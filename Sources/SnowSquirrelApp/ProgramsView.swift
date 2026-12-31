@_spi(SnowSquirrelEditions) import SnowSquirrelCore
import SwiftUI

/// The Programs tool's page: checks of the programs themselves, for ones running slowly or left behind. They are not
/// about this Mac's hardware, so they have their own page rather than a place on Diagnostics. With Whimsy on, the wind farm
/// stands at the top (WindScene).
struct ProgramsView: View {
    let close: () -> Void
    @AppStorage(Whimsy.key) private var whimsy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Label("Programs", systemImage: "wind").font(.body.weight(.semibold))
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(Ink.muted).accessibilityLabel("Close")
            }
            if whimsy { WindScene().frame(maxWidth: .infinity).frame(height: 120).clipShape(RoundedRectangle(cornerRadius: 8)) }
            SlowedScanSection(watcher: Watcher.shared)
            // what a unit adds to this page (see ProgramsUnit); nothing in the free build
            ProgramsSections()
        }
        .font(.callout)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }
}

/// A unit (see EditionUnit) that adds a check to the Programs page.
@_spi(SnowSquirrelEditions) public protocol ProgramsUnit: EditionUnit {
    /// The section. The page draws the divider above it. `sample`: the page is being drawn for a screenshot.
    @MainActor func programsSection(sample: Bool) -> AnyView
}

/// The units' sections on the Programs page, in the order the units started.
@MainActor struct ProgramsSections: View {
    /// Whether a unit adds a check here, so the tool's tip names only what the build has.
    static var any: Bool { Units.all.contains { $0 is any ProgramsUnit } }

    var body: some View {
        ForEach(Units.all.compactMap { $0 as? any ProgramsUnit }, id: \.id) { unit in
            Divider()
            unit.programsSection(sample: PanelView.sampleSnapshot)
        }
    }
}
