import SwiftUI

@MainActor struct SettingsScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ThemedList {
                NavigationLink { SourcesView() } label: {
                    LabeledContent("Playlists", value: "\(model.sources.filter(\.enabled).count) on")
                }
                NavigationLink { GuidesView() } label: {
                    LabeledContent("TV guides", value: "\(model.guideList().count) in use")
                }
                NavigationLink("Playback") { PlaybackSettings() }
                NavigationLink("Parental lock") { ParentalSettings() }
                NavigationLink("Appearance") { AppearanceSettings() }
                NavigationLink("Tip jar") { TipJarView() }
                NavigationLink("About") { AboutView() }
            }
            .navigationTitle("Settings")
        }
    }
}

// MARK: - Playlists

@MainActor struct SourcesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ThemedList {
            Section {
                ForEach(model.sources) { s in
                    NavigationLink { SourceEditor(source: s, isNew: false) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(s.name)
                                Text(kindText(s)).font(.caption).foregroundStyle(Theme.sub).lineLimit(1)
                                if let e = model.sourceErrors[s.id] { Text(e).font(.caption).foregroundStyle(.orange).lineLimit(2) }
                            }
                            Spacer()
                            Text(s.enabled ? "On" : "Off").foregroundStyle(s.enabled ? Theme.accent : Theme.sub)
                        }
                    }
                }
            } footer: {
                Text("Every playlist that is on shows in Live TV, under its own name. Open one to change, turn off or delete it.")
            }
            Section {
                NavigationLink("Add an Xtream login") { SourceEditor(source: Source(name: "Xtream \(model.sources.count + 1)", kind: .xtream), isNew: true) }
                NavigationLink("Add an M3U playlist") { SourceEditor(source: Source(name: "Playlist \(model.sources.count + 1)", kind: .m3u), isNew: true) }
                Button("Reload all playlists") { Task { await model.reloadChannels() } }
                if !model.hasDemo { Button("Add the demo") { model.addDemo() } }
            }
        }
        .navigationTitle("Playlists")
    }

    private func kindText(_ s: Source) -> String {
        switch s.kind {
        case .xtream: return "Xtream · \(XtreamURLs.normalize(s.server))"
        case .m3u: return "M3U playlist"
        case .demo: return "Freely licensed films and test streams"
        }
    }
}

@MainActor struct SourceEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Source
    let isNew: Bool
    @State private var checking = false
    @State private var problem: String?

    init(source: Source, isNew: Bool) {
        _draft = State(initialValue: source)
        self.isNew = isNew
    }

    var body: some View {
        ThemedForm {
            Section {
                TextField("Name", text: $draft.name)
                switch draft.kind {
                case .xtream:
                    TextField("Server (http://host:port)", text: $draft.server).plainEntry(url: true)
                    TextField("Username", text: $draft.username).textContentType(.username).plainEntry()
                    SecureField("Password", text: $draft.password)
                case .m3u:
                    TextField("Playlist address (http://…/playlist.m3u)", text: $draft.url).plainEntry(url: true)
                case .demo:
                    Text("The demo needs no login.").foregroundStyle(Theme.sub)
                }
                Toggle("Use the provider's own TV guide", isOn: $draft.useProviderGuide)
                if !isNew { Toggle("Playlist on", isOn: $draft.enabled) }
            } footer: {
                switch draft.kind {
                case .xtream: Text("The details your provider sent you. Movies and shows come from Xtream logins. Your login is kept in this device's Keychain and is only sent to your provider.")
                case .m3u: Text("An M3U address. Its own guide (url-tvg) is used when the switch above is on. The address is kept in this device's Keychain.")
                case .demo: Text("Films by the Blender Foundation, licensed CC BY, and Apple's public test streams.")
                }
            }
            if let problem { Section { Text(problem).foregroundStyle(.orange) } }
            Section {
                Button(checking ? "Checking…" : (isNew ? "Check and add" : "Check and save")) { Task { await save() } }
                    .disabled(checking)
                if !isNew {
                    Button("Delete this playlist", role: .destructive) {
                        Secrets.remove("source-\(draft.id)")
                        model.sources.removeAll { $0.id == draft.id }
                        Task { await model.reloadChannels() }
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(isNew ? "Add playlist" : draft.name)
    }

    private func save() async {
        problem = nil
        draft.name = draft.name.trimmingCharacters(in: .whitespaces)
        if draft.name.isEmpty { draft.name = draft.kind == .xtream ? "Xtream" : "Playlist" }
        checking = true
        defer { checking = false }
        do {
            switch draft.kind {
            case .xtream:
                guard !draft.server.isEmpty, !draft.username.isEmpty else { problem = "Fill in the server and username."; return }
                _ = try await XtreamClient(draft).login()
            case .m3u:
                let text = try await Http.text(draft.url)
                if M3UParser.entries(text).isEmpty { problem = "No channels found at that address."; return }
            case .demo: break
            }
        } catch {
            problem = describe(error)
            return
        }
        // Leave this screen first: adding the first playlist replaces the Welcome screen it was opened from.
        dismiss()
        let saved = draft, model = self.model
        DispatchQueue.main.async {
            if let i = model.sources.firstIndex(where: { $0.id == saved.id }) { model.sources[i] = saved } else { model.sources.append(saved) }
            Task { await model.reloadChannels() }
        }
    }
}

// MARK: - Guides

@MainActor struct GuidesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var m = model
        ThemedList {
            Section {
                ForEach(model.sources.filter(\.enabled)) { s in
                    if let i = model.sources.firstIndex(where: { $0.id == s.id }) {
                        Toggle(isOn: $m.sources[i].useProviderGuide) {
                            VStack(alignment: .leading) {
                                Text("\(s.name)'s own guide")
                                if model.catalogs[s.id]?.guideURL == nil && s.kind == .m3u {
                                    Text("This playlist names no guide.").font(.caption).foregroundStyle(Theme.sub)
                                }
                            }
                        }
                    }
                }
            } header: { Text("Playlist guides (used first)") }

            Section {
                ForEach(Array(model.guides.enumerated()), id: \.element.id) { i, g in
                    NavigationLink { GuideEditor(guide: g, isNew: false) } label: {
                        HStack {
                            Text("\(i + 1).  \(g.name)")
                            Spacer()
                            Text(g.enabled ? "On" : "Off").foregroundStyle(g.enabled ? Theme.accent : Theme.sub)
                        }
                    }
                    .contextMenu {
                        if i > 0 { Button("Move up") { model.guides.swapAt(i, i - 1) } }
                        if i < model.guides.count - 1 { Button("Move down") { model.guides.swapAt(i, i + 1) } }
                    }
                }
                NavigationLink("Add a guide (XMLTV address)") { GuideEditor(guide: GuideSource(name: "Guide \(model.guides.count + 1)", url: ""), isNew: true) }
            } header: {
                Text("Extra guides")
            } footer: {
                Text("Plain .xml or .xml.gz. Used in this order after the playlists' own guides: a later guide only fills channels and times the earlier ones leave empty. Press and hold a guide to move it.")
            }

            Section {
                #if os(tvOS)
                HStack {
                    Text("Guide time shift")
                    Spacer()
                    Button("−") { model.settings.guideShiftHours -= 0.5 }
                    Text(String(format: "%+.1f h", model.settings.guideShiftHours)).monospacedDigit().frame(width: 140)
                    Button("+") { model.settings.guideShiftHours += 0.5 }
                }
                #else
                Stepper(String(format: "Guide time shift: %+.1f h", model.settings.guideShiftHours), value: $m.settings.guideShiftHours, in: -14...14, step: 0.5)
                #endif
                Button(model.guideState == .loading ? model.guideNote : "Reload guides now") { Task { await model.reloadGuides(force: true) } }
                    .disabled(model.guideState == .loading)
                ForEach(model.guideReport, id: \.self) { line in Text(line).font(.caption).foregroundStyle(Theme.sub) }
            } header: { Text("Status") } footer: { Text("Guides are downloaded again every 12 hours. A time shift is applied on the next reload.") }
        }
        .navigationTitle("TV guides")
    }
}

@MainActor struct GuideEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: GuideSource
    let isNew: Bool

    init(guide: GuideSource, isNew: Bool) {
        _draft = State(initialValue: guide)
        self.isNew = isNew
    }

    var body: some View {
        ThemedForm {
            Section {
                TextField("Name", text: $draft.name)
                TextField("Guide address (http://…/guide.xml.gz)", text: $draft.url).plainEntry(url: true)
                if !isNew { Toggle("Guide on", isOn: $draft.enabled) }
            }
            Section {
                Button(isNew ? "Add" : "Save") {
                    let ok = (try? Http.url(draft.url)) != nil
                    guard ok else { return }
                    if let i = model.guides.firstIndex(where: { $0.id == draft.id }) { model.guides[i] = draft } else { model.guides.append(draft) }
                    Task { await model.reloadGuides() }
                    dismiss()
                }
                .disabled((try? Http.url(draft.url)) == nil)
                if !isNew {
                    Button("Delete this guide", role: .destructive) {
                        model.guides.removeAll { $0.id == draft.id }
                        Task { await model.reloadGuides() }
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(isNew ? "Add guide" : draft.name)
    }
}

// MARK: - Other settings

@MainActor struct PlaybackSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var m = model
        ThemedForm {
            Section {
                Toggle("Subtitles on by default", isOn: $m.settings.subtitlesOn)
                Picker("Subtitle language", selection: $m.settings.subtitleLanguage) { languages }
                Picker("Audio language", selection: $m.settings.audioLanguage) { languages }
            } footer: { Text("When subtitles are on and the stream has some, the chosen language is picked, otherwise the first track.") }
            Section {
                Picker("Live channel format", selection: $m.settings.liveFormat) {
                    Text("MPEG-TS (.ts)").tag("ts")
                    Text("HLS (.m3u8)").tag("m3u8")
                }
                Picker("Buffer", selection: $m.settings.bufferMs) {
                    Text("0.5 s (fast start)").tag(500)
                    Text("1.5 s").tag(1500)
                    Text("3 s").tag(3000)
                    Text("6 s (shaky connections)").tag(6000)
                }
            } footer: { Text("Format is for Xtream logins; change it if channels do not start. It applies after Reload all playlists.") }
            Section {
                Toggle("Catch-up in the provider's time zone", isOn: $m.settings.catchupServerTime)
            } footer: { Text("On suits most providers. Turn it off if replays start hours too early or too late.") }
            Section {
                Toggle("Multi-view", isOn: $m.settings.multiView)
            } footer: { Text("Watch \(Device.isPhone ? "two" : "up to four") channels at once. Each one counts as a connection with your provider.") }
        }
        .navigationTitle("Playback")
    }

    @ViewBuilder private var languages: some View {
        Text("Stream default").tag("")
        ForEach([("eng", "English"), ("pol", "Polish"), ("fre", "French"), ("ger", "German"), ("spa", "Spanish"), ("ita", "Italian"),
                 ("por", "Portuguese"), ("dut", "Dutch"), ("ara", "Arabic"), ("tur", "Turkish"), ("rus", "Russian"), ("ukr", "Ukrainian")], id: \.0) { code, name in
            Text(name).tag(code)
        }
    }
}

@MainActor struct ParentalSettings: View {
    @Environment(AppModel.self) private var model
    @State private var newPin = ""

    var body: some View {
        @Bindable var m = model
        ThemedForm {
            Section {
                SecureField(model.pin.isEmpty ? "Choose a PIN (4 or more digits)" : "New PIN", text: $newPin).numberPad()
                Button(model.pin.isEmpty ? "Set PIN" : "Change PIN") {
                    let p = newPin.filter(\.isNumber)
                    guard p.count >= 4 else { return }
                    model.withPinAlways { model.pin = p; newPin = "" }
                }
                .disabled(newPin.filter(\.isNumber).count < 4)
                if !model.pin.isEmpty {
                    Button("Remove PIN", role: .destructive) { model.withPinAlways { model.pin = ""; model.unlocked = false } }
                    Button("Lock again now") { model.unlocked = false }
                }
            } footer: { Text("Locked groups ask for the PIN once each time the app is opened.") }
            if !model.pin.isEmpty {
                Section {
                    Toggle("Hide locked groups", isOn: $m.settings.hideLocked)
                }
                Section("Locked groups") {
                    ForEach(model.groups) { g in
                        Button {
                            model.withPinAlways {
                                if model.lockedGroups.contains(g.id) { model.lockedGroups.remove(g.id) } else { model.lockedGroups.insert(g.id) }
                            }
                        } label: {
                            HStack {
                                Text(g.name)
                                if Set(model.groups.map(\.sourceId)).count > 1, let s = model.source(g.sourceId) { Text(s.name).font(.caption).foregroundStyle(Theme.sub) }
                                Spacer()
                                Image(systemName: model.lockedGroups.contains(g.id) ? "lock.fill" : "lock.open").foregroundStyle(model.lockedGroups.contains(g.id) ? Theme.accent : Theme.sub)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Parental lock")
    }
}

@MainActor struct AppearanceSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var m = model
        ThemedForm {
            Section {
                Toggle("Movies and shows A to Z", isOn: $m.settings.sortAtoZ)
            }
            Section("Theme") {
                ForEach(ThemePalette.all) { t in
                    Button { model.settings.theme = t.id } label: {
                        pickRow(t.name, on: model.settings.theme == t.id) {
                            HStack(spacing: 0) { Color(rgb: t.bg); Color(rgb: t.panel); Color(rgb: t.panel2) }
                                .frame(width: Device.isTV ? 150 : 66, height: Device.isTV ? 50 : 28)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.2)))
                        }
                    }
                }
            }
            Section("Accent colour") {
                ForEach(AccentChoice.all) { a in
                    Button { model.settings.accent = a.id } label: {
                        pickRow(a.name, on: model.settings.accent == a.id) {
                            Circle().fill(Color(rgb: a.color)).frame(width: Device.isTV ? 44 : 24, height: Device.isTV ? 44 : 24)
                        }
                    }
                }
            }
            Section("Start-up picture") {
                ForEach(SplashPictures.all, id: \.id) { p in
                    Button { model.settings.splash = p.id } label: {
                        pickRow(p.name, on: model.settings.splash == p.id) {
                            Image(SplashPictures.asset(p.id)).resizable().scaledToFill()
                                .frame(width: Device.isTV ? 240 : 96, height: Device.isTV ? 135 : 54).clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .rowButtons()
        .navigationTitle("Appearance")
    }

    private func pickRow<Sample: View>(_ name: String, on: Bool, @ViewBuilder sample: () -> Sample) -> some View {
        HStack(spacing: Device.isTV ? 30 : 14) {
            sample()
            Text(name)
            Spacer()
            if on { Image(systemName: "checkmark").foregroundStyle(Theme.accent).accessibilityLabel("Selected") }
        }
        .contentShape(Rectangle())
    }
}

@MainActor struct AboutView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ThemedList {
            Section {
                HStack(spacing: Device.isTV ? 30 : 16) {
                    RelayLogo(size: Device.isTV ? 100 : 60)
                    VStack(alignment: .leading) {
                        Text("PRX RelayTV").font(.title3)
                        Text("Version \(AppInfo.version) for \(Device.name)").foregroundStyle(Theme.sub)
                    }
                }
                LabeledContent("Channels", value: "\(model.channels.count)")
                LabeledContent("Groups", value: "\(model.groups.count)")
            }
            Section {
                Button("Reload everything") { Task { await model.reloadChannels() } }
                Button("Clear saved lists and guides") { Store.clearCache(); URLCache.shared.removeAllCachedResponses(); Task { await model.reloadGuides(force: true) } }
            }
            Section {
                #if os(tvOS)
                LabeledContent("Privacy policy", value: AppInfo.privacyAddress)
                LabeledContent("Help", value: AppInfo.supportAddress)
                #else
                Link("Privacy policy", destination: URL(string: AppInfo.privacyAddress)!)
                Link("Help", destination: URL(string: AppInfo.supportAddress)!)
                #endif
                NavigationLink("Privacy in short") { TextPage(title: "Privacy", text: AppInfo.privacyText) }
                NavigationLink("Licences and credits") { TextPage(title: "Licences and credits", text: AppInfo.creditsText) }
                NavigationLink("LGPL 2.1 (VLCKit)") { TextPage(title: "LGPL 2.1", text: AppInfo.lgpl) }
            } footer: {
                Text("PRX RelayTV plays your own TV subscription. It comes with no channels.\n© Pawel Klimas (PolandRoX Inc.)")
            }
        }
        .navigationTitle("About")
    }
}

/** A page of text. On Apple TV each paragraph can be focused, because that is how the remote scrolls. */
@MainActor struct TextPage: View {
    let title: String
    let text: String

    var body: some View {
        let parts = text.components(separatedBy: "\n\n")
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    Text(part).font(.callout).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
                        #if os(tvOS)
                        .focusable()
                        #else
                        .textSelection(.enabled)
                        #endif
                }
            }
            .padding(Metrics.sheetPadding)
        }
        .background(Theme.background)
        .navigationTitle(title)
        .inlineTitle()
    }
}
