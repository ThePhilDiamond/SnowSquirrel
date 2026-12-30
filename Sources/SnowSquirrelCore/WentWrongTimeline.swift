import Foundation

/// The records around the time given, in order, each with where it came from: what a saved report lays out as a
/// timeline, and Copy answer lists. It states what was recorded and never what caused what.
extension WentWrong {
    public struct Moment: Equatable, Sendable {
        public let at: Date
        public let what: String, from: String
        public init(_ at: Date, _ what: String, from: String) { self.at = at; self.what = what; self.from = from }
    }

    /// A line about this Mac: "Memory", "24 GB".
    public struct Fact: Equatable, Sendable {
        public let name: String, value: String
        public init(_ name: String, _ value: String) { self.name = name; self.value = value }
    }

    /// Everything a saved report holds: what was reported, this Mac, and the answer. `text` is the same as plain text.
    public struct Filing: Equatable, Sendable {
        public let report: Report, answer: Answer, next: Next?, words: String, mac: [Fact], text: String
        public init(report: Report, answer: Answer, next: Next?, words: String, mac: [Fact], text: String) {
            self.report = report; self.answer = answer; self.next = next; self.words = words; self.mac = mac; self.text = text
        }
    }

    /// Sleeping and waking can happen dozens of times in a few hours; the ones nearest the time given are kept.
    static let sleepsListed = 8

    static func timeline(_ r: Report, _ records: Records) -> [Moment] {
        let w = window(r)
        func within(_ d: Date) -> Bool { d >= w.from && d <= w.to }
        var out = [Moment(r.at, "Reported: \(r.problem.name)" + (r.app.map { " (\($0.name))" } ?? ""), from: "What was reported")]
        out += (records.startups ?? []).filter { within($0.at) }
            .map { Moment($0.at, $0.kind == .startup ? "This Mac started" : "This Mac shut down", from: "Startup and shutdown records") }
        out += (records.power ?? []).filter { ($0.kind == .sleep || $0.kind == .wake) && within($0.at) }
            .sorted { abs($0.at.timeIntervalSince(r.at)) < abs($1.at.timeIntervalSince(r.at)) }.prefix(sleepsListed)
            .map { Moment($0.at, $0.kind == .sleep ? "This Mac went to sleep" : "This Mac woke", from: "Sleep and wake records") }
        out += records.reports.filter { within($0.at) }.compactMap { f in
            line(f).map { Moment(f.at, $0, from: "macOS report") }
        }
        out += (records.installs ?? []).filter { within($0.at) }
            .map { Moment($0.at, "\($0.name) was installed", from: "Update history") }
        out += records.memory.filter { $0.slowed && $0.start <= w.to && ($0.end ?? $0.last) >= w.from }
            .map { Moment($0.start, "Memory became tight, and it slowed this Mac", from: "Snow Squirrel's memory history") }
        if let low = records.storage.filter({ within($0.at) && $0.free < StorageWatch.almostFull }).min(by: { $0.free < $1.free }) {
            out.append(Moment(low.at, "Storage was nearly full: \(Hardware.size(Double(low.free))) free",
                              from: "Snow Squirrel's storage history"))
        }
        return out.sorted { ($0.at, $0.what) < ($1.at, $1.what) }
    }

    /// What one of macOS's report files says happened, from its name; nil for a kind that says nothing by itself.
    private static func line(_ f: ReportFile) -> String? {
        if f.name.hasPrefix("JetsamEvent") {
            return f.closed.isEmpty ? "Memory ran short" : "Memory ran short, and macOS closed \(Fmt.list(Array(f.closed.prefix(3))))"
        }
        if f.name.hasSuffix(".panic") { return "macOS wrote a report of a crash of the whole Mac" }
        if f.name.hasSuffix(".shutdownStall") { return "Shutting down took macOS a long time" }
        guard let p = program(f.name) else { return nil }
        if f.name.hasSuffix(".hang") || f.name.hasSuffix(".spin") { return "\(p) stopped responding" }
        if f.name.hasSuffix(".cpu_resource.diag") { return "\(p) used a lot of processor" }
        if f.name.hasSuffix(".diag") { return "macOS wrote a report about \(p)" }
        return f.name.hasSuffix(".ips") && f.crashed ? "\(p) crashed" : nil
    }

    /// "Dec 29, 8:54pm".
    public static func short(_ d: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "MMM d"
        return "\(f.string(from: d)), \(clock(d, calendar))"
    }
}
