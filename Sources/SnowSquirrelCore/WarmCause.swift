import Foundation

/// Why a warm Mac is warm, for the line under the panel's title and the warm card (the owner, 29 December 2026: "The warm
/// at full speed is fine but we should try to identify WHY it's warm so the user doesn't worry"). Only for macOS's "fair"
/// heat, where the chip is at full speed; above it the line says macOS is slowing the Mac, which matters more. A cause is
/// named only where a measurement Snow Squirrel already takes supports it (each program's cores and share of the graphics
/// chip, the whole chip's load, fast charging, an update being prepared); otherwise it says that nothing stands out.
/// Never the room or the surface the Mac is on, which nothing here measures.
public enum WarmCause: Equatable, Sendable {
    /// One app (with its helpers and what it started) or one program does most of the work.
    case app(String)
    /// One program with no app above it, under a name too technical to show.
    case background
    /// macOS's own programs do most of the work: the task in plain words.
    case macOS(String)
    /// macOS preparing an update is most of the work (see SoftwareUpdating).
    case update
    /// No one of them leads. `apps`: all of those working are apps.
    case several(apps: Bool)
    case charging
    /// Read, and nothing measured stands out.
    case nothing

    /// One app or program leads only from a whole core: less is too little to blame for a warm Mac.
    static let leaderCores = 1.0
    /// ...and from half of all the chip's work.
    static let leaderShare = 0.5
    /// A leader already named stays while it keeps these (nothing else leading), so the line doesn't come and go.
    static let stayCores = 0.75
    static let stayShare = 0.4
    /// A named app or program under this is dropped at once rather than after `WarmCauseHold.wait`.
    static let goneCores = 0.5
    /// "Several": at least two, each this busy, and together at least `severalTogether` (or the chip half busy).
    static let severalEach = 0.5
    static let severalTogether = 1.5

    static let fullSpeed = " Still at full speed."

    /// The line under the panel's title.
    public var line: String {
        switch self {
        case .app(let n): return "Warm, mostly from \(n)'s work." + Self.fullSpeed
        case .background: return "Warm, mostly from one background program's work." + Self.fullSpeed
        case .macOS(let what): return "Warm, mostly from \(what)." + Self.fullSpeed
        case .update: return "Warm, probably from macOS preparing an update." + Self.fullSpeed
        case .several(let apps): return "Warm from several \(apps ? "apps" : "programs") working at once." + Self.fullSpeed
        case .charging: return "Warm while charging, which is normal." + Self.fullSpeed
        case .nothing: return "Warm, but at full speed. Nothing stands out as the cause."
        }
    }

    /// The warm card's headline when nothing keeps the chip busy enough for its other forms, after "Your Mac"; nil keeps
    /// "is warm, but nothing works hard right now", which would contradict a named cause.
    var cardWords: String? {
        switch self {
        case .app(let n): return "is warm, mostly from \(n)'s work"
        case .background: return "is warm, mostly from one background program's work"
        case .macOS(let what): return "is warm, mostly from \(what)"
        case .update: return "is warm, probably because macOS is preparing an update"
        case .several(let apps): return "is warm from several \(apps ? "apps" : "programs") working at once"
        case .charging: return "is warm while it charges"
        case .nothing: return nil
        }
    }

    /// The rule `choose` named it by, for the card's Numbers and Nerdy stuff.
    var rule: String {
        let lead = "at least \(Int(Self.leaderCores)) core and \(Int(Self.leaderShare * 100))% of the chip's work (less once named), or at least \(Int(GPU.busyShare * 100))% of the graphics chip."
        switch self {
        case .app, .background: return "Named as the cause: one app or program uses \(lead)"
        case .macOS: return "Named as the cause: macOS's own programs together use \(lead)"
        case .update: return "Named as the cause: macOS preparing an update is most of the work."
        case .several: return "Named as the cause: no one app or program leads, and several work at once."
        case .charging: return "Named as the cause: no app or program leads, and more than 15 W goes into the battery."
        case .nothing: return ""
        }
    }

    /// What one reading of the Mac says.
    struct Reading {
        /// Programs busy together (see `Watcher.busyGroups`).
        var groups: [Watcher.BusyGroup] = []
        /// Snow Squirrel's own cores, which the groups leave out: it says so when it is the one.
        var own = 0.0
        /// The cores used by every program measured, Snow Squirrel included.
        var measured = 0.0
        var cores = 8
        /// The chip's load over about 30 seconds (see ChipLoad), which also counts work too brief to measure by program.
        var load = 0.0
        /// The app or program using the most of the graphics chip, when it uses at least half (never a part of macOS:
        /// WindowServer draws for every app).
        var graphics: (name: String, share: Double)? = nil
        var fastCharging = false
        var updating = false
    }

    /// Someone who could be named: an app or program, or all of macOS's own programs together.
    private struct Party { var cause: WarmCause; var cores: Double; var app: Bool }

    static let ownName = "Snow Squirrel"

    /// A program's name as the line shows it: a bundle identifier is not a name anyone knows.
    static func named(_ name: String) -> WarmCause {
        name.hasPrefix("com.") || name.hasPrefix("org.") || name.filter { $0 == "." }.count >= 2 ? .background : .app(name)
    }

    /// The task one of macOS's programs does, in plain words; nil for the rest.
    static func task(_ name: String) -> String? {
        switch name {
        case "mds", "mds_stores", "mdworker", "mdworker_shared", "corespotlightd": return "Spotlight indexing your files"
        case "photoanalysisd", "photolibraryd", "mediaanalysisd": return "macOS analyzing your photos and videos"
        case "backupd": return "a Time Machine backup"
        case "cloudd", "bird": return "iCloud syncing"
        case "WindowServer": return "macOS drawing the screen"
        default: return nil
        }
    }

    /// Apps and programs by name, and macOS's own programs as one, since no single one of its many names means much.
    private static func parties(_ r: Reading) -> [Party] {
        var named: [String: Party] = [:]
        var system = 0.0, tasks: [String: Double] = [:]
        for g in r.groups {
            if g.macOS && g.app == nil {
                system += g.cores
                if let t = task(g.name) { tasks[t, default: 0] += g.cores }
                continue
            }
            var p = named[g.name] ?? Party(cause: Self.named(g.name), cores: 0, app: g.app != nil)
            p.cores += g.cores
            named[g.name] = p
        }
        if r.own >= severalEach { named[ownName] = Party(cause: .app(ownName), cores: r.own, app: true) }
        var out = named.sorted { $0.key < $1.key }.map(\.value)
        if system > 0 {
            // one task names it when it is at least half of macOS's work
            let top = tasks.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }
            let what = top.map { $0.value * 2 >= system } == true ? top!.key : "macOS's own background work"
            out.append(Party(cause: .macOS(what), cores: system, app: false))
        }
        return out.sorted { $0.cores > $1.cores }
    }

    /// The cause this reading supports. `current`: the one shown now, which a leader keeps on a little less (see
    /// `stayShare`). In order: an update; one leading the chip's work; one leading the graphics chip; a busy chip from
    /// several; fast charging; several; nothing.
    static func choose(_ r: Reading, current: WarmCause? = nil) -> WarmCause {
        if r.updating { return .update }
        let parties = parties(r)
        let all = max(r.load * Double(r.cores), r.measured)
        if let p = parties.first, p.cores >= leaderCores, p.cores >= leaderShare * all { return p.cause }
        if let current, let p = parties.first(where: { same($0.cause, current) && $0.cores >= stayCores && $0.cores >= stayShare * all }) {
            return p.cause
        }
        if let g = r.graphics, g.share >= GPU.busyShare { return named(g.name) }
        let working = parties.filter { $0.cores >= severalEach }
        let several = WarmCause.several(apps: working.count >= 2 && working.allSatisfy(\.app))
        if r.load >= ChipLoad.medium { return several }
        if r.fastCharging { return .charging }
        if working.count >= 2, working.reduce(0, { $0 + $1.cores }) >= severalTogether { return several }
        return .nothing
    }

    /// macOS's task may change while macOS's work goes on: the same party.
    private static func same(_ a: WarmCause, _ b: WarmCause) -> Bool {
        if case .macOS = a, case .macOS = b { return true }
        return a == b
    }

    /// Whether the reading no longer supports naming this at all, so it isn't held a moment longer: the charger is off,
    /// the update is done, or the app named has all but stopped or quit.
    static func gone(_ c: WarmCause, _ r: Reading) -> Bool {
        switch c {
        case .charging: return !r.fastCharging
        case .update: return !r.updating
        case .app, .background, .macOS:
            if let g = r.graphics, g.share >= GPU.quietShare, same(named(g.name), c) { return false }
            return !parties(r).contains { same($0.cause, c) && $0.cores >= goneCores }
        // "nothing stands out" is over once the chip is busy
        case .nothing: return r.load >= ChipLoad.medium
        case .several: return false
        }
    }

    /// For screenshots (COOLHEAD_SNAPSHOT_CAUSE): a made-up cause, never this Mac's.
    public static func sample(_ kind: String?) -> WarmCause? {
        switch kind {
        case "app": return .app("Google Chrome")
        case "own": return .app(ownName)
        case "background": return .background
        case "macos": return .macOS("Spotlight indexing your files")
        case "update": return .update
        case "several": return .several(apps: true)
        case "programs": return .several(apps: false)
        case "charging": return .charging
        case "nothing": return .nothing
        default: return nil
        }
    }
}

/// The cause as shown: it changes only once a different one has been read for `wait`, so the line doesn't flip between
/// causes at every reading (every 10 seconds). The first is shown at once; one that is plainly over (`WarmCause.gone`) is
/// replaced at once. Set at each full sample of a warm Mac, on the sampling queue; cleared by a sample with no reading (not
/// "fair", or no chip load yet) and by a gap longer than `gap` (sleep).
struct WarmCauseHold {
    static let wait: TimeInterval = 30
    static let gap: TimeInterval = 60

    private(set) var shown: WarmCause?
    private var differs: (since: Date, last: WarmCause)?
    private var readAt: Date?

    mutating func update(_ r: WarmCause.Reading?, now: Date) -> WarmCause? {
        if let t = readAt, now.timeIntervalSince(t) > Self.gap || now < t { self = WarmCauseHold() }
        guard let r else { self = WarmCauseHold(); return nil }
        readAt = now
        let read = WarmCause.choose(r, current: shown)
        guard let was = shown, was != read, !WarmCause.gone(was, r) else {
            shown = read; differs = nil
            return shown
        }
        let since = differs?.since ?? now
        // twice running, so a single odd reading at the end of the wait doesn't take over
        let waited = now.timeIntervalSince(since)
        if (waited >= Self.wait && differs?.last == read) || waited >= 2 * Self.wait {
            shown = read; differs = nil
        } else {
            differs = (since, read)
        }
        return shown
    }
}
