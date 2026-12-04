import SwiftUI

/** Groups on the left, channels with what is on now on the right. */
@MainActor struct LiveView: View {
    @Environment(AppModel.self) private var model
    @State private var catchup: Channel?

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            GroupList { pick in model.livePick = pick }
                .frame(width: 480)
                .focusSection()
            channelColumn
                .focusSection()
        }
        .padding(.horizontal, 60)
        .sheet(item: $catchup) { ch in CatchupSheet(channel: ch).environment(model) }
    }

    @ViewBuilder private var channelColumn: some View {
        switch model.channelState {
        case .loading where model.channels.isEmpty:
            VStack(spacing: 20) { ProgressView(); Text("Loading channels…").foregroundStyle(Theme.sub) }.frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let why):
            EmptyNote(title: "No channels", detail: why + "\nCheck the playlist in Settings.")
        default:
            let list = model.channels(model.livePick)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(model.groupName(model.livePick)).font(.title3).bold()
                    Text("\(list.count)").foregroundStyle(Theme.sub)
                    Spacer()
                    if model.guideState == .loading { Text(model.guideNote).font(.caption).foregroundStyle(Theme.sub) }
                }
                if list.isEmpty {
                    EmptyNote(title: model.livePick == .favourites ? "No favourites yet" : "Nothing here",
                              detail: model.livePick == .favourites ? "Press and hold a channel, then choose Add to favourites." : nil)
                } else {
                    List(list) { ch in
                        Button { model.play(ch, from: list) } label: { ChannelRow(channel: ch) }
                            .contextMenu {
                                Button(model.isFavourite(ch) ? "Remove from favourites" : "Add to favourites") { model.toggleFavourite(ch) }
                                if ch.archiveDays > 0 { Button("Catch-up") { model.withPin(for: ch.groupId) { catchup = ch } } }
                            }
                    }
                }
            }
        }
    }
}

