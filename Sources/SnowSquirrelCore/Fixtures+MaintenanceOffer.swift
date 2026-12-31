import Foundation

/// Checks for the offer of a setup prompt (MaintenanceOffer.swift; drawn by SnowSquirrelApp's MaintenanceCard.swift).
extension Fixture {
    static func maintenanceOfferChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        typealias M = MaintenanceOffer
        let files = FileManager.default
        let home = files.temporaryDirectory.appendingPathComponent("coolhead-selftest-maintenance-\(UUID().uuidString)")
        defer { try? files.removeItem(at: home) }
        let claude = home.appendingPathComponent(".claude")
        do {
            try files.createDirectory(at: home, withIntermediateDirectories: true)
            let none = M.finds(home: home)
            try Data().write(to: claude)
            let file = M.finds(home: home)
            try files.removeItem(at: claude)
            try files.createDirectory(at: claude, withIntermediateDirectories: false)
            let folder = M.finds(home: home)
            review.append(("maintenance-finds-claude", !none && !file && folder, "nothing: \(none); a file: \(file); a folder: \(folder)"))
        } catch {
            review.append(("maintenance-finds-claude", false, "could not make a folder to check in: \(error.localizedDescription)"))
        }

        var shown: [String] = []
        for found in [false, true] {
            for dismissed in [false, true] {
                for news in [false, true] where M.shows(found: found, dismissed: dismissed, otherNews: news) {
                    shown.append("found \(found), dismissed \(dismissed), other news \(news)")
                }
            }
        }
        review.append(("maintenance-card-shows", shown == ["found true, dismissed false, other news false"], shown.joined(separator: "; ")))

        // what gets copied keeps its safety rules, whatever else is edited
        let rules = ["Delete, stop, or change nothing until I say yes", "Never use sudo", "Do not upload logs or file lists anywhere",
                     "Ask before installing anything or scheduling any job", "set up only what I approve",
                     "never record or repeat arguments", "never takes the place of my yes"]
        let missing = rules.filter { !M.prompt.contains($0) }
        review.append(("maintenance-prompt-asks-first", missing.isEmpty, missing.isEmpty ? "\(rules.count) rules" : "missing: \(missing.joined(separator: "; "))"))

        let words = [M.title, M.body, M.note, M.settingTitle, M.notSetUp, M.failed, M.prompt]
        let bad = words.filter { $0.contains("!") || $0.range(of: "n['’]t\\b", options: .regularExpression) != nil }
        review.append(("maintenance-wording", bad.isEmpty, bad.isEmpty ? "plain" : "\(bad.count) with an exclamation mark or a negative contraction"))
        // when Claude last checked: read from the file's date alone, nil before the first, stale after three days
        do {
            let home = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("coolhead-test-checked-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: home) }
            let none = MaintenanceOffer.lastCheck(home: home) == nil
            let folder = home.appendingPathComponent("mac-maintenance")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: folder.appendingPathComponent("readings.csv").path, contents: Data())
            let read = MaintenanceOffer.lastCheck(home: home).map { abs($0.timeIntervalSinceNow) < 60 } == true
            var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC") ?? utc.timeZone
            let now = Date(timeIntervalSince1970: 1_800_000_000 - 1_800_000_000.truncatingRemainder(dividingBy: 86400) + 43200)
            func value(_ ago: Double) -> String { MaintenanceOffer.checkedValue(now.addingTimeInterval(-ago * 86400), now: now, calendar: utc) }
            let words = value(0) == "Checked today" && value(1) == "Checked yesterday" && value(2) == "Checked 2 days ago" && value(4) == "Last check 4 days ago"
            let old = !MaintenanceOffer.stale(now.addingTimeInterval(-2.9 * 86400), now: now) && MaintenanceOffer.stale(now.addingTimeInterval(-3.1 * 86400), now: now)
            let look = !MaintenanceOffer.worthALook(now.addingTimeInterval(-86400), now: now) && MaintenanceOffer.worthALook(now.addingTimeInterval(-5 * 86400), now: now) && !MaintenanceOffer.worthALook(now.addingTimeInterval(-15 * 86400), now: now)
            let said = MaintenanceOffer.settingDetail(nil, now: now) == MaintenanceOffer.notSetUp && MaintenanceOffer.settingDetail(now, now: now) == "Checked today."
            review.append(("maintenance-setting-words", said, "Settings says whether Claude has checked, and when \(said)"))
            review.append(("maintenance-last-check", none && read && words && old && look, "nil before the first \(none); read \(read); words \(words); stale after three days \(old)"))
        }
        return review
    }

    static func maintenanceOfferSamples(_ now: Date) -> [(String, Card)] { [] }
}
