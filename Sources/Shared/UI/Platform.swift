import SwiftUI

/*
 * The differences between Apple TV, iPhone/iPad and Mac, in one place, so the screens themselves stay free of #if.
 */

/** True in a wide window (iPad, Mac, Apple TV); false on iPhone and in narrow iPad windows. */
@propertyWrapper struct IsWide: DynamicProperty {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var size
    var wrappedValue: Bool { size == .regular }
    #else
    var wrappedValue: Bool { true }
    #endif
}

@MainActor enum Device {
    static var isPhone: Bool {
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .phone
        #else
        return false
        #endif
    }

    static var isTV: Bool {
        #if os(tvOS)
        return true
        #else
        return false
        #endif
    }

    static var name: String {
        #if os(tvOS)
        return "Apple TV"
        #elseif os(macOS)
        return "Mac"
        #else
        return isPhone ? "iPhone" : "iPad"
        #endif
    }
}

/** Sizes that differ between a TV across the room and a screen in the hand. */
@MainActor enum Metrics {
    static let detailPoster = Device.isTV ? CGSize(width: 400, height: 600) : (Device.isPhone ? CGSize(width: 150, height: 225) : CGSize(width: 220, height: 330))
    static let showPoster = Device.isTV ? CGSize(width: 320, height: 480) : (Device.isPhone ? CGSize(width: 120, height: 180) : CGSize(width: 200, height: 300))
    static let sheetPadding: CGFloat = Device.isTV ? 80 : (Device.isPhone ? 20 : 28)
    static let gap: CGFloat = Device.isTV ? 60 : 28
    static let buttonGap: CGFloat = Device.isTV ? 30 : 12
}

#if !os(tvOS)
extension ToolbarItemPlacement {
    #if os(macOS)
    static let barLeading: ToolbarItemPlacement = .navigation
    static let barTrailing: ToolbarItemPlacement = .primaryAction
    #else
    static let barLeading: ToolbarItemPlacement = .topBarLeading
    static let barTrailing: ToolbarItemPlacement = .topBarTrailing
    #endif
}
#endif

/** Rows made of a Button: the whole row is clickable on the Mac, and looks like a row, not a push button. */
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/** A button that shows only its content: no system focus look. Used for the full-screen video and guide cells. */
struct BareButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

extension View {
    /** A focus section on Apple TV (helps the remote move between columns); nothing elsewhere. */
    @ViewBuilder func tvFocusSection() -> some View {
        #if os(tvOS)
        self.focusSection()
        #else
        self
        #endif
    }

    /** For lists whose rows are buttons. Apple TV keeps its own look: a focused row turns white with dark text. */
    @ViewBuilder func rowButtons() -> some View {
        #if os(macOS)
        self.buttonStyle(RowButtonStyle()).foregroundStyle(Theme.text)
        #elseif os(tvOS)
        self
        #else
        self.foregroundStyle(Theme.text)
        #endif
    }

    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder func numberPad() -> some View {
        #if os(macOS)
        self
        #else
        self.keyboardType(.numberPad)
        #endif
    }

    /** Addresses and logins: no capital letters or corrections. */
    @ViewBuilder func plainEntry(url: Bool = false) -> some View {
        #if os(macOS)
        self.autocorrectionDisabled()
        #else
        self.autocorrectionDisabled().textInputAutocapitalization(.never).keyboardType(url ? .URL : .default)
        #endif
    }

    /** A filter box that is always visible above a list. */
    @ViewBuilder func filterBox(_ text: Binding<String>, prompt: String) -> some View {
        #if os(iOS)
        self.searchable(text: text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(prompt))
        #elseif os(macOS)
        self.searchable(text: text, prompt: Text(prompt))
        #else
        self
        #endif
    }

    /** Sheets have no natural size on the Mac. */
    @ViewBuilder func sheetSize(_ width: CGFloat = 760, _ height: CGFloat = 560) -> some View {
        #if os(macOS)
        self.frame(minWidth: width, minHeight: height)
        #else
        self
        #endif
    }

    /** A visible way out of a sheet. Apple TV uses the Menu button instead. */
    @ViewBuilder func closeButton(_ title: String = "Done", action: @escaping () -> Void) -> some View {
        #if os(tvOS)
        self
        #else
        self.toolbar { ToolbarItem(placement: .confirmationAction) { Button(title, action: action) } }
        #endif
    }
}

/** A List in the theme's colours. */
struct ThemedList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(tvOS)
        List { content }
        #else
        List { Group { content }.listRowBackground(Theme.panel) }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
        #endif
    }
}

/** A Form in the theme's colours. */
struct ThemedForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(tvOS)
        Form { content }
        #else
        Form { Group { content }.listRowBackground(Theme.panel) }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
        #endif
    }
}

/** Buttons side by side, or stacked when they do not fit (iPhone). */
struct ButtonRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Metrics.buttonGap) { content }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 12) { content }
        }
    }
}

/** Keeps the screen on while something plays. */
@MainActor final class KeepAwake {
    static let shared = KeepAwake()
    private var users = 0
    #if os(macOS)
    private var activity: NSObjectProtocol?
    #endif

    func begin() { users += 1; apply() }
    func end() { users = max(0, users - 1); apply() }

    private func apply() {
        #if os(macOS)
        if users > 0, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Playing video")
        } else if users == 0, let a = activity {
            ProcessInfo.processInfo.endActivity(a)
            activity = nil
        }
        #else
        UIApplication.shared.isIdleTimerDisabled = users > 0
        #endif
    }
}
