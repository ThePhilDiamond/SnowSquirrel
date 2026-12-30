import AppKit
import SnowSquirrelCore
import SwiftUI

/// The battery's part of the Diagnostics page: its health, what it is doing now, and what else helps it last. A battery
/// problem still gets its own card in the list as well.
struct BatteryDetails: View {
    let battery: BatteryHealth

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let b = battery
            Text(BatteryPage.verdict(b).meaning).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            let tiles = BatteryPage.tiles(b)
            if !tiles.isEmpty {
                HStack(spacing: 8) { ForEach(tiles, id: \.symbol) { FigureTile(t: $0) } }
            }
            let s = BatteryPage.status(b)
            HStack(spacing: 8) {
                Image(systemName: s.symbol).levelInk(s.level, otherwise: s.level > 0 ? nil : Ink.text)
                Text(s.text)
                Spacer()
                if let d = s.detail { Text(d).font(.caption).foregroundStyle(Ink.muted).multilineTextAlignment(.trailing) }
            }
            // more battery life: Low Power Mode needs a password to switch, so it opens Battery settings
            let low = !PanelView.sampleSnapshot && ProcessInfo.processInfo.isLowPowerModeEnabled   // a screenshot shows "off"
            Divider()
            HStack(spacing: 8) {
                Image(systemName: "leaf")
                Text("Low Power Mode")
                Text(low ? "On" : "Off").foregroundStyle(Ink.muted)
                Spacer()
                Button("Battery settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
                }
                .panelButton().controlSize(.small)
                .help("Low Power Mode slows the Mac a little and dims the screen so the battery lasts longer. Switching it needs your password, so Snow Squirrel opens Battery settings.")
            }
        }
    }
}

/// One figure in a tile, drawn as Test my network draws its own: the Battery page's figures and the drive's.
struct FigureTile: View {
    let t: BatteryPage.Tile
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: t.symbol).font(.caption.weight(.semibold)).levelInk(t.level)
                Text(t.value).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            Text(t.unit).font(.caption2).foregroundStyle(Ink.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
        // one element for VoiceOver: what it is, its figure, then its level, which the tile shows by color or a badge
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(t.unit)
        .accessibilityValue(t.value + NetworkView.levelWords(t.level))
    }
}

/// A switch drawn by Snow Squirrel, its label first, filled with the accent color when on. macOS's own switch draws "on" in
/// gray unless its window belongs to the app in front, and the panel never makes Snow Squirrel the app in front (it opens
/// without taking focus from what you're using), so the system switch looks off when it's on, with no fill. Every
/// switch in the panel uses this one.
///
/// It is a button, so the keyboard reaches it as it reaches every other button in the panel: with keyboard navigation
/// on (System Settings, Keyboard), Tab moves to it and Space switches it. Off, its track has an edge in `Ink.tintEdge`,
/// 3:1 or more on the panel's cards in light and dark; on, the accent fill is its edge (4.7:1 or more). When the keyboard
/// is on it, a ring in the accent goes around the track. The row is at least 24 points tall, the smallest target the
/// brand allows, and the knob doesn't slide when Reduce Motion is on.
struct PanelSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    /// The button's own look: the row as drawn, with nothing dimmed while it's pressed, as before it was a button.
    struct Bare: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label }
    }

    struct Row: View {
        let configuration: Configuration
        @FocusState private var focused: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let on = configuration.isOn
            Button { configuration.isOn.toggle() } label: {
                HStack(alignment: .center, spacing: 10) {
                    configuration.label
                    Spacer(minLength: 8)
                    // circular ends: the default ends draw partly flat, and the off edge showed the flat part as a short
                    // line at each end
                    Capsule(style: .circular)
                        .fill(on ? Ink.accent : Color.primary.opacity(0.2))
                        .overlay { if !on { Capsule(style: .circular).strokeBorder(Ink.tintEdge, lineWidth: 1) } }
                        .frame(width: 32, height: 18)
                        .overlay(alignment: on ? .trailing : .leading) {
                            Circle().fill(Color.white).shadow(color: .black.opacity(0.25), radius: 0.5, y: 0.5).padding(2)
                        }
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: on)
                        // the keyboard's ring, in Cool blue as on every Mac, drawn here in place of the system's
                        .overlay { Capsule(style: .circular).strokeBorder(Ink.accent, lineWidth: 2).padding(-4).opacity(focused ? 1 : 0) }
                }
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(Bare())
            .focused($focused)
            .focusEffectDisabled()
            .accessibilityAddTraits(.isToggle)
            .accessibilityValue(on ? "On" : "Off")
        }
    }
}
