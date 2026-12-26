import SwiftUI

/**
 * Several channels at once: up to four, or two on iPhone. One of them has the sound.
 * Touch and Mac: tap a picture for its sound, tap it again for its menu. Apple TV: move to a picture for its sound, Select for its menu.
 */
@MainActor struct MultiViewScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var tiles: [Tile]
    @State private var active: UUID?
    @State private var picking: Picking?
    @State private var menuFor: Tile?
    @State private var visible = true
    @FocusState private var focused: UUID?

    struct Tile: Identifiable, Equatable {
        let id = UUID()
        var channel: Channel
    }

    /** What the channel list is open for: an extra picture, or another channel in an existing one. */
    private struct Picking: Identifiable {
        let id = UUID()
        let replacing: UUID?
    }

    private let limit = Device.isPhone ? 2 : 4
    private static let addId = UUID()

    init(request: PlayRequest) {
        let first = request.zapList.prefix(Device.isPhone ? 2 : 4).map { Tile(channel: $0) }
        _tiles = State(initialValue: Array(first))
        _active = State(initialValue: first.first?.id)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { geo in
                let cells = tiles.count + (tiles.count < limit ? 1 : 0)
                // Two pictures go above each other when the screen is taller than wide.
                let columns = cells <= 1 ? 1 : (cells == 2 && geo.size.height > geo.size.width ? 1 : 2)
                let rows = max(1, Int((Double(cells) / Double(columns)).rounded(.up)))
                let gap: CGFloat = Device.isTV ? 24 : 6
                let w = (geo.size.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
                let h = (geo.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
                VStack(spacing: gap) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: gap) {
                            ForEach(0..<columns, id: \.self) { c in
                                let i = r * columns + c
                                if i < tiles.count { tile(tiles[i]).frame(width: w, height: h) }
                                else if i < cells { addButton.frame(width: w, height: h) }
                            }
                        }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .padding(Device.isTV ? 30 : 0)
            #if !os(tvOS)
            VStack {
                HStack {
                    Button { close() } label: {
                        Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40).background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.escape, modifiers: [])
                    .accessibilityLabel("Close multi-view")
                    Spacer()
                }
                Spacer()
            }
            .padding(14)
            #endif
        }
        #if os(tvOS)
        .onExitCommand { close() }
        .onChange(of: focused) { _, f in if let f, tiles.contains(where: { $0.id == f }) { active = f } }
        #endif
        .confirmationDialog(menuFor?.channel.name ?? "", isPresented: Binding(get: { menuFor != nil }, set: { if !$0 { menuFor = nil } }),
                            titleVisibility: .visible, presenting: menuFor) { t in
            Button("Full screen") { fullScreen(t) }
            Button("Change channel") { picking = Picking(replacing: t.id) }
            Button("Remove", role: .destructive) { remove(t) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $picking) { p in
            ChannelPicker { ch in
                picking = nil
                choose(ch, replacing: p.replacing)
            }
            .environment(model)
        }
        .onAppear {
            KeepAwake.shared.begin()
            focused = tiles.first?.id ?? Self.addId
            if tiles.isEmpty { picking = Picking(replacing: nil) }
        }
        .onDisappear { KeepAwake.shared.end() }
        .onChange(of: phase) { _, now in
            #if !os(macOS)
            if now == .background { visible = false }
            if now == .active, !visible {
                tiles.removeAll { model.isLocked($0.channel.groupId) }
                visible = true
            }
            #endif
        }
    }

    private func tile(_ t: Tile) -> some View {
        Button { pressed(t) } label: {
            ZStack(alignment: .bottomLeading) {
                Color.black
                if visible {
                    MultiTile(channel: t.channel, sound: active == t.id && picking == nil).id("\(t.id)|\(t.channel.id)")
                }
                HStack(spacing: 8) {
                    if active == t.id { Image(systemName: "speaker.wave.2.fill").accessibilityLabel("Sound on") }
                    Text(t.channel.name).lineLimit(1)
                }
                .font(Device.isTV ? .callout : .caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
                .padding(8)
            }
            .contentShape(Rectangle())
            .overlay(Rectangle().stroke(active == t.id ? Theme.accent : .clear, lineWidth: Device.isTV ? 6 : 3))
        }
        .buttonStyle(BareButtonStyle())
        .focused($focused, equals: t.id)
    }

    private var addButton: some View {
        Button { picking = Picking(replacing: nil) } label: {
            AddLabel()
        }
        .buttonStyle(BareButtonStyle())
        .focused($focused, equals: Self.addId)
    }

    private struct AddLabel: View {
        @Environment(\.isFocused) private var lit

        var body: some View {
            VStack(spacing: 10) {
                Image(systemName: "plus.circle").font(.system(size: Device.isTV ? 70 : 40))
                Text("Add a channel")
            }
            .foregroundStyle(lit ? Theme.onAccent : Theme.sub)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(lit ? Theme.accent : Theme.panel)
            .contentShape(Rectangle())
        }
    }

    private func pressed(_ t: Tile) {
        if Device.isTV || active == t.id { menuFor = t } else { active = t.id }
    }

    private func choose(_ ch: Channel, replacing: UUID?) {
        model.noteWatched(ch)
        if let id = replacing, let i = tiles.firstIndex(where: { $0.id == id }) {
            tiles[i].channel = ch
            active = id
        } else if tiles.count < limit {
            let t = Tile(channel: ch)
            tiles.append(t)
            active = t.id
            focused = t.id
        }
    }

    private func remove(_ t: Tile) {
        tiles.removeAll { $0.id == t.id }
        if active == t.id { active = tiles.first?.id }
        if tiles.isEmpty { close() }
    }

    private func fullScreen(_ t: Tile) {
        let list = tiles.map(\.channel)
        model.play(t.channel, from: list)
    }

    private func close() { model.nowPlaying = nil }
}

/** One picture of the multi-view, with its own player. */
@MainActor private struct MultiTile: View {
    @Environment(AppModel.self) private var model
    @StateObject private var engine = VLCEngine()
    let channel: Channel
    let sound: Bool
    @State private var retries = 0

    var body: some View {
        ZStack {
            PlayerSurface(engine: engine).allowsHitTesting(false)
            if engine.failed { Text("Not responding").foregroundStyle(.white) } else if engine.buffering { ProgressView().tint(.white) }
        }
        .onAppear { engine.muted = !sound; start() }
        .onDisappear { engine.stop() }
        .onChange(of: sound) { _, on in engine.muted = !on }
        .onChange(of: engine.failed) { _, failed in if failed { again() } }
        .onChange(of: engine.ended) { _, ended in if ended { again() } }
    }

    private func start() { engine.open(model.playURL(channel), startSeconds: 0, settings: model.settings, subtitles: false) }

    private func again() {
        guard retries < 2 else { return }
        retries += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { start() }
    }
}

/** Groups, then the channels in one. Locked groups are left out until the PIN has been entered in Live TV. */
@MainActor struct ChannelPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let onPick: (Channel) -> Void

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    link(.favourites, "star")
                    link(.recent, "clock")
                    link(.all, "square.grid.2x2")
                }
                Section("Groups") {
                    ForEach(model.groups.filter { !model.isLocked($0.id) }) { g in
                        NavigationLink(g.name) { PickList(pick: .group(g.id), onPick: onPick) }
                    }
                }
            }
            .rowButtons()
            .navigationTitle("Choose a channel")
            .inlineTitle()
            .closeButton("Cancel") { dismiss() }
        }
        .sheetSize(480, 560)
    }

    private func link(_ pick: GroupPick, _ icon: String) -> some View {
        NavigationLink { PickList(pick: pick, onPick: onPick) } label: { Label(model.groupName(pick), systemImage: icon) }
    }

    private struct PickList: View {
        @Environment(AppModel.self) private var model
        let pick: GroupPick
        let onPick: (Channel) -> Void
        @State private var filter = ""

        var body: some View {
            let open = model.channels(pick).filter { !model.isLocked($0.groupId) }
            let list = filter.isEmpty ? open : open.filter { $0.name.localizedCaseInsensitiveContains(filter) }
            ThemedList {
                if list.isEmpty { Text("Nothing here").foregroundStyle(Theme.sub) }
                ForEach(list) { ch in Button { onPick(ch) } label: { ChannelRow(channel: ch) } }
            }
            .rowButtons()
            .filterBox($filter, prompt: "Filter channels")
            .navigationTitle(model.groupName(pick))
            .inlineTitle()
        }
    }
}
