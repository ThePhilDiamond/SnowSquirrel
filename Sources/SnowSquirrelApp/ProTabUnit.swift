@_spi(SnowSquirrelEditions) import SnowSquirrelCore
import SwiftUI

/// A unit (see EditionUnit) that fills Settings' Pro tab. Without one, as in the free build, there is no such tab.
@_spi(SnowSquirrelEditions) public protocol ProTabUnit: EditionUnit {
    /// The tab's page, below the tabs. `watcher`: the app's.
    @MainActor func proTab(watcher: Watcher) -> AnyView
}

/// The unit that fills the Pro tab, if this build has one.
@MainActor enum ProTab {
    static var unit: (any ProTabUnit)? { Units.all.lazy.compactMap { $0 as? any ProTabUnit }.first }
}
