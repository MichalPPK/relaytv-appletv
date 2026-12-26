import SwiftUI

@MainActor struct ChannelRow: View {
    @Environment(AppModel.self) private var model
    let channel: Channel

    var body: some View {
        let _ = model.guideVersion
        HStack(spacing: Device.isTV ? 20 : 12) {
            Text("\(channel.number)").monospacedDigit().font(Device.isTV ? .body : .caption).foregroundStyle(Theme.sub)
                .lineLimit(1).minimumScaleFactor(0.6).frame(width: Device.isTV ? 80 : 34, alignment: .trailing)
            Logo(url: channel.logo, size: Device.isTV ? 50 : 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(channel.name).lineLimit(1)
                if let p = model.guide.now(channel, at: model.now) {
                    HStack(spacing: 12) {
                        Text(p.title).font(.caption).foregroundStyle(Theme.sub).lineLimit(1)
                        if !Device.isPhone { ProgressView(value: p.progress(at: model.now)).frame(width: 120) }
                    }
                }
            }
            Spacer(minLength: 0)
            if channel.archiveDays > 0 { Image(systemName: "clock.arrow.circlepath").foregroundStyle(Theme.sub).accessibilityLabel("Catch-up") }
            if model.isFavourite(channel) { Image(systemName: "star.fill").foregroundStyle(.yellow).accessibilityLabel("Favourite") }
        }
        .contentShape(Rectangle())
    }
}

/** The press-and-hold menu of a channel. */
@MainActor struct ChannelMenu: View {
    @Environment(AppModel.self) private var model
    let channel: Channel
    let onCatchup: () -> Void

    var body: some View {
        Button(model.isFavourite(channel) ? "Remove from favourites" : "Add to favourites") { model.toggleFavourite(channel) }
        if channel.archiveDays > 0 { Button("Catch-up") { model.withPin(for: channel.groupId, onCatchup) } }
        if model.settings.multiView {
            Button("Start multi-view with this") { model.withPin(for: channel.groupId) { model.playMulti([channel]) } }
        }
    }
}

/** Favourites, recent, all, then every group (under its playlist's name when there are several). */
@MainActor struct GroupList: View {
    @Environment(AppModel.self) private var model
    let onPick: (GroupPick) -> Void

    var body: some View {
        let multi = Set(model.groups.map(\.sourceId)).count > 1
        let visible = model.visibleGroups
        ThemedList {
            Section {
                row(.favourites, "Favourites", "star")
                row(.recent, "Recently watched", "clock")
                row(.all, "All channels", "square.grid.2x2")
            }
            if multi {
                ForEach(model.sources.filter(\.enabled)) { s in
                    let gs = visible.filter { $0.sourceId == s.id }
                    if !gs.isEmpty {
                        Section(s.name) { ForEach(gs) { g in groupRow(g) } }
                    }
                }
            } else {
                Section("Groups") { ForEach(visible) { g in groupRow(g) } }
            }
        }
        .rowButtons()
    }

    private func row(_ pick: GroupPick, _ title: String, _ icon: String) -> some View {
        Button { onPick(pick) } label: {
            HStack {
                Label(title, systemImage: icon)
                Spacer()
                if model.livePick == pick { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
        }
    }

    private func groupRow(_ g: ChannelGroup) -> some View {
        Button {
            model.withPin(for: g.id) { onPick(.group(g.id)) }
        } label: {
            HStack {
                Text(g.name).lineLimit(1)
                Spacer()
                if model.lockedGroups.contains(g.id) && !model.pin.isEmpty { Image(systemName: "lock.fill").foregroundStyle(Theme.sub) }
                if model.livePick == .group(g.id) { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
        }
    }
}

/** Past programmes of one channel that can still be replayed, newest first. */
@MainActor struct CatchupSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let channel: Channel

    var body: some View {
        let now = Date()
        let past = model.guide.between(channel, now.addingTimeInterval(-Double(channel.archiveDays) * 86400), now)
            .filter { $0.start < now }.reversed()
        NavigationStack {
            Group {
                if past.isEmpty {
                    EmptyNote(title: "Nothing to replay", detail: "Catch-up needs the guide for this channel. Check TV guides in Settings.")
                } else {
                    ThemedList { ForEach(Array(past), id: \.self) { p in
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { model.playCatchup(channel, p) }
                        } label: {
                            HStack(spacing: 24) {
                                Text(Fmt.dayTime(p.start)).foregroundStyle(Theme.sub).lineLimit(1).minimumScaleFactor(0.7).frame(width: Device.isTV ? 340 : 130, alignment: .leading)
                                Text(p.title).lineLimit(1)
                                Spacer()
                                if p.isOn(at: now) { Text("Now").foregroundStyle(Theme.accent) }
                            }
                        }
                        .disabled(model.catchupURL(channel, p) == nil)
                    } }
                    .rowButtons()
                }
            }
            .navigationTitle("Catch-up · \(channel.name)")
            .inlineTitle()
            .closeButton { dismiss() }
        }
        .sheetSize()
    }
}

struct GuideSelection: Identifiable {
    let channel: Channel
    let programme: Programme
    var id: String { "\(channel.id)|\(programme.start.timeIntervalSince1970)" }
}

/** A programme's details, with Watch (now), Replay (catch-up) or nothing (later). */
@MainActor struct ProgrammeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let selection: GuideSelection

    var body: some View {
        let p = selection.programme, ch = selection.channel
        VStack(alignment: .leading, spacing: 24) {
            Text(p.title).font(.title2).bold()
            Text("\(ch.name)  ·  \(Fmt.dayTime(p.start)) – \(Fmt.time(p.end))").foregroundStyle(Theme.sub)
            if let d = p.desc, !d.isEmpty { Text(d).frame(maxWidth: 1200, alignment: .leading) }
            ButtonRow {
                if model.catchupURL(ch, p) != nil {
                    Button("Replay") { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { model.playCatchup(ch, p) } }
                }
                Button("Watch \(ch.name) live") { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { model.play(ch, from: [ch]) } }
                Button("Close", role: .cancel) { dismiss() }
            }
        }
        .padding(Metrics.sheetPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background)
        #if !os(tvOS)
        .buttonStyle(.bordered)
        #endif
        .sheetSize(560, 300)
    }
}
