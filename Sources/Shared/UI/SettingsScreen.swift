import SwiftUI

@MainActor struct SettingsScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            List {
                NavigationLink { SourcesView() } label: {
                    LabeledContent("Playlists", value: "\(model.sources.filter(\.enabled).count) on")
                }
                NavigationLink { GuidesView() } label: {
                    LabeledContent("TV guides", value: "\(model.guideList().count) in use")
                }
                NavigationLink("Playback") { PlaybackSettings() }
                NavigationLink("Parental lock") { ParentalSettings() }
                NavigationLink("Appearance") { AppearanceSettings() }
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
        List {
            Section {
                ForEach(model.sources) { s in
                    NavigationLink { SourceEditor(source: s, isNew: false) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(s.name)
                                Text(s.kind == .xtream ? "Xtream · \(XtreamURLs.normalize(s.server))" : "M3U playlist").font(.caption).foregroundStyle(Theme.sub).lineLimit(1)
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
            }
        }
        .navigationTitle("Playlists")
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
        Form {
            Section {
                TextField("Name", text: $draft.name)
                if draft.kind == .xtream {
                    TextField("Server (http://host:port)", text: $draft.server).textContentType(.URL).autocorrectionDisabled()
                    TextField("Username", text: $draft.username).textContentType(.username).autocorrectionDisabled()
                    SecureField("Password", text: $draft.password)
                } else {
                    TextField("Playlist address (http://…/playlist.m3u)", text: $draft.url).textContentType(.URL).autocorrectionDisabled()
                }
                Toggle("Use the provider's own TV guide", isOn: $draft.useProviderGuide)
                if !isNew { Toggle("Playlist on", isOn: $draft.enabled) }
            } footer: {
                Text(draft.kind == .xtream
                     ? "The details your provider sent you. Movies and shows come from Xtream logins."
                     : "An M3U address. Its own guide (url-tvg) is used when the switch above is on.")
            }
            if let problem { Section { Text(problem).foregroundStyle(.orange) } }
            Section {
                Button(checking ? "Checking…" : (isNew ? "Check and add" : "Check and save")) { Task { await save() } }
                    .disabled(checking)
                if !isNew {
                    Button("Delete this playlist", role: .destructive) {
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
            }
        } catch {
            problem = describe(error)
            return
        }
        if let i = model.sources.firstIndex(where: { $0.id == draft.id }) { model.sources[i] = draft } else { model.sources.append(draft) }
        Task { await model.reloadChannels() }
        dismiss()
    }
}

// MARK: - Guides

@MainActor struct GuidesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var m = model
        List {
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
                HStack {
                    Text("Guide time shift")
                    Spacer()
                    Button("−") { model.settings.guideShiftHours -= 0.5 }
                    Text(String(format: "%+.1f h", model.settings.guideShiftHours)).monospacedDigit().frame(width: 140)
                    Button("+") { model.settings.guideShiftHours += 0.5 }
                }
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
        Form {
            Section {
                TextField("Name", text: $draft.name)
                TextField("Guide address (http://…/guide.xml.gz)", text: $draft.url).textContentType(.URL).autocorrectionDisabled()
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
        Form {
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
    @State private var askOld = false

    var body: some View {
        @Bindable var m = model
        Form {
            Section {
                SecureField(model.pin.isEmpty ? "Choose a PIN (4 or more digits)" : "New PIN", text: $newPin).keyboardType(.numberPad)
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
            } footer: { Text("Locked groups ask for the PIN once each time the app starts.") }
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
        Form {
            Section {
                Toggle("Movies and shows A to Z", isOn: $m.settings.sortAtoZ)
            }
            Section("Start-up picture") {
                ForEach(SplashPictures.all, id: \.id) { p in
                    Button { model.settings.splash = p.id } label: {
                        HStack(spacing: 30) {
                            Image(SplashPictures.asset(p.id)).resizable().scaledToFill().frame(width: 240, height: 135).clipShape(RoundedRectangle(cornerRadius: 10))
                            Text(p.name)
                            Spacer()
                            if model.settings.splash == p.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Appearance")
    }
}

@MainActor struct AboutView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            HStack(spacing: 30) {
                RelayLogo(size: 100)
                VStack(alignment: .leading) {
                    Text("PRX RelayTV for Apple TV").font(.title3)
                    Text("Version \(AppInfo.version)").foregroundStyle(Theme.sub)
                }
            }
            LabeledContent("Channels", value: "\(model.channels.count)")
            LabeledContent("Groups", value: "\(model.groups.count)")
            Button("Reload everything") { Task { await model.reloadChannels() } }
            Button("Clear saved lists and guides") { Store.clearCache(); Task { await model.reloadGuides(force: true) } }
            Text("PRX RelayTV plays your own IPTV subscription. It comes with no channels.").font(.caption).foregroundStyle(Theme.sub)
        }
        .navigationTitle("About")
    }
}
