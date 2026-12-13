import Foundation

/// Installed apps by bundle identifier, used to tie caches and Library files to their app.
public struct InstalledApps: Sendable {
    var byIdentifier: [String: String] = [:]
    /// Every app folder was read, so a missing identifier really means the app is gone.
    public var complete = false

    public init() {}

    /// The app bundle path for a bundle identifier or a folder named after one.
    public func path(for identifier: String) -> String? { byIdentifier[identifier.lowercased()] }
}

/// An app found in /Applications or ~/Applications, with its own files in the Library.
public struct InstalledApp: Identifiable, Sendable {
    public var id: UUID { bundle.id }
    public let bundle: CleanupTarget
    public let identifier: String?
    public let version: String?
    public var related: [CleanupTarget]
    public var totalBytes: Int64 { related.reduce(bundle.bytes) { $0 + $1.bytes } }

    public init(bundle: CleanupTarget, identifier: String?, version: String?, related: [CleanupTarget]) {
        self.bundle = bundle
        self.identifier = identifier
        self.version = version
        self.related = related
    }
}

public struct AppScan: Sendable {
    public var apps: ScanSection<InstalledApp>
    /// Caches left behind by apps that are no longer installed.
    public var leftovers: [CleanupTarget]
    public var installed: InstalledApps
}

extension DiskScanner {
    static let maxApps = 2_000
    static let relatedFolders: [(folder: String, kind: ItemKind, suffix: String)] = [
        ("Caches", .cache, ""), ("Logs", .log, ""), ("Preferences", .preference, ".plist"),
        ("Saved Application State", .state, ".savedState"), ("HTTPStorages", .web, ""), ("WebKit", .web, ""),
        ("Application Support", .support, ""), ("Containers", .container, ""), ("Application Scripts", .script, ""),
    ]
    /// Vendor-documented support folders. The marker tells a real profile from a folder that only shares the name.
    static let namedProfiles: [String: (directory: String, marker: String, markerIsFile: Bool)] = [
        "com.microsoft.vscode": ("Code", "User", false),
        "com.google.chrome": ("Google/Chrome", "Local State", true),
        "org.chromium.chromium": ("Chromium", "Local State", true),
    ]

    /// Only reads Info.plists, for tagging caches with their app during a junk-only scan.
    public func installedApps(activity: ScanActivity? = nil) throws -> InstalledApps {
        try listApps(Walker(budget: ScanBudget(activity: activity))).installed
    }

    private struct Found {
        let entry: Entry
        let root: Boundary
        let info: BundleInfo
    }

    private func listApps(_ walker: Walker) throws -> (found: [Found], installed: InstalledApps) {
        var found: [Found] = []
        var counts: [String: Int] = [:]
        var unknownOwner = false
        let roots = [Boundary(pinning: systemApps), home.child(home.path + "/Applications")].compactMap { $0 }
        for root in roots {
            try walker.walk(root, include: Self.isVisible, descend: { Self.pathExtension($0.name).isEmpty }) { entry, _ in
                guard entry.identity.isDirectory, Self.pathExtension(entry.name) == "app" else { return }
                guard found.count < Self.maxApps else {
                    walker.budget.limited = true
                    return
                }
                let info = BundleInfo.read(app: entry.path, in: root)
                if let id = info.identifier?.lowercased() { counts[id, default: 0] += 1 } else { unknownOwner = true }
                found.append(Found(entry: entry, root: root, info: info))
            }
        }
        var installed = InstalledApps()
        for app in found {
            guard let id = app.info.identifier?.lowercased(), counts[id] == 1 else { continue }
            installed.byIdentifier[id] = app.entry.path
        }
        installed.complete = !walker.budget.limited && walker.budget.skipped == 0 && !unknownOwner
        return (found, installed)
    }

    /// Installed apps with their sizes and Library files, plus caches of apps that are gone.
    public func apps(activity: ScanActivity? = nil) throws -> AppScan {
        let budget = ScanBudget(activity: activity)
        let walker = Walker(budget: budget)
        try activity?.stage("Finding apps")
        let (found, installed) = try listApps(walker)

        var roots: [String: Boundary] = [:]
        for (folder, _, _) in Self.relatedFolders {
            roots[folder] = library(folder, walker)
        }

        try activity?.stage("Matching apps with Library files")
        var apps: [InstalledApp] = []
        for app in found {
            try Task.checkCancellation()
            let id = app.info.identifier
            let key = id?.lowercased()
            if key == Self.ownBundleIdentifier || app.entry.name == "Airy.app" { continue }
            // Apps that ship with macOS are protected by the system and cannot be removed, so they are not offered.
            if app.entry.identity.isSystemProtected { continue }
            let bytes = try walker.bytes(of: app.entry)
            let bundle = target(app.entry, in: app.root, kind: .app, bytes: bytes, ownerApp: app.entry.path)
            var related: [CleanupTarget] = []
            // Library files are matched by exact identifier, and only for an identifier no other found app shares.
            if let id, let key, !key.hasPrefix("com.apple."), installed.path(for: key) == app.entry.path {
                related = try relatedFiles(id: id, app: app.entry.path, roots: roots, walker)
            }
            apps.append(InstalledApp(bundle: bundle, identifier: id, version: app.info.version, related: related))
        }
        apps.sort { CleanupTarget.biggestFirst($0.bundle, $1.bundle) }

        var leftovers = LargestItems()
        if let caches = roots["Caches"], installed.complete {
            try activity?.stage("Finding leftovers of removed apps")
            var families = Set<String>()
            for id in installed.byIdentifier.keys {
                var parts = id.split(separator: ".")
                while parts.count > 2 {
                    parts.removeLast()
                    families.insert(parts.joined(separator: "."))
                }
            }
            for entry in try walker.children(of: caches, include: Self.isVisible) {
                let id = entry.name.lowercased()
                guard BundleInfo.isBundleIdentifier(id, minimumParts: 3), !id.hasPrefix("com.apple."),
                      id != Self.ownBundleIdentifier, installed.path(for: id) == nil, !families.contains(id)
                else { continue }
                var parts = id.split(separator: ".")
                var belongsToInstalledApp = false
                while parts.count > 1, !belongsToInstalledApp {
                    parts.removeLast()
                    belongsToInstalledApp = installed.path(for: parts.joined(separator: ".")) != nil
                }
                guard !belongsToInstalledApp else { continue }
                let bytes = try walker.bytes(of: entry)
                if bytes > 0 { leftovers.add(target(entry, in: caches, kind: .cache, bytes: bytes)) }
            }
        }
        let leftoverItems = leftovers.finish()
        return AppScan(apps: ScanSection(items: apps, budget: budget, limited: budget.limited || leftovers.limited),
                       leftovers: leftoverItems, installed: installed)
    }

    private func relatedFiles(id: String, app: String, roots: [String: Boundary], _ walker: Walker) throws -> [CleanupTarget] {
        var related: [CleanupTarget] = []
        for (folder, kind, suffix) in Self.relatedFolders {
            guard let root = roots[folder] else { continue }
            let name = id + suffix
            let path = root.path + "/" + name
            guard let identity = root.inspect(path), identity.isDirectory || identity.isRegularFile else { continue }
            if kind == .preference, !identity.isRegularFile { continue }
            if kind == .state, !identity.isDirectory { continue }
            let entry = Entry(path: path, name: name, identity: identity)
            related.append(target(entry, in: root, kind: kind, bytes: try walker.bytes(of: entry), ownerApp: app))
        }
        if let profile = Self.namedProfiles[id.lowercased()], let support = roots["Application Support"] {
            let path = support.path + "/" + profile.directory
            let marker = support.inspect(path + "/" + profile.marker)
            let matches = profile.markerIsFile ? marker?.isRegularFile == true : marker?.isDirectory == true
            if matches, let identity = support.inspect(path), identity.isDirectory {
                let entry = Entry(path: path, name: (path as NSString).lastPathComponent, identity: identity)
                related.append(target(entry, in: support, kind: .support, bytes: try walker.bytes(of: entry), ownerApp: app))
            }
        }
        return related
    }
}
