@_spi(SnowSquirrelEditions) import SnowSquirrelCore
import SwiftUI

/// A unit (see EditionUnit) that saves Something went wrong's answer as a report: it fills the Save report tab, which
/// without one says what Pro would save. It is here rather than in EditionUnit because a tab is a view.
@_spi(SnowSquirrelEditions) public protocol ReportUnit: EditionUnit {
    /// The button under what the tab says the report holds, for what `filing` holds. `sample`: the page is being drawn
    /// for a screenshot, so nothing is read or saved.
    @MainActor func reportSave(_ filing: WentWrong.Filing, sample: Bool) -> AnyView
}
