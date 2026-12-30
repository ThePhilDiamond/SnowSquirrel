import AppKit
@_spi(SnowSquirrelEditions) import SnowSquirrelCore
import SwiftUI

/// What Something went wrong holds while the app runs, so the answer is still there after a trip to Terminal closes the
/// panel. Opened by the row on the Diagnostics page, emptied by its close button; Check another time returns to the filled-in form.
@MainActor final class WentWrongModel: ObservableObject {
    enum When: String, CaseIterable { case justNow = "Just now", today = "Earlier today", yesterday = "Yesterday", another = "Another day" }
    enum Tab { case yourself, report }
    typealias Result = WentWrong.Filing

    static let shared = WentWrongModel()

    private init() {
        if PanelView.sampleSnapshot, let kind = Snapshot.env["COOLHEAD_SNAPSHOT_WRONG"] { sample(kind) }
    }

    @Published var open = false
    @Published var problem: WentWrong.Problem?
    @Published var app: WentWrong.Installed?
    @Published var search = ""
    @Published var when: When?
    /// The hour and minute for today and yesterday; the whole date for another day.
    @Published var time = Date()
    @Published var next: WentWrong.Next?
    @Published var words = ""
    @Published var checking = false
    @Published var result: Result?
    @Published var tab: Tab?
    @Published var apps: [WentWrong.Installed] = []
    @Published var inUse: [String] = []

    var ready: Bool { problem != nil && when != nil && (problem != .app || app != nil) && !checking }

    func at(now: Date = Date(), calendar: Calendar = .current) -> Date {
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        func on(_ day: Date) -> Date { calendar.date(bySettingHour: clock.hour ?? 12, minute: clock.minute ?? 0, second: 0, of: day) ?? day }
        switch when ?? .justNow {
        case .justNow: return now
        case .today: return min(on(now), now)
        case .yesterday: return on(calendar.date(byAdding: .day, value: -1, to: now) ?? now)
        case .another: return min(time, now)
        }
    }

    var draft: WentWrong.Report {
        WentWrong.Report(problem: problem ?? .other, at: at(), app: problem == .app ? app?.app : nil)
    }

    /// The installed apps, and which were in front around the time given; read only once A problem with an app is picked.
    func readApps() {
        guard problem == .app, !PanelView.sampleSnapshot else { return }
        let report = draft
        Task {
            let found = await Task.detached { (WentWrong.installed(), WentWrong.appsInFront(report)) }.value
            // dropped when the time has since changed or the check was closed
            guard open, report.at == draft.at else { return }
            apps = found.0
            inUse = found.1
        }
    }

    /// The check under way, counted, so an answer from one that was closed is dropped.
    private var run = 0

    func check() {
        guard ready else { return }
        checking = true
        run += 1
        let this = run, report = draft, next = next, words = words
        Task {
            let result = await Task.detached { () -> Result in
                let records = WentWrong.read(report, next: next)
                let followed = WentWrong.following(report, next: next, records)
                let answer = WentWrong.answer(followed, records)
                let mac = Self.facts()
                return Result(report: followed, answer: answer, next: next, words: words, mac: mac,
                              text: WentWrong.text(followed, answer, next: next, words: words, mac: mac))
            }.value
            guard this == run else { return }
            checking = false
            self.result = result
            tab = nil
        }
    }

    func close() {
        run += 1
        open = false; problem = nil; app = nil; search = ""; when = nil; next = nil; words = ""; checking = false; result = nil; tab = nil
        apps = []; inUse = []; time = Date()
    }

    /// For screenshots: the form, or an answer worked out by the same rules from made-up records, never this Mac's own.
    private func sample(_ kind: String) {
        let calendar = Calendar.current, now = Date()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        func on(_ h: Int, _ m: Int) -> Date { calendar.date(bySettingHour: h, minute: m, second: 0, of: yesterday) ?? yesterday }
        open = true
        problem = kind == "app" || kind == "quit" ? .app : kind == "calm" ? .restarted : .froze
        when = .yesterday
        time = kind == "calm" ? on(3, 0) : on(20, 30)
        next = .restarted
        words = "The Mac turned on, but would not take typing in the password box."
        let word = WentWrong.Installed(app: WentWrong.App(name: "Microsoft Word", program: "Microsoft Word"), bundle: "com.microsoft.Word")
        if problem == .app {
            apps = ["Calculator", "Calendar", "Google Chrome", "Mail", "Microsoft Word", "Zoom"].map {
                $0 == word.app.name ? word : WentWrong.Installed(app: WentWrong.App(name: $0, program: $0), bundle: $0)
            }
            inUse = [word.bundle, "Google Chrome", "Mail"]
            app = word
            next = nil; words = ""
        }
        if kind == "form" || kind == "app" { return }
        var records = WentWrong.Records(power: [WentWrong.Power(.wake, calendar.date(byAdding: .day, value: -5, to: now) ?? now)])
        var drive = DriveHealth()
        if kind == "act" { drive.criticalWarning = 4 }
        records.drive = drive
        switch kind {
        case "calm":
            records.startups = [WentWrong.Startup(.shutdown, on(3, 5)), WentWrong.Startup(.startup, on(3, 12))]
            records.installs = [WentWrong.Install("macOS 26.7", on(3, 18))]
        case "quit":
            records.reports = [WentWrong.ReportFile("Microsoft Word-2026-01-01-203000.ips", on(20, 31), crashed: true)]
        default:
            records.startups = [WentWrong.Startup(.shutdown, on(20, 54)), WentWrong.Startup(.startup, on(22, 0))]
            records.reports = [WentWrong.ReportFile("shutdown_stall_2026-01-01-205400.shutdownStall", on(20, 54))]
        }
        let report = WentWrong.following(draft, next: next, records)
        let answer = WentWrong.answer(report, records)
        let mac = [WentWrong.Fact("Model", "MacBook Air (M2, 2022)")]
        result = Result(report: report, answer: answer, next: next, words: words, mac: mac,
                        text: WentWrong.text(report, answer, next: next, words: words, mac: mac))
        if kind == "get" { tab = .report }
    }

    /// This Mac, without its name or serial number.
    nonisolated static func facts() -> [WentWrong.Fact] {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        var out: [WentWrong.Fact] = []
        if let model = ThisMac.modelName() { out.append(.init("Model", model)) }
        out.append(.init("macOS", "\(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")))
        out.append(.init("Memory", "\(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB"))
        if let s = ThisMac.space() { out.append(.init("Storage", "\(MemoryAdvice.diskGB(s.free)) free of \(MemoryAdvice.diskGB(s.total))")) }
        if let b = BatteryHealth.read(profile: true) {
            let parts = [b.condition, b.maxCapacity.map { "\($0)% capacity" }].compactMap { $0 }
            if !parts.isEmpty { out.append(.init("Battery", parts.joined(separator: ", "))) }
        }
        // macOS's own record of the start: the process uptime leaves out time asleep
        var boot = timeval(), size = MemoryLayout<timeval>.size
        if sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0, boot.tv_sec > 0 {
            out.append(.init("Last started", WentWrong.short(Date(timeIntervalSince1970: TimeInterval(boot.tv_sec)))))
        }
        out.append(.init("Serial number", "Not included"))
        return out
    }
}

/// The Diagnostics tool: its page, or Something went wrong opened from it.
struct ThisMacPage: View {
    let close: () -> Void
    @ObservedObject private var model = WentWrongModel.shared
    var body: some View {
        if model.open { WentWrongView(model: model) } else { HardwareView(close: close) }
    }
}

/// The row on the Diagnostics page that opens it.
struct WentWrongRow: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "questionmark.bubble").accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Did something go wrong?")
                Text("Say what happened, and see what this Mac recorded.").font(.caption).foregroundStyle(Ink.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button("Something went wrong") { WentWrongModel.shared.open = true }.panelButton().controlSize(.small).fixedSize()
        }
    }
}

struct WentWrongView: View {
    @ObservedObject var model: WentWrongModel
    @State private var info = false
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Something went wrong", systemImage: "questionmark.bubble").font(.body.weight(.semibold))
                Spacer()
                Button { model.close() } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(Ink.muted).accessibilityLabel("Close")
            }
            if let r = model.result { answer(r) } else { form }
        }
        .font(.callout)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }

    // MARK: the form

    @ViewBuilder private var form: some View {
        heading("What happened?")
        VStack(alignment: .leading, spacing: 6) {
            chips([WentWrong.Problem.froze, .restarted], \.name, on: model.problem) { pick($0) }
            chips([WentWrong.Problem.app, .slow, .hot], \.name, on: model.problem) { pick($0) }
            chips([WentWrong.Problem.wifi, .bluetooth, .other], \.name, on: model.problem) { pick($0) }
        }
        if model.problem == .app { appPicker }
        heading("When?")
        chips(WentWrongModel.When.allCases, \.rawValue, on: model.when) { model.when = $0; model.readApps() }
        if let w = model.when, w != .justNow {
            HStack(spacing: 6) {
                Text("About").foregroundStyle(Ink.muted)
                // only a date can be too late: today's time is held to now in at(), and yesterday's may be later than now
                DatePicker("About when", selection: $model.time, in: ...(w == .another ? Date() : Date.distantFuture),
                           displayedComponents: w == .another ? [.date, .hourAndMinute] : [.hourAndMinute])
                    .labelsHidden().fixedSize()
                    .onChange(of: model.time) { model.readApps() }
                Text("A rough time is enough.").font(.caption).foregroundStyle(Ink.muted)
            }
        }
        heading("What happened next?")
        VStack(alignment: .leading, spacing: 6) {
            chips([WentWrong.Next.restarted, .shutDown, .forcedOff], \.rawValue, on: model.next) { model.next = $0 }
            chips([WentWrong.Next.recovered, .ongoing], \.rawValue, on: model.next) { model.next = $0 }
        }
        heading("In your own words (optional)")
        TextEditor(text: $model.words)
            .font(.callout).scrollContentBackground(.hidden).scrollIndicators(.never).frame(height: 52).padding(4)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityLabel("In your own words")
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("Checked on this Mac. Nothing is sent anywhere.").font(.caption).foregroundStyle(Ink.muted)
            if model.problem != nil {
                Button { info.toggle() } label: { Image(systemName: "info.circle") }
                    .buttonStyle(.plain).foregroundStyle(info ? Ink.accent : Ink.muted)
                    .accessibilityLabel("What gets checked")
                    .popover(isPresented: $info, arrowEdge: .top) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("What gets checked").font(.callout.weight(.semibold))
                            small(WentWrong.checked(model.draft))
                        }
                        .padding(12).frame(width: 270, alignment: .leading)
                    }
            }
            Spacer(minLength: 0)
            if model.checking { ProgressView().controlSize(.small) }
            Button("Check") { model.check() }.panelButton(prominent: true).controlSize(.small).disabled(!model.ready)
        }
    }

    private func pick(_ p: WentWrong.Problem) {
        model.problem = p
        model.readApps()
    }

    private func heading(_ t: String) -> some View { Text(t).font(.callout.weight(.semibold)).accessibilityAddTraits(.isHeader) }
    private func small(_ t: String) -> some View { Text(t).font(.caption).fixedSize(horizontal: false, vertical: true) }

    private func chips<T: Hashable>(_ all: [T], _ name: KeyPath<T, String>, on: T?, press: @escaping (T) -> Void) -> some View {
        HStack(spacing: 6) {
            ForEach(all, id: \.self) { one in
                let chosen = one == on
                Button { press(one) } label: {
                    Text(one[keyPath: name]).font(.caption).lineLimit(1).fixedSize()
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(chosen ? Ink.accent.opacity(0.15) : Color.primary.opacity(0.06), in: Capsule())
                        .overlay(Capsule().strokeBorder(chosen ? Ink.accent : Color.clear, lineWidth: 1.5))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }

    // MARK: which app

    private var appPicker: some View {
        let matching = model.apps.filter { model.search.isEmpty || $0.app.name.localizedCaseInsensitiveContains(model.search) }
        let front = model.inUse.compactMap { id in matching.first { $0.bundle == id } }
        return VStack(alignment: .leading, spacing: 6) {
            heading("Which app?")
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted).accessibilityHidden(true)
                    TextField("Search the apps on this Mac", text: $model.search).textFieldStyle(.plain)
                }
                .padding(7)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if !front.isEmpty {
                            group("In use around \(WentWrong.time(model.at()))", front)
                            Divider()
                        }
                        group("All apps", matching)
                    }
                }
                .frame(height: 170)
            }
            .font(.caption)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Ink.edge, lineWidth: 1))
        }
    }

    private func group(_ title: String, _ apps: [WentWrong.Installed]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(Ink.muted).padding(.horizontal, 7).padding(.vertical, 4)
            ForEach(apps) { a in
                let chosen = model.app == a
                Button { model.app = a } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "app.fill").foregroundStyle(Ink.muted).accessibilityHidden(true)
                        Text(a.app.name)
                        Spacer(minLength: 0)
                        if chosen { Image(systemName: "checkmark").fontWeight(.semibold) }
                    }
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(chosen ? Ink.accent.opacity(0.18) : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }

    // MARK: the answer

    @ViewBuilder private func answer(_ r: WentWrongModel.Result) -> some View {
        let a = r.answer
        HStack {
            Text("\(r.report.problem.name) · \(WentWrong.about(r.report.at))").font(.caption).foregroundStyle(Ink.muted)
            Spacer()
            Button("Check another time") { model.result = nil }.panelButton().controlSize(.small)
        }
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: ["checkmark.circle.fill", "eye.circle.fill", "exclamationmark.triangle.fill"][a.concern.rawValue])
                .font(.title3).levelInk(a.concern.rawValue, filled: true).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(a.title).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text(a.meaning).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        part("What the records show", a.found)
        part("Also around then (this may not be related)", a.around)
        part("What to do", a.next)
        if a.concern == .act {
            HStack {
                Button("Set up Time Machine") {
                    openURL("x-apple.systempreferences:com.apple.Time-Machine-Settings.extension")
                }.panelButton(prominent: true).controlSize(.small)
                Button("How to run Apple Diagnostics") { openURL("https://support.apple.com/en-us/102550") }
                    .panelButton().controlSize(.small)
            }
        }
        VStack(alignment: .leading, spacing: 3) {
            Text("What was checked").font(.caption.weight(.semibold))
            ForEach(a.checked, id: \.what) { c in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: c.read ? "checkmark" : "minus").font(.system(size: 9, weight: .semibold)).frame(width: 10)
                        .accessibilityLabel(c.read ? "Read" : "Could not be read")
                    small(c.read ? c.what : "\(c.what): could not be read")
                }
                .foregroundStyle(Ink.muted)
            }
        }
        routes(r)
    }

    private func openURL(_ s: String) { URL(string: s).map { _ = NSWorkspace.shared.open($0) } }

    @ViewBuilder private func part(_ title: String, _ lines: [String]) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.semibold)).accessibilityAddTraits(.isHeader)
                ForEach(lines, id: \.self) { small($0).foregroundStyle(Ink.muted).textSelection(.enabled) }
            }
        }
    }

    // MARK: keep or share: do it yourself, or Pro's report

    private var saver: (any ReportUnit)? { Units.all.lazy.compactMap { $0 as? any ReportUnit }.first }
    private var bought: Bool { saver != nil || (PanelView.sampleSnapshot && Snapshot.env["COOLHEAD_SNAPSHOT_PRO"] != nil) }
    private var openTab: WentWrongModel.Tab { model.tab ?? (bought ? .report : .yourself) }
    private var panel: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 8, bottomTrailingRadius: 8, topTrailingRadius: 8)
    }
    private static let inside = Ink.dynamic(0xFFFFFF, 0x1F1F1F)

    private func routes(_ r: WentWrongModel.Result) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Text("Keep or share this answer").font(.caption.weight(.semibold)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 3) {
                    tab("Do it yourself", .yourself, locked: false)
                    tab("Save report", .report, locked: !bought)
                    Spacer(minLength: 0)
                }
                .padding(.bottom, -1).zIndex(1)
                VStack(alignment: .leading, spacing: 9) {
                    switch openTab {
                    case .yourself: yourself(r)
                    case .report: report(r)
                    }
                }
                .font(.caption)
                .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                .background(Self.inside, in: panel)
                .overlay(panel.strokeBorder(Ink.tintEdge, lineWidth: 1))
            }
        }
    }

    private func tab(_ title: String, _ t: WentWrongModel.Tab, locked: Bool) -> some View {
        let on = t == openTab
        let shape = UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
        return Button { model.tab = t } label: {
            HStack(spacing: 4) {
                if locked { Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold)).accessibilityHidden(true) }
                Text(title).fixedSize()
                if locked { ProBadge().padding(.leading, 3) }
            }
            .frame(height: 17)
            .font(.caption.weight(on ? .semibold : .regular)).foregroundStyle(on ? Ink.text : Ink.muted)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(on ? Self.inside : Color.primary.opacity(0.07), in: shape)
            .overlay(shape.strokeBorder(on ? Ink.tintEdge : Ink.edge, lineWidth: 1))
            .overlay(alignment: .bottom) { if on { Self.inside.frame(height: 1.5).padding(.horizontal, 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(locked ? "Part of Pro" : "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func words(_ t: String) -> some View { Text(t).fixedSize(horizontal: false, vertical: true) }
    private func step(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) { Text("\(n).").monospacedDigit(); words(t) }
    }

    private func copy(_ text: String, _ what: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = what
    }

    @ViewBuilder private func yourself(_ r: WentWrongModel.Result) -> some View {
        let command = WentWrong.command(r.report)
        Text("**Three steps.** You get the same information as the Pro report, and everything tech support needs, as plain text and raw files rather than a neatly organized PDF. You send them yourself.")
            .fixedSize(horizontal: false, vertical: true)
        step(1, "Copy the answer and the details about this Mac, and paste them into a note or an email.")
        Button(copied == r.text ? "Copied" : "Copy answer") { copy(r.text, r.text) }
            .panelButton().controlSize(.small).padding(.leading, 15)
        step(2, "Open Terminal, paste this command, and press Return. It copies only the records that fit this problem, from around the time you gave, into a new folder on your Desktop. If macOS asks to let Terminal use your Desktop, choose Allow.")
        VStack(alignment: .leading, spacing: 7) {
            Text(verbatim: command).font(.system(size: 9.5, design: .monospaced)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(copied == command ? "Copied" : "Copy command") { copy(command, command) }.panelButton().controlSize(.small)
                Button("Open Terminal") {
                    _ = NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"))
                }.panelButton().controlSize(.small)
            }
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 6))
        .padding(.leading, 15)
        step(3, "In Finder, Control-click the Snow Squirrel records folder, choose Compress, and attach the zip file to your email.")
        words("The command only copies records; it changes and deletes nothing. They can name apps and files on this Mac, so look through them before you send them. Some need an administrator account.")
            .foregroundStyle(Ink.muted)
    }

    @ViewBuilder private func report(_ r: WentWrongModel.Result) -> some View {
        words("One zipped folder, ready to show or send to Apple or your tech support:")
        VStack(alignment: .leading, spacing: 3) {
            words("\u{2022}  A neatly organized PDF that gets them up to speed quickly")
            words("\u{2022}  An AI-friendly summary, to troubleshoot it yourself if you want to")
            words("\u{2022}  Only the records that fit this problem, from around that time")
        }
        if bought {
            words("The records can name apps and files, so look through them first.").foregroundStyle(Ink.muted)
            if let saver {
                saver.reportSave(r, sample: PanelView.sampleSnapshot)
            } else {
                // a screenshot of the bought tab, in a build without Pro
                Button("Save report…") {}.panelButton(prominent: true).controlSize(.small)
            }
        } else {
            words("Do it yourself is free, with the same information, as more of a data dump.").foregroundStyle(Ink.muted)
            Button("Get Pro") { NSWorkspace.shared.open(Edition.current.proPage) }
                .panelButton(prominent: true).controlSize(.small)
                .accessibilityHint("Opens a web page in your browser")
        }
    }
}
