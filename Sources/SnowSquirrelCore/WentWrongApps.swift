import Foundation

/// Which apps were in front around the time a person gave, to list those first under Which app? Read from macOS's own
/// power log only when they pick A problem with an app, through a connection that can read that one table and no other
/// (see SECURITY.md). Nothing from it is kept or sent.
extension WentWrong {
    static let frontTable = "PLApplicationAgent_EventForward_FrontmostApp"

    /// The bundle identifiers of the apps in front between `from` and `to`, the latest first, with the one already in
    /// front when that time began. macOS keeps a few days of this, so an older time gives none.
    static func inFront(_ db: Database, from: Date, to: Date) -> [String] {
        let a = from.timeIntervalSince1970, b = to.timeIntervalSince1970
        var out: [String] = []
        db.rows("SELECT BundleID FROM \(frontTable) WHERE (timestamp >= \(a) AND timestamp <= \(b)) "
                + "OR timestamp = (SELECT max(timestamp) FROM \(frontTable) WHERE timestamp < \(a) AND timestamp > \(a - 3600)) "
                + "GROUP BY BundleID ORDER BY max(timestamp) DESC") { r in
            if let id = r.text(0), !id.isEmpty { out.append(id) }
        }
        return out
    }

    /// The same, from this Mac's power log.
    public static func appsInFront(_ r: Report) -> [String] {
        guard r.problem == .app, let db = Database(path: PowerHistory.folder + "/CurrentPowerlog.PLSQL", may: [frontTable]) else { return [] }
        let w = window(r)
        return inFront(db, from: w.from, to: w.to)
    }
}
