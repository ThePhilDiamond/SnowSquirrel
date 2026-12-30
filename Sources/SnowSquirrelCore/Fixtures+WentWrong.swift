import Foundation
import SQLite3

/// Checks for Something went wrong (see WentWrong.swift): the hours looked at, the records that bear on each problem, the
/// words under What gets checked, and a command that copies only those records.
extension Fixture {
    /// It makes no card.
    static func wentWrongSamples(_ now: Date) -> [(String, Card)] { [] }

    static func wentWrongChecks(_ now: Date) -> [(String, Bool, String)] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        func time(_ day: Int, _ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
        let at = time(27, 20, 30), today = time(28, 12, 0)
        func report(_ p: WentWrong.Problem, app: WentWrong.App? = nil, startedAgain: Date? = nil) -> WentWrong.Report {
            WentWrong.Report(problem: p, at: at, app: app, startedAgain: startedAgain)
        }
        var out: [(String, Bool, String)] = []

        let plain = WentWrong.window(report(.froze))
        let restarted = WentWrong.window(report(.froze, startedAgain: time(27, 23, 10)))
        let weekLater = WentWrong.window(report(.froze, startedAgain: time(31, 9, 0)))
        out.append(("went-wrong-window",
                    plain == (time(27, 19, 30), time(27, 22, 30)) && restarted.to == time(27, 23, 20) && weekLater.to == plain.to,
                    "an hour before to two after, on to a startup that night but not one days later"))

        let word = WentWrong.App(name: "Microsoft Word", program: "Microsoft Word")
        let ofWord = report(.app, app: word)
        out.append(("went-wrong-records",
                    WentWrong.bears("Microsoft Word-2026-12-27-203000.ips", on: ofWord)
                        && !WentWrong.bears("Google Chrome-2026-12-27-203000.ips", on: ofWord)
                        && WentWrong.bears("JetsamEvent-2026-12-27-203000.ips", on: ofWord)
                        && !WentWrong.bears("Mail-2026-12-27-203000.ips", on: report(.restarted))
                        && !WentWrong.bears("anything.ips", on: report(.wifi))
                        && !WentWrong.bears("Other-1.ips", on: report(.app, app: .init(name: "Star", program: "*"))),
                    "each problem takes its own reports, and a * in a program's name matches only a *"))

        let froze = WentWrong.checked(report(.froze), calendar: cal, now: today)
        out.append(("went-wrong-checked-words",
                    froze == "Yesterday from 7:30pm to 10:30pm: startup and shutdown times, sleep and wake, freeze and stall reports, and low-memory reports. Copying the records includes the whole startup history, not only that time."
                        && WentWrong.checked(report(.wifi), calendar: cal, now: today).contains("the Wi-Fi log from 8:15pm to 8:45pm (administrator accounts)"),
                    froze))

        let whole = WentWrong.Problem.allCases.map { WentWrong.checked(report($0), calendar: cal, now: today) }
        out.append(("went-wrong-whole-histories",
                    zip(WentWrong.Problem.allCases, whole).allSatisfy { p, words in
                        let said = ["startup and update", "startup", "update"].first { words.contains("the whole \($0) history") }
                        let want: String? = [.restarted, .other].contains(p) ? "startup and update"
                            : p == .froze ? "startup" : [.app, .bluetooth].contains(p) ? "update" : nil
                        return said == want
                    },
                    "What gets checked names each history that is copied whole, and no other"))

        let commands = WentWrong.Problem.allCases.map { WentWrong.command(report($0, app: $0 == .app ? word : nil), calendar: cal) }
        let harmless = !commands.contains { c in [" rm ", "sudo", " mv ", "curl"].contains { c.contains($0) } }
        out.append(("went-wrong-command-only-copies", harmless, "no command deletes, moves, sends, or asks for an administrator password"))
        out.append(wentWrongQuoting(at, cal))
        out.append(wentWrongInFront(at))
        return out
    }

    /// An app's program name goes into the command as one word, whatever characters it holds: the word is printed by a
    /// real shell here, with nothing in it run.
    private static func wentWrongQuoting(_ at: Date, _ cal: Calendar) -> (String, Bool, String) {
        let program = "A'; echo INJECTED; '$(echo SUB)`echo TICK`"
        let command = WentWrong.command(.init(problem: .app, at: at, app: .init(name: "Made up", program: program)), calendar: cal)
        let pattern = WentWrong.literal(program) + "-*.ips"
        let word = WentWrong.quoted(pattern)
        let printed = Hardware.run("/bin/sh", ["-c", "printf %s \(word)"]).map { String(decoding: $0, as: UTF8.self) }
        return ("went-wrong-command-quoting", command.contains(word) && printed == pattern,
                "a program name with quotes and shell characters stays one word")
    }

    /// The apps in front around the time, the one already in front first included, and no other table readable.
    private static func wentWrongInFront(_ at: Date) -> (String, Bool, String) {
        let t = at.timeIntervalSince1970
        let rows = [(t - 90000, "com.example.long-before"), (t - 4000, "com.example.already"), (t - 100, "com.example.editor"),
                    (t + 60, "com.example.mail"), (t + 90, "com.example.editor"), (t + 90000, "com.example.after")]
        let sql = "CREATE TABLE \(WentWrong.frontTable) (ID INTEGER PRIMARY KEY, timestamp REAL, BundleID TEXT);"
            + "CREATE TABLE PLCoalitionAgent_EventInterval_CoalitionInterval (ID INTEGER PRIMARY KEY, timestamp REAL);"
            + rows.map { "INSERT INTO \(WentWrong.frontTable) (timestamp, BundleID) VALUES (\($0.0), '\($0.1)');" }.joined()
        var made: OpaquePointer?
        var bytes = Data()
        if sqlite3_open(":memory:", &made) == SQLITE_OK, sqlite3_exec(made, sql, nil, nil, nil) == SQLITE_OK {
            var size: sqlite3_int64 = 0
            if let p = sqlite3_serialize(made, "main", &size, 0) { bytes = Data(bytes: p, count: Int(size)); sqlite3_free(p) }
        }
        sqlite3_close(made)
        var got: [String] = [], other = true
        if let db = Database(bytes: bytes, may: [WentWrong.frontTable]) {
            got = WentWrong.inFront(db, from: at.addingTimeInterval(-3600), to: at.addingTimeInterval(7200))
            other = db.rows("SELECT ID FROM PLCoalitionAgent_EventInterval_CoalitionInterval") { _ in }
        }
        return ("went-wrong-apps-in-front",
                got == ["com.example.editor", "com.example.mail", "com.example.already"] && !other,
                "the apps in front then, latest first, and no other table readable: \(got)")
    }
}
