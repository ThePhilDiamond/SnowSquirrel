import Foundation

/// Checks for macOS preparing an update (SoftwareUpdating): when it is given as the reason, and when it is not.
extension Fixture {
    private static let brainPath = "/private/var/db/com.apple.xpc.roleaccountd.staging/com.apple.MobileSoftwareUpdate.UpdateBrainService.ABC123.xpc/Contents/MacOS/com.apple.MobileSoftwareUpdate.UpdateBrainService"
    private static let daemonPath = "/System/Library/CoreServices/Software Update.app/Contents/Resources/softwareupdated"
    private static let assetsPath = "/usr/libexec/mobileassetd"

    private static func busy(_ name: String, _ path: String, now: Date, cores: Double = 1.2) -> Card {
        Card.make(.sample(name: name, path: path, start: now.addingTimeInterval(-1800), cores: cores), now: now, busySince: now.addingTimeInterval(-1800))
    }

    private static func mac(behind: Bool, underway: Bool = true, thermal: String = "nominal", queue: Double? = nil) -> MacState {
        var s = MacState()
        s.thermal = thermal; s.heldQueue = queue; s.updateBehind = behind; s.updateUnderway = underway
        return s
    }

    private static func explained(_ name: String, _ path: String, _ state: MacState, now: Date) -> Card {
        SoftwareUpdating.explaining(busy(name, path, now: now), path: path, mac: state)
    }

    private static func together(updating: Bool, queued: Bool, memoryFull: Bool = false, now: Date) -> Card {
        let groups = [Watcher.BusyGroup(name: "softwareupdated", cores: 3, macOS: true), Watcher.BusyGroup(name: "mobileassetd", cores: 1.5, macOS: true)]
        return Watcher.warmCard(busiest: ("softwareupdated", 3), memoryFull: memoryFull, together: groups,
                                queue: queued ? (ready: 20, cores: 8) : nil, warm: !queued, updating: updating, now: now)
    }

    /// Free storage every 5 minutes for `hours`, falling by `perHour` GB, ending at `free` GB.
    private static func readings(free: Double, perHour: Double, hours: Double, now: Date) -> [StorageWatch.Point] {
        let n = Int(hours * 12)
        return (0...n).map { i in
            let back = Double(n - i) * 300
            return StorageWatch.Point(at: now.addingTimeInterval(-back), free: UInt64((free + perHour * back / 3600) * 1_000_000_000))
        }
    }

    private static func note(free: Double = 200, perHour: Double = 8, hours: Double = 1, running: Bool = true,
                             warnings: [LiveCard] = [], writers: [StorageWatch.Writer] = [], now: Date) -> [LiveCard] {
        SoftwareUpdating.storageCards(warnings, points: readings(free: free, perHour: perHour, hours: hours, now: now),
                                      serviceRunning: running, writers: writers, now: now)
    }

    static func softwareUpdatingChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        // the service starts outside macOS's folders: it still is the update's, and a copy of the name anywhere else is not
        let name = SoftwareUpdating.service
        let real = Pattern.match(name: name, path: brainPath, pid: 100)?.id
        let fakes = ["/private/tmp/" + name, "/Users/x/" + name, "/private/var/db/" + name].filter {
            Pattern.match(name: name, path: $0, pid: 100) != nil || SoftwareUpdating.isService($0)
        }
        let other = Pattern.match(name: "mds", path: SoftwareUpdating.staging + "x/mds", pid: 100)
        review.append(("update-service-found-where-macos-runs-it", real == "software-update" && SoftwareUpdating.isService(brainPath) && fakes.isEmpty && other == nil,
                       "real: \(real ?? "not matched"); fakes matched: \(fakes); another name there: \(other?.id ?? "not matched")"))

        // underway and behind, from programs and cores
        func p(_ path: String, _ cores: Double) -> (path: String, cores: Double) { (path, cores) }
        let cases: [(String, [(path: String, cores: Double)], Bool, Bool)] = [
            ("service idle", [p(brainPath, 0), p("/Applications/Xcode.app/x", 3)], true, false),
            ("service busy", [p(brainPath, 1), p("/usr/libexec/logd", 0.2)], true, true),
            ("daemon working", [p(daemonPath, 0.5)], true, false),
            ("daemon at a core", [p(daemonPath, 1)], true, true),
            ("daemon checking", [p(daemonPath, 0.3), p(assetsPath, 2)], false, false),
            ("helpers alone", [p(assetsPath, 2)], false, false),
            ("half is the update", [p(brainPath, 1), p("/Applications/a", 1)], true, true),
            ("under half", [p(brainPath, 1), p("/Applications/a", 1.1)], true, false),
            ("with its helper", [p(brainPath, 0.2), p(assetsPath, 1), p("/Applications/a", 1)], true, true),
            ("under a core", [p(brainPath, 0.9)], true, false),
            ("nothing", [], false, false),
        ]
        let wrong = cases.filter { SoftwareUpdating.underway($0.1) != $0.2 || SoftwareUpdating.behind($0.1) != $0.3 }
        // programs too short-lived to measure show only in the chip's load, and the graphics chip uses no core
        let service = [p(brainPath, 1.2)]
        let elsewhere = !SoftwareUpdating.behind(service, chipCores: 8) && SoftwareUpdating.behind(service, chipCores: 2)
            && !SoftwareUpdating.behind(service, chipCores: 2, otherGraphics: true)
        review.append(("update-blamed-only-when-it-is-the-work", wrong.isEmpty && elsewhere,
                       wrong.isEmpty ? "\(cases.count) cases; other work counted: \(elsewhere)" : "wrong: \(wrong.map(\.0))"))

        // the update's own card says when it ends, and gives the reason only on a warm or slow Mac that the update keeps busy
        let cool = explained("softwareupdated", daemonPath, mac(behind: true), now: now)
        let warm = explained("softwareupdated", daemonPath, mac(behind: true, thermal: "fair"), now: now)
        let slow = explained(name, brainPath, mac(behind: true, queue: 20), now: now)
        let both = explained("softwareupdated", daemonPath, mac(behind: true, thermal: "serious", queue: 20), now: now)
        let notIt = explained("softwareupdated", daemonPath, mac(behind: false, thermal: "fair", queue: 20), now: now)
        let ends = "It usually ends once the update is prepared."
        let says = [cool, warm, slow, both, notIt].map { $0.explanation.components(separatedBy: "The update is probably why your Mac is ").dropFirst().first?.components(separatedBy: ".").first ?? "" }
        review.append(("update-card-says-why-and-when-it-ends",
                       says == ["", "warm", "slow", "slow and warm", ""] && [cool, warm, slow, both, notIt].allSatisfy { $0.explanation.contains(ends) && !$0.explanation.contains("It stops on its own") },
                       "reasons: \(says); \(warm.headline) \(warm.explanation)"))
        let long = Card.make(.sample(name: "softwareupdated", path: daemonPath, start: now.addingTimeInterval(-4 * 3600), cores: 1),
                             now: now, busySince: now.addingTimeInterval(-4 * 3600))
        review.append(("update-card-past-its-time-still-says-when-it-ends", long.explanation.contains("less than 2 hours") && long.explanation.contains(ends), long.explanation))

        // never cut by the explanation's limit of 3 sentences, and never for heat that is not the update's
        let longCard = SoftwareUpdating.explaining(long.adding(evidence: "It runs at low priority, so it makes little heat."), path: daemonPath,
                                                   mac: mac(behind: true, thermal: "fair"))
        var charging = mac(behind: true, thermal: "fair"); charging.charging = true; charging.batteryWatts = 30
        let notHeat = [explained("softwareupdated", daemonPath, charging, now: now),
                       SoftwareUpdating.explaining(busy("softwareupdated", daemonPath, now: now), path: daemonPath,
                                                   mac: mac(behind: true, thermal: "fair"), lowPriority: true)]
        review.append(("update-reason-kept-and-only-for-its-own-heat",
                       longCard.explanation.contains("The update is probably why your Mac is warm.") && notHeat.allSatisfy { !$0.explanation.contains("probably why") },
                       longCard.explanation))

        // a helper's card names the update only during one
        let during = explained("mobileassetd", assetsPath, mac(behind: false), now: now)
        let without = explained("mobileassetd", assetsPath, mac(behind: false, underway: false), now: now)
        let someoneElse = explained("node", "/opt/homebrew/bin/node", mac(behind: true, thermal: "fair"), now: now)
        review.append(("update-named-on-a-helper-card", during.explanation.contains("preparing an update") && !without.explanation.contains("update")
                       && !someoneElse.explanation.contains("update"), during.explanation))

        // many programs together: the reason, in both forms, and not otherwise
        let cards = [(true, true), (true, false), (false, true), (false, false)].map { together(updating: $0.0, queued: $0.1, now: now) }
        let named = cards.map { $0.explanation.contains(SoftwareUpdating.together) }
        let full = together(updating: true, queued: true, memoryFull: true, now: now)
        review.append(("update-named-when-programs-together-keep-the-chip-busy", named == [true, true, false, false] && full.explanation.contains(SoftwareUpdating.together),
                       cards[0].explanation))

        // the calm storage note: only with no warning, plenty of room, storage falling, and the service running
        let shown = note(now: now)
        let quiet: [(String, [LiveCard])] = [("not running", note(running: false, now: now)), ("not falling", note(perHour: 0, now: now)),
                                             ("rising", note(perHour: -8, now: now)), ("barely falling", note(perHour: 1, now: now)),
                                             ("low", note(free: 29, now: now)),
                                             ("your own download", note(writers: [.init(name: "Downloader", pid: 9, path: "/Applications/Downloader.app/x",
                                                                                        bytes: 6_000_000_000)], now: now))]
        let warned = note(free: 60, perHour: 8, hours: 4, now: now)
        let warning = StorageWatch.cards(readings(free: 60, perHour: 8, hours: 4, now: now), now: now)
        let kept = SoftwareUpdating.storageCards(warning, points: readings(free: 60, perHour: 8, hours: 4, now: now), serviceRunning: true, now: now)
        let ok = shown.count == 1 && !shown[0].needsLook && !shown[0].heatCause && shown[0].card.fixes.isEmpty
            && shown[0].card.headline.contains("probably preparing an update") && quiet.allSatisfy { $0.1.isEmpty }
            && !warning.isEmpty && kept.map(\.id) == warning.map(\.id) && warned.count == 1
        review.append(("update-storage-note-is-calm-and-only-when-true", ok,
                       (shown.first.map { "\($0.card.headline) \($0.card.explanation)" } ?? "no note")
                       + " quiet cases shown: \(quiet.filter { !$0.1.isEmpty }.map(\.0)); warning kept: \(kept.map(\.id))"))
        // the two together: a large, fast fall with plenty of room gives no storage warning, and the note says why
        let large = readings(free: 300, perHour: 22, hours: 1.5, now: now)
        let none = StorageWatch.cards(large, now: now)
        let told = SoftwareUpdating.storageCards(none, points: large, serviceRunning: true, now: now)
        review.append(("update-note-where-a-large-fall-is-no-warning", none.isEmpty && told.map(\.id) == ["storage-update"],
                       "warnings: \(none.map(\.id)); shown: \(told.map(\.id))"))
        return review
    }

    static func softwareUpdatingSamples(_ now: Date) -> [(String, Card)] {
        [("update-warm", explained("softwareupdated", daemonPath, mac(behind: true, thermal: "fair"), now: now)),
         ("update-slow", explained(SoftwareUpdating.service, brainPath, mac(behind: true, queue: 20), now: now)),
         ("update-helper", explained("mobileassetd", assetsPath, mac(behind: false), now: now)),
         ("update-together-queued", together(updating: true, queued: true, now: now)),
         ("update-together-warm", together(updating: true, queued: false, now: now)),
         ("update-storage-note", note(now: now)[0].card)]
    }
}
