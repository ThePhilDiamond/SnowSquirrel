@_spi(SnowSquirrelEditions) import SnowSquirrelCore
import AppKit
import SwiftUI

/// A unit (see EditionUnit) that fills Settings' Pro tab. Without one, as in the free build, there is no such tab.
@_spi(SnowSquirrelEditions) public protocol ProTabUnit: EditionUnit {
    /// The tab's page, below the tabs. `watcher`: the app's.
    @MainActor func proTab(watcher: Watcher) -> AnyView
    /// The words of a button that opens the tab to start a trial, shown where something that is part of Pro is offered;
    /// nil, the default, for none.
    @MainActor var trialButton: String? { get }
}

@_spi(SnowSquirrelEditions) extension ProTabUnit {
    @MainActor public var trialButton: String? { nil }
}

/// The unit that fills the Pro tab, if this build has one.
@MainActor enum ProTab {
    static var unit: (any ProTabUnit)? { Units.all.lazy.compactMap { $0 as? any ProTabUnit }.first }
}

/// A unit that puts a card of its own at the top of the panel, such as a welcome after its build is turned on, and can
/// have the panel opened for it as the app starts.
@_spi(SnowSquirrelEditions) public protocol PanelCardUnit: EditionUnit {
    /// The card; a view that draws nothing while there is nothing to show. It keeps track of that itself.
    @MainActor func panelCard() -> AnyView
    /// Asked once, as the app starts: true opens the panel under the menu bar icon.
    @MainActor func opensPanelAtStart() -> Bool
}

/// The started units that have a card for the panel.
@MainActor enum PanelCards {
    static var units: [any PanelCardUnit] { Units.all.compactMap { $0 as? any PanelCardUnit } }
    /// Each unit is asked, so none is left waiting by an earlier one's yes.
    static func opensAtStart() -> Bool { units.map { $0.opensPanelAtStart() }.contains(true) }
}

/// What someone without Pro can do where a part of it is offered: start a trial, where the build offers one (it opens the
/// Pro tab, which says what starting does), and the link to the page about Pro.
struct ProActions: View {
    var prominent = false

    var body: some View {
        HStack(spacing: 12) {
            if let title = ProTab.unit?.trialButton {
                Button(title) { Tools.openPro(Watcher.shared) }.panelButton(prominent: prominent).controlSize(.small)
            }
            // a plain link, not a filled button: it opens a web page and buys nothing
            Button { NSWorkspace.shared.open(Edition.current.proPage) } label: {
                HStack(spacing: 3) {
                    Text(StorageChoice.proLink).underline()
                    Image(systemName: "arrow.up.forward").font(.system(size: 9, weight: .semibold)).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(Ink.accentText)
            .accessibilityHint("Opens a web page in your browser")
            .accessibilityRemoveTraits(.isButton)
            .accessibilityAddTraits(.isLink)
        }
    }
}
