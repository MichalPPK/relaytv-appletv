import SwiftUI
import Observation

/** One look for the whole app. The accent colour is chosen separately. The same set as the Android app. */
struct ThemePalette: Identifiable {
    let id: String, name: String
    let bg: UInt32, panel: UInt32, panel2: UInt32, text: UInt32, sub: UInt32, glow: UInt32

    static let all = [
        ThemePalette(id: "midnight", name: "Midnight blue", bg: 0x0F1B2D, panel: 0x13233D, panel2: 0x213656, text: 0xEAF2FF, sub: 0x9FB2CC, glow: 0x7A3FA8),
        ThemePalette(id: "black", name: "Black (OLED)", bg: 0x000000, panel: 0x111111, panel2: 0x2A2A2A, text: 0xF2F2F2, sub: 0xA6A6A6, glow: 0x000000),
        ThemePalette(id: "slate", name: "Slate grey", bg: 0x1A1D23, panel: 0x232830, panel2: 0x383E4A, text: 0xEDEFF3, sub: 0xA2A9B6, glow: 0x4A5568),
        ThemePalette(id: "forest", name: "Forest green", bg: 0x0E1D17, panel: 0x14291F, panel2: 0x244A38, text: 0xE8F6EE, sub: 0x9DBBAA, glow: 0x2E7D5B),
        ThemePalette(id: "wine", name: "Wine red", bg: 0x1F0F16, panel: 0x2B1621, panel2: 0x4F2A3C, text: 0xFAEAF0, sub: 0xC4A3B2, glow: 0x8E2B52),
        ThemePalette(id: "crimson", name: "Crimson red", bg: 0x220C0E, panel: 0x301214, panel2: 0x5A2326, text: 0xFFECEC, sub: 0xD0A3A5, glow: 0xC0392B),
        ThemePalette(id: "rose", name: "Rose pink", bg: 0x26111C, panel: 0x35182A, panel2: 0x633353, text: 0xFFEEF6, sub: 0xD7A9C2, glow: 0xE6639F),
        ThemePalette(id: "sunset", name: "Sunset orange", bg: 0x24150B, panel: 0x33200F, panel2: 0x5E3A1C, text: 0xFFF1E4, sub: 0xD2B08E, glow: 0xE67E22),
        ThemePalette(id: "ocean", name: "Ocean teal", bg: 0x0B1E22, panel: 0x10292E, panel2: 0x1F4A52, text: 0xE6F8FA, sub: 0x9CC0C6, glow: 0x1FA3A3),
        ThemePalette(id: "royal", name: "Royal purple", bg: 0x171027, panel: 0x21173A, panel2: 0x3F2E6B, text: 0xF1EBFF, sub: 0xB6A7D8, glow: 0x8E44AD),
        ThemePalette(id: "laura", name: "Laura", bg: 0x211628, panel: 0x2E1F38, panel2: 0x553C6B, text: 0xFDF0FF, sub: 0xCDB0DD, glow: 0xD96CC0),
        ThemePalette(id: "misiu", name: "Misiu", bg: 0x1F1610, panel: 0x2E2016, panel2: 0x5A4030, text: 0xFFF4E6, sub: 0xCBB297, glow: 0xC98A3C),
    ]
}

struct AccentChoice: Identifiable {
    let id: String, name: String
    let color: UInt32

    static let all = [
        AccentChoice(id: "sky", name: "Sky blue", color: 0x4DA8F0),
        AccentChoice(id: "teal", name: "Teal", color: 0x2CB5A0),
        AccentChoice(id: "green", name: "Green", color: 0x3CC47C),
        AccentChoice(id: "gold", name: "Gold", color: 0xE0B040),
        AccentChoice(id: "orange", name: "Orange", color: 0xF08A2E),
        AccentChoice(id: "pink", name: "Pink", color: 0xE9589F),
        AccentChoice(id: "violet", name: "Violet", color: 0x8F68F0),
    ]
}

/** The theme in use. Views that read a colour from [Theme] redraw when it changes. */
@Observable final class ThemeStore {
    static let shared = ThemeStore()
    var palette = ThemePalette.all[0]
    var accent = AccentChoice.all[0]

    func set(theme: String, accent accentId: String) {
        palette = ThemePalette.all.first { $0.id == theme } ?? ThemePalette.all[0]
        accent = AccentChoice.all.first { $0.id == accentId } ?? AccentChoice.all[0]
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

enum Theme {
    static var bg: Color { Color(rgb: ThemeStore.shared.palette.bg) }
    static var panel: Color { Color(rgb: ThemeStore.shared.palette.panel) }
    static var panel2: Color { Color(rgb: ThemeStore.shared.palette.panel2) }
    static var text: Color { Color(rgb: ThemeStore.shared.palette.text) }
    static var sub: Color { Color(rgb: ThemeStore.shared.palette.sub) }
    static var accent: Color { Color(rgb: ThemeStore.shared.accent.color) }
    static let onAccent = Color(red: 4 / 255, green: 16 / 255, blue: 31 / 255)

    static var background: some View { ThemeBackground() }
}

struct ThemeBackground: View {
    var body: some View {
        let glow = Color(rgb: ThemeStore.shared.palette.glow).opacity(ThemeStore.shared.palette.glow == 0 ? 0 : 0.22)
        ZStack {
            Theme.bg
            LinearGradient(colors: [glow, .clear], startPoint: .topLeading, endPoint: .center)
        }
        .ignoresSafeArea()
    }
}

/** A picture from the web, or from the app itself when the address starts with "asset:" (the built-in demo). */
struct Art<Fallback: View>: View {
    let address: String?
    var fill = true
    @ViewBuilder let fallback: Fallback

    var body: some View {
        if let address, address.hasPrefix("asset:") {
            fitted(Image(String(address.dropFirst(6))))
        } else if let address, let u = URL(string: address) {
            AsyncImage(url: u) { fitted($0) } placeholder: { fallback }
        } else {
            fallback
        }
    }

    @ViewBuilder private func fitted(_ image: Image) -> some View {
        if fill { image.resizable().scaledToFill() } else { image.resizable().scaledToFit() }
    }
}

/** A channel logo, or a plain tile with a TV symbol. */
@MainActor struct Logo: View {
    let url: String?
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(Theme.panel2)
            Art(address: url, fill: false) { Image(systemName: "tv").foregroundStyle(Theme.sub) }.padding(4)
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

    static let privacyAddress = "https://relaytv.pawel.win/apple/privacy.html"
    static let supportAddress = "https://relaytv.pawel.win/apple/support.html"

    static let privacyText = """
    PRX RelayTV collects nothing. There are no accounts, no ads, no analytics and no tracking.

    Your playlists, logins, favourites and watch positions stay on this device. Logins and the parental PIN are kept in the system Keychain.

    The app connects only to the playlist, guide and stream addresses you enter, and to the picture addresses those lists contain. Your provider can see those requests, as with any player.

    The demo connects to public servers that host freely licensed films and test streams.

    Tips are handled by Apple. The app only learns that a tip was made.
    """

    static let creditsText = """
    Playback uses VLCKit (TVVLCKit, MobileVLCKit) by VideoLAN, unmodified, under the GNU Lesser General Public License 2.1 or later. Its source code is at https://code.videolan.org/videolan/VLCKit. The library is a separate framework inside the app.

    VLC and VideoLAN are trademarks of VideoLAN. PRX RelayTV is not made or endorsed by VideoLAN.

    Demo films, all licensed under Creative Commons Attribution (CC BY):

    Big Buck Bunny (www.bigbuckbunny.org), Tears of Steel (www.tearsofsteel.org) and Caminandes: Llamigos. © Blender Foundation, www.blender.org.

    The demo's guide and pictures were made for this app. Its test streams are published by Apple for developers.
    """

    /** The licence text that ships with the app. */
    static var lgpl: String {
        guard let u = Bundle.main.url(forResource: "LGPL-2.1", withExtension: "txt"), let s = try? String(contentsOf: u, encoding: .utf8) else {
            return "https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html"
        }
        return s
    }
}

/** The start-up pictures that ship with the app (asset names "Splash-<id>"). */
enum SplashPictures {
    static let all: [(id: String, name: String)] = [
        ("signal", "Midnight signal"), ("aurora", "Aurora"), ("horizon", "Neon horizon"), ("space", "Deep space"),
    ]
    static func asset(_ id: String) -> String { all.contains { $0.id == id } ? "Splash-\(id)" : "Splash-signal" }
}

/** Start-up screen: the chosen picture with the logo, name and version on top. */
@MainActor struct SplashView: View {
    let picture: String
    private let scale: CGFloat = Device.isTV ? 1 : (Device.isPhone ? 0.5 : 0.7)

    var body: some View {
        // The picture sits in the background so that its own size never pushes the logo off a narrow screen.
        VStack {
            HStack { Spacer(); Text("v\(AppInfo.version)").font(.caption).foregroundStyle(.white.opacity(0.6)) }
            Spacer()
            HStack(spacing: 20 * scale) {
                RelayLogo(size: 90 * scale)
                Text("PRX RelayTV").font(.system(size: 52 * scale, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                ProgressView().tint(Theme.accent).padding(.leading, 20 * scale)
                Spacer()
            }
        }
        .padding(.horizontal, 80 * scale).padding(.vertical, 60 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Image(SplashPictures.asset(picture)).resizable().scaledToFill()
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            }
            .ignoresSafeArea()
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
        VStack(spacing: Device.isTV ? 30 : 18) {
            Image(systemName: "lock.fill").font(.system(size: Device.isTV ? 60 : 40)).foregroundStyle(Theme.accent)
            Text(prompt.reason).font(.title3).multilineTextAlignment(.center)
            SecureField("PIN", text: $entered).numberPad().frame(maxWidth: Device.isTV ? 500 : 260)
                #if !os(tvOS)
                .textFieldStyle(.roundedBorder)
                #endif
                .onSubmit(check)
            if wrong { Text("Wrong PIN. Try again.").foregroundStyle(.red) }
            HStack(spacing: Metrics.buttonGap) {
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Unlock", action: check).keyboardAction()
            }
        }
        .padding(Metrics.sheetPadding)
        .sheetSize(380, 260)
        #if os(iOS)
        .presentationDetents([.medium])
        #endif
    }

    private func check() {
        if model.checkPin(entered) {
            let action = prompt.onSuccess
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { action() }
        } else {
            wrong = true
            entered = ""
        }
    }
}

private extension View {
    /** Return presses this button. */
    @ViewBuilder func keyboardAction() -> some View {
        #if os(tvOS)
        self
        #else
        self.keyboardShortcut(.defaultAction)
        #endif
    }
}
