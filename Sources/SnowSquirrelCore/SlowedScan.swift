import Foundation

/// A look, on request, for programs of yours at background priority that Snow Squirrel has no record of slowing. It only
/// reports: nothing is changed unless you press Undo on one. A scan can't tell who slowed a program: another app, macOS
/// itself, a Terminal command (`taskpolicy -b -p`), and Snow Squirrel after its record was lost look the same, and some
/// programs are meant to run this way (macOS runs its own housekeeping at background priority). So each is described as
/// slowed by something, never as slowed by Snow Squirrel.
///
/// Lifetime: nothing is kept. Each scan reads the processes as they are, against what Snow Squirrel holds now (its lines, an
/// app's tools, what started under them, and the record on disk), and the answer is dropped when the list is.
///
/// Limits: a program that has only just started reads as normal priority however slow it will be, and so isn't found
/// until a scan after it has settled; programs of other users, and Snow Squirrel itself, are never listed.
public enum SlowedScan {
    public struct Found: Equatable {
        public let pid: pid_t
        /// When it started, as seconds since 1970, so Undo only acts on this program and not another given its number.
        public let start: Double
        public let name: String
        /// Part of macOS running in the background, which macOS slows on purpose (see `isMacOSBackground`).
        public var macOS = false
        /// The app it belongs to (the outermost .app in its path), or nil for a program that is in none.
        public var app: String? = nil
        /// A page renderer of an app built on a browser, which that app slows itself while the page is out of sight.
        public var ownPage = false

        public init(pid: pid_t, start: Double, name: String, macOS: Bool = false, app: String? = nil, ownPage: Bool = false) {
            self.pid = pid; self.start = start; self.name = name; self.macOS = macOS; self.app = app; self.ownPage = ownPage
        }
    }

    /// One program found at `path`. A part of macOS keeps its own name: it is not the app whose folder it sits in.
    public static func found(pid: pid_t, start: Double, name: String, path: String) -> Found {
        let macOS = isMacOSBackground(path)
        return Found(pid: pid, start: start, name: name, macOS: macOS, app: macOS ? nil : appName(path), ownPage: !macOS && isOwnPage(path))
    }
    public static func appName(_ path: String) -> String? {
        path.split(separator: "/").first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
    }
    public static func isOwnPage(_ path: String) -> Bool { path.contains("Helper (Renderer).app/") }

    /// Rows that share a name are one line: by the app they belong to, or their own name.
    public static func grouped(_ found: [Found]) -> [(name: String, members: [Found])] {
        var order: [String] = []
        var by: [String: [Found]] = [:]
        for f in found {
            let name = f.app ?? f.name
            if by[name] == nil { order.append(name) }
            by[name, default: []].append(f)
        }
        return order.map { ($0, by[$0] ?? []) }.sorted { $0.members.count > $1.members.count }
    }

    /// The three parts of the list: your programs (always shown), apps' background pages, and parts of macOS (both folded).
    public static func parts(_ found: [Found]) -> (yours: [Found], pages: [Found], macOS: [Found]) {
        (found.filter { !$0.macOS && !$0.ownPage }, found.filter { !$0.macOS && $0.ownPage }, found.filter { $0.macOS })
    }

    /// The words over the list: what was found, without calling a folded part something it isn't.
    public static func headline(_ found: [Found]?) -> String {
        let ask = "Check for slowed programs"
        guard let found else { return ask }
        if found.isEmpty { return none }
        let p = parts(found)
        if !p.yours.isEmpty { return ask }
        if p.pages.isEmpty { return onlyMacOS }
        return p.macOS.isEmpty ? onlyPages : onlyPagesAndMacOS
    }
    public static let onlyPages = "Only apps\u{2019} background pages are running slowed"
    public static let onlyPagesAndMacOS = "Only background pages and parts of macOS are running slowed"

    /// What is said after Undo on a line of `total` processes, `failed` of which would not go back.
    public static func undoFailed(_ failed: Int, of total: Int, why: String) -> String {
        total == 1 ? "That did not work: \(why)." : "\(failed) of \(total) did not go back to full speed: \(why)."
    }
    /// The one result for a line, from what happened to each of its processes. One that had ended was not set back.
    public static func undoResult(_ name: String, _ outcomes: [Watcher.Outcome]) -> String {
        var done = 0
        var whys: [String] = []
        for o in outcomes {
            switch o {
            case .done: done += 1
            case .failed(let why): whys.append(why)
            case .gone: break
            }
        }
        if let why = whys.first { return undoFailed(whys.count, of: outcomes.count, why: why) }
        if done > 0 { return undone(name, done) }
        return outcomes.count == 1 ? "\(name) had already ended, so nothing changed."
                                   : "\(name): all \(outcomes.count) processes had already ended, so nothing changed."
    }
    /// What VoiceOver says when a check finishes: the headline and the lines as they are on screen.
    public static func spoken(_ list: [Found]) -> String {
        let p = parts(list)
        var say = [list.isEmpty ? none : headline(list)]
        if headline(list) == "Check for slowed programs" { say = [] }
        say += grouped(p.yours).map { groupTitle($0.name, $0.members.count) }
        if !p.pages.isEmpty { say.append(ownPagesLine(p.pages.count)) }
        if !p.macOS.isEmpty && !(p.yours.isEmpty && p.pages.isEmpty) { say.append(macOSLine(p.macOS.count)) }
        return say.joined(separator: ". ")
    }
    public static func undone(_ name: String, _ total: Int) -> String {
        total == 1 ? "\(name) is back to full speed." : "\(name): \(total) processes are back to full speed."
    }

    public static func groupTitle(_ name: String, _ n: Int) -> String {
        n == 1 ? "\(name) is running slowed by something" : "\(name): \(n) processes are running slowed by something"
    }
    public static func ownPagesLine(_ n: Int) -> String {
        n == 1 ? "1 background page is slowed, which its app usually does itself while it is out of sight"
               : "\(n) background pages are slowed, which their apps usually do themselves while they are out of sight"
    }
    public static func pages(_ n: Int) -> String { n == 1 ? "1 page" : "\(n) pages" }

    /// Whether the program at `path` is one of macOS's own background programs. The apps that come with macOS
    /// (Mail, Music, Safari) are not: a person knows them by name. Nor are the command-line tools in /bin and /usr/bin, which a person runs.
    public static func isMacOSBackground(_ path: String) -> Bool {
        // the background extensions inside macOS's own apps (News's and Weather's) are macOS's, not the app you know
        let extensionOfAnApp = path.contains(".appex/") || path.contains(".xpc/")
        if (path.contains("/System/Applications/") && !extensionOfAnApp) || path.contains("/CoreServices/Finder.app/") { return false }
        return ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/Library/Apple/"].contains { path.hasPrefix($0) }
    }

    /// Your programs at background priority (`slow`, by default the scheduling priority at or below the background band)
    /// that are not in `known` (number and start time), other than `me`. Oldest number first.
    public static func find(known: [(pid: pid_t, start: Double)], me: pid_t = getpid(), uid: uid_t = getuid(),
                            pids: [pid_t] = Proc.allPIDs(), isSlow: (pid_t) -> Bool = { (Proc.schedulingPriority($0) ?? 99) <= 4 }) -> [Found] {
        pids.sorted().compactMap { p -> Found? in
            guard p != me, p > 1, let b = Proc.bsd(p), b.uid == uid, isSlow(p) else { return nil }
            let st = b.start.timeIntervalSince1970
            guard !known.contains(where: { $0.pid == p && abs($0.start - st) < 1 }) else { return nil }
            return found(pid: p, start: st, name: b.name.isEmpty ? "A program" : b.name, path: Proc.path(p) ?? "")
        }
    }

    /// The headline of one program's line in the panel, and the words under it.
    public static func title(_ f: Found) -> String { "\(f.name) is running slowed by something" }
    public static let detail = "Snow Squirrel has no record of slowing it. Another app, macOS, or a command could have. Some programs are meant to run this way. Undo sets back only what is on that line."
    /// The words for the check's result when no program was found, and under the button before and after it.
    public static let before = "Looks for programs running slowly that Snow Squirrel did not slow. Changes nothing until you press Undo."
    public static let none = "No programs are running slowed that Snow Squirrel does not know about"
    public static let noneDetail = "A program that has only just started can take a moment to show."

    /// The words where only macOS's own are found, and the line that shows or hides them.
    public static let onlyMacOS = "Only parts of macOS are running slowed"
    public static func macOSLine(_ n: Int) -> String {
        n == 1 ? "1 part of macOS is running slowed, which is usually on purpose" : "\(n) parts of macOS are running slowed, which is usually on purpose"
    }

    /// What one line of the report says.
    public static func words(_ f: Found) -> String {
        "\(f.name) is running slowed by something (Snow Squirrel has no record of slowing it). Some programs are meant to run this way; Undo sets just this one back to full speed."
    }
}
