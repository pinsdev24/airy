import Foundation

/// Everything the latest scans found. The UI shows it and sends back IDs; cleanup resolves them here.
public struct ScanReport: Sendable {
    public var junk: ScanSection<CleanupTarget>?
    public var large: ScanSection<CleanupTarget>?
    public var largeFolder: String?
    public var duplicates: ScanSection<DuplicateGroup>?
    public var duplicateFolder: String?
    public var apps: ScanSection<InstalledApp>?
    /// Caches of apps that are no longer installed.
    public var leftovers: [CleanupTarget] = []
    /// What fills the disk. Read-only.
    public var spaceMap: SpaceNode?

    public init() {}

    /// Every item that can be chosen for cleanup, by ID.
    public var targets: [UUID: CleanupTarget] {
        var all: [CleanupTarget] = leftovers
        all += junk?.items ?? []
        all += large?.items ?? []
        all += duplicates?.items.flatMap(\.copies) ?? []
        all += apps?.items.flatMap { [$0.bundle] + $0.related } ?? []
        return Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Junk from the junk scan, without the caches that are also listed as leftovers of removed apps.
    public var junkWithoutLeftovers: [CleanupTarget] {
        let leftoverPaths = Set(leftovers.map(\.path))
        return (junk?.items ?? []).filter { !leftoverPaths.contains($0.path) }
    }

    /// Junk and leftovers together, each path once, so all of it can be chosen in one cleanup.
    public var junkItems: [CleanupTarget] { junkWithoutLeftovers + leftovers }

    /// App bundles by path, so cleanup can check an owner app is unchanged.
    public var appBundles: [String: VerifiedFile] {
        Dictionary((apps?.items ?? []).map { ($0.bundle.path, $0.bundle.file) }, uniquingKeysWith: { first, _ in first })
    }

    /// Drops everything at or inside these paths, after they moved or turned out to have changed.
    public mutating func forget(_ paths: Set<String>) {
        guard !paths.isEmpty else { return }
        let keep = { (target: CleanupTarget) in !paths.contains(target.path) && !PathSafety.hasAncestor(in: paths, target.path) }
        leftovers = leftovers.filter(keep)
        if var section = junk {
            section.items = section.items.filter(keep)
            junk = section
        }
        if var section = large {
            section.items = section.items.filter(keep)
            large = section
        }
        if var section = duplicates {
            section.items = section.items.filter { keep($0.keeper) }.compactMap { group -> DuplicateGroup? in
                var group = group
                group.copies = group.copies.filter(keep)
                return group.copies.isEmpty ? nil : group
            }
            duplicates = section
        }
        if var section = apps {
            section.items = section.items.filter { keep($0.bundle) }.map { app -> InstalledApp in
                var app = app
                app.related = app.related.filter(keep)
                return app
            }
            apps = section
        }
    }
}

extension DiskScanner {
    /// The one-button scan: apps and their leftovers, junk tagged with owner apps,
    /// large files across the home folder, and duplicates in Downloads.
    public func smartScan(activity: ScanActivity? = nil) throws -> ScanReport {
        var report = ScanReport()
        activity?.begin(step: 0)
        let appScan = try apps(activity: activity)
        report.apps = appScan.apps
        report.leftovers = appScan.leftovers
        activity?.begin(step: 1)
        report.junk = try junk(apps: appScan.installed, activity: activity)
        activity?.begin(step: 2)
        report.large = try largeFiles(in: home.path, activity: activity)
        report.largeFolder = home.path
        let downloads = home.path + "/Downloads"
        activity?.begin(step: 3)
        if home.child(downloads) != nil {
            report.duplicates = try duplicates(in: downloads, activity: activity)
            report.duplicateFolder = downloads
        }
        return report
    }
}
