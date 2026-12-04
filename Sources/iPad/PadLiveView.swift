import SwiftUI

/**
 * Live TV on iPad. Wide windows show the groups next to the channels; narrow ones (Split View, portrait) pick the group
 * from the toolbar. Tap a channel to watch, swipe it for favourite or catch-up, or type to filter the list.
 */
@MainActor struct PadLiveView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var filter = ""
    @State private var catchup: Channel?
    @State private var pickingGroup = false

    var body: some View {
        Group {
            if sizeClass == .regular {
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
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if sizeClass != .regular {
                ToolbarItem(placement: .topBarLeading) {
                    Button { pickingGroup = true } label: { Label("Groups", systemImage: "line.3.horizontal.decrease.circle") }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { Task { await model.reloadChannels() } } label: { Label("Reload", systemImage: "arrow.clockwise") }
                    .disabled(model.channelState == .loading)
            }
        }
        .searchable(text: $filter, placement: .navigationBarDrawer(displayMode: .always), prompt: "Filter channels")
        .sheet(item: $catchup) { ch in CatchupSheet(channel: ch).environment(model) }
        .sheet(isPresented: $pickingGroup) {
            NavigationStack {
                GroupList { model.livePick = $0; pickingGroup = false }
                    .navigationTitle("Groups")
                    .toolbar { Button("Done") { pickingGroup = false } }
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
                          detail: model.livePick == .favourites && q.isEmpty ? "Swipe a channel to the left and tap the star." : nil)
            } else {
                List(list) { ch in
                    Button { model.play(ch, from: list) } label: { ChannelRow(channel: ch) }
                        .foregroundStyle(Theme.text)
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
                            Button(model.isFavourite(ch) ? "Remove from favourites" : "Add to favourites") { model.toggleFavourite(ch) }
                            if ch.archiveDays > 0 { Button("Catch-up") { model.withPin(for: ch.groupId) { catchup = ch } } }
                        }
                }
                .listStyle(.plain)
                .overlay(alignment: .bottom) {
                    if model.guideState == .loading {
                        Text(model.guideNote).font(.caption).padding(8).background(.thinMaterial, in: Capsule()).padding()
                    }
                }
            }
        }
    }
}
