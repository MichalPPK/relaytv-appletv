import SwiftUI

/** The TV guide grid: three hours across, channels of the chosen group down. */
@MainActor struct GuideView: View {
    @Environment(AppModel.self) private var model
    @State private var page = 0
    @State private var pickingGroup = false
    @State private var info: GuideSelection?

    private let minutes = 180
    private let perMinute: CGFloat = 7.5
    private let nameWidth: CGFloat = 330

    private var windowStart: Date {
        let t = model.now.timeIntervalSince1970
        return Date(timeIntervalSince1970: (t / 1800).rounded(.down) * 1800 + Double(page * minutes) * 60)
    }

    var body: some View {
        let start = windowStart
        let end = start.addingTimeInterval(Double(minutes) * 60)
        let list = model.channels(model.livePick)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 24) {
                Button { pickingGroup = true } label: { Label(model.groupName(model.livePick), systemImage: "line.3.horizontal.decrease") }
                Button { page -= 1 } label: { Image(systemName: "chevron.left") }
                Button("Now") { page = 0 }
                Button { page += 1 } label: { Image(systemName: "chevron.right") }
                Spacer()
                Text(Fmt.dayTime(start)).foregroundStyle(Theme.sub)
            }
            .focusSection()
            HStack(spacing: 0) {
                Color.clear.frame(width: nameWidth, height: 1)
                ForEach(0..<(minutes / 30), id: \.self) { i in
                    Text(Fmt.time(start.addingTimeInterval(Double(i) * 1800))).font(.caption).foregroundStyle(Theme.sub)
                        .frame(width: perMinute * 30, alignment: .leading)
                }
            }
            if model.guide.isEmpty {
                EmptyNote(title: model.guideState == .loading ? "Loading the guide…" : "No guide loaded",
                          detail: model.guideState == .loading ? model.guideNote : "Add a TV guide in Settings, or turn on the playlist's own guide.")
            } else if list.isEmpty {
                EmptyNote(title: "No channels in this group")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(list) { ch in row(ch, list: list, start: start, end: end) }
                    }
                    .padding(.vertical, 10)
                }
                .focusSection()
            }
        }
        .padding(.horizontal, 60)
        .sheet(isPresented: $pickingGroup) {
            NavigationStack {
                GroupList { pick in model.livePick = pick; pickingGroup = false }.navigationTitle("Group")
            }
            .environment(model)
        }
        .sheet(item: $info) { sel in ProgrammeSheet(selection: sel).environment(model) }
    }

    private func row(_ ch: Channel, list: [Channel], start: Date, end: Date) -> some View {
        let _ = model.guideVersion
        let progs = model.guide.between(ch, start, end)
        return HStack(spacing: 0) {
            Button { model.play(ch, from: list) } label: {
                GuideCell(title: "\(ch.number)  \(ch.name)", detail: nil, live: false, past: false)
            }
            .buttonStyle(BareButtonStyle())
            .frame(width: nameWidth - 8, height: 76)
            .padding(.trailing, 8)
            if progs.isEmpty {
                Button { model.play(ch, from: list) } label: { GuideCell(title: "No information", detail: nil, live: false, past: false) }
                    .buttonStyle(BareButtonStyle())
                    .frame(width: perMinute * CGFloat(minutes), height: 76)
            } else {
                ForEach(segments(progs, start: start, end: end), id: \.offset) { seg in
                    if let p = seg.programme {
                        Button { tapped(ch, p, list: list) } label: {
                            GuideCell(title: p.title, detail: Fmt.span(p), live: p.isOn(at: model.now), past: p.end <= model.now)
                        }
                        .buttonStyle(BareButtonStyle())
                        .frame(width: max(seg.width - 4, 10), height: 76)
                        .padding(.trailing, 4)
                    } else {
                        Color.clear.frame(width: seg.width, height: 76)
                    }
                }
            }
        }
    }

    private struct Segment { let offset: Int; let width: CGFloat; let programme: Programme? }

    /** Programmes clipped to the window, with empty space where the guide has nothing. */
    private func segments(_ progs: [Programme], start: Date, end: Date) -> [Segment] {
        var out: [Segment] = []
        var cursor = start
        for p in progs {
            let s = max(p.start, cursor), e = min(p.end, end)
            guard e > s else { continue }
            if s > cursor { out.append(Segment(offset: out.count, width: CGFloat(s.timeIntervalSince(cursor) / 60) * perMinute, programme: nil)) }
            out.append(Segment(offset: out.count, width: CGFloat(e.timeIntervalSince(s) / 60) * perMinute, programme: p))
            cursor = e
        }
        return out
    }

    private func tapped(_ ch: Channel, _ p: Programme, list: [Channel]) {
        if p.isOn(at: Date()) { model.play(ch, from: list) } else { info = GuideSelection(channel: ch, programme: p) }
    }
}

@MainActor struct GuideCell: View {
    @Environment(\.isFocused) private var focused
    let title: String
    let detail: String?
    let live: Bool
    let past: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout).lineLimit(1)
            if let detail { Text(detail).font(.caption2).lineLimit(1).opacity(0.75) }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(focused ? Theme.onAccent : (past ? Theme.sub : Theme.text))
        .background(focused ? Theme.accent : (live ? Theme.panel2 : Theme.panel), in: RoundedRectangle(cornerRadius: 10))
        .scaleEffect(focused ? 1.03 : 1)
        .animation(.easeOut(duration: 0.12), value: focused)
    }
}

