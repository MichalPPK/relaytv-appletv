import SwiftUI

enum Theme {
    static let bg = Color(red: 15 / 255, green: 27 / 255, blue: 45 / 255)
    static let panel = Color(red: 19 / 255, green: 35 / 255, blue: 61 / 255)
    static let panel2 = Color(red: 28 / 255, green: 48 / 255, blue: 80 / 255)
    static let text = Color(red: 234 / 255, green: 242 / 255, blue: 255 / 255)
    static let sub = Color(red: 159 / 255, green: 178 / 255, blue: 204 / 255)
    static let accent = Color(red: 79 / 255, green: 163 / 255, blue: 255 / 255)
    static let onAccent = Color(red: 4 / 255, green: 16 / 255, blue: 31 / 255)

    static var background: some View {
        LinearGradient(colors: [Color(red: 22 / 255, green: 42 / 255, blue: 72 / 255), bg], startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()
    }
}

/** A channel logo, or a plain tile with a TV symbol. */
@MainActor struct Logo: View {
    let url: String?
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(Theme.panel2)
            if let url, let u = URL(string: url) {
                AsyncImage(url: u) { img in img.resizable().scaledToFit().padding(4) } placeholder: { Image(systemName: "tv").foregroundStyle(Theme.sub) }
            } else {
                Image(systemName: "tv").foregroundStyle(Theme.sub)
            }
        }
        .frame(width: size * 1.4, height: size)
    }
}

/** A message in the middle of an empty area. */
@MainActor struct EmptyNote: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            Text(title).font(.title3).foregroundStyle(Theme.text)
            if let detail { Text(detail).foregroundStyle(Theme.sub).multilineTextAlignment(.center).frame(maxWidth: 900) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/** The app's logo, from the asset catalog. */
@MainActor struct RelayLogo: View {
    var size: CGFloat = 80
    var body: some View {
        Image("Logo").resizable().scaledToFit().frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.22))
    }
}

enum AppInfo {
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
}

/** The start-up pictures that ship with the app (asset names "Splash-<id>"). Free on Apple TV. */
enum SplashPictures {
    static let all: [(id: String, name: String)] = [
        ("default", "PRX RelayTV (original)"), ("signal", "Midnight signal"), ("aurora", "Aurora"),
        ("horizon", "Neon horizon"), ("space", "Deep space"),
    ]
    static func asset(_ id: String) -> String { all.contains { $0.id == id } ? "Splash-\(id)" : "Splash-default" }
}

/** Start-up screen: the chosen picture with the logo, name and version on top. */
@MainActor struct SplashView: View {
    let picture: String
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Image(SplashPictures.asset(picture)).resizable().scaledToFill().ignoresSafeArea()
            LinearGradient(colors: [.clear, Theme.bg.opacity(0.85)], startPoint: .center, endPoint: .bottom).ignoresSafeArea()
            HStack(spacing: 20) {
                RelayLogo(size: 90)
                Text("PRX RelayTV").font(.system(size: 52, weight: .semibold))
                ProgressView().tint(Theme.accent).padding(.leading, 20)
            }
            .padding(.leading, 90).padding(.bottom, 70)
        }
        .overlay(alignment: .topTrailing) {
            Text("v\(AppInfo.version)").font(.caption).foregroundStyle(.white.opacity(0.6)).padding(40)
        }
    }
}

/** Asks for the PIN, then runs what was waiting for it. */
@MainActor struct PinSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let prompt: PinPrompt
    @State private var entered = ""
    @State private var wrong = false

    var body: some View {
        VStack(spacing: 30) {
            Image(systemName: "lock.fill").font(.system(size: 60)).foregroundStyle(Theme.accent)
            Text(prompt.reason).font(.title3)
            SecureField("PIN", text: $entered).keyboardType(.numberPad).frame(width: 500)
                .onSubmit(check)
            if wrong { Text("Wrong PIN. Try again.").foregroundStyle(.red) }
            HStack(spacing: 30) {
                Button("Unlock", action: check)
                Button("Cancel", role: .cancel) { dismiss() }
            }
        }
        .padding(80)
    }

    private func check() {
        if model.checkPin(entered) {
            let action = prompt.onSuccess
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { action() }
        } else {
            wrong = true
            entered = ""
        }
    }
}
