import SwiftUI

/**
 * Live TV on iPhone, iPad and Mac. Wide windows show the groups next to the channels; narrow ones (Split View, portrait) pick the group
 * from the toolbar. Tap a channel to watch, swipe it for favourite or catch-up, or type to filter the list.
 */
@MainActor struct TouchLiveView: View {
    @Environment(AppModel.self) private var model
    @IsWide private var wide
    @State private var filter = ""
    @State private var catchup: Channel?
    @State private var pickingGroup = false

    var body: some View {
        Group {
            if wide {
                HStack(spacing: 0) {
                    GroupList { model.livePick = $0 }
                        .frame(width: 300)
                    Divider()
                    channels
                }
            } else {
                channels
            }
        }
        .navigationTitle(model.groupName(model.livePick))
        .inlineTitle()
        .toolbar {
            if !wide {
                ToolbarItem(placement: .barLeading) {
                    Button { pickingGroup = true } label: { Label("Groups", systemImage: "line.3.horizontal.decrease.circle") }
                }
            }
            ToolbarItem(placement: .barTrailing) {
                Button { Task { await model.reloadChannels() } } label: { Label("Reload", systemImage: "arrow.clockwise") }
                    .disabled(model.channelState == .loading)
            }
            if model.settings.multiView && !model.channels.isEmpty {
                ToolbarItem(placement: .barTrailing) {
                    Button { model.playMulti([]) } label: { Label("Multi-view", systemImage: "rectangle.split.2x2") }
                }
            }
        }
        .filterBox($filter, prompt: "Filter channels")
        .background(Theme.background)
        .sheet(item: $catchup) { ch in CatchupSheet(channel: ch).environment(model) }
        .sheet(isPresented: $pickingGroup) {
            NavigationStack {
                GroupList { model.livePick = $0; pickingGroup = false }
                    .navigationTitle("Groups")
                    .inlineTitle()
                    .closeButton { pickingGroup = false }
            }
            .environment(model)
        }
    }

    @ViewBuilder private var channels: some View {
        switch model.channelState {
        case .loading where model.channels.isEmpty:
            VStack(spacing: 16) { ProgressView(); Text("Loading channels…").foregroundStyle(Theme.sub) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let why):
            EmptyNote(title: "No channels", detail: why + "\nCheck the playlist in Settings.")
        default:
            let all = model.channels(model.livePick)
            let q = filter.trimmingCharacters(in: .whitespaces)
            let list = q.isEmpty ? all : all.filter { $0.name.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            if list.isEmpty {
                EmptyNote(title: model.livePick == .favourites && q.isEmpty ? "No favourites yet" : "Nothing here",
                          detail: model.livePick == .favourites && q.isEmpty ? "Press and hold a channel, or swipe it to the left, and choose Favourite." : nil)
            } else {
                List(list) { ch in
                    Button { model.play(ch, from: list) } label: { ChannelRow(channel: ch) }
                        .listRowBackground(Color.clear)
                        .swipeActions(edge: .trailing) {
                            Button { model.toggleFavourite(ch) } label: {
                                Label("Favourite", systemImage: model.isFavourite(ch) ? "star.slash" : "star")
                            }
                            .tint(.yellow)
                            if ch.archiveDays > 0 {
                                Button { model.withPin(for: ch.groupId) { catchup = ch } } label: { Label("Catch-up", systemImage: "clock.arrow.circlepath") }
                                    .tint(Theme.accent)
                            }
                        }
                        .contextMenu {
                            ChannelMenu(channel: ch) { catchup = ch }
                        }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .rowButtons()
                .overlay(alignment: .bottom) {
                    if model.guideState == .loading {
                        Text(model.guideNote).font(.caption).padding(8).background(.thinMaterial, in: Capsule()).padding()
                    }
                }
            }
        }
    }
}
