import Foundation

/// Checks for the answers of Something went wrong: what each record says, that a cause is named only when a record names
/// it, and that the records are read right from their own text.
extension Fixture {
    /// It makes no card.
    static func wentWrongAnswerSamples(_ now: Date) -> [(String, Card)] { [] }

    static func wentWrongAnswerChecks(_ now: Date) -> [(String, Bool, String)] {
        typealias W = WentWrong
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        func time(_ day: Int, _ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
        let at = time(27, 20, 30), today = time(28, 12, 0)
        // the sleep log begins well before, so nothing here is too old
        let early = W.Power(.wake, time(22, 9, 0))
        let word = W.App(name: "Microsoft Word", program: "Microsoft Word")
        func ask(_ p: W.Problem, _ records: W.Records, app: W.App? = nil) -> W.Answer {
            W.answer(W.Report(problem: p, at: at, app: app), records, calendar: cal, now: today)
        }
        func records(_ reports: [W.ReportFile] = [], startups: [W.Startup] = [], power: [W.Power] = [], installs: [W.Install] = []) -> W.Records {
            W.Records(startups: startups, power: [early] + power, reports: reports, installs: installs)
        }
        var out: [(String, Bool, String)] = []

        let empty = ask(.froze, records())
        let forgotten = ask(.froze, W.Records(power: [W.Power(.wake, time(28, 9, 0))]))
        out.append(("went-wrong-nothing",
                    empty.outcome == .nothing && empty.concern == .watch && empty.meaning == W.unexplained
                    && forgotten.outcome == .tooOld && forgotten.meaning == W.gone,
                    "nothing found says so and is not called fine; records that are gone say that instead"))

        let nearby = ask(.froze, W.Records(power: [early], reports: [
            W.ReportFile("shutdown_stall_2026-12-27-205400.shutdownStall", time(27, 20, 54)),
            W.ReportFile("JetsamEvent-2026-12-27-201000.ips", time(27, 20, 10), closed: ["Mail"])]))
        out.append(("went-wrong-nearby",
                    nearby.meaning == W.unexplained && nearby.found.isEmpty && nearby.around.count == 2,
                    "what only happened around then is kept apart and never the headline"))

        var failing = DriveHealth(); failing.criticalWarning = 4
        var drive = records(); drive.drive = failing
        let act = ask(.wifi, drive)
        out.append(("went-wrong-drive",
                    act.concern == .act && act.title == "Act now: back up this Mac"
                    && act.found.contains("These records do not show that the drive caused this."),
                    "a failing drive says act now whatever was asked, and not that it caused it"))

        let down = W.Startup(.shutdown, time(27, 20, 54)), up = W.Startup(.startup, time(27, 21, 0))
        let os = W.Install("macOS 27.4", time(27, 21, 5))
        let updated = ask(.restarted, records(startups: [down, up], installs: [os]))
        let alsoCrashed = ask(.restarted, records([W.ReportFile("panic-full-2026-12-27-210000.panic", time(27, 21, 0))],
                                                  startups: [down, up], installs: [os]))
        out.append(("went-wrong-update",
                    updated.concern == .calm && updated.title == "Nothing to worry about" && updated.meaning.contains("macOS 27.4")
                    && updated.found.contains("This Mac shut down yesterday at 8:54pm and started again yesterday at 9:00pm.")
                    && alsoCrashed.concern == .watch && alsoCrashed.meaning.contains("crash"),
                    "an update explains a restart, unless macOS also recorded a crash"))

        let flat = ask(.restarted, records(startups: [up], power: [W.Power(.other, time(27, 20, 40), charge: 1, onBattery: true)]))
        let plugged = ask(.restarted, records(startups: [up], power: [W.Power(.other, time(27, 20, 40), charge: 1, onBattery: false)]))
        let none = ask(.restarted, records())
        out.append(("went-wrong-battery",
                    flat.concern == .calm && flat.meaning.contains("ran out of power")
                    && plugged.concern == .watch && plugged.outcome == .narrowed
                    && none.meaning == "This Mac's records show no restart around then.",
                    "a flat battery explains a startup only when it was on the battery; no startup is said"))

        let crash = W.ReportFile("Microsoft Word-2026-12-27-203000.ips", time(27, 20, 30), crashed: true)
        let other = W.ReportFile("Mail-2026-12-27-203000.ips", time(27, 20, 30), crashed: true)
        let helper = W.ReportFile("Microsoft Word Helper-2026-12-27-204000.ips", time(27, 20, 40), crashed: true)
        let crashed = ask(.app, records([crash, helper, other]), app: word)
        let quiet = ask(.app, records([other]), app: word)
        out.append(("went-wrong-app",
                    crashed.outcome == .recorded && crashed.found == ["Microsoft Word crashed 2 times, the first yesterday at 8:30pm and the last yesterday at 8:40pm."]
                    && quiet.outcome == .nothing && quiet.found == ["No record of a crash or freeze of Microsoft Word around then."],
                    "only the picked app's crashes, its helper's with them; with none it is not ruled out"))

        let long = ask(.wifi, records(power: [W.Power(.sleep, time(27, 19, 0)), W.Power(.wake, time(27, 22, 0))]))
        let short = ask(.wifi, records(power: [W.Power(.sleep, time(27, 20, 20)), W.Power(.wake, time(27, 20, 25))]))
        out.append(("went-wrong-asleep",
                    long.concern == .calm && short.concern == .watch && short.around.count == 1 && short.meaning.contains("Wi-Fi log"),
                    "asleep the whole time explains a dropped connection, a short sleep does not"))

        var standard = records(); standard.systemReports = false
        out.append(("went-wrong-unread",
                    ask(.froze, standard).checked.contains { $0.what == "Reports macOS wrote about the whole Mac" && !$0.read },
                    "an account that cannot open the system reports is told they were not read"))

        let last = "reboot time                                Sun Dec 27 18:40\nshutdown time    Wed Dec 31 21:14\n\nwtmp begins Tue Dec  1 21:19:31 EST 2026\n"
        let starts = W.startups(last: last, now: today, calendar: cal)
        out.append(("went-wrong-last-lines",
                    starts == [W.Startup(.shutdown, cal.date(from: DateComponents(year: 2025, month: 12, day: 31, hour: 21, minute: 14))!),
                               W.Startup(.startup, time(27, 18, 40))],
                    "`last` gives no year: a date later than now is last year's"))

        let log = """
        2026-12-27 19:00:00 -0500 Sleep               \tEntering Sleep state due to 'Clamshell Sleep': Using Batt (Charge:41%) 5 secs
        2026-12-27 19:00:01 -0500 Wake Requests       \t[process=dasd request=SleepService]
        2026-12-27 19:30:00 -0500 DarkWake            \tDarkWake from Deep Idle : Using AC (Charge:40%)
        2026-12-27 20:00:00 -0500 Wake                \tWake from Deep Idle : due to lid Using AC (Charge:40%)
        """
        out.append(("went-wrong-power-lines",
                    W.power(log: log) == [W.Power(.sleep, time(27, 19, 0), charge: 41, onBattery: true),
                                          W.Power(.darkWake, time(27, 19, 30), charge: 40),
                                          W.Power(.wake, time(27, 20, 0), charge: 40)],
                    "sleep, dark wake, and wake, with the charge; a request to wake later is not a wake"))

        let jetsam = "{\"bug_type\":\"298\"}\n{\"processes\":[{\"name\":\"Mail\",\"reason\":\"per-process-limit\"},{\"name\":\"Notes\"}]}"
        out.append(("went-wrong-report-text",
                    W.closed(jetsam: Data(jetsam.utf8)) == ["Mail"]
                    && W.program("Microsoft Word-2026-12-27-203000.ips") == "Microsoft Word"
                    && W.program("mds_stores_2026-12-27-203000_Mac.cpu_resource.diag") == "mds_stores",
                    "a low-memory report names only what it closed; a report file names its program"))
        out.append(wentWrongText(act, cal, today))
        out.append(wentWrongFollowing(at, up))
        out.append(wentWrongPicker())
        out.append(wentWrongOnlyWhatFits(at, today, cal))
        out += wentWrongCannotTell(at, today, cal)
        return out
    }

    private static func wentWrongText(_ a: WentWrong.Answer, _ cal: Calendar, _ now: Date) -> (String, Bool, String) {
        let at = cal.date(byAdding: .day, value: -1, to: now)!
        let report = WentWrong.Report(problem: .app, at: at, app: WentWrong.App(name: "Notes", program: "Notes"))
        let text = WentWrong.text(report, a, next: .forcedOff, words: "  it stuck \n", mac: [WentWrong.Fact("Model", "MacBook Air")], calendar: cal, now: now)
        let shown = [a.title, a.meaning] + a.found + a.around + a.next + a.checked.map(\.what)
        let blank = WentWrong.text(report, a, next: nil, words: " ", mac: [], calendar: cal, now: now)
        return ("went-wrong-text",
                shown.allSatisfy(text.contains) && text.contains("(Notes)") && text.contains("In my words: it stuck\n")
                && text.contains("I forced it off") && text.contains("- Model: MacBook Air") && a.timeline.allSatisfy { text.contains($0.what) }
                && !a.timeline.isEmpty
                && !blank.contains("In my words") && !blank.contains("This Mac\n-") && !blank.contains("What happened next"),
                "the text copy holds everything the answer shows, and no empty parts")
    }

    private static func wentWrongFollowing(_ at: Date, _ up: WentWrong.Startup) -> (String, Bool, String) {
        let report = WentWrong.Report(problem: .froze, at: at)
        let records = WentWrong.Records(startups: [up])
        let after = { WentWrong.following(report, next: $0, records).startedAgain }
        return ("went-wrong-following",
                after(.forcedOff) == up.at && after(.shutDown) == up.at && after(.recovered) == nil && after(nil) == nil,
                "the time window runs on to the next startup only when the Mac started again")
    }

    private static func wentWrongPicker() -> (String, Bool, String) {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("coolhead-test-apps-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        func app(_ folder: String, _ name: String, _ bundle: String?) {
            let contents = root.appendingPathComponent("\(folder)/\(name)/Contents")
            try? files.createDirectory(at: contents, withIntermediateDirectories: true)
            guard let bundle else { return }
            let plist = ["CFBundleIdentifier": bundle, "CFBundleExecutable": "run"]
            (plist as NSDictionary).write(to: contents.appendingPathComponent("Info.plist"), atomically: true)
        }
        app("one", "zed.app", "test.zed"); app("one", "Bare.app", nil); app("one", "Folder", "test.folder")
        app("two", "Alpha.app", "test.alpha"); app("two", "Zed copy.app", "test.zed")
        let found = WentWrong.installed(in: ["one", "two", "gone"].map { root.appendingPathComponent($0).path })
        return ("went-wrong-picker", found.map(\.app.name) == ["Alpha", "zed"],
                "apps to pick from: by name, one per bundle, and only real apps")
    }

    private static func wentWrongOnlyWhatFits(_ at: Date, _ now: Date, _ cal: Calendar) -> (String, Bool, String) {
        typealias W = WentWrong
        let word = W.App(name: "Microsoft Word", program: "Microsoft Word")
        let ofWord = W.Report(problem: .app, at: at, app: word)
        let mine = ["Microsoft Word-2026-12-27-203000.ips", "Microsoft Word Helper (Renderer)-2026-12-27-203000.ips",
                    "JetsamEvent-2026-12-27-201000.ips"]
        let others = ["Mail-2026-12-27-203000.ips", "panic-full-2026-12-27-210000.panic"]
        let month = cal.date(byAdding: .day, value: -30, to: now)!
        let old = { (p: W.Problem) in W.answer(W.Report(problem: p, at: month), W.Records(), calendar: cal, now: now).outcome }
        return ("went-wrong-only-what-fits",
                mine.allSatisfy { W.bears($0, on: ofWord) } && !others.contains { W.bears($0, on: ofWord) }
                && W.Problem.allCases.filter(W.wantsSleepLog) == [.froze, .restarted, .wifi, .bluetooth, .other]
                && old(.slow) == .nothing && old(.hot) == .nothing && old(.app) == .nothing && old(.froze) == .tooOld,
                "an app's helpers are its own and nothing else is; only problems that read the sleep log say records are gone")
    }

    /// Where the records cannot say: sleep left open by a power cut, a second restart, sources that could not be read,
    /// and a Mac whose calendar is not the Gregorian one.
    private static func wentWrongCannotTell(_ at: Date, _ now: Date, _ cal: Calendar) -> [(String, Bool, String)] {
        typealias W = WentWrong
        func time(_ day: Int, _ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
        func ask(_ p: W.Problem, _ records: W.Records) -> W.Answer {
            W.answer(W.Report(problem: p, at: at), records, calendar: cal, now: now)
        }
        let early = W.Power(.wake, time(22, 9, 0))
        let cut = ask(.wifi, W.Records(power: [early, W.Power(.sleep, time(27, 1, 0)), W.Power(.sleep, time(27, 22, 0)), W.Power(.wake, time(27, 23, 0))]))
        let slept = ask(.wifi, W.Records(power: [early, W.Power(.sleep, time(27, 20, 0)), W.Power(.darkWake, time(27, 20, 30)),
                                                 W.Power(.sleep, time(27, 20, 31)), W.Power(.wake, time(27, 21, 0))]))

        let update = W.Startup(.startup, time(27, 19, 40)), unexplained = W.Startup(.startup, time(27, 20, 31))
        let os = W.Install("macOS 27.4", time(27, 19, 45))
        let twice = ask(.restarted, W.Records(startups: [update, unexplained], power: [early], installs: [os]))

        let unread = ask(.froze, W.Records(startups: nil, power: [early], systemReports: false))
        let hidden = ask(.restarted, W.Records(startups: [update], power: [early], systemReports: false, installs: [os]))

        var thai = Calendar(identifier: .buddhist); thai.timeZone = cal.timeZone
        let command = W.command(W.Report(problem: .wifi, at: at), calendar: thai)

        return [
            ("went-wrong-sleep-without-wake",
             cut.concern == .watch && cut.meaning.contains("Wi-Fi log") && slept.concern == .calm,
             "a sleep the power cut ended is not taken as sleeping all day; a sleep with dark wakes is one sleep"),
            ("went-wrong-every-restart", twice.concern == .watch && twice.meaning.contains("8:31pm"),
             "an update explaining one restart says nothing about another"),
            ("went-wrong-cannot-tell",
             unread.meaning.contains("cannot tell") && hidden.concern == .watch && hidden.meaning.contains("not certain"),
             "records that could not be read are never taken to mean nothing happened, or nothing to worry about"),
            ("went-wrong-command-dates",
             command.contains("2026-12-27 20:15:00") && !command.contains("2569") && command.contains("/usr/bin/log show"),
             "the command's dates are Gregorian whatever the Mac shows, and log is macOS's own, not the shell's")]
    }
}
