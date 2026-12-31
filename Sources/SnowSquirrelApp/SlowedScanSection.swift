import SnowSquirrelCore
import SwiftUI

/// Programs: a check, on request, for programs running slowed that Snow Squirrel has no record of slowing. It
/// changes nothing until Undo is pressed on one, and says "slowed by something", never "slowed by Snow Squirrel" (the words
/// are SlowedScan's). Nothing is kept: the list is the last check's, and is dropped when the page closes.
struct SlowedScanSection: View {
    let watcher: Watcher
    @State private var found: [SlowedScan.Found]? = SlowedScanSection.sample
    @State private var checkedAt: Date? = SlowedScanSection.sample == nil ? nil : Date()
    @State private var failed: [pid_t: String] = [:]
    @State private var showingMacOS = false
    @State private var showingPages = false

    /// Made-up programs for a screenshot that asks for them (COOLHEAD_SNAPSHOT_SLOWED).
    static var sample: [SlowedScan.Found]? {
        guard Snapshot.env["COOLHEAD_SNAPSHOT"] != nil, Snapshot.env["COOLHEAD_SNAPSHOT_SLOWED"] != nil else { return nil }
        func made(_ n: Int, _ name: String, app: String? = nil, page: Bool = false, macOS: Bool = false) -> [SlowedScan.Found] {
            (0..<n).map { SlowedScan.Found(pid: pid_t(90000 + name.count * 100 + $0), start: 0, name: name, macOS: macOS, app: app, ownPage: page) }
        }
        return made(11, "Google Chrome Helper", app: "Google Chrome", page: true) + made(1, "Claude Helper", app: "Claude", page: true)
            + made(2, "Python") + made(4, "NewsTodayIntents", macOS: true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline).font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(found == nil ? SlowedScan.before : checkedWords + (found?.isEmpty == true ? " " + SlowedScan.noneDetail : ""))
                        .font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button(found == nil ? "Check" : "Check again") { check() }
                    .controlSize(.small).panelButton().fixedSize()
            }
            // the rule is the same for every program in the list, so it is said once
            if !(found ?? []).isEmpty {
                Text(SlowedScan.detail).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(SlowedScan.grouped(yours), id: \.name) { row($0.name, $0.members, title: SlowedScan.groupTitle($0.name, $0.members.count)) }
            if !ownPages.isEmpty {
                Divider()
                fold(SlowedScan.ownPagesLine(ownPages.count), what: "the apps' background pages", showing: $showingPages)
                if showingPages {
                    ForEach(SlowedScan.grouped(ownPages), id: \.name) { row($0.name, $0.members, title: "\($0.name): \(SlowedScan.pages($0.members.count))") }
                }
            }
            if !theirs.isEmpty {
                Divider()
                fold(SlowedScan.macOSLine(theirs.count), what: "the parts of macOS", showing: $showingMacOS)
                if showingMacOS {
                    ForEach(SlowedScan.grouped(theirs), id: \.name) { row($0.name, $0.members, title: SlowedScan.groupTitle($0.name, $0.members.count)) }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var yours: [SlowedScan.Found] { (found ?? []).filter { !$0.macOS && !$0.ownPage } }
    private var ownPages: [SlowedScan.Found] { (found ?? []).filter { !$0.macOS && $0.ownPage } }
    private var theirs: [SlowedScan.Found] { (found ?? []).filter { $0.macOS } }

    private var headline: String {
        guard let found else { return "Check for slowed programs" }
        if found.isEmpty { return SlowedScan.none }
        return yours.isEmpty ? SlowedScan.onlyMacOS : "Check for slowed programs"
    }

    private func fold(_ words: String, what: String, showing: Binding<Bool>) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(words).font(.caption).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(showing.wrappedValue ? "Hide" : "Show") { showing.wrappedValue.toggle() }.controlSize(.small).panelButton().fixedSize()
                .accessibilityLabel(showing.wrappedValue ? "Hide \(what)" : "Show \(what)")
        }
    }

    /// One line for a name, however many processes it has; its Undo sets all of them back.
    @ViewBuilder private func row(_ name: String, _ members: [SlowedScan.Found], title: String) -> some View {
        Divider()
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "gauge.with.dots.needle.33percent").frame(width: 18).accessibilityHidden(true)
                Text(title).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button(members.count == 1 ? "Undo" : "Undo all") { members.forEach(undo) }.controlSize(.small).panelButton().fixedSize()
                    .accessibilityLabel("Undo, \(name)")
            }
            if let why = members.compactMap({ failed[$0.pid] }).first {
                Text(why).font(.caption).foregroundStyle(Ink.warnText).fixedSize(horizontal: false, vertical: true).padding(.leading, 26)
            }
        }
    }

    private var checkedWords: String {
        guard let at = checkedAt else { return "" }
        return "Checked at \(Self.clock.string(from: at))."
    }

    /// 8:45am, 2pm style (a cached formatter, in a fixed locale so the words don't change with the Mac's region).
    private static let clock: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "h:mma"; f.amSymbol = "am"; f.pmSymbol = "pm"
        return f
    }()

    /// What VoiceOver says as a result arrives, since a press changes the page without moving the focus.
    private func say(_ words: String) { AccessibilityNotification.Announcement(words).post() }

    private func check() {
        failed = [:]
        let list = watcher.slowedBySomething()
        found = list
        checkedAt = Date()
        showingMacOS = false
        showingPages = false
        say(list.isEmpty ? SlowedScan.none : "\(list.count) \(list.count == 1 ? "program is" : "programs are") running slowed by something: " + list.map(\.name).joined(separator: ", "))
    }

    private func undo(_ f: SlowedScan.Found) {
        switch watcher.undoSlowedBySomething(f) {
        case .failed(let why):
            failed[f.pid] = "That did not work: \(why)."
            say("That did not work for \(f.name): \(why).")
        case .gone:
            found?.removeAll { $0.pid == f.pid }       // it had ended, or another program has its number
            say("\(f.name) had already ended, so nothing changed.")
        case .done:
            found?.removeAll { $0.pid == f.pid }
            say("\(f.name) is back to full speed.")
        }
    }
}
