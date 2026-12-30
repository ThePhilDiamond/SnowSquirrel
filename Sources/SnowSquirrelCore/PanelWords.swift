import Foundation

/// The few words the panel shows before anyone asks for more (docs/BRAND.md, The panel): a short line for each card, the
/// cost under the recommended option, why it is recommended, a reason beside every other option, the friendly line in an
/// empty section, and what to say a minute after a press. Kept here so the selftest can check them
/// (Fixtures+PanelWords.swift). Each is worked out from facts the card already carries, never guessed from its wording
/// where a fact exists.
public enum PanelWords {
    public static let actionHeading = "Requires action"
    public static let monitoringHeading = "Monitoring"
    public static let moreLink = "More about this"
    public static let chooseLink = "See the options"
    public static let showAll = "Always show all options"
    public static let showAllDetail = "Each card lists every option, with why it is or is not recommended."
    public static let otherOptions = "Other options"
    public static let firstLook = "Taking a first look…"
    public static let showDetails = "Show details"
    public static let hideDetails = "Hide details"
    public static let numbers = "Numbers"
    public static let numbersAndOptions = "Numbers and options"
    public static let options = "Options"

    /// UserDefaults key for `showAll`; off to start.
    public static let showAllKey = "showAllOptions"

    /// The heading over the actions, with how many there are.
    public static func actionHeading(count: Int) -> String { count > 0 ? "\(actionHeading) · \(count)" : actionHeading }

    /// Over the recommended option: a fix, or, where it only tells you more, a step.
    public static func recommended(_ f: Fix) -> String { f.result > .informs ? "Recommended fix" : "Recommended step" }

    /// The link to the reason: it says there are other options where there are.
    public static func whyLink(_ card: Card, beside f: Fix) -> String {
        card.fixes.contains { $0.id != f.id } ? "Why and other options" : "Why this fix?"
    }

    // MARK: - The short line

    /// A card in a few words: what it is about, and its state. A card written without the template keeps its first
    /// sentence, with no state.
    public static func short(_ card: Card) -> (name: String, state: String) {
        guard let t = card.template, let verdict = t.verdict else { return (firstSentence(card.headline), "") }
        var name = t.subject
        var stripped = false
        // "A program Terminal started" keeps its article: without it, "Program Terminal started" reads as a program named Terminal
        let keepsArticle = name.hasPrefix("A program ") && name.hasSuffix(" started")
        for article in ["A ", "An ", "a ", "an "] where !keepsArticle && name.hasPrefix(article) { name = String(name.dropFirst(article.count)); stripped = true }
        // "local AI model" lost its article, so it takes the capital; a program's own name ("nehelper") keeps its letters
        name = stripped ? name.prefix(1).uppercased() + name.dropFirst() : Fmt.sentenceStart(name)
        // a memory card is about the whole Mac; its subject is only who uses the most
        switch verdict {
        case .lowOnMemory: return ("Memory almost full", name)
        case .veryLowOnMemory: return ("Memory full", name)
        default: return (name, state(verdict))
        }
    }

    /// One line for a row under Requires action: "Google Chrome tab: more than usual".
    public static func line(_ card: Card) -> String {
        let s = short(card)
        guard !s.state.isEmpty else { return s.name }
        // the subject of a memory card keeps its own capital after the colon
        return "\(s.name): \(s.state)"
    }

    /// The headline over an opened card. Never on a Monitoring line: its line and its details have said it.
    public static func openedHeadline(_ card: Card, monitoring: Bool, verbose: Bool = false) -> String? {
        monitoring ? nil : verbose ? card.verboseHeadline : card.headline
    }

    /// A Monitoring line's details, before anyone presses its link: the explanation, after the card's verdict where
    /// neither the line nor the explanation says it, or the headline where there is no explanation.
    public static func detail(_ c: LiveCard, verbose: Bool = false) -> String {
        let body = verbose ? c.card.verboseExplanation : c.card.explanation
        guard !body.isEmpty else { return c.card.headline }
        guard let said = c.card.template?.verdict?.sentence, !body.contains(said),
              !(c.card.template?.verdict == .normal && watching(c).why.hasSuffix("which is normal")) else { return body }
        return "\(said) \(body)"
    }

    /// The link under those details, named for what it opens: the key readings, the options, or something else the card
    /// has to add. Nil with none of these, so no link opens onto nothing but Nerdy stuff. `card`: as shown now.
    public static func monitoringLink(_ c: LiveCard, card: Card, copies: Int = 1) -> String? {
        let readings = !(c.nerdy?.key() ?? []).isEmpty
        if readings { return card.fixes.isEmpty ? numbers : numbersAndOptions }
        if !card.fixes.isEmpty { return options }
        return c.card.provenance != nil || copies > 1 || (c.card.batteryAlone && Units.onlyOffer) ? moreLink : nil
    }

    // MARK: - A Monitoring line

    /// What and why, for one line under Monitoring: the program, and what it is doing that makes it busy, from the card's
    /// own reading. Where the card's verdict says something is wrong, or it carries no reason, the line says its state
    /// and guesses at nothing.
    public static func watching(_ c: LiveCard) -> (what: String, why: String) {
        // the headline of the storage note does not say that storage is falling, which is why it shows
        if c.causeKey == "storage-update" { return ("Storage falling", "probably macOS preparing an update") }
        let s = short(c.card)
        guard let t = c.card.template, let verdict = t.verdict else { return (s.name, s.state) }
        switch verdict {
        case .lowOnMemory, .veryLowOnMemory: return (s.name, "\(s.state) uses the most")
        case .notBusyNow: return (s.name, s.state)
        default: break
        }
        if t.reading == nil, verdict == .normal || verdict == .normalAfterUpdate,
           let split = s.name.range(of: " (is|are) ", options: .regularExpression) {
            var doing = String(s.name[split.upperBound...])
            if verdict == .normalAfterUpdate { doing += " after an update" }
            else if !doing.contains(" ") { doing += ", which is normal" }
            return (String(s.name[..<split.lowerBound]), doing)
        }
        if verdict == .moreThanUsual, case .words(var fact)? = t.reading {
            for verb in ["is ", "are "] where fact.hasPrefix(verb) { fact = String(fact.dropFirst(verb.count)) }
            return (s.name, fact)
        }
        guard !Triage.saysAProblem(c.card), var doing = t.reading?.words else { return (s.name, s.state) }
        for verb in ["is ", "are "] where doing.hasPrefix(verb) { doing = String(doing.dropFirst(verb.count)) }
        switch verdict {
        case .normalAfterUpdate: return (s.name, "\(doing) after an update")
        case .waitAFewMinutes: return (s.name, "\(doing), checking")
        default: break
        }
        // "working" alone gives no why, so it carries the card's own verdict: there is nothing wrong with it
        switch t.reading {
        case .working?, .coresNow?: if verdict == .normal { doing += ", which is normal" }
        default: break
        }
        return (s.name, doing)
    }

    /// Whether every line shows its details.
    public static func allShown(_ ids: [String], open: Set<String>) -> Bool { !ids.isEmpty && ids.allSatisfy(open.contains) }

    /// The lines open after a press on the control over Monitoring: every one of them, or, where all were, none.
    public static func pressed(_ ids: [String], open: Set<String>) -> Set<String> {
        allShown(ids, open: open) ? open.subtracting(ids) : open.union(ids)
    }

    /// Every verdict in a few words, with no default, so a new one has to say what it is.
    static func state(_ v: CardTemplate.Verdict) -> String {
        switch v {
        case .normal: return "normal"
        case .everythingSlower: return "everything is slower"
        case .normalAfterUpdate: return "normal after an update"
        case .notBusyNow: return "not busy now"
        case .waitsForYou: return "waiting for you"
        case .probablyHarmful: return "probably harmful"
        case .probablyForgot: return "probably forgot to stop"
        case .longerThanUsual: return "longer than usual"
        case .moreThanUsual: return "more than usual"
        case .waitAFewMinutes: return "checking"
        case .probablyStuck: return "probably stuck"
        case .stuck: return "stuck"
        case .notResponding: return "not responding"
        case .stillAddsHeat: return "still adds heat"
        case .lowOnMemory: return "memory almost full"
        case .veryLowOnMemory: return "memory full"
        case .probablyLeaks: return "probably leaks memory"
        case .mayFail: return "may fail"
        case .needsService: return "needs a repair"
        case .normalWear: return "normal wear"
        case .batteryDrains: return "battery drains while plugged in"
        case .letItCool: return "let it cool"
        case .finishAt: return "finishing"
        case .almostDone: return "almost done"
        case .almostFull: return "low"
        case .almostFullAt: return "will be low soon"
        }
    }

    static func firstSentence(_ s: String) -> String {
        guard let end = s.range(of: #"[.?!](\s|$)"#, options: .regularExpression) else { return s }
        return String(s[..<end.lowerBound])
    }

    // MARK: - Under the recommended option

    /// What pressing the recommended option costs, in as few words as stay true. A Caution option keeps its whole
    /// consequence, so no loss is ever left out before a press.
    public static func cost(_ f: Fix) -> String {
        if f.caution { return f.consequence }
        if slows(f) { return "Nothing is lost, and you can undo it." }
        if guided(f) != nil { return "Click to see the steps." }
        switch f.kind {
        case .guide:
            let rest = f.consequence.replacingOccurrences(of: #"^This shows [^.]*\.\s*"#, with: "", options: .regularExpression)
            return rest.isEmpty ? "Shows you how." : rest
        default:
            return f.consequence.hasPrefix(CardTemplate.Loss.nothing.sentence) ? CardTemplate.Loss.nothing.sentence : f.consequence
        }
    }

    /// An option that opens another app for you to finish there, with two steps or more: the steps, and the words of
    /// the button that opens it once they've been read. The panel folds them until the option is clicked, so they're not a
    /// wall of text, and they're still read before the panel gives way to the other app. Nil for anything else, and for a
    /// Caution option, whose words stay in sight.
    public static func guided(_ f: Fix) -> (open: String, steps: [String])? {
        guard f.doer == .you, !f.caution else { return nil }
        let open: String
        switch f.kind {
        case .openApp(let path, _), .openPage(let path, _):
            open = "Open \(((path as NSString).lastPathComponent as NSString).deletingPathExtension)"
        case .reveal: open = "Show it in Finder"
        default: return nil
        }
        // the first sentence says what opens, which the button says; the rest are the steps, in their own words
        let sentences = f.consequence.replacingOccurrences(of: #"([.?!])\s+(?=[A-Z])"#, with: "$1\n", options: .regularExpression)
            .split(separator: "\n").map(String.init)
        guard let first = sentences.first, first.hasPrefix("This opens "), sentences.count > 2 else { return nil }
        return (open, Array(sentences.dropFirst()))
    }

    /// The option's whole consequence for the opened card, where the line under its button leaves some of it out; nil
    /// where it would only say that line again.
    public static func whole(_ f: Fix) -> String? {
        let line = cost(f)
        return line == f.consequence || f.consequence == "This shows how. \(line)" || guided(f) != nil ? nil : f.consequence
    }

    public static func slows(_ f: Fix) -> Bool {
        switch f.kind {
        case .cooler, .coolerGroup, .coolerBusiest, .cpuCap: return true
        default: return false
        }
    }

    // MARK: - Why this one

    /// Why the recommendation, and how the other options compare. Built from each option's facts (how much it does, who
    /// does it, whether it is Caution), so it never claims what is not so.
    public static func why(_ card: Card) -> String {
        guard let r = card.recommended else { return "" }
        var out: [String] = []
        if let w = card.why, w != "Snow Squirrel recommends this." { out.append(w) }
        else if slows(r) { out.append("It only slows the work down, and closes nothing.") }
        let others = card.fixes.filter { $0.id != r.id && $0.kind.isAction }
        let more = others.filter { $0.result > r.result }
        if !more.isEmpty {
            let some = more.count == 1 ? "One other option does more" : "Some other options do more"
            let you = more.contains { $0.doer == .you }, risk = more.contains { $0.caution }
            switch (you, risk) {
            case (true, true) where r.doer != .you: out.append("\(some), but you do the steps or take a risk.")
            case (true, false) where r.doer != .you: out.append("\(some), but you do the steps.")
            case (true, true): out.append("\(some), but with a risk.")
            case (true, false): break
            case (false, true): out.append("\(some), but with a risk.")
            case (false, false): break
            }
        } else if !r.caution, others.contains(where: \.caution) {
            out.append("The options with a risk do not do more.")
        }
        return out.joined(separator: " ")
    }

    /// The one case where another option is the better choice, with the option: quitting an app fixes the cause, so it
    /// is better for someone who is done with that app. Nil where no option is a quit that does more than the
    /// recommendation.
    public static func better(_ card: Card) -> (words: String, fix: Fix)? {
        guard let r = card.recommended else { return nil }
        for f in card.fixes where f.id != r.id && f.result == .fixesCause && f.result > r.result {
            guard case .quitApp(let bundle) = f.kind else { continue }
            let app = ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
            return ("Done with \(app)? Then this is better:", f)
        }
        return nil
    }

    /// Beside each other option in the full list: why it is not the recommendation, then what it costs.
    public static func beside(_ f: Fix, in card: Card) -> String {
        guard let r = card.recommended, f.id != r.id else { return cost(f) }
        var words: String
        if !f.kind.isAction || f.result == .informs { words = "Tells you more, and does not fix it." }
        else if f.result > r.result { words = f.doer == .you && r.doer != .you ? "Does more, but you do the steps." : "Does more." }
        else if f.result < r.result { words = f.doer == .you && r.doer != .you ? "Does less, and you do the steps." : "Does less." }
        else { words = f.doer == .you && r.doer != .you ? "Does about the same, but you do the steps." : "Does about the same." }
        words += " " + (guided(f) == nil ? f.consequence : cost(f))
        return words.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Empty sections

    static let noAction = ["Great news: nothing to do.", "Nothing needs you right now.", "All clear. Nothing to fix.",
                           "Nothing to see here.", "Your Mac does not need you.", "No chores today."]
    static let noWatch = ["Nothing unusual to watch.", "All quiet here.", "Nothing on the watch list."]

    /// The line in an empty Requires action section: another at each opening of the panel (`opening`), and never good
    /// news before the first look is over.
    public static func emptyAction(opening: Int, firstLooking: Bool) -> String {
        firstLooking ? firstLook : noAction[abs(opening % noAction.count)]
    }

    /// The line in an empty Monitoring section; with something to act on, that there is nothing else.
    public static func emptyWatch(opening: Int, firstLooking: Bool, acting: Bool) -> String {
        if firstLooking { return firstLook }
        return acting ? "Nothing else to watch." : noWatch[abs(opening % noWatch.count)]
    }

    // MARK: - After a press

    /// How long after a press that worked before Snow Squirrel looks again.
    public static let checkAfter: TimeInterval = 60
    /// How long a press is remembered: after this, the card is judged afresh.
    public static let remember: TimeInterval = 10 * 60

    public enum Check: Equatable {
        /// Too soon to tell: no next step yet.
        case checking
        /// Still there: say so, and offer the next step.
        case still(String)
        /// What was wrong is not so now.
        case enough(String)
    }

    /// What to say `since` seconds after a press: `memory` and `stuck` say what kind of problem the card is about,
    /// `eased` that it adds heat or was made to run cooler, and `warm` whether the Mac is warm now. A card that has gone says nothing, since it is not shown.
    public static func check(since: TimeInterval, memory: Bool, stuck: Bool, eased: Bool, warm: Bool, wasWarm: Bool) -> Check {
        if since < checkAfter { return .checking }
        if memory { return .still("Memory is still almost full.") }
        if stuck { return .still("It is still stuck.") }
        if warm { return .still("Your Mac is still warm.") }
        if !eased { return .still("It is still here.") }
        return .enough(wasWarm ? "Your Mac is not warm now." : "It runs more slowly now.")
    }

    public static let checkingWords = "Checking if that helped…"
    public static let next = "Try this next:"
}
