import Foundation

/// A Monitoring line's link and what is under it.
extension Fixture {
    static func monitoringLinkSamples(_ now: Date) -> [(String, Card)] { [] }

    static func monitoringLinkChecks(_ now: Date) -> [(String, Bool, String)] {
        let samples = Wording.samples(now: now)
        func card(_ id: String) -> Card? { samples.first { $0.0 == id }?.1 }
        guard let warm = card("warm-calm"), let quiet = card("spotlight-normal"), let drive = card("sync-app") else {
            return [("monitoring-link", false, "a sample is missing")]
        }
        func link(_ c: Card, readings: Bool, copies: Int = 1) -> String {
            var lc = LiveCard.sample("x", c)
            if readings { var n = NerdyStuff(); n.verdict = ["A rule."]; lc.nerdy = n }
            return PanelWords.monitoringLink(lc, card: c, copies: copies) ?? "none"
        }
        // readings or not, options or not, and something else to add or not
        let links = [link(quiet, readings: true), link(drive, readings: true), link(drive, readings: false),
                     link(quiet, readings: false), link(quiet, readings: false, copies: 2), link(warm, readings: true)]
        let wanted = [PanelWords.numbers, PanelWords.numbersAndOptions, PanelWords.options, "none", PanelWords.moreLink,
                      PanelWords.numbersAndOptions]
        var out = [("monitoring-link", links == wanted, links.joined(separator: ", "))]

        // every card: its Monitoring details say the verdict, once, and nothing puts the headline under them again
        let wrong = samples.filter { id, c in
            let lc = LiveCard.sample(id, c)
            if PanelWords.openedHeadline(c, monitoring: true) != nil || PanelWords.openedHeadline(c, monitoring: false) != c.headline { return true }
            guard let v = c.template?.verdict, !c.explanation.isEmpty else { return false }
            let said = PanelWords.detail(lc).components(separatedBy: v.sentence).count - 1
            return PanelWords.watching(lc).why.hasSuffix("which is normal") && v == .normal ? false : said != 1
        }.map(\.0)
        out.append(("monitoring-detail-verdict", wrong.isEmpty, wrong.joined(separator: ", ")))
        return out
    }
}
