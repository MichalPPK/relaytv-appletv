import SwiftUI

/**
 * The guide on iPhone, iPad and Mac: channels down, time across, fitted to the window width. Tap a programme on now to watch,
 * any other for details (and Replay on catch-up channels). Swipe sideways or use ⌘← / ⌘→ for earlier and later.
 */
@MainActor struct TouchGuideView: View {
    @Environment(AppModel.self) private var model
    @IsWide private var wide
    @State private var page = 0
    @State private var pickingGroup = false
    @State private var info: GuideSelection?

    /** Minutes across: three hours in a wide window, an hour and a half on iPhone so titles stay readable. */
    private var minutes: Int { wide ? 180 : 90 }
    private var nameWidth: CGFloat { wide ? 190 : 96 }
    private let rowHeight: CGFloat = 58

    private func windowStart(_ now: Date) -> Date {
        let t = now.timeIntervalSince1970
        return Date(timeIntervalSince1970: (t / 1800).rounded(.down) * 1800 + Double(page * minutes) * 60)
    }

    var body: some View {
        let start = windowStart(model.now)
        let end = start.addingTimeInterval(Double(minutes) * 60)
        let list = model.channels(model.livePick)
        GeometryReader { geo in
            let perMinute = max(2, (geo.size.width - nameWidth - 24) / CGFloat(minutes))
            VStack(spacing: 0) {
                timeHeader(start, perMinute: perMinute)
                Divider()
                if model.guide.isEmpty {
                    EmptyNote(title: model.guideState == .loading ? "Loading the guide…" : "No guide loaded",
                              detail: model.guideState == .loading ? model.guideNote : "Add a TV guide in Settings, or turn on the playlist's own guide.")
                } else if list.isEmpty {
                    EmptyNote(title: "No channels in this group")
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(list) { ch in row(ch, list: list, start: start, end: end, perMinute: perMinute) }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                    }
                    .gesture(DragGesture(minimumDistance: 40).onEnded { v in
                        guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                        page += v.translation.width < 0 ? 1 : -1
                    })
                }
            }
        }
        .navigationTitle(wide ? "Guide · \(model.groupName(model.livePick))" : model.groupName(model.livePick))
        .inlineTitle()
        .background(Theme.background)
        .toolbar {
            ToolbarItemGroup(placement: .barTrailing) {
                Button { pickingGroup = true } label: { Label("Group", systemImage: "line.3.horizontal.decrease.circle") }
                Button { page -= 1 } label: { Label("Earlier", systemImage: "chevron.left") }
                    .keyboardShortcut(.leftArrow, modifiers: .command)
                Button("Now") { page = 0 }.keyboardShortcut("0", modifiers: .command)
                Button { page += 1 } label: { Label("Later", systemImage: "chevron.right") }
                    .keyboardShortcut(.rightArrow, modifiers: .command)
            }
        }
        .sheet(isPresented: $pickingGroup) {
            NavigationStack {
                GroupList { model.livePick = $0; pickingGroup = false }
                    .navigationTitle("Group")
                    .inlineTitle()
                    .closeButton { pickingGroup = false }
            }
            .environment(model)
        }
        .sheet(item: $info) { sel in
            ProgrammeSheet(selection: sel).environment(model)
                #if os(iOS)
                .presentationDetents([.medium, .large])
                #endif
        }
    }

    private func timeHeader(_ start: Date, perMinute: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text(Fmt.dayTime(start)).font(.caption).foregroundStyle(Theme.sub).frame(width: nameWidth, alignment: .leading)
            ForEach(0..<(minutes / 30), id: \.self) { i in
                Text(Fmt.time(start.addingTimeInterval(Double(i) * 1800))).font(.caption).foregroundStyle(Theme.sub)
                    .frame(width: perMinute * 30, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func row(_ ch: Channel, list: [Channel], start: Date, end: Date, perMinute: CGFloat) -> some View {
        let _ = model.guideVersion
        let progs = model.guide.between(ch, start, end)
        return HStack(spacing: 0) {
            Button { model.play(ch, from: list) } label: {
                HStack(spacing: 8) {
                    if wide { Logo(url: ch.logo, size: 28) }
                    Text(ch.name).font(.caption).lineLimit(2).foregroundStyle(Theme.text)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
                .frame(width: nameWidth - 4, height: rowHeight)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .padding(.trailing, 4)
            if progs.isEmpty {
                Text("No information").font(.caption).foregroundStyle(Theme.sub).padding(.horizontal, 10)
                    .frame(width: perMinute * CGFloat(minutes), height: rowHeight, alignment: .leading)
                    .background(Theme.panel.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            } else {
                ForEach(segments(progs, start: start, end: end, perMinute: perMinute), id: \.offset) { seg in
                    if let p = seg.programme {
                        Button { tapped(ch, p, list: list) } label: { cell(p) }
                            .buttonStyle(.plain)
                            .frame(width: max(seg.width - 3, 6), height: rowHeight)
                            .padding(.trailing, 3)
                    } else {
                        Color.clear.frame(width: seg.width, height: rowHeight)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func cell(_ p: Programme) -> some View {
        let live = p.isOn(at: model.now), past = p.end <= model.now
        return VStack(alignment: .leading, spacing: 2) {
            Text(p.title).font(.caption).bold().lineLimit(1)
            Text(Fmt.span(p)).font(.caption2).lineLimit(1).opacity(0.7)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(past ? Theme.sub : Theme.text)
        .background(live ? Theme.accent.opacity(0.35) : Theme.panel, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }

    private struct Segment { let offset: Int; let width: CGFloat; let programme: Programme? }

    private func segments(_ progs: [Programme], start: Date, end: Date, perMinute: CGFloat) -> [Segment] {
        var out: [Segment] = []
        var cursor = start
        for p in progs {
            let s = max(p.start, cursor), e = min(p.end, end)
            guard e > s else { continue }
            if s > cursor { out.append(Segment(offset: out.count, width: CGFloat(s.timeIntervalSince(cursor) / 60) * perMinute, programme: nil)) }
            out.append(Segment(offset: out.count, width: CGFloat(e.timeIntervalSince(s) / 60) * perMinute, programme: p))
            cursor = e
        }
        return out
    }

    private func tapped(_ ch: Channel, _ p: Programme, list: [Channel]) {
        if p.isOn(at: Date()) { model.play(ch, from: list) } else { info = GuideSelection(channel: ch, programme: p) }
    }
}
