import Foundation

/// The answer to Something went wrong: how worried to be, what the records show, and what to do. A cause is named only
/// when a record names it. Things that only happened around the same time are kept apart, and "nothing to worry about"
/// is said only when the records give an ordinary reason.
extension WentWrong {
    public enum Concern: Int, Comparable, Sendable {
        case calm, watch, act
        public static func < (a: Concern, b: Concern) -> Bool { a.rawValue < b.rawValue }
    }

    /// macOS recorded it; something is confirmed but not why; nothing found; or the records are no longer kept.
    public enum Outcome: Equatable, Sendable { case recorded, narrowed, nothing, tooOld }

    public struct Checked: Equatable, Sendable {
        public let what: String, read: Bool
    }

    public struct Answer: Equatable, Sendable {
        public var concern: Concern
        public var outcome: Outcome
        public var title: String
        public var meaning: String
        public var found: [String]
        /// Happened around then, and may not be related.
        public var around: [String]
        public var next: [String]
        public var checked: [Checked]
        public var timeline: [Moment]
    }

    static let unexplained = "Nothing in this Mac's records explains it. That does not mean nothing happened."
    static let gone = "The records from then are no longer kept."

    public static func answer(_ r: Report, _ records: Records, calendar: Calendar = .current, now: Date = Date()) -> Answer {
        var a = Draft(r: r, records: records, calendar: calendar, now: now)
        a.drive()
        switch r.problem {
        case .froze: a.froze()
        case .restarted: a.restarted()
        case .app: a.app()
        case .slow, .hot: a.slowOrHot()
        case .wifi, .bluetooth: a.radio()
        case .other: a.other()
        }
        return a.finish()
    }

    /// An answer while it is put together. The first reason at the highest concern is the headline.
    struct Draft {
        let r: Report, records: Records, calendar: Calendar, now: Date
        var found: [String] = [], around: [String] = []
        var reasons: [(concern: Concern, outcome: Outcome, meaning: String)] = []
        var driveFault = false

        init(r: Report, records: Records, calendar: Calendar, now: Date) {
            self.r = r; self.records = records; self.calendar = calendar; self.now = now
        }

        // MARK: the words for times

        /// "yesterday at 8:54pm", the day first.
        func when(_ d: Date) -> String { "\(dayWords(d)) at \(WentWrong.clock(d, calendar))" }
        func span(_ a: Date, _ b: Date) -> String {
            calendar.isDate(a, inSameDayAs: b) ? "\(dayWords(a)) from \(WentWrong.clock(a, calendar)) to \(WentWrong.clock(b, calendar))"
                : "from \(when(a)) to \(when(b))"
        }
        private func dayWords(_ d: Date) -> String {
            let day = WentWrong.day(d, calendar: calendar, now: now)
            return day == "Today" || day == "Yesterday" ? day.lowercased() : day
        }
        static func sentence(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

        mutating func reason(_ concern: Concern, _ outcome: Outcome, _ meaning: String) {
            reasons.append((concern, outcome, meaning))
        }
        mutating func show(_ line: String) { if !found.contains(line) { found.append(line) } }
        mutating func also(_ line: String) { if !around.contains(line) { around.append(line) } }

        // MARK: what the records hold

        var window: (from: Date, to: Date) { WentWrong.window(r) }
        func within(_ d: Date) -> Bool { d >= window.from && d <= window.to }

        func reports(ending: [String]) -> [ReportFile] {
            records.reports.filter { f in within(f.at) && ending.contains { f.name.hasSuffix($0) } }.sorted { $0.at < $1.at }
        }

        var startupsThen: [Startup] { (records.startups ?? []).filter { $0.kind == .startup && within($0.at) } }

        /// The shutdown recorded before a startup, after the startup before it.
        func shutdown(before s: Startup) -> Startup? {
            let earlier = (records.startups ?? []).filter { $0.at <= s.at && $0 != s }
            guard let last = earlier.last, last.kind == .shutdown, s.at.timeIntervalSince(last.at) < 86400 else { return nil }
            return last
        }

        /// A macOS update installed as this startup happened.
        func update(at s: Startup) -> Install? {
            let from = (shutdown(before: s)?.at ?? s.at).addingTimeInterval(-600)
            return (records.installs ?? []).first {
                ($0.name.hasPrefix("macOS ") || $0.name.hasPrefix("Security")) && $0.at >= from && $0.at <= s.at.addingTimeInterval(1800)
            }
        }

        /// The battery's last reading before a startup, when it was all but empty.
        func flatBattery(before s: Startup) -> Power? {
            let last = (records.power ?? []).last { $0.charge != nil && $0.at < s.at.addingTimeInterval(-60) }
            guard let p = last, let charge = p.charge, charge <= 2, p.onBattery, s.at.timeIntervalSince(p.at) < 12 * 3600 else { return nil }
            return p
        }

        /// The stretches asleep: from a sleep to the next full wake. A sleep with no wake, as when the power was lost, is
        /// dropped: another sleep with no dark wake between, or a startup, shows the Mac was on again in between.
        var sleeps: [(from: Date, to: Date)] {
            var out: [(from: Date, to: Date)] = []
            var since: Date?, stirred = false
            for p in records.power ?? [] {
                if p.kind == .sleep {
                    if since == nil || !stirred { since = p.at }
                    stirred = false
                }
                if p.kind == .darkWake { stirred = true }
                if p.kind == .wake, let s = since {
                    if !(records.startups ?? []).contains(where: { $0.kind == .startup && $0.at > s && $0.at < p.at }) { out.append((s, p.at)) }
                    since = nil
                }
            }
            return out
        }

        // MARK: the parts answers share

        mutating func drive() {
            guard let d = records.drive else { return }
            if d.fault {
                driveFault = true
                reason(.act, .recorded, "The built-in drive reports a fault. It can fail, and take the files on it with it.")
                let warnings = d.warnings.isEmpty ? "running out of spare space" : Fmt.list(d.warnings)
                show("The drive's own health check warns that it is \(warnings).")
                show("These records do not show that the drive caused this.")
            } else if d.mediaErrors > 0 {
                also("The drive has counted errors it could not correct in its life. Keep your backups current.")
            }
        }

        mutating func panic() {
            let files = reports(ending: [".panic"])
            let last = records.crashes.lastDate.flatMap { within($0) ? $0 : nil }
            guard let at = last ?? files.last?.at else { return }
            let again = records.crashes.countThisWeek(now: now) >= 2
            reason(again ? .act : .watch, .recorded, again ? "macOS has recorded more than one crash of the whole Mac this week."
                   : "macOS recorded a crash of the whole Mac.")
            show("macOS wrote a crash report \(when(at)).")
            if last != nil, let text = records.crashes.lastText {
                for line in CrashRestarts.plainCause(CrashRestarts.cause(text)) { show(line) }
            }
        }

        mutating func startups() {
            for s in startupsThen {
                if let down = shutdown(before: s) { show("This Mac shut down \(when(down.at)) and started again \(when(s.at)).") }
                else { show("This Mac started up \(when(s.at)).") }
            }
        }

        mutating func stalls() {
            for f in reports(ending: [".shutdownStall"]) {
                also("Shutting down \(when(f.at)) took macOS a long time. This is often harmless.")
            }
        }

        /// Reports naming programs that stopped responding.
        mutating func hangs() {
            var names: [String] = []
            for f in reports(ending: [".hang", ".spin"]) {
                guard let p = WentWrong.program(f.name), !names.contains(p), names.count < 3 else { continue }
                names.append(p)
                reason(.watch, .narrowed, "\(p) stopped responding around then. The records do not say why, or that it froze the whole Mac.")
                show("macOS recorded that \(p) stopped responding \(when(f.at)).")
            }
        }

        /// Reports naming programs that used too much processor. `effect`: what that does, when it can be what was reported.
        mutating func busy(effect: String?) {
            var names: [String] = []
            for f in reports(ending: [".cpu_resource.diag"]) {
                guard let p = WentWrong.program(f.name), !names.contains(p), names.count < 3 else { continue }
                names.append(p)
                let line = "macOS recorded that \(p) used a lot of processor \(when(f.at))."
                if let effect {
                    reason(.watch, .recorded, "\(p) was working hard around then, which \(effect).")
                    show(line)
                } else { also(line) }
            }
        }

        mutating func memory(headline: Bool) {
            var lines = records.memory.filter { $0.slowed && $0.start <= window.to && ($0.end ?? $0.last) >= window.from }
                .map { "Memory was tight \(span($0.start, $0.end ?? $0.last)), and it slowed this Mac." }
            lines += records.reports.filter { $0.name.hasPrefix("JetsamEvent") && within($0.at) && !$0.closed.isEmpty }
                .map { "Memory ran short \(when($0.at)), and macOS closed \(Fmt.list(Array($0.closed.prefix(3))))." }
            for line in lines {
                if headline {
                    reason(.watch, .recorded, "This Mac was short of memory around then, which slows it down.")
                    show(line)
                } else { also(line) }
            }
        }

        mutating func storage(headline: Bool) {
            let low = records.storage.filter { within($0.at) && $0.free < StorageWatch.almostFull }.min { $0.free < $1.free }
            guard let p = low else { return }
            let line = "Storage was nearly full: \(Hardware.size(Double(p.free))) free \(when(p.at))."
            if headline {
                reason(.watch, .recorded, "Storage was nearly full around then, which slows a Mac down.")
                show(line)
            } else { also(line) }
        }

        // MARK: each problem

        mutating func froze() {
            panic()
            startups()
            hangs()
            stalls()
            memory(headline: false)
            storage(headline: false)
            busy(effect: nil)
        }

        mutating func restarted() {
            let before = reasons.count
            panic()
            let panicked = reasons.count > before
            startups()
            stalls()
            if panicked { return }
            if startupsThen.isEmpty, records.startups != nil, !tooOld { reason(.watch, .nothing, "This Mac's records show no restart around then.") }
            // every restart in the window: one that an update explains says nothing about another
            for s in startupsThen {
                if let u = update(at: s) {
                    reason(.calm, .recorded, "This Mac restarted \(when(s.at)), when \(u.name) was installed. An update restarts a Mac, so this is expected.")
                    show("\(u.name) was installed \(when(u.at)).")
                } else if let p = flatBattery(before: s), let charge = p.charge {
                    reason(.calm, .recorded, "The battery was at \(charge)% \(when(p.at)), so this Mac most likely ran out of power.")
                } else {
                    reason(.watch, .narrowed, "This Mac did start up \(when(s.at)), but its records do not say why.")
                }
            }
        }

        mutating func app() {
            guard let app = r.app else { return }
            func ofApp(_ name: String) -> Bool { CrashLoops.parent(name) == app.program }
            let mine = records.reports.filter { f in within(f.at) && WentWrong.program(f.name).map(ofApp) == true }
                .sorted { $0.at < $1.at }
            let crashes = mine.filter(\.crashed)
            if let first = crashes.first, let last = crashes.last {
                reason(.watch, .recorded, "macOS recorded that \(app.name) crashed.")
                show(crashes.count == 1 ? "\(app.name) crashed \(when(first.at))."
                     : "\(app.name) crashed \(crashes.count) times, the first \(when(first.at)) and the last \(when(last.at)).")
            }
            if let f = mine.first(where: { $0.name.hasSuffix(".hang") || $0.name.hasSuffix(".spin") }) {
                reason(.watch, .recorded, "macOS recorded that \(app.name) stopped responding.")
                show("\(app.name) stopped responding \(when(f.at)).")
            }
            if let f = records.reports.first(where: { within($0.at) && $0.closed.contains(where: ofApp) }) {
                reason(.watch, .recorded, "macOS closed \(app.name) to free memory, so it was not a crash of the app's own.")
                show("macOS closed \(app.name) \(when(f.at)) to free memory.")
            }
            for f in mine where f.name.hasSuffix(".diag") {
                also("macOS recorded that \(app.name) used a lot of processor or wrote a lot to the drive \(when(f.at)).")
            }
            for u in records.installs ?? [] where within(u.at) && u.name.localizedCaseInsensitiveContains(app.name) {
                also("\(Self.sentence(u.name)) was installed \(when(u.at)).")
            }
            if found.isEmpty, !tooOld, !longAgo {
                show(unread ? "No crash of \(app.name) in the reports this account can read around then. Some could not be read."
                     : "No record of a crash or freeze of \(app.name) around then.")
            }
        }

        mutating func slowOrHot() {
            busy(effect: r.problem == .hot ? "makes a Mac warm and its fan loud" : "can slow a Mac down")
            memory(headline: r.problem == .slow)
            storage(headline: r.problem == .slow)
        }

        mutating func radio() {
            let what = r.problem == .wifi ? "Wi-Fi" : "Bluetooth"
            let near = WentWrong.logWindow(r)
            if let s = sleeps.first(where: { $0.from <= near.from && $0.to >= near.to }) {
                reason(.calm, .recorded, "This Mac was asleep then, and a sleeping Mac can drop \(what) to save power.")
                show("This Mac was asleep \(span(s.from, s.to)).")
            } else {
                for s in sleeps where s.from <= near.to && s.to >= near.from {
                    also("This Mac was asleep \(span(s.from, s.to)), which can drop \(what).")
                }
            }
            if r.problem == .bluetooth {
                for u in records.installs ?? [] where within(u.at) { also("\(Self.sentence(u.name)) was installed \(when(u.at)).") }
            }
        }

        mutating func other() {
            panic()
            startups()
            hangs()
            for f in reports(ending: [".ips"]) where f.crashed {
                guard let p = WentWrong.program(f.name) else { continue }
                reason(.watch, .narrowed, "An app crashed around then. It may or may not be what you noticed.")
                show("\(p) crashed \(when(f.at)).")
            }
            stalls()
            busy(effect: nil)
            memory(headline: false)
            storage(headline: false)
        }

        // MARK: putting it together

        /// Whether a record that bears on the problem could not be read, so finding nothing proves nothing.
        var unread: Bool {
            let p = r.problem
            if WentWrong.wantsStartups(p), records.startups == nil { return true }
            if WentWrong.wantsSleepLog(p), records.power == nil { return true }
            if WentWrong.wantsUpdates(p), records.installs == nil { return true }
            return !WentWrong.reportNames(r).isEmpty && (!records.systemReports || records.unreadableReports)
        }

        /// Over a month ago: macOS and Snow Squirrel clear old records, so none found may mean none kept.
        var longAgo: Bool { r.at < now.addingTimeInterval(-30 * 86400) }

        /// Nothing that old is left to read: the sleep log, which is kept about a week, begins after the window.
        var tooOld: Bool {
            // only a problem whose records include the sleep log can say this
            guard WentWrong.wantsSleepLog(r.problem), records.power != nil else { return false }
            if let first = records.power?.first { return first.at > window.to }
            return window.to < now.addingTimeInterval(-7 * 86400)
        }

        var checked: [Checked] {
            var out: [Checked] = []
            func add(_ what: String, _ read: Bool) { out.append(Checked(what: what, read: read)) }
            let p = r.problem
            if WentWrong.wantsStartups(p) { add("Startup and shutdown records", records.startups != nil) }
            if WentWrong.wantsSleepLog(p) { add("Sleep and wake records", records.power != nil) }
            switch p {
            case .wifi, .bluetooth: break
            case .app: add("Reports macOS wrote about \(r.app?.name ?? "the app"), and low-memory reports", records.systemReports)
            case .slow, .hot: add("Reports of busy programs, and low-memory reports", records.systemReports)
            case .froze, .restarted, .other: add("Reports macOS wrote about the whole Mac", records.systemReports)
            }
            if WentWrong.wantsUpdates(p) { add("Update history", records.installs != nil) }
            if WentWrong.wantsHistory(p) { add("Memory and storage history from Snow Squirrel", true) }
            add("Drive health", records.drive != nil)
            return out
        }

        func finish() -> Answer {
            let top = reasons.map(\.concern).max()
            let head = reasons.first { $0.concern == top }
            var nothing = WentWrong.unexplained
            if let log = r.problem == .wifi ? "Wi-Fi" : r.problem == .bluetooth ? "Bluetooth" : nil {
                nothing = "What was read does not explain it. The \(log) log may: copying the records includes it, on an administrator account."
            }
            if longAgo { nothing = "That was a while ago, and the records from then may be gone, so this cannot tell." }
            if unread { nothing = "Some records could not be read, so this cannot tell what happened." }
            if tooOld { nothing = WentWrong.gone }
            var concern = head?.concern ?? .watch
            var meaning = head?.meaning ?? nothing
            // an ordinary reason is not the whole story when something else could not be looked at
            if concern == .calm, unread {
                concern = .watch
                meaning += " Some records could not be read, so this is not certain."
            }
            var answer = Answer(concern: concern, outcome: head?.outcome ?? (tooOld ? .tooOld : .nothing), title: "", meaning: meaning,
                                found: found, around: around, next: [], checked: checked,
                                timeline: WentWrong.timeline(r, records))
            switch answer.concern {
            case .act:
                answer.title = driveFault ? "Act now: back up this Mac" : "Act now"
                answer.next = driveFault ? ["Back up this Mac with Time Machine now.", "Then run Apple Diagnostics."]
                    : ["Back up this Mac with Time Machine.", "Take this answer to Apple Support."]
            case .watch:
                answer.title = "Keep an eye on it"
                if r.problem == .app, let app = r.app { answer.next.append("Check for an update to \(app.name), and install it if there is one.") }
                answer.next += ["If it happens again, note the time and what you were doing, then press Something went wrong soon after.",
                                "A second time is worth taking to Apple Support, with this answer."]
            case .calm:
                answer.title = "Nothing to worry about"
                answer.next = ["Nothing. If it happens again for no reason you can see, press Something went wrong again."]
            }
            return answer
        }
    }
}
