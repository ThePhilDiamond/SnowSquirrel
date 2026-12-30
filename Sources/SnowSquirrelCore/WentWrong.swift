import Foundation

/// Something went wrong: what a person reports, the hours of records that bear on it, and the command that copies them.
/// The app reads nothing here until they press Check, and nothing is sent anywhere.
public enum WentWrong {
    public enum Problem: String, CaseIterable, Sendable {
        case froze, restarted, app, slow, hot, wifi, bluetooth, other

        public var name: String {
            switch self {
            case .froze: return "Froze or did not respond"
            case .restarted: return "Restarted by itself"
            case .app: return "A problem with an app"
            case .slow: return "Slow"
            case .hot: return "Hot or loud"
            case .wifi: return "Wi-Fi"
            case .bluetooth: return "Bluetooth"
            case .other: return "Something else"
            }
        }
    }

    /// The app a person picked: its name, and its program's name, which is how macOS names its reports.
    public struct App: Equatable, Sendable {
        public let name: String, program: String
        public init(name: String, program: String) { self.name = name; self.program = program }
    }

    public struct Report: Equatable, Sendable {
        public let problem: Problem
        /// About when it happened.
        public let at: Date
        public let app: App?
        /// The first startup after `at`, when the Mac restarted: the window runs on to it.
        public let startedAgain: Date?

        public init(problem: Problem, at: Date, app: App? = nil, startedAgain: Date? = nil) {
            self.problem = problem; self.at = at; self.app = app; self.startedAgain = startedAgain
        }
    }

    /// From an hour before the time given to two hours after, and on to the next startup when the Mac restarted.
    public static func window(_ r: Report) -> (from: Date, to: Date) {
        let to = r.at.addingTimeInterval(2 * 3600)
        // a startup days later says nothing about when it happened, so the window follows one only within a day
        let next = r.startedAgain.flatMap { $0 > r.at && $0.timeIntervalSince(r.at) < 86400 ? $0.addingTimeInterval(600) : nil }
        return (r.at.addingTimeInterval(-3600), max(to, next ?? to))
    }

    /// The Wi-Fi and Bluetooth logs run to thousands of lines in minutes, so they cover a quarter hour each side.
    public static func logWindow(_ r: Report) -> (from: Date, to: Date) {
        (r.at.addingTimeInterval(-900), r.at.addingTimeInterval(900))
    }

    // MARK: which records bear on a problem

    /// The patterns of macOS's report names that bear on the problem, as `find -name` takes them.
    public static func reportNames(_ r: Report) -> [String] {
        switch r.problem {
        case .froze: return ["*.panic", "*.shutdownStall", "*.hang", "*.spin", "JetsamEvent*"]
        case .restarted: return ["*.panic", "*.shutdownStall"]
        case .app:
            guard let p = r.app.map({ literal($0.program) }) else { return ["JetsamEvent*"] }
            // its helpers report under their own names, "<app> Helper (Renderer)"
            return ["\(p)-*.ips", "\(p)_*.hang", "\(p)_*.spin", "\(p)_*.diag", "\(p) Helper*", "JetsamEvent*"]
        case .slow, .hot: return ["*.cpu_resource.diag", "JetsamEvent*"]
        case .wifi, .bluetooth: return []
        case .other: return ["*"]
        }
    }

    /// A name with the characters a pattern would read as wildcards taken literally.
    static func literal(_ s: String) -> String {
        s.reduce(into: "") { out, c in
            if "*?[]\\".contains(c) { out.append("\\") }
            out.append(c)
        }
    }

    /// Whether a report's file name bears on the problem.
    public static func bears(_ file: String, on r: Report) -> Bool {
        reportNames(r).contains { fnmatch($0, file, 0) == 0 }
    }

    static func wantsSleepLog(_ p: Problem) -> Bool { [.froze, .restarted, .wifi, .bluetooth, .other].contains(p) }
    static func wantsStartups(_ p: Problem) -> Bool { [.froze, .restarted, .other].contains(p) }
    static func wantsUpdates(_ p: Problem) -> Bool { [.restarted, .app, .bluetooth, .other].contains(p) }
    static func wantsCrashRestarts(_ p: Problem) -> Bool { [.froze, .restarted, .other].contains(p) }
    static func wantsHistory(_ p: Problem) -> Bool { [.froze, .slow, .hot, .other].contains(p) }
    /// The program whose log lines are the problem's own, for Wi-Fi and Bluetooth.
    public static func logProgram(_ p: Problem) -> String? { p == .wifi ? "airportd" : p == .bluetooth ? "bluetoothd" : nil }

    // MARK: what gets checked

    /// The words under What gets checked: only the problem picked, with its own times.
    public static func checked(_ r: Report, calendar: Calendar = .current, now: Date = Date()) -> String {
        let w = window(r), l = logWindow(r)
        let from = "\(day(w.from, calendar: calendar, now: now)) from \(clock(w.from, calendar)) to \(clock(w.to, calendar))"
        let near = "from \(clock(l.from, calendar)) to \(clock(l.to, calendar))"
        let history = wholeHistory(r.problem)
        switch r.problem {
        case .froze: return "\(from): startup and shutdown times, sleep and wake, freeze and stall reports, and low-memory reports.\(history)"
        case .restarted: return "\(from): startup and shutdown times, sleep, wake, and battery, crash reports of the Mac, and updates installed.\(history)"
        case .app: return "\(from): crash and freeze reports for \(r.app?.name ?? "the app you pick"), low-memory reports, and updates installed.\(history)"
        case .slow, .hot: return "\(from): reports naming a program that used too much processor, low-memory reports, memory history, and free space."
        case .wifi:
            return "\(from): when the Mac slept and woke.\n\nAlso the Wi-Fi log \(near) (administrator accounts). "
                + "Snow Squirrel does not normally use this log. It retrieves it only when you save a Pro report, or you "
                + "retrieve it yourself with the free Terminal command. Either way, it stays on your Mac and is not sent to "
                + "anyone, including us, unless you send it."
        case .bluetooth:
            return "\(from): when the Mac slept and woke, and updates installed.\(history)\n\nAlso the Bluetooth log \(near) "
                + "(administrator accounts), your paired devices, and their battery levels. Snow Squirrel does not normally "
                + "use these. It retrieves them only when you save a Pro report, or you retrieve them yourself with the free "
                + "Terminal command. Either way, they stay on your Mac and are not sent to anyone, including us, unless you "
                + "send them."
        case .other: return "\(from): every report, with startup, sleep, and update history.\(history)"
        }
    }

    /// These histories are copied from start to end, unlike everything else, which is copied for the time given.
    static func wholeHistory(_ p: Problem) -> String {
        let kinds = [wantsStartups(p) ? "startup" : nil, wantsUpdates(p) ? "update" : nil].compactMap { $0 }
        return kinds.isEmpty ? "" : " Copying the records includes the whole \(kinds.joined(separator: " and ")) history, not only that time."
    }

    static func clock(_ d: Date, _ calendar: Calendar) -> String {
        let f = formatter("h:mma", calendar)
        f.amSymbol = "am"; f.pmSymbol = "pm"
        return f.string(from: d)
    }

    static func day(_ d: Date, calendar: Calendar, now: Date) -> String {
        if calendar.isDate(d, inSameDayAs: now) { return "Today" }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(d, inSameDayAs: y) { return "Yesterday" }
        return formatter("MMMM d", calendar).string(from: d)
    }

    private static func formatter(_ format: String, _ calendar: Calendar) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = format
        return f
    }

    // MARK: the command that copies the same records, for someone without Pro

    public static let recordsFolder = "Snow Squirrel records"

    /// One command for Terminal, which copies only what bears on the problem into a new folder on the Desktop, named for
    /// the problem and its time so two checks never share one. It changes and deletes nothing.
    public static func command(_ r: Report, calendar: Calendar = .current) -> String {
        let name = formatter("MM-dd HHmm", gregorian(calendar)).string(from: r.at)
        let folder = #"~/Desktop/"\#(recordsFolder) \#(name) \#(r.problem.rawValue)""#
        return "mkdir -p \(folder) && cd \(folder) && \(copying(r, calendar: calendar))"
    }

    /// The steps in one line, run in the folder they copy into.
    public static func copying(_ r: Report, calendar: Calendar = .current) -> String {
        "{ \(steps(r, calendar: calendar).map(\.command).joined(separator: "; ")) ; }"
    }

    /// One thing copied, in words, and the command that copies it. Pro's saved report runs them one at a time, so it can
    /// say which could not be copied.
    public struct Step: Equatable, Sendable {
        public let what: String, command: String
        public init(what: String, command: String) { self.what = what; self.command = command }
    }

    /// The dates in commands and file names are always the Gregorian ones macOS's tools read, whatever calendar the Mac shows.
    static func gregorian(_ calendar: Calendar) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = calendar.timeZone
        return c
    }

    public static func steps(_ r: Report, calendar: Calendar = .current) -> [Step] {
        let stamp = formatter("yyyy-MM-dd HH:mm", gregorian(calendar))
        let w = window(r), l = logWindow(r)
        let from = stamp.string(from: w.from), to = stamp.string(from: w.to)
        var steps: [Step] = []
        func add(_ what: String, _ command: String) { steps.append(Step(what: what, command: command)) }
        if wantsStartups(r.problem) { add("Startup and shutdown records", #"last reboot shutdown > "Startup and shutdown.txt""#) }
        if wantsSleepLog(r.problem) {
            add("Sleep and wake records", #"pmset -g log | awk '$0>="\#(from)" && $0<"\#(to)"' > "Sleep and wake.txt""#)
        }
        if wantsUpdates(r.problem) { add("Update history", "cp /Library/Receipts/InstallHistory.plist .") }
        if r.problem == .slow || r.problem == .hot { add("Free space", #"df -h / > "Free space.txt""#) }
        if let program = logProgram(r.problem) {
            let log = r.problem == .wifi ? "Wi-Fi log" : "Bluetooth log"
            // the full path: in zsh, log on its own is a different thing, built into the shell
            add(log, #"/usr/bin/log show --style compact --start "\#(stamp.string(from: l.from)):00" --end "\#(stamp.string(from: l.to)):00" "#
                + #"--predicate 'process == "\#(program)"' > "\#(log).txt""#)
        }
        if r.problem == .bluetooth { add("Paired devices", #"system_profiler SPBluetoothDataType > "Bluetooth devices.txt""#) }
        let names = reportNames(r)
        if !names.isEmpty {
            let match = names == ["*"] ? "" : " \\( " + names.map { "-name " + quoted($0) }.joined(separator: " -o ") + " \\)"
            add("Reports macOS wrote", "find /Library/Logs/DiagnosticReports ~/Library/Logs/DiagnosticReports -type f\(match) "
                + #"-newermt "\#(from)" ! -newermt "\#(to)" -exec cp {} . \;"#)
        }
        return steps
    }

    /// One word for the shell, whatever is in it: an app's program name comes from that app, not from Snow Squirrel.
    static func quoted(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
}
