import Foundation

/// The answer as plain text, for Copy answer and Pro's saved report, and the apps a person can pick from.
extension WentWrong {
    /// What a person said happened next: after all but "It recovered" and "Still happening" the Mac started again.
    public enum Next: String, CaseIterable, Sendable {
        case restarted = "I restarted it", shutDown = "I shut it down", forcedOff = "I forced it off"
        case recovered = "It recovered", ongoing = "Still happening"
        public var startsAgain: Bool { self == .restarted || self == .shutDown || self == .forcedOff }
    }

    /// The report with the startup the window runs on to, from this Mac's records.
    public static func following(_ r: Report, next: Next?, _ records: Records) -> Report {
        guard r.problem == .restarted || next?.startsAgain == true else { return r }
        let again = records.startups?.first { $0.kind == .startup && $0.at > r.at }?.at
        return Report(problem: r.problem, at: r.at, app: r.app, startedAgain: again)
    }

    /// Everything the answer shows, with what was reported and this Mac, so nothing in a saved report is missing here.
    public static func text(_ r: Report, _ a: Answer, next: Next?, words: String, mac: [Fact],
                            calendar: Calendar = .current, now: Date = Date()) -> String {
        var out = ["Something went wrong on my Mac", ""]
        out.append("What happened: \(r.problem.name)" + (r.app.map { " (\($0.name))" } ?? ""))
        out.append("About when: \(stamp(r.at, calendar))")
        if let next { out.append("What happened next: \(next.rawValue)") }
        let own = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if !own.isEmpty { out.append("In my words: \(own)") }
        func part(_ title: String, _ lines: [String]) {
            guard !lines.isEmpty else { return }
            out += ["", title] + lines.map { "- " + $0 }
        }
        part("This Mac", mac.map { "\($0.name): \($0.value)" })
        out += ["", a.title, a.meaning]
        part("What the records show", a.found)
        part("Also around then (this may not be related)", a.around)
        part("What to do", a.next)
        part("Timeline", a.timeline.map { "\(short($0.at, calendar: calendar)): \($0.what) (\($0.from))" })
        part("What was checked", a.checked.map { $0.read ? $0.what : "\($0.what): could not be read" })
        out += ["", "Prepared by Snow Squirrel (snowsquirrel.app) on \(stamp(now, calendar))."]
        return out.joined(separator: "\n") + "\n"
    }

    /// "8:30pm".
    public static func time(_ d: Date, calendar: Calendar = .current) -> String { clock(d, calendar) }

    /// "yesterday, about 8:30pm".
    public static func about(_ d: Date, calendar: Calendar = .current, now: Date = Date()) -> String {
        let words = day(d, calendar: calendar, now: now)
        return (words == "Today" || words == "Yesterday" ? words.lowercased() : words) + ", about " + clock(d, calendar)
    }

    static func stamp(_ d: Date, _ calendar: Calendar) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "MMMM d, yyyy"
        return "\(f.string(from: d)) at \(clock(d, calendar))"
    }

    // MARK: the apps to pick from

    public struct Installed: Equatable, Identifiable, Sendable {
        public let app: App, bundle: String
        public var id: String { bundle }
        public init(app: App, bundle: String) { self.app = app; self.bundle = bundle }
    }

    public static var appFolders: [String] {
        ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
         NSHomeDirectory() + "/Applications"]
    }

    /// The apps in `folders`, by name, one for each bundle ID.
    public static func installed(in folders: [String] = appFolders) -> [Installed] {
        var seen = Set<String>(), out: [Installed] = []
        for folder in folders {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where file.hasSuffix(".app") {
                let info = folder + "/" + file + "/Contents/Info.plist"
                guard let data = FileManager.default.contents(atPath: info),
                      let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
                      let bundle = plist["CFBundleIdentifier"] as? String, let program = plist["CFBundleExecutable"] as? String,
                      seen.insert(bundle).inserted else { continue }
                let name = CrashLoops.clean(String(file.dropLast(4)))
                out.append(Installed(app: App(name: name, program: program), bundle: bundle))
            }
        }
        return out.sorted { $0.app.name.localizedCaseInsensitiveCompare($1.app.name) == .orderedAscending }
    }
}
