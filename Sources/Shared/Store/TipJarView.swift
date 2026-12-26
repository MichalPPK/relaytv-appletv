import StoreKit
import SwiftUI

@MainActor struct TipJarView: View {
    @Environment(TipJar.self) private var jar
    @Environment(\.purchase) private var purchase

    var body: some View {
        ThemedList {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Label(jar.hasTipped ? "Thank you for your support" : "Enjoying PRX RelayTV?", systemImage: "heart.fill")
                        .font(.headline).foregroundStyle(Theme.accent)
                    Text("Everything in the app is free, with no ads. If you would like to help with its upkeep, you can leave a tip. Tips are optional and unlock nothing extra.")
                        .foregroundStyle(Theme.text)
                }
                .padding(.vertical, 6)
            }
            Section {
                switch jar.phase {
                case .idle, .loading:
                    ProgressView().frame(maxWidth: .infinity)
                case .unavailable:
                    Text("The App Store is not available right now.").foregroundStyle(Theme.sub)
                    Button("Try again") { Task { await jar.load() } }
                case .ready:
                    ForEach(jar.products) { p in
                        Button { Task { await jar.buy(p) { try await purchase($0) } } } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(p.displayName)
                                    Text(p.description).font(.caption).opacity(0.75)
                                }
                                Spacer()
                                if jar.buying == p.id { ProgressView() } else { Text(p.displayPrice).bold().monospacedDigit() }
                            }
                            .contentShape(Rectangle())
                        }
                        .disabled(jar.buying != nil)
                    }
                }
            } footer: {
                if let note = jar.note { Text(note).foregroundStyle(Theme.accent) }
            }
        }
        .rowButtons()
        .navigationTitle("Tip jar")
        .task { await jar.load() }
    }
}
