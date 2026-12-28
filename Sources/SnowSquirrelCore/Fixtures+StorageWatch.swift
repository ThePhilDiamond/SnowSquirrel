import Foundation

/// Checks for the storage card (see StorageWatch.swift): a fall needs 3 hours, every hour falling, and 2 GB, or 1 hour
/// and 20 GB when storage would be low within 6 hours (and it stays
/// until that is more than 9); steps and sleep are left out of the rate; the card shows only while the rate reaches the almost-full line within 3 days, or
/// once storage is low; and a cause is named only when a folder grew, or a program wrote, at least half the fall.
extension Fixture {
    static let gb: Double = 1_000_000_000

    /// Readings every 5 minutes for `hours`, falling `perHour` GB an hour to `endFree` GB at `now`, after `flat` hours
    /// that do not change.
    static func storagePoints(hours: Double, perHour: Double, endFree: Double, flat: Double = 2, clearable: Double = 0, now: Date) -> [StorageWatch.Point] {
        let n = Int(hours * 12), f = Int(flat * 12)
        let falling = (0...n).map { i -> StorageWatch.Point in
            let free = (endFree + perHour * Double(n - i) / 12) * gb
            return .init(at: now.addingTimeInterval(-Double(n - i) * 300), free: UInt64(free.rounded()), important: UInt64((free + clearable * gb).rounded()))
        }
        let before = (1...max(f, 1)).reversed().map { i -> StorageWatch.Point in
            let free = (endFree + perHour * hours) * gb
            return .init(at: now.addingTimeInterval(-hours * 3600 - Double(i) * 300), free: UInt64(free.rounded()), important: UInt64((free + clearable * gb).rounded()))
        }
        return (f > 0 ? before : []) + falling
    }

    static func icons(_ gbWritten: Double) -> StorageWatch.Writer {
        .init(name: "iconservicesagent", pid: 812, path: "/System/Library/CoreServices/iconservicesagent", bytes: UInt64(gbWritten * gb))
    }

    static func codeCache(_ grew: Double, during: TimeInterval) -> StorageWatch.Growth {
        .init(owner: "Visual Studio Code", app: "/Applications/Visual Studio Code.app", holds: "cache files",
              path: NSHomeDirectory() + "/Library/Caches/com.microsoft.VSCode", grew: UInt64(grew * gb), during: during)
    }

    static func storageWatchChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        typealias S = StorageWatch
        func fallText(_ f: S.Fall?) -> String { f.map { "\($0.hours) h, \(S.gigabytesText($0.fallen)), \(S.gigabytesText(UInt64($0.perHour)))/h" } ?? "none" }

        // a fall: 3 hours and 2 GB, not 2 hours or 1.5 GB; it ends at the first hour that does not fall
        let nine = S.fall(storagePoints(hours: 9, perHour: 1.9, endFree: 31, now: now))
        let two = S.fall(storagePoints(hours: 2, perHour: 3, endFree: 31, now: now))
        let small = S.fall(storagePoints(hours: 4, perHour: 0.3, endFree: 31, now: now))
        let r1 = nine?.hours == 9 && abs((nine?.perHour ?? 0) / gb - 1.9) < 0.05 && two == nil && small == nil
        review.append(("storage-fall-threshold", r1, "9 hours: \(fallText(nine)); 2 hours: \(fallText(two)); 0.3 GB an hour: \(fallText(small))"))

        // an hour that rises ends the run; a step (macOS clearing 10 GB, a 5 GB copy) is left out, so it neither ends
        // the run nor counts in the rate; a sleeping hour is passed over
        // 1 GB an hour down from 6 to 5 hours ago, up from 5 to 4 hours ago, then down again to now
        let rise = (0...72).map { i -> StorageWatch.Point in
            let h = Double(72 - i) / 12                     // hours before now
            let free = 31 + (h <= 4 ? h : h <= 5 ? 4 - (h - 4) : 3 + (h - 5))
            return .init(at: now.addingTimeInterval(-h * 3600), free: UInt64((free * gb).rounded()))
        }
        let rose = S.fall(rise)
        var purge = storagePoints(hours: 6, perHour: 1, endFree: 31, now: now)
        for i in purge.indices where purge[i].at > now.addingTimeInterval(-3 * 3600) { purge[i].free += 10_000_000_000 }
        var copy = storagePoints(hours: 6, perHour: 1, endFree: 31, now: now)
        for i in copy.indices where copy[i].at > now.addingTimeInterval(-2 * 3600) { copy[i].free -= 5_000_000_000 }
        let slept = storagePoints(hours: 6, perHour: 1, endFree: 31, now: now).filter {
            !($0.at > now.addingTimeInterval(-4.5 * 3600) && $0.at < now.addingTimeInterval(-2.5 * 3600))
        }
        let p = S.fall(purge), c = S.fall(copy), s = S.fall(slept)
        let r2 = rose?.hours == 4 && p?.hours == 6 && abs((p?.perHour ?? 0) / gb - 1) < 0.05 && c?.hours == 6 && abs((c?.perHour ?? 0) / gb - 1) < 0.05
            && (s?.hours ?? 0) >= 4 && abs((s?.perHour ?? 0) / gb - 1) < 0.05
        // a runaway: large falls in a run count (more than 36 GB an hour, every reading a step), and 20 GB in 1 hour is
        // enough; 18 GB in 1.5 hours is not; two large falls an hour apart are still steps, each on its own
        let runaway = S.fall(storagePoints(hours: 2, perHour: 132, endFree: 30, now: now))
        let quick = S.fall(storagePoints(hours: 1.5, perHour: 16, endFree: 60, now: now))
        let slowQuick = S.fall(storagePoints(hours: 1.5, perHour: 12, endFree: 60, now: now))
        var twoSteps = storagePoints(hours: 6, perHour: 1, endFree: 31, now: now)
        for i in twoSteps.indices {
            if twoSteps[i].at > now.addingTimeInterval(-4 * 3600) { twoSteps[i].free -= 5_000_000_000 }
            if twoSteps[i].at > now.addingTimeInterval(-2 * 3600) { twoSteps[i].free -= 5_000_000_000 }
        }
        let t2 = S.fall(twoSteps)
        let runawayCard = S.cards(storagePoints(hours: 2, perHour: 132, endFree: 30, now: now), now: now)
        let rFast = runaway?.hours == 2 && abs((runaway?.perHour ?? 0) / gb - 132) < 2 && quick?.hours == 2 && abs((quick?.perHour ?? 0) / gb - 16) < 0.5 && slowQuick == nil
            && t2?.hours == 6 && abs((t2?.perHour ?? 0) / gb - 1) < 0.05 && runawayCard.count == 1
        review.append(("storage-fall-fast", rFast, "132 GB an hour for 2 hours: \(fallText(runaway)), \(runawayCard.first?.card.headline ?? "no card"); 24 GB in 1.5 hours: \(fallText(quick)); 18 GB in 1.5 hours: \(fallText(slowQuick)); two 5 GB steps 2 hours apart: \(fallText(t2))"))

        review.append(("storage-fall-steps-and-sleep", r2, "a rising hour: \(fallText(rose)); a purge: \(fallText(p)); a 5 GB copy: \(fallText(c)); asleep 2 hours: \(fallText(s))"))

        // the card shows while the line is within 3 days: 1 GB an hour from 50 GB (20 hours) shows, from 120 GB (90 hours) does not
        let soon = S.cards(storagePoints(hours: 6, perHour: 1, endFree: 50, now: now), now: now)
        let far = S.cards(storagePoints(hours: 6, perHour: 1, endFree: 120, now: now), now: now)
        let steady = S.cards(storagePoints(hours: 6, perHour: 0, endFree: 50, now: now), now: now)
        let r3 = soon.count == 1 && far.isEmpty && steady.isEmpty && soon.first?.needsLook == true
        review.append(("storage-horizon", r3, "\(soon.first?.card.headline ?? "none") | 100 hours away: \(far.count) cards | steady: \(steady.count) cards"))

        // low under 30 GB, falling or not; the line itself is not under it
        let low = S.cards(storagePoints(hours: 6, perHour: 0, endFree: 14, now: now), now: now)
        let atLine = S.cards(storagePoints(hours: 6, perHour: 0, endFree: 30, now: now), now: now)
        let justUnder = S.cards([.init(at: now, free: S.almostFull - 1)], now: now)
        let r4 = low.first?.card.headline == "Your Mac's storage has 14 GB free. It is low." && atLine.isEmpty && justUnder.first?.card.headline == "Your Mac's storage has 29 GB free. It is low."
        review.append(("storage-almost-full", r4, "\(low.first?.card.headline ?? "none") | at 30 GB: \(atLine.count) cards | a byte under: \(justUnder.first?.card.headline ?? "none")"))

        // a cause: a folder that grew at least half the fall beats a writer; a writer needs half the fall and 1 GB
        let fall = S.Fall(hours: 6, fallen: 12_000_000_000, perHour: 2_000_000_000, since: now.addingTimeInterval(-6 * 3600))
        let folderWins = S.cause(fall, folders: [codeCache(5, during: 4 * 3600)], writers: [icons(11)])
        let smallFolder = S.cause(fall, folders: [codeCache(3, during: 4 * 3600)], writers: [icons(11)])
        let smallWriter = S.cause(fall, folders: [], writers: [icons(5.9)])
        let r5 = folderWins == .folder(codeCache(5, during: 4 * 3600)) && smallFolder == .writer(icons(11)) && smallWriter == .unknown
            && S.cause(S.Fall(hours: 3, fallen: 1_200_000_000, perHour: 400_000_000, since: now.addingTimeInterval(-3 * 3600)), folders: [], writers: [icons(0.9)]) == .unknown
        review.append(("storage-cause-rule", r5, "folder 5 GB of 8: \(folderWins); folder 3 GB of 8: \(smallFolder); writer 5.9 GB of 12: \(smallWriter)"))

        // the options: the cause's own quit first; a part of macOS has a search; an unknown cause has making room, the
        // snapshots, and sending the case; low recommends Xcode's build data where there is enough
        let ids = storageWatchSamples(now).map { ($0.0, $0.1.fixes.map(\.id), $0.1.recommended?.id ?? "none") }
        let want: [String: ([String], String)] = [
            "storage-filling-icons": (["icons", "restart", "disk"], "icons"),
            "storage-filling-fast": (["disk", "snapshots", "share"], "disk"),
            "storage-filling-folder": (["quit", "folder"], "quit"),
            "storage-filling-unknown": (["disk", "snapshots", "share"], "disk"),
            "storage-almost-full": (["builddata", "disk"], "builddata"),
            "storage-almost-full-after-update": (["disk"], "disk"),
            "storage-almost-full-falling": (["quit", "disk", "lookup"], "quit"),
        ]
        func matches(_ x: (String, [String], String)) -> Bool { guard let w = want[x.0] else { return false }; return w.0 == x.1 && w.1 == x.2 }
        let r6 = ids.count == want.count && ids.allSatisfy(matches)
        review.append(("storage-options", r6, ids.map { "\($0.0): \($0.1.joined(separator: ",")) → \($0.2)" }.joined(separator: "; ")))

        // the icon store's guide: Oakley's two commands, exactly, each in its own copyable pane under the step that says to
        // copy it, never typed into a step's words; and across every sample card, a command sits under a step that exists
        let iconFix = storageWatchSamples(now).first { $0.0 == "storage-filling-icons" }?.1.fixes.first { $0.id == "icons" }
        var iconSteps: [String] = []
        if case .guide(let st)? = iconFix?.kind { iconSteps = st }
        let exact = iconFix?.commands == [4: "sudo rm -rfv /Library/Caches/com.apple.iconservices.store",
                                          5: "sudo find /private/var/folders/ \\( -name com.apple.dock.iconcache -or -name com.apple.iconservices \\) -exec rm -rfv {} \\;"]
        let typed = iconSteps.filter { $0.contains("sudo rm") || $0.contains("sudo find") }
        var misplaced: [String] = []
        for (id, c) in Wording.samples(now: now) {
            for f in c.fixes where !f.commands.isEmpty {
                guard case .guide(let st) = f.kind else { misplaced.append("\(id) \(f.id): commands on an option that is not a guide"); continue }
                for (i, cmd) in f.commands where !st.indices.contains(i) || cmd.isEmpty { misplaced.append("\(id) \(f.id): command at step \(i + 1) of \(st.count)") }
            }
        }
        let rCmd = exact && typed.isEmpty && iconSteps.count == 7 && misplaced.isEmpty
        review.append(("storage-icon-commands", rCmd, "commands \(iconFix?.commands.keys.sorted().map { $0 + 1 } ?? []) of \(iconSteps.count) steps, exact \(exact); typed into steps \(typed.count); misplaced \(misplaced.isEmpty ? "none" : misplaced.joined(separator: "; "))"))

        // the words: every sample follows the template, and its Nerdy stuff keeps the clarity rules and names its sources
        let made = storageWatchLive(now)
        var bad: [String] = []
        let sources = NerdyStuff.Source.allCases.map(\.rawValue)
        for (id, c) in made {
            bad += CardTemplate.problems(c.card).map { "\(id): \($0)" }
            for l in c.nerdy?.lines() ?? [] { bad += CardTemplate.clarity(l).map { "\(id): \($0)" } }
            for r in c.nerdy?.saw ?? [] where !sources.contains(r.source.rawValue) { bad.append("\(id): \(r.name) names no source") }
            if c.nerdy == nil { bad.append("\(id): no Nerdy stuff") }
        }
        review.append(("storage-words", bad.isEmpty, bad.isEmpty ? "\(made.count) cards follow the template" : bad.joined(separator: "; ")))

        // showing after 1 hour is only for storage that would be low within 6 hours. A real case: 31 GB in 1 hour 27
        // minutes with 330 GB free (macOS preparing an update), low about 14 hours later, shows nothing
        let download = storagePoints(hours: 87.0 / 60, perHour: 31 / (85.0 / 60), endFree: 330, now: now)
        // either side of 6 hours at 25 GB an hour (150 GB of room); under the line, the low card keeps the fall
        let past = S.fall(storagePoints(hours: 1, perHour: 25, endFree: 180.1, now: now))
        let inside = S.fall(storagePoints(hours: 1, perHour: 25, endFree: 179.9, now: now))
        let below = S.fall(storagePoints(hours: 1, perHour: 21, endFree: 25, now: now))
        let r7 = S.fall(download) == nil && S.cards(download, now: now).isEmpty && past == nil && inside != nil && below != nil
        review.append(("storage-fast-needs-low-soon", r7, "31 GB in 1 h 25 with 330 GB free: \(fallText(S.fall(download))); 6 hours and a little: \(fallText(past)); a little under: \(fallText(inside)); under the line: \(fallText(below))"))

        // the pace for those 6 hours is the faster of the run's average and the last hour's: a slow fall that speeds up
        // is not hidden by its average, and a fast one does not drop out as it slows
        func paced(_ parts: [(hours: Double, perHour: Double)], endFree: Double) -> [S.Point] {
            var free = endFree, back = 0.0
            var out = [S.Point(at: now, free: UInt64(free * gb))]
            for part in parts.reversed() {
                for _ in 0..<Int((part.hours * 12).rounded()) {
                    free += part.perHour / 12; back += 300
                    out.append(.init(at: now.addingTimeInterval(-back), free: UInt64((free * gb).rounded())))
                }
            }
            return out
        }
        let faster = S.fall(paced([(1, 1), (1, 30)], endFree: 180))
        let slower = S.fall(paced([(1, 40), (0.5, 10)], endFree: 190))
        // readings a little under 5 minutes apart put 13 in the last hour: its pace is still 25 GB an hour, not 27
        let jitter: [S.Point] = (0...14).map { (i: Int) -> S.Point in
            let back = Double(14 - i)
            let free: Double = (185 + 25 * back / 12) * gb
            return S.Point(at: now.addingTimeInterval(-back * 299.99), free: UInt64(free.rounded()))
        }
        // an early card's forecast uses the pace that made it show; what fell stays the average, on the low card too
        let early = (faster?.pace ?? 0) / gb
        let headline = S.cards(paced([(1, 1), (1, 30)], endFree: 180), now: now).first?.card.headline ?? "no card"
        let lowWords = S.cards(paced([(1, 10), (1, 60)], endFree: 25), now: now).first?.card.explanation ?? "no card"
        let average: Double = (faster?.perHour ?? 0) / gb
        let slowed: Double = (slower?.pace ?? 0) / gb
        let paces = abs(early - 30) < 0.5 && abs(average - 15.5) < 0.5 && abs(slowed - 30) < 0.5
        let words = headline.contains("by about 30 GB an hour") && lowWords.contains("by about 35 GB an hour")
        let rPace = paces && words && S.fall(jitter) == nil
        review.append(("storage-fast-pace", rPace, "1 GB then 30 GB an hour: \(fallText(faster)); 40 GB then 10 GB an hour: \(fallText(slower)); 25 GB an hour, readings 299.99 seconds apart, 6.2 hours away: \(fallText(S.fall(jitter))) | \(headline) | \(lowWords)"))

        // once shown, it stays while the line is under 9 hours away, so an uneven pace near 6 hours does not make it come
        // and go. Only a showing in the same run counts: after a pause long enough to end the run, the 6 hours apply again
        let stays = S.fall(paced([(1, 30), (1, 18)], endFree: 190))          // 5.9 hours at 1 hour, 6.7 now
        let neverOn = S.fall(paced([(1, 24), (1, 24)], endFree: 190))        // never under 6 hours, 6.7 now
        let goes = S.fall(paced([(1, 30), (1, 4)], endFree: 190))            // shown at 1 hour, 9.4 hours now
        let paused = S.fall(paced([(1, 30), (1.5, 0), (1, 22)], endFree: 180))   // shown before the pause, 6.8 now
        // a showing worked out from readings before this run does not count, though its time falls inside it
        let earlier = S.fall(paced([(80.0 / 60, 60), (55.0 / 60, 45), (70.0 / 60, 0), (40.0 / 60, 10), (20.0 / 60, 60)], endFree: 203.1))
        review.append(("storage-fast-stays", stays != nil && neverOn == nil && goes == nil && paused == nil && earlier == nil,
                       "shown, then 6.7 hours: \(fallText(stays)); never under 6, 6.7 hours: \(fallText(neverOn)); shown, then 9.4 hours: \(fallText(goes)); shown before a pause, 6.8 hours: \(fallText(paused)); shown only with readings before the run: \(fallText(earlier))"))

        // when a card first shows, reading by reading, for the cases storage is known to take (notes: a runaway, a slow
        // leak, a log loop, a large download), in minutes awake from the start of the fall; -1 is never
        func firstCard(start: Double, _ parts: [(hours: Double, perHour: Double)]) -> Int {
            var free = start, readings = [S.Point(at: now, free: UInt64(free * gb))], minute = 0
            for part in parts {
                for _ in 0..<Int((part.hours * 12).rounded()) {
                    free = max(0, free - part.perHour / 12); minute += 5
                    let at = now.addingTimeInterval(Double(minute) * 60)
                    readings.append(.init(at: at, free: UInt64((free * gb).rounded())))
                    if !S.cards(readings, now: at).isEmpty { return minute }
                }
            }
            return -1
        }
        let cases: [(String, Int, Int)] = [
            ("large download, 330 GB to spare", firstCard(start: 361, [(1.5, 21)]), -1),
            ("the same, still going after 3 hours", firstCard(start: 361, [(4, 21)]), 180),
            ("runaway, 270 GB free", firstCard(start: 270, [(2, 135)]), 60),
            ("runaway, 800 GB free", firstCard(start: 800, [(4, 135)]), 60),
            ("35 GB an hour, 200 GB free", firstCard(start: 200, [(4, 35)]), 60),
            ("25 GB an hour, 300 GB free", firstCard(start: 300, [(4, 25)]), 180),
            ("leak of 2 GB an hour, 80 GB free", firstCard(start: 80, [(8, 2)]), 180),
            ("log loop, 20 GB a day, 80 GB free", firstCard(start: 80, [(8, 20.0 / 24)]), 180),
            ("leak of 0.45 GB an hour, 50 GB free", firstCard(start: 50, [(8, 0.45)]), 270),
            ("15 GB download, 60 GB free", firstCard(start: 60, [(1.25, 12)]), -1),
            ("8 GB an hour from 40 GB free", firstCard(start: 40, [(3, 8)]), 80),
        ]
        let wrong = cases.filter { $0.1 != $0.2 }
        review.append(("storage-first-card", wrong.isEmpty, cases.map { "\($0.0): \($0.1)\($0.1 == $0.2 ? "" : " (want \($0.2))")" }.joined(separator: "; ")))
        return review
    }

    /// The sample cards as the app makes them, with their Nerdy stuff.
    static func storageWatchLive(_ now: Date) -> [(String, LiveCard)] {
        typealias S = StorageWatch
        var out: [(String, LiveCard)] = []
        func add(_ id: String, _ cards: [LiveCard]) { if let c = cards.first { out.append((id, c)) } }
        // a part of macOS writing as storage falls: the icon store's runaway (research 2.3)
        add("storage-filling-icons", S.cards(storagePoints(hours: 9, perHour: 1.9, endFree: 31, clearable: 4, now: now), writers: [icons(17)], now: now))
        // a runaway nothing Snow Squirrel can read accounts for, too fast for the 3-hour rule (research N-025 F4)
        add("storage-filling-fast", S.cards(storagePoints(hours: 1.5, perHour: 60, endFree: 120, now: now), now: now))
        // an app's cache folder growing
        add("storage-filling-folder", S.cards(storagePoints(hours: 5, perHour: 2.8, endFree: 44, now: now),
                                              folders: [codeCache(11, during: 4 * 3600)], now: now))
        // nothing Snow Squirrel can read accounts for it
        add("storage-filling-unknown", S.cards(storagePoints(hours: 4, perHour: 6, endFree: 52, now: now),
                                               writers: [icons(0.4)], now: now))
        // low, not falling, with Xcode's build data to delete and space macOS can clear
        add("storage-almost-full", S.cards(storagePoints(hours: 6, perHour: 0, endFree: 14, clearable: 9, now: now), buildData: 8_400_000_000, now: now))
        // low after a macOS update
        add("storage-almost-full-after-update", S.cards(storagePoints(hours: 6, perHour: 0, endFree: 16, clearable: 0.5, now: now),
                                                        update: ("macOS 26.2", now.addingTimeInterval(-2 * 3600)), now: now))
        // low and still falling, with an app writing
        add("storage-almost-full-falling", S.cards(storagePoints(hours: 5, perHour: 2, endFree: 12, now: now),
                                                   writers: [.init(name: "Docker", pid: 2210, path: "/Applications/Docker.app/Contents/MacOS/com.docker.backend",
                                                                   app: "/Applications/Docker.app", bytes: 9_000_000_000)], now: now))
        return out
    }

    /// For `coolhead wording` and screenshots.
    static func storageWatchSamples(_ now: Date) -> [(String, Card)] {
        storageWatchLive(now).map { ($0.0, $0.1.card) }
    }
}
