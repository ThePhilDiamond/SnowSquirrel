/// The two ways to make room, shown as tabs where a card offers "Make room in storage": macOS's own Storage settings,
/// where the person picks through their files, and the Cleaner, part of Pro. The words live here so checks can read them.
public enum StorageChoice {
    public enum Tab: String, CaseIterable, Sendable {
        case macOS, cleaner
        public var title: String { self == .macOS ? "Review in macOS" : "Cleaner" }
    }

    /// Whether this option is shown as the tabs.
    public static func applies(to fix: Fix) -> Bool { fix.id == MemoryAdvice.freeDisk.id }

    /// With Pro the Cleaner comes first; without it, the free way does. The first is the one open to start with.
    /// Where the Cleaner has looked and has under a gigabyte to offer, it does not lead either.
    public static func tabs(pro: Bool, found: UInt64? = nil) -> [Tab] {
        pro && (found ?? .max) >= 1_000_000_000 ? [.cleaner, .macOS] : [.macOS, .cleaner]
    }

    public static func lead(_ tab: Tab) -> String {
        tab == .macOS ? "You pick through your files yourself:" : "The Cleaner does the looking for you, including in folders macOS hides:"
    }

    public static func points(_ tab: Tab) -> [String] {
        switch tab {
        case .macOS:
            return ["Storage shows how much each type of file takes, and some types open to a list you can sort by size.",
                    "It does not say which files are safe to delete.",
                    "It cannot open System Data, where caches and logs are counted."]
        case .cleaner:
            return ["What deleted apps left behind, such as helpers, caches, and saved windows",
                    "Old logs, and files that apps rebuild, such as Xcode\u{2019}s and Chrome\u{2019}s caches",
                    "Identical copies of files, in a folder you choose"]
        }
    }

    public static let whyItMatters = "Why it matters: guessing can break an app. Each find says what it is, what the Cleaner is unsure of is left unticked, and everything goes to the Trash, so you can put it back."
    /// The link under the Pro tab for someone without Pro; it opens Edition.current.proPage.
    public static let proLink = "Upgrade to Pro"
    public static let withoutPro = "How much it finds depends on your Mac. Review in macOS is free."

    /// What the Cleaner found on this Mac; nil when it hasn't looked or found nothing worth saying.
    public static func found(_ bytes: UInt64?) -> String? {
        guard let bytes, bytes >= 100_000_000 else { return nil }
        return "Found on this Mac: \(MemoryAdvice.diskGB(bytes))."
    }
}
