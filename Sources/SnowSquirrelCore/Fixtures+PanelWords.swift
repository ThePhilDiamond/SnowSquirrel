import Foundation

/// Checks for the panel's few words (PanelWords.swift): the short line, the cost under the recommended option, why it is
/// recommended, the reason beside each other option, the empty sections, and what is said after a press. Each runs on
/// every sample card, so a new card is checked too.
extension Fixture {
    static func panelWordsSamples(_ now: Date) -> [(String, Card)] { [] }

    static func panelWordsChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let cards = Wording.samples(now: now)

        // the short line: never empty, at most 14 words for a card written from the template
        let long = cards.filter { $0.1.template?.verdict != nil }
            .filter { let l = PanelWords.line($0.1); return l.isEmpty || l.split(separator: " ").count > 14 }
        review.append(("panel-short-line", long.isEmpty, long.map { "\($0.0): \(PanelWords.line($0.1))" }.joined(separator: " | ")))

        // a loss is never left out before a press: a Caution option keeps its whole consequence under the button and in
        // the full list
        var lost: [String] = []
        for (id, card) in cards {
            for f in card.fixes where f.caution {
                if PanelWords.cost(f) != f.consequence { lost.append("\(id) cost: \(f.title)") }
                if !f.recommended, card.recommended != nil, f.doer == .coolHead, !PanelWords.beside(f, in: card).hasSuffix(f.consequence) {
                    lost.append("\(id) beside: \(f.title)")
                }
            }
        }
        review.append(("panel-loss-kept", lost.isEmpty, lost.prefix(5).joined(separator: " | ")))

        // "Nothing is lost" is only said of what slows work down, or of an option whose own words say so
        let claimed = cards.flatMap { id, card in card.fixes.filter { f in
            PanelWords.cost(f).hasPrefix("Nothing is lost") && !PanelWords.slows(f) && !f.consequence.hasPrefix("Nothing is lost")
        }.map { "\(id): \($0.title)" } }
        review.append(("panel-nothing-lost", claimed.isEmpty, claimed.prefix(5).joined(separator: " | ")))

        // "does more" is said only where an option does more, and a better case is only a quit that does more
        var wrong: [String] = []
        for (id, card) in cards {
            guard let r = card.recommended else {
                if !PanelWords.why(card).isEmpty || PanelWords.better(card) != nil { wrong.append("\(id): words with no recommendation") }
                continue
            }
            if PanelWords.why(card).contains("more"), !PanelWords.why(card).contains("do not do more"),
               !card.fixes.contains(where: { $0.id != r.id && $0.result > r.result }) { wrong.append("\(id): why says more") }
            if let b = PanelWords.better(card), !(b.fix.result > r.result && b.fix.id != r.id) { wrong.append("\(id): better is not") }
            for f in card.fixes where f.id != r.id && PanelWords.beside(f, in: card).hasPrefix("Does more") && !(f.result > r.result) {
                wrong.append("\(id): \(f.title) does not do more")
            }
        }
        review.append(("panel-why-true", wrong.isEmpty, wrong.prefix(5).joined(separator: " | ")))

        // the drafted case: a busy Chrome tab slows, and quitting Chrome is better for someone done with it
        if let chrome = cards.first(where: { $0.0 == "chrome-tab" })?.1, let r = chrome.recommended {
            let got = [PanelWords.line(chrome), PanelWords.cost(r), PanelWords.better(chrome)?.words ?? "none"]
            review.append(("panel-chrome-tab", got == ["Google Chrome tab: more than usual", "Nothing is lost, and you can undo it.",
                                                      "Done with Google Chrome? Then this is better:"], got.joined(separator: " | ")))
        } else {
            review.append(("panel-chrome-tab", false, "no chrome-tab sample with a recommendation"))
        }

        // another line at each opening, and no good news during the first look
        let openings = (0..<6).map { PanelWords.emptyAction(opening: $0, firstLooking: false) }
        review.append(("panel-empty", Set(openings).count == openings.count
                       && PanelWords.emptyAction(opening: 3, firstLooking: true) == PanelWords.firstLook
                       && PanelWords.emptyWatch(opening: 0, firstLooking: true, acting: false) == PanelWords.firstLook
                       && PanelWords.emptyWatch(opening: 1, firstLooking: false, acting: true) == "Nothing else to watch.",
                       openings.joined(separator: " | ")))

        // Monitoring says what and why from the card's facts, and only the state where something is wrong
        func watched(_ card: Card, cause: String? = nil) -> String {
            var c = LiveCard(id: "w", pid: nil, card: card, details: [])
            if let cause { c.causeKey = cause }
            let w = PanelWords.watching(c)
            return w.why.isEmpty ? w.what : "\(w.what): \(w.why)"
        }
        func made(_ subject: String, _ reading: CardTemplate.Reading?, _ verdict: CardTemplate.Verdict) -> Card {
            Card(state: .working, CardTemplate(subject, reading, verdict), fixes: [])
        }
        let lines = [
            watched(made("Spotlight", .words("is preparing your files for search"), .normal)),
            watched(made("Spotlight", .words("is preparing your files for search"), .normalAfterUpdate)),
            watched(made("Spotlight", .words("is preparing your files for search"), .longerThanUsual)),
            watched(made("Photos", .working, .waitAFewMinutes)),
            watched(made("Photos", .working, .notBusyNow)),
            watched(made("Docker", nil, .normal)),
            watched(made("Spotlight is preparing your files for search", nil, .normal)),
            watched(made("Spotlight is preparing your files for search", nil, .normalAfterUpdate)),
            watched(made("Docker's virtual machine is running", nil, .normal)),
            watched(made("swift-frontend", .working, .normal)),
            watched(made("Python", .coresNow(1), .normal)),
            watched(Card(state: .working, headline: "Test tools crashed 48 times in the last day. That is expected.", explanation: "", fixes: [])),
            watched(made("Google Chrome", .words("uses the most, 5.1 GB"), .lowOnMemory)),
            watched(made("macOS", .words("is probably preparing an update"), .normal), cause: "storage-update"),
        ]
        review.append(("panel-watching", lines == [
            "Spotlight: preparing your files for search", "Spotlight: preparing your files for search after an update",
            "Spotlight: longer than usual", "Photos: working, checking", "Photos: not busy now", "Docker: normal",
            "Spotlight: preparing your files for search", "Spotlight: preparing your files for search after an update",
            "Docker's virtual machine: running, which is normal",
            "swift-frontend: working, which is normal", "Python: working hard, which is normal", "Test tools crashed 48 times in the last day",
            "Memory almost full: Google Chrome uses the most", "Storage falling: probably macOS preparing an update",
        ], lines.joined(separator: " | ")))

        // one press opens every line, the next closes them, and a line outside Monitoring is left as it was
        let some = PanelWords.pressed(["a", "b"], open: ["a", "z"])
        let none = PanelWords.pressed(["a", "b"], open: some)
        review.append(("panel-details", some == ["a", "b", "z"] && none == ["z"] && PanelWords.allShown(["a", "b"], open: some)
                       && !PanelWords.allShown(["a", "b"], open: ["a"]) && !PanelWords.allShown([], open: []), "\(some) \(none)"))

        // the label says fix only of what fixes or helps, and the link says there are other options only where there are
        var labels: [String] = []
        for (id, card) in cards {
            guard let r = card.recommended else { continue }
            if PanelWords.recommended(r).hasSuffix("fix") != (r.result > .informs) { labels.append("\(id): label") }
            if PanelWords.whyLink(card, beside: r).contains("other options") != (card.fixes.count > 1) { labels.append("\(id): link") }
        }
        review.append(("panel-labels", labels.isEmpty && PanelWords.actionHeading(count: 2) == "Requires action · 2"
                       && PanelWords.actionHeading(count: 0) == "Requires action", labels.prefix(5).joined(separator: " | ")))

        // the steps of a task you finish in another app are folded: every word of them is kept, and only a task folds
        var steps: [String] = []
        var folded = 0
        for (id, card) in cards {
            for f in card.fixes {
                guard let g = PanelWords.guided(f) else { continue }
                folded += 1
                if f.doer != .you || f.caution || g.steps.count < 2 || !f.consequence.hasSuffix(g.steps.joined(separator: " ")) { steps.append("\(id): \(f.title)") }
                if PanelWords.cost(f) != "Click to see the steps." { steps.append("\(id) cost: \(f.title)") }
            }
        }
        let tab = cards.first { $0.0 == "browser-tab" }?.1.recommended.flatMap(PanelWords.guided)
        review.append(("panel-steps", steps.isEmpty && folded > 0 && tab?.open == "Open Google Chrome" && tab?.steps.count == 3,
                       "\(folded) folded; \(tab?.open ?? "none"), \(tab?.steps.count ?? 0); \(steps.prefix(5).joined(separator: " | "))"))

        // every option's words are there to read: in the full list, and, for the recommended one, on the face or inside
        var unsaid: [String] = []
        for (id, card) in cards {
            guard let r = card.recommended else { continue }
            for f in card.fixes where f.id != r.id && PanelWords.guided(f) == nil && !PanelWords.beside(f, in: card).hasSuffix(f.consequence) {
                unsaid.append("\(id): \(f.title)")
            }
            if case .guide = r.kind, !r.caution, !r.consequence.hasSuffix(PanelWords.cost(r)), PanelWords.cost(r) != "Shows you how." {
                unsaid.append("\(id) face: \(r.title)")
            }
        }
        review.append(("panel-nothing-unsaid", unsaid.isEmpty, unsaid.prefix(5).joined(separator: " | ")))

        // a task recommended is never compared as if the others were the ones you do
        let both = cards.filter { _, card in card.recommended?.doer == .you && PanelWords.why(card).contains("you do the steps") }.map(\.0)
        let tiles = cards.map { PanelWords.watching(LiveCard(id: "w", pid: nil, card: $0.1, details: [])).what }
        let lower = tiles.filter { $0.hasPrefix("local ") || $0.hasPrefix("web ") || $0.hasPrefix("background ") || $0.hasPrefix("part of") }
        // making room: the free way first without Pro, the Cleaner first with it, and nothing said of an amount not found
        let room = StorageChoice.tabs(pro: false) == [.macOS, .cleaner] && StorageChoice.tabs(pro: true) == [.cleaner, .macOS]
            && StorageChoice.tabs(pro: true, found: 300_000_000) == [.macOS, .cleaner] && StorageChoice.tabs(pro: true, found: 1_000_000_000) == [.cleaner, .macOS]
            && StorageChoice.applies(to: MemoryAdvice.freeDisk) && !StorageChoice.applies(to: Card.share)
            && StorageChoice.found(nil) == nil && StorageChoice.found(99_999_999) == nil
            && StorageChoice.found(12_000_000_000) == "Found on this Mac: 12 GB."
        review.append(("panel-storage-tabs", room, "\(StorageChoice.tabs(pro: false)) \(StorageChoice.tabs(pro: true))"))
        review.append(("panel-wording", both.isEmpty && lower.isEmpty, (both + lower).prefix(5).joined(separator: " | ")))

        // no next step before a minute is over; a warm Mac says so, and a cool one says that was enough
        func after(_ s: TimeInterval, memory: Bool = false, stuck: Bool = false, eased: Bool = true, warm: Bool = true, wasWarm: Bool = true) -> PanelWords.Check {
            PanelWords.check(since: s, memory: memory, stuck: stuck, eased: eased, warm: warm, wasWarm: wasWarm)
        }
        review.append(("panel-after-press", after(0) == .checking && after(59) == .checking && after(60) == .still("Your Mac is still warm.")
                       && after(60, warm: false) == .enough("Your Mac is not warm now.")
                       && after(60, memory: true, warm: false) == .still("Memory is still almost full.")
                       && after(60, stuck: true, warm: false) == .still("It is still stuck.")
                       && after(60, eased: false, warm: false) == .still("It is still here.")
                       && after(60, warm: false, wasWarm: false) == .enough("It runs more slowly now."), "\(after(60))"))
        return review
    }
}
