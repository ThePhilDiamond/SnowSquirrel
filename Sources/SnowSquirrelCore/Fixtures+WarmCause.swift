import Foundation

/// Checks for why a warm Mac is warm (see WarmCause.swift): each cause only from a measurement that supports it, the
/// line under the title and the warm card in agreement, and no flipping between causes from reading to reading.
extension Fixture {
    /// The warm card with a cause named, when nothing keeps the chip busy enough for its other forms.
    static func warmCauseSamples(_ now: Date) -> [(String, Card)] { warmCauseLiveSamples(now).map { ($0.0, $0.1.card) } }
    /// The same, as the panel shows it, so a screenshot's title doesn't count it as a job.
    static func warmCauseLiveSamples(_ now: Date) -> [(String, LiveCard)] {
        var m = MacState(); m.thermal = "fair"; m.chipLoad = 0.3; m.cores = 8; m.warmCause = WarmCause.sample("app")
        m.memoryPressure = "normal"
        guard var lc = Watcher.warmLive(m, together: [], busiest: nil, now: now) else { return [] }
        lc.nerdy = NerdyStuff.warm(m, card: lc.card, busiest: [("Google Chrome Helper", 1.4), ("Google Chrome", 0.3)], now: now)
        return [("warm-cause-app", lc)]
    }
    static func warmCauseChecks(_ now: Date) -> [(String, Bool, String)] {
        typealias R = WarmCause.Reading
        typealias C = WarmCause
        func group(_ name: String, _ cores: Double, app: Bool = true, macOS: Bool = false) -> Watcher.BusyGroup {
            var g = Watcher.BusyGroup(name: name, cores: cores, macOS: macOS)
            if app { g.app = (100, "/Applications/\(name).app") }
            return g
        }
        func reading(_ groups: [Watcher.BusyGroup] = [], load: Double = 0.2, own: Double = 0, measured: Double? = nil, graphics: (name: String, share: Double)? = nil,
                     charging: Bool = false, updating: Bool = false) -> R {
            R(groups: groups, own: own, measured: measured ?? groups.reduce(own) { $0 + $1.cores }, cores: 8, load: load,
              graphics: graphics, fastCharging: charging, updating: updating)
        }
        var out: [(String, Bool, String)] = []
        func check(_ id: String, _ cases: [(R, C)]) {
            let got = cases.map { C.choose($0.0) }
            out.append((id, got == cases.map(\.1), got.map(\.line).joined(separator: " | ")))
        }
        let chrome = group("Google Chrome", 2.4), slack = group("Slack", 0.8), notes = group("Notes", 0.3)

        // one leader: at least a core and at least half of all the chip's work, short-lived work included (the load)
        check("warm-cause-one-app", [
            (reading([chrome]), .app("Google Chrome")),
            (reading([chrome, notes]), .app("Google Chrome")),
            (reading([group("Google Chrome", 1.0)]), .app("Google Chrome")),
            (reading([group("Google Chrome", 0.99)]), .nothing),                          // small use is never blamed
            (reading([chrome], load: 0.62), .several(apps: false)),                        // 2.4 of 5 cores: not half
            (reading([group("python3", 3, app: false)]), .app("python3")),
            (reading([group("com.docker.hyperkit", 3, app: false)]), .background),
        ])
        // Snow Squirrel itself, which the groups leave out: said, not hidden behind another or "nothing"
        check("warm-cause-own", [
            (reading(own: 1.5), .app("Snow Squirrel")),
            (reading([notes], own: 1.5), .app("Snow Squirrel")),
            (reading(own: 0.2), .nothing),
            (reading([chrome], own: 2.6), .app("Snow Squirrel")),
        ])
        // macOS's own programs count together, in plain words
        check("warm-cause-macos", [
            (reading([group("mds_stores", 1.1, app: false, macOS: true), group("mdworker_shared", 0.6, app: false, macOS: true)]), .macOS("Spotlight indexing your files")),
            (reading([group("backupd", 2, app: false, macOS: true)]), .macOS("a Time Machine backup")),
            (reading([group("nehelper", 0.6, app: false, macOS: true), group("syspolicyd", 0.6, app: false, macOS: true), group("mds", 0.3, app: false, macOS: true)]),
             .macOS("macOS's own background work")),
            (reading([group("nehelper", 0.5, app: false, macOS: true)]), .nothing),
            (reading([chrome], updating: true), .update),
        ])
        check("warm-cause-several", [
            (reading([group("Google Chrome", 0.9), group("Slack", 0.8)]), .several(apps: true)),
            (reading([group("Google Chrome", 0.9), group("node", 0.8, app: false)]), .several(apps: false)),
            (reading([group("Google Chrome", 0.7), group("Slack", 0.7)]), .nothing),       // together under 1.5 cores
            (reading([group("A", 0.9), group("B", 0.9), group("C", 0.9)], load: 0.55), .several(apps: true)),
            (reading(load: 0.5, measured: 0.4), .several(apps: false)),                    // busy from work too brief to see
            (reading(load: 0.49, measured: 0.4), .nothing),
        ])
        // charging: only fast charging (the charging card's own threshold), behind a leader or a busy chip
        check("warm-cause-charging", [
            (reading(charging: true), .charging),
            (reading([slack], charging: true), .charging),
            (reading([group("Google Chrome", 0.9), group("Slack", 0.8)], charging: true), .charging),
            (reading([chrome], charging: true), .app("Google Chrome")),
            (reading(load: 0.7, measured: 1, charging: true), .several(apps: false)),
            (reading(), .nothing),                                                         // a desktop, or not charging
        ])
        check("warm-cause-graphics", [
            (reading(graphics: ("Blender", 0.8)), .app("Blender")),
            (reading(graphics: ("Blender", 0.49)), .nothing),
            (reading([chrome], graphics: ("Blender", 0.8)), .app("Google Chrome")),
            (reading(graphics: ("Blender", 0.8), charging: true), .app("Blender")),
        ])

        // held: shown at once, then changed only after another has been read for 30 seconds; dropped at once when over
        func run(_ readings: [R?], every: TimeInterval = 10) -> [C?] {
            var hold = WarmCauseHold()
            return readings.enumerated().map { hold.update($0.element, now: now.addingTimeInterval(Double($0.offset) * every)) }
        }
        let a = reading([group("Google Chrome", 2)]), b = reading([group("Xcode", 3), group("Google Chrome", 0.6)])
        let app = C.app("Google Chrome"), xcode = C.app("Xcode")
        let flipping = run([a, b, a, b, a, b, a, b])
        let changed = run([a, b, b, b, b, b])
        let blip = run([a, a, a, a, reading([group("Google Chrome", 0.6), group("Slack", 0.6)]), a])
        // a single odd reading just as the wait ends doesn't take over
        let odd = run([a, b, b, b, reading([group("Google Chrome", 0.6), group("Slack", 0.6)])])
        // Chrome keeps the lead on a little less, and no longer on much less
        let eased = run([a] + Array(repeating: reading([group("Google Chrome", 0.8)], load: 0.2, measured: 1.9), count: 5))
        let faded = run([a] + Array(repeating: reading([group("Google Chrome", 0.6)], load: 0.2), count: 4))
        let quit = run([a, b.dropping("Google Chrome")])
        let unplugged = run([reading(charging: true), reading()])
        let done = run([reading(updating: true), reading()])
        let cooled = run([a, nil, b])
        var slept = WarmCauseHold()
        _ = slept.update(a, now: now)
        let woke = slept.update(b, now: now.addingTimeInterval(3600))
        let held = flipping == Array(repeating: app, count: 8)
            && changed == [app, app, app, app, xcode, xcode]
            && blip == Array(repeating: app, count: 6) && odd == Array(repeating: app, count: 5)
            && eased == Array(repeating: app, count: 6)
            && faded == [app, app, app, app, .nothing]
            && quit == [app, xcode] && unplugged == [.charging, .nothing] && done == [.update, .nothing]
            && cooled == [app, nil, xcode] && woke == xcode
        out.append(("warm-cause-held", held, "flipping \(flipping.compactMap { $0?.line }.count), changed \(changed.map { $0?.line ?? "none" }), faded \(faded.map { $0?.line ?? "none" }), quit \(quit.map { $0?.line ?? "none" }), woke \(woke?.line ?? "none")"))

        // the line under the title: only a "fair" Mac says a cause; a busier sign (memory, a hot part, stuck) still leads
        typealias S = HardwarePage.Signs
        func signs(_ c: C?, _ change: (inout S) -> Void = { _ in }) -> S { var s = S(); s.warmCause = c; change(&s); return s }
        func line(_ thermal: String, _ s: S) -> String { HardwarePage.running(thermal: thermal, signs: s, fans: nil).meaning }
        let chromeLine = "Warm, mostly from Google Chrome's work. Still at full speed."
        let lines = line("fair", signs(app)) == chromeLine
            && line("fair", signs(app) { $0.toWatch = 1 }) == chromeLine
            && line("fair", signs(app) { $0.addingHeat = true }) == chromeLine
            && line("fair", signs(.nothing)) == "Warm, but at full speed. Nothing stands out as the cause."
            && line("fair", signs(.nothing) { $0.addingHeat = true }) == "Your Mac is warm, and something running is adding to the heat."
            && line("fair", signs(nil)) == "Warm, but at full speed."
            && line("fair", signs(app) { $0.memoryTight = true }) == "Your Mac is slower than it could be."
            && line("fair", signs(app) { $0.stuck = 1 }) == "A program is not making progress."
            && line("nominal", signs(app)) == "A normal temperature, at full speed."
            && line("serious", signs(app)) == "macOS is slowing your Mac a little to cool it."
            && line("critical", signs(app)).hasPrefix("macOS is slowing your Mac a lot")
        // the icon's level is the same with or without a cause
        let icons = [signs(app), signs(app) { $0.addingHeat = true }, signs(app) { $0.toWatch = 1 }].map { HardwarePage.running(thermal: "fair", signs: $0, fans: nil).icon }
        out.append(("warm-cause-line", lines && icons == [0, 1, 1], "\(line("fair", signs(app))); icons \(icons)"))

        // the warm card and the watcher's signs carry the same cause
        var mac = MacState(); mac.thermal = "fair"; mac.chipLoad = 0.2; mac.cores = 8; mac.warmCause = app
        let card = Watcher.warmLive(mac, together: [], busiest: nil, now: now)?.card
        mac.warmCause = .nothing
        let plain = Watcher.warmLive(mac, together: [], busiest: nil, now: now)?.card
        let watcher = Watcher()
        watcher.applyResults(mac, [], own: 0, ruled: [], look: (true, 0), now: now)
        let carried = watcher.signs([]).warmCause == .nothing
        out.append(("warm-cause-card", card?.headline.contains("mostly from Google Chrome's work") == true && plain?.headline.contains("nothing works hard") == true && carried,
                    "\(card?.headline ?? "none"); \(plain?.headline ?? "none"); carried \(carried)"))

        // with a cause named, nothing on the card suggests anything is wrong or to be done, memory tight or not; with none
        // named, and on a hotter Mac, the card is as before
        func made(_ thermal: String, _ c: C?, memory: String = "normal") -> Card? {
            var m = MacState(); m.thermal = thermal; m.chipLoad = 0.2; m.cores = 8; m.warmCause = c; m.memoryPressure = memory
            return Watcher.warmLive(m, together: [], busiest: ("node", 0.4), now: now)?.card
        }
        func words(_ c: Card) -> String { ([c.headline, c.explanation] + c.facts + c.fixes.flatMap { [$0.title, $0.consequence] }).joined(separator: " ") }
        let named: [C] = [.app("Google Chrome"), .background, .macOS("iCloud syncing"), .update, .several(apps: true), .charging]
        let quiet = named.flatMap { c in ["normal", "warning"].compactMap { made("fair", c, memory: $0) } }
        let calm = quiet.count == 12 && quiet.allSatisfy { card in
            card.headline.hasSuffix("This is normal.") && card.fixes.isEmpty
                && !["Let it cool", "Give it air", "hard surface", "out of the sun", "memory"].contains { words(card).contains($0) }
        }
        let others = [made("fair", nil), made("fair", .nothing), made("serious", nil), made("critical", nil), made("serious", .app("Google Chrome"))]
        let kept = others.count == 5 && others.allSatisfy { card in
            card.map { $0.headline.contains("nothing works hard right now. Let it cool.") && $0.fixes.contains { $0.id == "air" } } ?? false
        }
        out.append(("warm-cause-card-asks-nothing", calm && kept, "named \(calm): \(quiet.first.map(words) ?? "none"); unchanged otherwise \(kept)"))

        // each named cause is said once on its card: on its line, never again beneath it, collapsed or opened
        let once = named.map { c -> (Bool, String) in
            var m = MacState(); m.thermal = "fair"; m.chipLoad = 0.2; m.cores = 8; m.warmCause = c
            guard let lc = Watcher.warmLive(m, together: [], busiest: ("node", 0.4), now: now), let words = c.cardWords else { return (false, "no card") }
            let w = PanelWords.watching(lc), line = "\(w.what): \(w.why)"
            let under = [false, true].flatMap { v in
                [v ? lc.card.verboseExplanation : lc.card.explanation, PanelWords.openedHeadline(lc.card, monitoring: true, verbose: v) ?? ""]
            }
            let sentence = "This is normal. The chip is still at full speed, so nothing is slowed down."
            let ok = line == "Your Mac: " + words.dropFirst(3) && under == [sentence, "", sentence, ""]
            return (ok, "\(line) / \(under.joined(separator: " | "))")
        }
        // with no cause named, the advice the line leaves out is in its details, and the headline is not repeated
        var m = MacState(); m.thermal = "fair"; m.chipLoad = 0.2; m.cores = 8
        let unnamed = Watcher.warmLive(m, together: [], busiest: ("node", 0.4), now: now).map { lc in
            PanelWords.detail(lc).hasPrefix("Let it cool. ") && PanelWords.openedHeadline(lc.card, monitoring: true) == nil
                && PanelWords.openedHeadline(lc.card, monitoring: false) == lc.card.headline
        } ?? false
        // its Numbers give the rule for the cause it names, and an unnamed card's option isn't said twice
        let rules = ["app", "background", "macos", "update", "several", "charging"].map { kind -> String in
            var m = MacState(); m.thermal = "fair"; m.chipLoad = 0.2; m.cores = 8; m.warmCause = WarmCause.sample(kind)
            guard let lc = Watcher.warmLive(m, together: [], busiest: nil, now: now) else { return "" }
            return NerdyStuff.warm(m, card: lc.card, busiest: [], now: now).verdict.first ?? ""
        }
        out.append(("warm-cause-numbers-rule", rules.allSatisfy { $0.hasPrefix("Named as the cause:") }, rules.joined(separator: " // ")))
        let air = Watcher.warmLive({ var m = MacState(); m.thermal = "fair"; m.chipLoad = 0.2; m.cores = 8; return m }(),
                                   together: [], busiest: nil, now: now)?.card.fixes.first { $0.id == "air" }
        out.append(("warm-option-said-once", air != nil && air.flatMap(PanelWords.whole) == nil, air?.consequence ?? "no option"))
        // a browser's pages and a virtual machine count as the app they work for, and never over an app already above
        let page = Watcher.BusyProgram(pid: 7, name: "com.apple.WebKit.WebContent", cores: 3, app: nil, macOS: true)
        let safari = Watcher.credited(page, to: (pid: 6, name: "Safari"), bundle: "/Applications/Safari.app")
        var under = page; under.app = (pid: 5, name: "Mail")
        let mine = Watcher.credited(under, to: (pid: 6, name: "Safari"), bundle: "/Applications/Safari.app")
        let pages = C.choose(reading(Watcher.busyGroups([safari])))
        out.append(("warm-cause-served", pages == .app("Safari") && mine.app?.name == "Mail", "\(pages.line); \(mine.app?.name ?? "none")"))

        // a busy chip's card names the leader the line names; several keeps the busy words
        let pair = [group("Google Chrome", 3), group("Slack", 0.8)]
        func busyHeadline(_ c: C) -> String {
            var m = MacState(); m.thermal = "fair"; m.chipLoad = 0.55; m.cores = 8; m.warmCause = c
            return Watcher.warmLive(m, together: pair, busiest: nil, now: now)?.card.headline ?? "none"
        }
        let led = busyHeadline(app), many = busyHeadline(.several(apps: true))
        out.append(("warm-cause-busy-agrees", led.contains("mostly from Google Chrome's work") && many.contains("many programs together"), "\(led); \(many)"))

        // readings that never agree twice still replace the old one, and "nothing" ends once the chip is busy
        let c2 = reading([group("Google Chrome", 0.9), group("node", 0.8, app: false)])
        let torn = run([reading()] + (0..<8).map { $0 % 2 == 0 ? reading([group("Xcode", 3)]) : c2 })
        let busyNow = run([reading(), reading(load: 0.6, measured: 0.4)])
        // Spotlight's work turning into other macOS work keeps the lead on a little less
        let task = run([reading([group("mds", 2, app: false, macOS: true)])]
                       + Array(repeating: reading([group("nehelper", 0.9, app: false, macOS: true)], load: 0.2, measured: 1.9), count: 5))
        out.append(("warm-cause-held-replaced", torn.last != .nothing && busyNow == [.nothing, .several(apps: false)]
                    && task.last == .macOS("macOS's own background work"), (torn + busyNow + task).compactMap { $0?.line }.joined(separator: " | ")))

        // memory full: no claim that nothing is slowed, and a report says a cause was named
        var full = MacState(); full.thermal = "fair"; full.chipLoad = 0.2; full.cores = 8; full.warmCause = app; full.memoryPressure = "warning"
        let tight = Watcher.warmLive(full, together: [], busiest: nil, now: now)
        out.append(("warm-cause-card-true", full.memoryLevel != nil && tight?.card.explanation.contains("nothing is slowed") == false
                    && tight?.reportSubject == "warm with a named cause", "\(tight?.card.explanation ?? "none"); \(tight?.reportSubject ?? "none")"))
        out.append(("warm-cause-said-once", once.count == 6 && once.allSatisfy(\.0) && unnamed, once.map(\.1).joined(separator: " // ")))
        return out
    }
}

private extension WarmCause.Reading {
    func dropping(_ name: String) -> WarmCause.Reading {
        var r = self
        r.groups.removeAll { $0.name == name }
        r.measured = r.groups.reduce(r.own) { $0 + $1.cores }
        return r
    }
}
