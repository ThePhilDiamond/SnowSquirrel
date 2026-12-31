import AppKit
import SwiftUI
import SnowSquirrelCore

/// Offers MaintenanceOffer's prompt to someone who uses Claude Code, under the monitoring list.
struct MaintenanceCard: View {
    let done: () -> Void
    @State private var copied = false
    @State private var failed = false
    @State private var reading = Snapshot.env["COOLHEAD_SNAPSHOT_MAINTENANCE"] == "read"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "checklist").font(.title3).foregroundStyle(Ink.accent).accessibilityHidden(true)
                Text(MaintenanceOffer.title).font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
            }
            Text(MaintenanceOffer.body)
                .font(.callout).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            Text(MaintenanceOffer.note)
                .font(.callout).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            if reading {
                ScrollView {
                    Text(MaintenanceOffer.prompt)
                        .font(.caption).foregroundStyle(Ink.text).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
                .frame(height: 200)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Ink.edge, lineWidth: 1))
            }
            if failed {
                Text(MaintenanceOffer.failed).font(.callout).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button(copied ? "Copied" : "Copy prompt") {
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(MaintenanceOffer.prompt, forType: .string)
                    failed = !copied
                    AccessibilityNotification.Announcement(copied ? "Copied" : MaintenanceOffer.failed).post()
                }
                .panelButton(prominent: true).controlSize(.small)
                Button("Hide card", action: done).panelButton(prominent: false).controlSize(.small)
                Button(reading ? "Hide the prompt" : "Read the prompt") { reading.toggle() }
                    .buttonStyle(.link).font(.callout)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.edge, lineWidth: 1))
    }
}

extension MaintenanceOffer {
    /// Whether the panel and Settings offer it: never in a screenshot unless it asks (COOLHEAD_SNAPSHOT_MAINTENANCE),
    /// so a screenshot says nothing of what this Mac has.
    static var offered: Bool {
        if Snapshot.env["COOLHEAD_SNAPSHOT"] != nil { return Snapshot.env["COOLHEAD_SNAPSHOT_MAINTENANCE"] != nil }
        return finds()
    }
}

/// The checkup in Settings: when Claude last checked, and the prompt to copy. Nothing to switch on or off.
struct CheckupRow: View {
    @State private var copied = false
    @State private var failed = false

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(MaintenanceOffer.settingTitle)
                Text(MaintenanceOffer.settingDetail(PanelView.sampleSnapshot ? nil : MaintenanceOffer.lastCheck(), now: Date()))
                    .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(failed ? "Try again" : copied ? "Copied" : "Copy prompt") {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(MaintenanceOffer.prompt, forType: .string)
                failed = !copied
                AccessibilityNotification.Announcement(copied ? "Copied" : "The copy did not work.").post()
            }
            .panelButton().controlSize(.small).fixedSize()
            .accessibilityLabel(failed ? "Try copying the Claude checkup prompt again" : copied ? "Copied" : "Copy the Claude checkup prompt")
        }
        .padding(.vertical, 2)
    }
}
