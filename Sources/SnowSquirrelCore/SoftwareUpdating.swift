import Foundation

/// macOS downloading or preparing an update: which programs do it, when Snow Squirrel gives it as the reason a Mac is
/// slow, warm, or filling up, and the words. Each sentence says "probably": macOS runs these programs as root, so Snow
/// Squirrel sees their CPU but not what they write.
public enum SoftwareUpdating {
    /// Apple's update service. It runs only while an update is being prepared or installed.
    public static let service = "com.apple.MobileSoftwareUpdate.UpdateBrainService"
    /// macOS starts the service from here, a folder only root can write to, not from a folder of macOS's own.
    static let staging = "/private/var/db/com.apple.xpc.roleaccountd.staging/"
    /// Also runs for routine checks, so it counts only while it works hard.
    static let daemon = "softwareupdated"
    /// Parts of macOS that download and unpack an update, and also do other work: counted only during one.
    static let helpers = ["mobileassetd", "com.apple.StreamingUnzipService.privileged"]
    /// As busy as a program is before it has a card of its own.
    static let working = 0.5

    static let ends = "It usually ends once the update is prepared."

    private static func name(_ path: String) -> String { (path as NSString).lastPathComponent }

    /// The update service's own copy, by the folder macOS starts it from.
    static func isStagedService(_ path: String) -> Bool { path.hasPrefix(staging) && name(path) == service }

    public static func isService(_ path: String) -> Bool { name(path) == service && (CaseReport.isMacOS(path) || isStagedService(path)) }
    static func isDaemon(_ path: String) -> Bool { name(path) == daemon && CaseReport.isMacOS(path) }
    static func isHelper(_ path: String) -> Bool { helpers.contains(name(path)) && CaseReport.isMacOS(path) }

    /// Whether an update is being prepared, from each program's path and the cores it uses.
    public static func underway(_ programs: [(path: String, cores: Double)]) -> Bool {
        programs.contains { isService($0.path) || (isDaemon($0.path) && $0.cores >= working) }
    }

    /// Whether the update is also what keeps the chip busy: its programs use at least a core, and at least half of the
    /// chip's work, so your own build or export is never put down to an update. `chipCores`: the whole chip's load in
    /// cores, which also counts programs that come and go too fast to measure one by one. `otherGraphics`: something else
    /// works the graphics chip hard, which warms a Mac without using a core.
    public static func behind(_ programs: [(path: String, cores: Double)], chipCores: Double? = nil, otherGraphics: Bool = false) -> Bool {
        guard underway(programs), !otherGraphics else { return false }
        let update = programs.filter { isService($0.path) || isDaemon($0.path) || isHelper($0.path) }.reduce(0) { $0 + $1.cores }
        let all = max(chipCores ?? 0, programs.reduce(0) { $0 + $1.cores })
        return update >= 1 && update * 2 >= all
    }

    /// A busy program's card, with the update given as the reason where it is one: on the update's own card when the Mac
    /// is warm or programs wait for the chip, and on a helper's card during an update. The reason goes first, so the
    /// explanation's 3 sentences never leave it out. `lowPriority`: the program runs at low priority, so it makes little
    /// heat, and is not why the Mac is warm.
    static func explaining(_ c: Card, path: String?, mac: MacState, lowPriority: Bool = false) -> Card {
        guard let path, c.state != .quiet else { return c }
        if isService(path) || isDaemon(path) {
            // charging fast warms a Mac by itself (its own card says so)
            let warm = mac.thermal != "nominal" && !lowPriority && !Watcher.fastCharging(mac), slow = mac.heldQueue != nil
            guard mac.updateBehind, warm || slow else { return c }
            let what = slow ? (warm ? "slow and warm" : "slow") : "warm"
            return c.adding(first: "The update is probably why your Mac is \(what).")
        }
        if mac.updateUnderway, isHelper(path) {
            return c.adding(first: "macOS is probably preparing an update, and this is part of that work, which usually ends once the update is prepared.")
        }
        return c
    }

    /// For the "Your Mac" card, when many programs together keep the chip busy and most of that is the update.
    static let together = "The cause is probably macOS preparing an update, which usually ends once the update is prepared."

    /// The storage cards, with a calm note where there is no warning, but storage falls while an update is prepared.
    /// No alert and nothing to press: it says why, and that it is for a while. It promises no amount back. There is no note
    /// where a folder or a program of your own accounts for the fall (the storage card's own test).
    public static func storageCards(_ warnings: [LiveCard], points: [StorageWatch.Point], serviceRunning: Bool,
                                    folders: [StorageWatch.Growth] = [], writers: [StorageWatch.Writer] = [], now: Date) -> [LiveCard] {
        guard warnings.isEmpty, serviceRunning, let last = points.max(by: { $0.at < $1.at }), last.free >= StorageWatch.almostFull,
              let fall = StorageWatch.run(points), fall.fallen >= StorageWatch.minimumFall,
              StorageWatch.cause(fall, folders: folders, writers: writers) == .unknown else { return warnings }
        let card = Card(state: .working,
                        CardTemplate("macOS", .words("is probably preparing an update"), .normal,
                                     evidence: ["Storage is falling, and the part of macOS that prepares updates is running.",
                                                "An update uses extra storage for a while."]),
                        fixes: [])
        var c = LiveCard(id: "storage-update", pid: nil, card: card, details: [])
        c.nerdy = NerdyStuff.facts([], source: .storageReadings, verdict: [
            "Shown when free storage falls by \(StorageWatch.gigabytesText(StorageWatch.minimumFall)) or more, \(StorageWatch.gigabytesText(StorageWatch.almostFull)) or more is still free, no storage warning applies, no folder or program of your own accounts for the fall, and the part of macOS that prepares updates (UpdateBrainService) is running.",
            "Snow Squirrel cannot read what parts of macOS write, so the update is the probable cause.",
        ], card: card, now: now, before: [
            .init("Free storage", StorageWatch.freeText(last.free), .diskSpace, at: last.at, check: "df -H /"),
            .init("Fall", "\(StorageWatch.gigabytesText(fall.fallen)) in \(Fmt.duration(fall.awake)) awake", .storageReadings),
        ], identity: [])
        c.aboutTheMac = true
        c.causeKey = "storage-update"
        c.displaySubject = "Your Mac's storage"
        c.reportSubject = "macOS preparing an update"
        return [c]
    }
}
