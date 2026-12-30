import Foundation

/// Checks for Settings' tabs (SettingsPage.swift; drawn by SnowSquirrelApp's SettingsView.swift): every opening starts on
/// General, and a tab picked holds until Settings closes.
extension Fixture {
    static func settingsPageChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []

        // General first (the page's top left corner is square under the first tab); Pro only where a unit fills it, and
        // asked for without one (a screenshot setting), General is drawn
        let free = SettingsTab.shown(pro: false), with = SettingsTab.shown(pro: true)
        review.append(("settings-tabs", free.map(\.name) == ["General", "Look"] && with.map(\.name) == ["General", "Look", "Pro"]
                       && SettingsTab.allCases.first == .general,
                       "without Pro's unit \(free.map(\.name).joined(separator: ", ")); with \(with.map(\.name).joined(separator: ", "))"))
        review.append(("settings-pro-tab-needs-unit", SettingsTab.pro.orGeneral(pro: false) == .general && SettingsTab.pro.orGeneral(pro: true) == .pro
                       && SettingsTab.look.orGeneral(pro: false) == .look, "pro without a unit draws \(SettingsTab.pro.orGeneral(pro: false).rawValue)"))

        // within one opening: Look, once picked, stays open; setting open again while open changes nothing
        var page = SettingsPage()
        let fresh = page.tab
        page.isOpen = true
        page.tab = .look
        page.isOpen = true
        let within = page.tab
        page.tab = .general
        page.tab = .look
        let back = page.tab
        review.append(("settings-tab-holds-while-open", fresh == .general && within == .look && back == .look,
                       "new \(fresh.rawValue), picked look \(within.rawValue), general then look \(back.rawValue)"))

        // each opening after Look was left open: closed by the ✕, the panel closing, or another tool (all set it closed),
        // and opened by the gear or the right-click menu (both close every tool first, then open Settings), twice over
        var seen: [String] = []
        for round in 1...2 {
            page.tab = .look
            page.isOpen = false
            page.isOpen = false               // closing every tool, then opening, as Settings… in the right-click menu does
            page.isOpen = true
            seen.append("round \(round): \(page.tab.rawValue)")
        }
        // left on Look while closed (a click as it closed) still opens on General
        page.isOpen = false
        page.tab = .look
        page.isOpen = true
        seen.append("picked while closed: \(page.tab.rawValue)")
        // a button that leads to the Pro tab lands on it from closed or already open, and the next opening is General
        var led = SettingsPage()
        led.open(on: .pro)
        let fromClosed = led.tab
        led.tab = .look
        led.open(on: .pro)
        let fromOpen = led.tab
        led.isOpen = false
        led.isOpen = true
        review.append(("settings-opens-on-pro", fromClosed == .pro && fromOpen == .pro && led.tab == .general,
                       "closed \(fromClosed.rawValue), open \(fromOpen.rawValue), next \(led.tab.rawValue)"))
        review.append(("settings-opens-on-general", seen.allSatisfy { $0.hasSuffix("general") }, seen.joined(separator: "; ")))
        return review
    }

    static func settingsPageSamples(_ now: Date) -> [(String, Card)] { [] }
}
