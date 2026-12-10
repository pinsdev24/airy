import Foundation

/// Finds cleanup candidates inside the user's home folder.
///
/// Every method runs synchronously, checks for task cancellation as it goes, and only returns
/// items found inside a pinned boundary, so `Cleaner` can verify them again before moving them.
public struct DiskScanner: Sendable {
    public static let ownBundleIdentifier = "io.github.pinsdev24.airy"
    public static let largeFileMinimum: Int64 = 100_000_000
    public static let duplicateFileMinimum: Int64 = 1_000_000
    static let oldAge: TimeInterval = 30 * 86_400
    static let ownFolderNames: Set<String> = [ownBundleIdentifier, "airy"]
    static let installerExtensions: Set<String> = ["dmg", "pkg", "mpkg"]
    static let packageExtensions: Set<String> = [
        "app", "bundle", "framework", "plugin", "kext", "pkg", "rtfd", "pages", "numbers", "key",
        "photoslibrary", "photolibrary", "musiclibrary", "imovielibrary", "fcpbundle", "logicx", "band",
        "xcodeproj", "xcworkspace", "playground", "sparsebundle", "backupbundle", "vmwarevm", "pvm", "vmbundle",
    ]

    public let home: Boundary
    public let systemApps: String

    /// Pins the home folder. Fails if it is missing, is `/`, or is reached through a link.
    public init?(home: String = NSHomeDirectory(), systemApps: String = "/Applications") {
        guard let real = PathSafety.realPath(home), real != "/", let pinned = Boundary(pinning: real) else { return nil }
        self.home = pinned
        self.systemApps = systemApps
    }

    func library(_ folder: String, _ walker: Walker) -> Boundary? {
        home.child(home.path + "/Library/" + folder)
    }

    func target(_ entry: Entry, in boundary: Boundary, kind: ItemKind, bytes: Int64,
                name: String? = nil, ownerApp: String? = nil) -> CleanupTarget {
        let file = VerifiedFile(path: entry.path, boundary: boundary, identity: entry.identity)
        let shown = name ?? (kind == .app ? String(entry.name.dropLast(4)) : entry.name)
        return CleanupTarget(file: file, name: shown, kind: kind, bytes: bytes,
                             modified: entry.identity.modifiedDate, ownerApp: ownerApp)
    }

    static func isVisible(_ name: String) -> Bool { !name.hasPrefix(".") }

    static func pathExtension(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return name[name.index(after: dot)...].lowercased()
    }

    // MARK: - Junk

    /// User caches, old logs, Xcode build products and the npm cache.
    ///
    /// Caches whose folder is named after an installed app carry that app as their owner,
    /// so they are left alone while it runs.
    public func junk(apps: InstalledApps = InstalledApps(), activity: ScanActivity? = nil) throws -> ScanSection<CleanupTarget> {
        let budget = ScanBudget(activity: activity)
        let walker = Walker(budget: budget)
        var found = LargestItems()
        let cutoff = Date().addingTimeInterval(-Self.oldAge)

        if let caches = library("Caches", walker) {
            try activity?.stage("Measuring caches")
            for entry in try walker.children(of: caches, include: Self.isVisible)
            where !Self.ownFolderNames.contains(entry.name.lowercased()) {
                let bytes = try walker.bytes(of: entry)
                guard bytes > 0 else { continue }
                found.add(target(entry, in: caches, kind: .cache, bytes: bytes,
                                 ownerApp: apps.path(for: entry.name)))
            }
        }
        if let logs = library("Logs", walker) {
            try activity?.stage("Finding old logs")
            let include = { (name: String) in Self.isVisible(name) && !Self.ownFolderNames.contains(name.lowercased()) }
            try walker.walk(logs, include: include) { entry, _ in
                guard entry.identity.isRegularFile, Self.isLogName(entry.name),
                      entry.identity.modifiedDate <= cutoff else { return }
                found.add(target(entry, in: logs, kind: .log, bytes: entry.identity.allocatedBytes))
            }
        }
        if let derived = home.child(home.path + "/Library/Developer/Xcode/DerivedData") {
            try activity?.stage("Measuring Xcode build data")
            for project in try walker.children(of: derived, include: Self.isVisible) where project.identity.isDirectory {
                let buildPath = project.path + "/Build"
                guard let identity = derived.inspect(buildPath), identity.isDirectory else { continue }
                let entry = Entry(path: buildPath, name: "Build", identity: identity)
                let bytes = try walker.bytes(of: entry)
                let projectName = project.name.split(separator: "-").dropLast().joined(separator: "-")
                if bytes > 0 {
                    found.add(target(entry, in: derived, kind: .build, bytes: bytes,
                                     name: "\(projectName.isEmpty ? project.name : projectName) build data"))
                }
            }
        }
        if let npm = home.child(home.path + "/.npm"), let identity = npm.inspect(npm.path + "/_cacache"), identity.isDirectory {
            try activity?.stage("Measuring developer caches")
            let entry = Entry(path: npm.path + "/_cacache", name: "_cacache", identity: identity)
            let bytes = try walker.bytes(of: entry)
            if bytes > 0 { found.add(target(entry, in: npm, kind: .cache, bytes: bytes, name: "npm cache")) }
        }
        let items = found.finish()
        return ScanSection(items: items, budget: budget, limited: budget.limited || found.limited)
    }

    /// `.log`, `.log.1`, `.log.gz`, `.log.2.gz`, and crash or diagnostic reports.
    static func isLogName(_ name: String) -> Bool {
        var lower = name.lowercased()
        if lower.hasSuffix(".gz") { lower.removeLast(3) }
        for suffix in [".log", ".ips", ".crash", ".diag", ".hang", ".spin"] where lower.hasSuffix(suffix) { return true }
        guard let range = lower.range(of: ".log.", options: .backwards) else { return false }
        let tail = lower[range.upperBound...]
        return !tail.isEmpty && tail.allSatisfy(\.isNumber)
    }

    // MARK: - Personal folders

    /// A visible folder in the home folder, not inside Library, Applications or a package.
    public func isPersonalFolder(_ path: String) -> Bool {
        if path == home.path { return true }
        guard let parts = PathSafety.relativeComponents(from: home.path, to: path) else { return false }
        return parts.allSatisfy { Self.isVisible(String($0)) && !Self.packageExtensions.contains(Self.pathExtension(String($0))) }
            && !["library", "applications"].contains(parts[0].lowercased())
    }

    func personalFiles(in path: String, _ walker: Walker, visit: (Entry, Boundary) throws -> Void) throws {
        guard isPersonalFolder(path), let folder = path == home.path ? home : home.child(path) else { return }
        let descend = { (entry: Entry) -> Bool in
            !Self.packageExtensions.contains(Self.pathExtension(entry.name))
                && !(entry.path == home.path + "/" + entry.name && ["library", "applications"].contains(entry.name.lowercased()))
        }
        try walker.walk(folder, include: Self.isVisible, descend: descend) { entry, parent in
            guard entry.identity.isRegularFile, !entry.name.hasSuffix(".icloud") else { return }
            try visit(entry, parent)
        }
    }

    // MARK: - Large files

    /// Files of 100 MB or more, and installers older than 30 days, in a personal folder.
    public func largeFiles(in path: String, activity: ScanActivity? = nil) throws -> ScanSection<CleanupTarget> {
        let budget = ScanBudget(activity: activity)
        let walker = Walker(budget: budget)
        var found = LargestItems()
        let cutoff = Date().addingTimeInterval(-Self.oldAge)
        try activity?.stage("Finding large files and installers")
        try personalFiles(in: path, walker) { entry, parent in
            let bytes = entry.identity.allocatedBytes
            let installer = Self.installerExtensions.contains(Self.pathExtension(entry.name))
                && entry.identity.modifiedDate <= cutoff
            guard bytes > 0, bytes >= Self.largeFileMinimum || installer else { return }
            found.add(target(entry, in: parent, kind: installer ? .installer : .large, bytes: bytes))
        }
        let items = found.finish()
        return ScanSection(items: items, budget: budget, limited: budget.limited || found.limited)
    }
}

extension FileIdentity {
    public var modifiedDate: Date {
        Date(timeIntervalSince1970: TimeInterval(modified.seconds) + TimeInterval(modified.nanoseconds) / 1e9)
    }
}
