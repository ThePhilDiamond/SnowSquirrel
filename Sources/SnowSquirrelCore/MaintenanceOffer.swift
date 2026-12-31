import Foundation

/// The offer of a setup prompt to someone who uses Claude Code: Claude then checks this Mac for stuck work and full
/// storage. Everything the panel says about it is here, so that recommending something else changes this one place.
public enum MaintenanceOffer {
    /// Set by Hide card on the card.
    public static let dismissedKey = "maintenanceCardDismissed"

    /// Set when a first check has been seen, which puts the card away that once.
    public static let seenKey = "maintenanceChecksSeen"

    public static let title = "Let Claude watch for stuck work"
    public static let body = "Paste this prompt into a new Claude thread. Claude then checks for stuck work, runaway programs, and full storage."
    public static let note = "The prompt tells Claude to ask before it changes anything. Checks use some of your AI allowance."
    public static let failed = "The copy did not work. Press Read the prompt, then select the text."
    public static let settingTitle = "Claude checkup"
    public static let notSetUp = "Not set up. Paste the prompt into a new Claude thread, and Claude watches for stuck work."

    /// What Settings says under the checkup: whether Claude has checked, and when.
    public static func settingDetail(_ at: Date?, now: Date) -> String {
        at.map { checkedValue($0, now: now) + "." } ?? notSetUp
    }

    /// Whether Claude Code has been used here: it keeps a folder named .claude in the home folder. Only that the folder
    /// exists is looked at, never what is in it.
    public static func finds(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        var folder: ObjCBool = false
        return FileManager.default.fileExists(atPath: home.appendingPathComponent(".claude").path, isDirectory: &folder) && folder.boolValue
    }

    /// When Claude last wrote down a check, as the prompt has it do (a row in mac-maintenance/readings.csv for each).
    /// Only the file's date is read, never what is in it. Nil before the first check.
    public static func lastCheck(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Date? {
        let file = home.appendingPathComponent("mac-maintenance/readings.csv")
        return (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }

    /// The prompt asks for a full check once a day, so three days without one means it has stopped.
    public static func stale(_ at: Date, now: Date) -> Bool { now.timeIntervalSince(at) > 3 * 86400 }
    /// Stale, but not for so long that the person has plainly stopped them, or never scheduled any.
    public static func worthALook(_ at: Date, now: Date) -> Bool { stale(at, now: now) && now.timeIntervalSince(at) < 14 * 86400 }

    /// "Checked today", "Checked yesterday", "Last check 5 days ago".
    public static func checkedValue(_ at: Date, now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: at), to: calendar.startOfDay(for: now)).day ?? 0
        if stale(at, now: now) { return "Last check \(days) days ago" }
        return days <= 0 ? "Checked today" : days == 1 ? "Checked yesterday" : "Checked \(days) days ago"
    }

    public static let checking = "Claude is checking this Mac with the prompt."
    public static let stopped = "No check for a few days. If you scheduled them, ask that thread to set them up again, since a schedule can be lost when the Claude app restarts."

    /// The card waits while the welcome, What's new, or Whimsy's card is up, and never comes back once dismissed.
    public static func shows(found: Bool, dismissed: Bool, otherNews: Bool) -> Bool { found && !dismissed && !otherNews }

    public static let prompt = """
    You are the maintenance and governance thread for this Mac. Your job is to catch things that slow it down, fill its disk, or stall it, and to help me set rules so they do not recur.

    Keep your files in a folder called mac-maintenance in my home folder: rules.md (rules I have approved), incidents.md (what went wrong, the likely cause, and what fixed it), and readings.csv (one row per check).

    Safety rules, which come before everything else:
    1. Measure and report first. Delete, stop, or change nothing until I say yes to that specific item. Tell me what it is, its size, whether it can be rebuilt, and whether that can be undone.
    2. Never use sudo. If something needs it, give me the command to run myself and say what it does.
    3. Do not open my documents, mail, messages, photos, or other private folders, and do not read the contents of other AI conversations without asking. Names, sizes, and process details are enough for most checks. If macOS asks for permission during a check, skip that folder and tell me. A program's arguments can hold passwords or keys, so list programs by name, and never record or repeat arguments.
    4. Do not upload logs or file lists anywhere.
    5. Ask before installing anything or scheduling any job.

    First run: record a baseline (free space, swap, the largest folders you can read without extra permission, and what is running), then tell me the three things most worth attention. Ask what I run that is meant to be busy or large, so you do not flag it.

    Each check:
    - Disk: free space (df -H /System/Volumes/Data). Flag under 20 GB or under 10% free, or a drop of more than 5 GB since the last check.
    - Temporary files: the size of $TMPDIR (normal is under 2 GB; flag over 4 GB), and which tool is filling it.
    - Build and package files: large caches, old build folders, and half-written downloads or Git files. Flag any folder that grew more than 5 GB.
    - Memory: memory pressure (memory_pressure -Q), swap (sysctl vm.swapusage), and the largest programs (ps -axm -o pid,rss,etime,comm). Call it a possible memory leak only when one program's memory rises across at least three checks and does not fall.
    - Stuck and runaway work: look for programs that have used a lot of processor time for a long while with nobody using them, commands or test runs still going after 20 minutes, and AI threads with a command running and no activity for 30 minutes. Before calling a job stuck, check whether it is still moving (its log's last write, and ps -o pid,etime,time,comm -p followed by its process number); slow is not stuck. If I name a project and allow it, read only the last entries of that project's AI thread records to see what each was waiting on.
    - Leftovers: what tools leave in $TMPDIR, without macOS's own folders, and half-written Git files (tmp_pack_* in a project's .git folder, over 1 GB in all). Check that no Git command is running before suggesting they be cleared.
    - Downloads: anything downloading with no limit or repeating itself (model downloads, package installs, sync, updates). nettop -P -L 2 prints two samples of running totals; a program whose total rises between them is receiving data.

    How to report: say "Nothing needs attention" in one line when that is so. Otherwise give, for each item: what it is, the evidence, the likely cause (and say when you are not sure), what I can do, and what happens if I leave it. Mention each problem once until it changes. Follow up every warning before moving on; a large reading you noticed and ignored is a failure.

    Governance: when something happens twice, propose a short rule for rules.md, such as ask me to clear build folders when a task finishes, at most two builds run at once, or downloads over 5 GB need my yes. A rule applies only after I approve it, and it never takes the place of my yes to deleting or stopping a particular item. Never clear files belonging to work that is still open.

    Schedule: offer two checks and set up only what I approve. A quick check for stuck and runaway work every 15 minutes while I am working, and a full check once a day. The quick check says one line when nothing is stuck. Never stop a program that another thread or I started without my yes.

    Limits: you can only check while this app is running, so you are not a continuous monitor. More frequent checks use more of my AI allowance. A scheduled check can be lost when the app restarts or expire after some weeks, so tell me if one has stopped.
    """
}
