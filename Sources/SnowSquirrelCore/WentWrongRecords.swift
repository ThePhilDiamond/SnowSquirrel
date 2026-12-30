import Foundation

/// The records Something went wrong reads when a person presses Check: startups and shutdowns, sleep and wake, macOS's
/// report files, updates installed, and what Snow Squirrel already reads or keeps about the drive, memory, and free space.
/// Each is parsed from its own text, so the checks run on made-up text. Nothing is kept or sent.
extension WentWrong {
    public struct Startup: Equatable, Sendable {
        public enum Kind: Sendable { case startup, shutdown }
        public let kind: Kind, at: Date
        public init(_ kind: Kind, _ at: Date) { self.kind = kind; self.at = at }
    }

    public struct Power: Equatable, Sendable {
        public enum Kind: Sendable { case sleep, wake, darkWake, other }
        public let kind: Kind, at: Date
        /// The battery's charge in percent, when the line gives one, and whether the Mac was running on it.
        public let charge: Int?, onBattery: Bool
        public init(_ kind: Kind, _ at: Date, charge: Int? = nil, onBattery: Bool = false) {
            self.kind = kind; self.at = at; self.charge = charge; self.onBattery = onBattery
        }
    }

    /// One of macOS's report files: its name, when it was written, for a low-memory report the programs it closed, and
    /// whether it is an app's crash report.
    public struct ReportFile: Equatable, Sendable {
        public let name: String, at: Date
        public var closed: [String], crashed: Bool
        public init(_ name: String, _ at: Date, closed: [String] = [], crashed: Bool = false) {
            self.name = name; self.at = at; self.closed = closed; self.crashed = crashed
        }
    }

    public struct Install: Equatable, Sendable {
        public let name: String, at: Date
        public init(_ name: String, _ at: Date) { self.name = name; self.at = at }
    }

    /// Everything an answer is worked out from. nil means it could not be read, which the answer says.
    public struct Records {
        public var startups: [Startup]?
        public var power: [Power]?
        public var reports: [ReportFile]
        /// Whether macOS's system report folder could be listed: only an administrator's account can.
        public var systemReports: Bool
        /// Whether a report that bears on the problem was there and could not be read.
        public var unreadableReports = false
        public var installs: [Install]?
        public var crashes: CrashRestarts
        public var drive: DriveHealth?
        public var memory: [PressureHistory.Episode]
        public var storage: [StorageWatch.Point]
        public init(startups: [Startup]? = [], power: [Power]? = [], reports: [ReportFile] = [], systemReports: Bool = true,
                    installs: [Install]? = [], crashes: CrashRestarts = CrashRestarts(), drive: DriveHealth? = nil,
                    memory: [PressureHistory.Episode] = [], storage: [StorageWatch.Point] = []) {
            self.startups = startups; self.power = power; self.reports = reports; self.systemReports = systemReports
            self.installs = installs; self.crashes = crashes; self.drive = drive; self.memory = memory; self.storage = storage
        }
    }

    // MARK: parsing

    /// The lines of `last reboot shutdown`, newest first, which give a weekday but no year: each takes the latest year
    /// that falls on that weekday and is no later than the line above it.
    static func startups(last: String, now: Date, calendar: Calendar = .current) -> [Startup] {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let calendar = gregorian(calendar)
        var latest = now.addingTimeInterval(86400)
        var out: [Startup] = []
        for line in last.split(separator: "\n") {
            let p = line.split(separator: " ").map(String.init)
            guard p.count >= 6, p[0] == "reboot" || p[0] == "shutdown" else { continue }
            let n = p.count
            let clock = p[n - 1].split(separator: ":").compactMap { Int($0) }
            guard clock.count == 2, let day = Int(p[n - 2]), let month = months.firstIndex(of: p[n - 3]),
                  let weekday = weekdays.firstIndex(of: p[n - 4]) else { continue }
            let year = calendar.component(.year, from: latest)
            for y in stride(from: year, through: year - 12, by: -1) {
                let c = DateComponents(year: y, month: month + 1, day: day, hour: clock[0], minute: clock[1])
                guard let at = calendar.date(from: c), at <= latest, calendar.component(.weekday, from: at) == weekday + 1 else { continue }
                out.append(Startup(p[0] == "reboot" ? .startup : .shutdown, at))
                latest = at.addingTimeInterval(3600)
                break
            }
        }
        return out.sorted { $0.at < $1.at }
    }

    /// The Sleep, Wake, and DarkWake lines of `pmset -g log`, and every line that gives the battery's charge.
    static func power(log: String) -> [Power] {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        var out: [Power] = []
        for line in log.split(separator: "\n") where line.hasPrefix("20") {
            let p = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard p.count >= 4 else { continue }
            let kind: Power.Kind
            // "Wake Requests" and "WakeTime" are about waking later, not a wake
            switch p[3] {
            case "Sleep": kind = .sleep
            case "DarkWake": kind = .darkWake
            case "Wake": kind = p.count > 4 && p[4].hasPrefix("Requests") ? .other : .wake
            default: kind = .other
            }
            var charge: Int?
            if let r = line.range(of: #"\(Charge: ?[0-9]+"#, options: .regularExpression) {
                charge = Int(line[r].drop { !$0.isNumber })
            }
            guard kind != .other || charge != nil, let at = stamp.date(from: "\(p[0]) \(p[1]) \(p[2])") else { continue }
            let battery = line.range(of: "Using Batt", options: .caseInsensitive) != nil
            out.append(Power(kind, at, charge: charge, onBattery: battery))
        }
        return out.sorted { $0.at < $1.at }
    }

    static func installs(plist: Data) -> [Install]? {
        guard let list = (try? PropertyListSerialization.propertyList(from: plist, format: nil)) as? [[String: Any]] else { return nil }
        return list.compactMap { e in
            guard let name = e["displayName"] as? String, let at = e["date"] as? Date else { return nil }
            let version = (e["displayVersion"] as? String).flatMap { $0.isEmpty || name.hasSuffix($0) ? nil : $0 }
            return Install(CrashLoops.clean(version.map { "\(name) \($0)" } ?? name), at)
        }
    }

    /// The programs a low-memory report says macOS closed: those listed with a reason. Every report lists all programs.
    static func closed(jetsam: Data) -> [String] {
        guard let newline = jetsam.firstIndex(of: 10),
              let body = (try? JSONSerialization.jsonObject(with: jetsam[jetsam.index(after: newline)...])) as? [String: Any],
              let processes = body["processes"] as? [[String: Any]] else { return [] }
        return processes.compactMap { p in p["reason"] == nil ? nil : (p["name"] as? String).map(CrashLoops.clean) }
    }

    /// The program a report file is named for: "Mail-2026-12-27-203000.ips", "Mail_2026-12-27-203000_name.hang".
    static func program(_ file: String) -> String? {
        guard let r = file.range(of: #"[-_]\d{4}-\d{2}-\d{2}-\d{6}"#, options: .regularExpression), r.lowerBound > file.startIndex else { return nil }
        return CrashLoops.clean(String(file[..<r.lowerBound]))
    }

    // MARK: reading this Mac

    /// A report's first line, its header, without reading the rest.
    private static func firstLine(_ path: String) -> String? {
        guard let file = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? file.close() }
        guard let head = try? file.read(upToCount: 4096) else { return nil }
        return String(decoding: head.prefix { $0 != 10 }, as: UTF8.self)
    }

    public static func read(_ report: Report, next: Next?, now: Date = Date()) -> Records {
        var r = Records()
        func text(_ path: String, _ args: [String]) -> String? { Hardware.run(path, args).map { String(decoding: $0, as: UTF8.self) } }
        if wantsStartups(report.problem) || next?.startsAgain == true {
            r.startups = text("/usr/bin/last", ["reboot", "shutdown"]).map { startups(last: $0, now: now) }
        }
        if wantsSleepLog(report.problem) { r.power = text("/usr/bin/pmset", ["-g", "log"]).map { power(log: $0) } }
        let files = FileManager.default
        for (i, folder) in CrashLoops.folders.enumerated() {
            // and the folders inside, such as Retired, as the command's find does
            guard (try? files.contentsOfDirectory(atPath: folder)) != nil, let paths = try? files.subpathsOfDirectory(atPath: folder) else {
                if i == 1 { r.systemReports = false } else if files.fileExists(atPath: folder) { r.unreadableReports = true }
                continue
            }
            for inside in paths {
                let name = (inside as NSString).lastPathComponent
                guard !name.hasPrefix("."), bears(name, on: report) else { continue }
                let path = folder + "/" + inside
                guard let at = (try? files.attributesOfItem(atPath: path))?[.modificationDate] as? Date else {
                    r.unreadableReports = true
                    continue
                }
                var file = ReportFile(name, at)
                if name.hasPrefix("JetsamEvent") {
                    if let data = files.contents(atPath: path) { file.closed = closed(jetsam: data) } else { r.unreadableReports = true }
                }
                if name.hasSuffix(".ips") {
                    let head = firstLine(path)
                    if head == nil { r.unreadableReports = true }
                    file.crashed = head.flatMap(CrashLoops.parseHeader) != nil
                }
                r.reports.append(file)
            }
        }
        if wantsUpdates(report.problem) {
            r.installs = files.contents(atPath: "/Library/Receipts/InstallHistory.plist").flatMap { installs(plist: $0) }
        }
        if wantsCrashRestarts(report.problem) { r.crashes = CrashRestarts.read(now: now) }
        r.drive = DriveHealth.read()
        if wantsHistory(report.problem) {
            r.memory = PressureHistory.load()
            r.storage = StorageWatch.History.decoded(UserDefaults.standard.data(forKey: StorageWatch.History.key), now: now).points
        }
        return r
    }
}
