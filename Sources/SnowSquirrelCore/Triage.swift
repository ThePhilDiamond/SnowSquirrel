import Foundation

/// How the panel lays out its cards, so the first thing seen is what to do (Panel Triage): one action at the top, the
/// one click that helps most now; then anything else worth doing; then everything being monitored, one line each, under its own heading. The header counts what there is to act on, and the bar back to the cards
/// (shown while a tool is open) names the action rather than counting recommendations.
///
/// A card is to act on when it needs a look (stuck, or busy with no explanation), is red, adds heat or drains the battery and isn't
/// already being eased, or says something is wrong in its own verdict ("It probably forgot to stop.", "The battery drains
/// while plugged in."; see `saysAProblem`). A card whose verdict says all is as it should be ("This is normal.",
/// "Let it cool."), and only recommends something to try (a warm Mac with nothing working hard: "Give it air"), is
/// monitored, so the bar never calls someone back for something with nothing to press.
public enum Triage {
    /// The cards, laid out: `lead` is the one action at the top, `rows` the rest to act on, most serious first, and
    /// `expected` everything else, grouped by program, so several copies of one program doing the same are one line.
    public struct Plan {
        public var lead: LiveCard?
        public var rows: [LiveCard]
        public var expected: [[LiveCard]]
        /// How many cards are to act on now, by the rule: one held in its place after it was dealt with isn't counted.
        public var toActOn: Int
    }

    /// Whether a card is to act on (stuck cards need a look too). `cooled`: it already runs cooler, so the heat it adds
    /// is being eased.
    public static func needsAction(_ c: LiveCard, cooled: Bool) -> Bool {
        c.needsLook || c.serious || c.safety || ((c.heatCause || c.draining) && !cooled) || (!c.trusted && saysAProblem(c.card))
    }

    /// Whether the card's own verdict says only to wait ("Wait a few minutes.", "Let it cool."): nothing to press that
    /// helps now, so the card is never a cause of heat to act on, however warm the Mac is, and sits with what's
    /// monitored. If the program is still adding heat once it has been judged, its card changes and it counts.
    public static func saysWait(_ card: Card) -> Bool {
        switch card.template?.verdict {
        case .waitAFewMinutes?, .letItCool?: return true
        default: return false
        }
    }

    /// Whether the card's own verdict says something is wrong, as the card was written (CardTemplate.Verdict): a fact
    /// it carries, not a guess from its words. A trusted card stays calm whatever it says, as Trust promises (see
    /// `needsAction`); a card written without a verdict is judged by the other rules alone.
    public static func saysAProblem(_ card: Card) -> Bool {
        guard let v = card.template?.verdict else { return false }
        // every verdict listed, with no default, so a new one has to say which it is
        switch v {
        case .normal, .normalAfterUpdate, .notBusyNow, .normalWear, .letItCool, .finishAt, .almostDone, .waitAFewMinutes:
            return false
        case .everythingSlower, .waitsForYou, .probablyHarmful, .probablyForgot, .longerThanUsual, .moreThanUsual,
             .probablyStuck, .stuck, .notResponding, .stillAddsHeat, .lowOnMemory, .veryLowOnMemory, .probablyLeaks,
             .mayFail, .needsService, .batteryDrains, .almostFull, .almostFullAt:
            return true
        }
    }

    /// The option the top of the panel would press for this card: its recommendation, when Snow Squirrel does it in one
    /// click. Not Run it cooler once it already runs cooler, where that option is Back to full speed and isn't the
    /// recommendation (see the panel's FixRow).
    public static func oneClick(_ c: LiveCard, cooled: Bool) -> Fix? {
        guard let r = c.card.recommended, r.doer == .coolHead else { return nil }
        if cooled, r.kind == .cooler { return nil }
        return r
    }

    /// What several cards have in common when they are copies of one program judged the same way: the same kind of
    /// card, about the same program, in the same state. Nil for a card about the Mac as a whole, or one that names no
    /// process, which is never grouped.
    public static func program(_ c: LiveCard) -> String? {
        guard c.pid != nil, !c.aboutTheMac, let kind = c.card.cardID, !c.card.names.isEmpty else { return nil }
        return [kind, c.card.names.joined(separator: ","), c.card.state.rawValue].joined(separator: "|")
    }

    /// How much a card costs the Mac, for the order under Requires action: a red one (serious or a safety matter), then
    /// one that slows the whole Mac (programs queued for the chip, or memory), then the rest by severity.
    public static func impact(_ c: LiveCard) -> Int {
        let red = c.serious || c.safety
        let everything = c.slowsMac || c.causeKey == "memory" || c.id.hasPrefix("memory-")
        return (red ? 6 : 0) + (everything ? 3 : 0) + c.severity
    }

    /// The layout for these cards. Those to act on are ordered by their impact, the watcher's order breaking a tie. The
    /// first of them is the lead when its recommendation is one click; otherwise there is no lead, and every card to act
    /// on is a row.
    ///
    /// `held` and `heldLead`: the cards shown at the top or as rows earlier while the panel is open, and the one at the
    /// top. They stay where they are until the panel closes, even once dealt with (Run it cooler pressed, say), so a
    /// card never moves while its note says what a press did, and nothing moves under the pointer; the panel is laid
    /// out afresh each time it opens. A card still moves up when it comes to need acting on.
    public static func plan(_ cards: [LiveCard], cooled: (LiveCard) -> Bool, held: [String] = [], heldLead: String? = nil) -> Plan {
        func belongsOnTop(_ c: LiveCard) -> Bool { needsAction(c, cooled: cooled(c)) || held.contains(c.id) }
        let act = cards.enumerated().filter { belongsOnTop($0.element) }
            .sorted { a, b in
                // what was on show keeps its place; what's new goes under it, by impact
                let x = held.firstIndex(of: a.element.id) ?? held.count, y = held.firstIndex(of: b.element.id) ?? held.count
                if x != y { return x < y }
                return impact(a.element) == impact(b.element) ? a.offset < b.offset : impact(b.element) < impact(a.element)
            }.map(\.element)
        // once the card held at the top has gone, a held row stays a row (moving it would lose its note), and the top
        // goes to a card not yet placed, if any
        let lead = act.first { $0.id == heldLead }
            ?? act.first.flatMap { oneClick($0, cooled: cooled($0)) != nil && !held.contains($0.id) ? $0 : nil }
        var groups: [[LiveCard]] = []
        var at: [String: Int] = [:]
        for c in cards where !belongsOnTop(c) {
            if let key = program(c), let i = at[key] { groups[i].append(c); continue }
            if let key = program(c) { at[key] = groups.count }
            groups.append([c])
        }
        return Plan(lead: lead, rows: act.filter { $0.id != lead?.id }, expected: groups,
                    toActOn: cards.filter { needsAction($0, cooled: cooled($0)) }.count)
    }

    /// The bar back to the cards while a tool is open: the action at the top ("Do this first: Sleep 14 Chrome tabs"),
    /// or, with none, the first task to act on ("To do: Restart your Mac"), or how many cards need a look when none
    /// recommends anything. Only cards still to act on count, not one held in its place after it was dealt with. Nil
    /// with nothing to act on, so the bar isn't shown.
    public static func bar(_ p: Plan, cooled: (LiveCard) -> Bool) -> String? {
        let still = ([p.lead].compactMap { $0 } + p.rows).filter { needsAction($0, cooled: cooled($0)) }
        if let l = p.lead, still.contains(where: { $0.id == l.id }), let f = oneClick(l, cooled: cooled(l)) { return "Do this first: \(f.title)" }
        for c in still {
            if let f = c.card.recommended, !(f.kind == .cooler && cooled(c)) { return "To do: \(f.title)" }
        }
        return still.isEmpty ? nil : LakeRule.cardsNeedALook(still.count)
    }

    /// The header's count: "1 to act on", "3 to act on". Nil for none.
    public static func count(_ n: Int) -> String? { n > 0 ? "\(n) to act on" : nil }

    /// Under a program's card in Monitoring, when it runs several times at once: "One of 3 copies of
    /// swift-frontend running now; the other 2 look the same." Nil for one.
    public static func copies(_ group: [LiveCard]) -> String? {
        guard group.count > 1, let name = group.first?.card.names.first else { return nil }
        let others = group.count - 1
        return "One of \(group.count) copies of \(name) running now; the other \(others == 1 ? "one looks" : "\(others) look") the same."
    }
}
