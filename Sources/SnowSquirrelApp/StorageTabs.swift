import AppKit
@_spi(SnowSquirrelEditions) import SnowSquirrelCore
import SwiftUI

/// "Make room in storage" as two tabs (see StorageChoice): each says what that way does, with its own button.
struct StorageTabs: View {
    let fix: Fix
    /// The line under the title when another option is recommended: how this one compares. The recommended one has the
    /// card's "Recommended fix" above it.
    var line: String? = nil
    /// Opens macOS's Storage settings and leaves the card as it is, so the other tab is still there afterwards.
    let openStorage: () -> Void
    @State private var chosen = StorageTabs.snapshotTab
    @State private var found: UInt64? = StorageTabs.snapshotPro ? 12_000_000_000 : nil
    /// For screenshots, which press nothing: COOLHEAD_SNAPSHOT_TAB=cleaner or macOS, and COOLHEAD_SNAPSHOT_PRO with a
    /// made-up amount found.
    private static let snapshotTab: StorageChoice.Tab? = PanelView.sampleSnapshot
        ? Snapshot.env["COOLHEAD_SNAPSHOT_TAB"].flatMap(StorageChoice.Tab.init) : nil
    private static let snapshotPro = PanelView.sampleSnapshot && Snapshot.env["COOLHEAD_SNAPSHOT_PRO"] != nil

    private var pro: Bool { StorageTabs.snapshotPro || CleanerPage.unit != nil }
    private var tabs: [StorageChoice.Tab] { StorageChoice.tabs(pro: pro) }
    private var open: StorageChoice.Tab { chosen ?? tabs[0] }
    private var panel: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 8, bottomTrailingRadius: 8, topTrailingRadius: 8)
    }
    private static let inside = Ink.dynamic(0xFFFFFF, 0x1F1F1F)

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            VStack(alignment: .leading, spacing: 2) {
                Text(fix.title).font(.callout.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if let line { words(line).font(.caption).foregroundStyle(Ink.muted) }
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(tabs, id: \.self) { tab($0) }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, -1).zIndex(1)
                content.font(.caption).foregroundStyle(Ink.text)
                    .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                    .background(StorageTabs.inside, in: panel)
                    .overlay(panel.strokeBorder(Ink.tintEdge, lineWidth: 1))
            }
        }
        .task {
            // a screenshot shows made-up data only, never what is on this Mac
            guard !PanelView.sampleSnapshot, !StorageSpace.cleanerSnapshot, let unit = CleanerPage.unit else { return }
            found = await unit.clearableBytes()
        }
    }

    private func tab(_ t: StorageChoice.Tab) -> some View {
        let on = t == open, locked = t == .cleaner && !pro
        let shape = UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
        return Button { chosen = t } label: {
            HStack(spacing: 5) {
                // the Cleaner as it is in the toolbar: its icon, with the padlock at its corner without Pro
                if t == .cleaner {
                    ToolIcon(symbol: HardDisk.name, size: 13)
                        .overlay(alignment: .topTrailing) {
                            if locked { Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold)).offset(x: 3, y: -3) }
                        }
                        .accessibilityHidden(true)
                }
                Text(t.title).fixedSize()
                if locked { ProBadge().padding(.leading, 3) }
            }
            .frame(height: 17)
            .font(.caption.weight(on ? .semibold : .regular)).foregroundStyle(on ? Ink.text : Ink.muted)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(on ? StorageTabs.inside : Color.primary.opacity(0.07), in: shape)
            .overlay(shape.strokeBorder(on ? Ink.tintEdge : Ink.edge, lineWidth: 1))
            // the open tab runs into its panel
            .overlay(alignment: .bottom) { if on { StorageTabs.inside.frame(height: 1.5).padding(.horizontal, 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.title)
        .accessibilityValue(locked ? "Part of Pro" : "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 9) {
            words(StorageChoice.lead(open)).fontWeight(.semibold)
            ForEach(StorageChoice.points(open), id: \.self) { point in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\u{2022}").accessibilityHidden(true)
                    words(point)
                }
            }
            switch open {
            case .macOS:
                Button("Open Storage") { openStorage() }.panelButton(prominent: fix.recommended).controlSize(.small)
                    .accessibilityHint("Opens another app or your browser")
            case .cleaner:
                words(StorageChoice.whyItMatters)
                if pro {
                    if let line = StorageChoice.found(found) { words(line).fontWeight(.semibold) }
                    Button("Open Cleaner") { Tools.shared.cleaner = true }.panelButton(prominent: fix.recommended).controlSize(.small)
                } else {
                    words(StorageChoice.withoutPro).foregroundStyle(Ink.muted)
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
    }

    private func words(_ t: String) -> some View { Text(t).fixedSize(horizontal: false, vertical: true) }
}

/// The mark for what Pro adds: white on a deep blue of its own, the same on any background.
struct ProBadge: View {
    var body: some View {
        Text("PRO").font(.system(size: 10, weight: .heavy)).tracking(0.6).foregroundStyle(.white).fixedSize()
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Color(.sRGB, red: 0.04, green: 0.29, blue: 0.66), in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white, lineWidth: 1.2))
            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            .accessibilityHidden(true)    // whatever carries it says "Part of Pro"
    }
}
