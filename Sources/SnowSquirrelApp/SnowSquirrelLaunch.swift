@_spi(SnowSquirrelEditions) import SnowSquirrelCore
import SwiftUI

/// How a build starts Snow Squirrel. The app's code is a library (SnowSquirrelAppKit) so that a build can start it with more
/// added; the free build's launcher (Sources/SnowSquirrelAppLauncher) starts it with nothing added, as Snow Squirrel always
/// started.
public enum SnowSquirrelLaunch {
    /// Starts the app as this edition (where its links go and where it looks for updates) and runs until it quits, as
    /// a SwiftUI app's own starting point would. The free build's launcher calls this, with no units.
    @MainActor public static func run(as edition: Edition = .free) {
        run(as: edition, units: [])
    }

    /// Starts the app as this edition with these units joined (see EditionUnit), for another of Snow Squirrel's builds.
    @_spi(SnowSquirrelEditions) @MainActor public static func run(as edition: Edition, units: [any EditionUnit]) {
        Edition.start(as: edition)
        Units.start(units)
        SnowSquirrelApp.main()
    }
}
