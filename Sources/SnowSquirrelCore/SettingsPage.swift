import Foundation

/// Settings' tabs: General, what Snow Squirrel does, Look, how it looks, and Pro, which only a build that fills it has
/// (ProTabUnit); drawn by SnowSquirrelApp's SettingsView.swift.
public enum SettingsTab: String, CaseIterable, Sendable {
    case general, look, pro
    public var name: String {
        switch self {
        case .general: return "General"
        case .look: return "Look"
        case .pro: return "Pro"
        }
    }
    public var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .look: return "circle.lefthalf.filled"
        case .pro: return "star"
        }
    }

    /// The tabs shown: Pro only when a unit fills it.
    public static func shown(pro: Bool) -> [SettingsTab] { allCases.filter { $0 != .pro || pro } }

    /// The tab to draw when `self` is asked for: General in place of one that isn't shown.
    public func orGeneral(pro: Bool) -> SettingsTab { SettingsTab.shown(pro: pro).contains(self) ? self : .general }
}

/// Whether Settings is open in the panel, and on which tab, kept here so the selftest can check the rule
/// (Fixtures+SettingsPage.swift): every opening of Settings starts on General, and a tab picked holds only until Settings
/// closes. Nothing is kept between openings, so Settings never opens on whatever tab was left open the time before.
///
/// Settings opens from the gear in the toolbar, Settings… in the right-click menu, and the screenshot setting; all of
/// them set `isOpen`, so the rule lives here rather than in each.
public struct SettingsPage: Equatable, Sendable {
    /// Settings is open in the panel. Opening it (closed, then open) puts it back on General.
    public var isOpen = false {
        didSet { if isOpen && !oldValue { tab = .general } }
    }
    /// The open tab: set by clicking a tab, and back to General each time Settings opens.
    public var tab = SettingsTab.general

    public init() {}

    /// Opens Settings on a tab, for a button that leads to it; closing and opening again is back on General, as ever.
    public mutating func open(on tab: SettingsTab) {
        isOpen = true
        self.tab = tab
    }
}
