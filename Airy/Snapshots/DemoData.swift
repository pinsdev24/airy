#if DEBUG
// Screenshot mode exists in debug builds only (see AiryApp).
import CleanerKit
import Foundation

/// Sample results for design screenshots.
///
/// Builds a throwaway home folder in the temporary folder with tiny real files, so every item is a real,
/// verified file, then labels them with realistic sizes. Apps come from /Applications when there are any,
/// for their real icons. Nothing outside the throwaway folder is ever written.
struct DemoData {
    let home: String
    let storage: AppModel.Storage
    let history: [CleanupHistory.Entry]
    let report: ScanReport
    let spaceMap: SpaceNode

    private static let gb: Double = 1_000_000_000
    private static let mb: Double = 1_000_000

    static func make() -> DemoData? {
        let base = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AiryDemo-\(UUID().uuidString)/Demo User")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        guard let home = PathSafety.realPath(base.path), let boundary = Boundary(pinning: home) else { return nil }
        let maker = Maker(home: home, boundary: boundary)

        // Apps, with their Library files.
        let apps = maker.apps()
        var appCaches: [CleanupTarget] = []
        var installed: [InstalledApp] = []
        for (index, app) in apps.enumerated() {
            let id = app.identifier ?? "com.example.\(app.name.lowercased())"
            let scale = Double((index * 37) % 11 + 3) / 10
            var related: [CleanupTarget] = []
            related += maker.item("Library/Preferences/\(id).plist", 0.04 * mb * scale, .preference)
            related += maker.item("Library/Application Support/\(app.name)", 0.9 * gb * scale, .support, directory: true)
            related += maker.item("Library/Saved Application State/\(id).savedState", 0.2 * mb * scale, .state, directory: true)
            related += maker.item("Library/HTTPStorages/\(id)", 3 * mb * scale, .web, directory: true)
            if index % 2 == 0 {
                related += maker.item("Library/Containers/\(id)", 0.6 * gb * scale, .container, directory: true)
            }
            let cache = maker.item("Library/Caches/\(id)", 0.8 * gb * scale, .cache, directory: true, owner: app.path)
            related += cache
            appCaches += cache
            if let bundle = app.target(bytes: Int64(app.bytes)) {
                installed.append(InstalledApp(bundle: bundle, identifier: app.identifier, version: app.version, related: related))
            }
        }

        // Junk.
        var junk = appCaches
        junk += maker.item("Library/Caches/Homebrew", 2.1 * gb, .cache, directory: true)
        junk += maker.item("Library/Caches/pip", 0.64 * gb, .cache, directory: true)
        junk += maker.item("Library/Caches/com.apple.Music", 0.31 * gb, .cache, directory: true)
        junk += maker.item(".npm/_cacache", 1.3 * gb, .cache, directory: true, name: "npm cache")
        junk += maker.item("Library/Logs/DiagnosticReports/Xcode-2026-10-02-101523.ips", 2.1 * mb, .log, days: 69)
        junk += maker.item("Library/Logs/DiagnosticReports/Docker-2026-09-14-083011.ips", 1.4 * mb, .log, days: 87)
        junk += maker.item("Library/Logs/JetBrains/IntelliJIdea2025.2/idea.log.3", 48 * mb, .log, days: 41)
        junk += maker.item("Library/Logs/zoom.us/zoom_stdout_stderr.log", 12 * mb, .log, days: 120)
        junk += maker.item("Library/Developer/Xcode/DerivedData/Airy-dkqzbnwhx/Build", 4.2 * gb, .build,
                           directory: true, name: "Airy build data")
        junk += maker.item("Library/Developer/Xcode/DerivedData/Weather-fhwwjelq/Build", 1.8 * gb, .build,
                           directory: true, name: "Weather build data")
        junk += maker.item("Library/Developer/Xcode/DerivedData/Sandbox-bmaxyzqt/Build", 0.76 * gb, .build,
                           directory: true, name: "Sandbox build data")
        var leftovers: [CleanupTarget] = []
        leftovers += maker.item("Library/Caches/com.bohemiancoding.sketch3", 1.1 * gb, .cache, directory: true)
        leftovers += maker.item("Library/Caches/com.evernote.Evernote", 0.48 * gb, .cache, directory: true)
        leftovers += maker.item("Library/Caches/us.zoom.xos", 0.22 * gb, .cache, directory: true)

        // Large files across the home folder.
        var large: [CleanupTarget] = []
        large += maker.item("Movies/Family trip, Lisbon.mov", 8.4 * gb, .large, days: 220)
        large += maker.item("Movies/Screen Recording 2026-03-02 at 10.14.mov", 2.6 * gb, .large, days: 283)
        large += maker.item("Desktop/Product demo final v3.mp4", 1.4 * gb, .large, days: 31)
        large += maker.item("Documents/Archive/Photos 2019.zip", 6.1 * gb, .large, days: 702)
        large += maker.item("Downloads/Xcode_16.2.xip", 3.2 * gb, .large, days: 96)
        large += maker.item("Virtual Machines/Ubuntu 24.04.utm", 12.8 * gb, .large, days: 150, directory: true)
        large += maker.item("Downloads/ubuntu-24.04-desktop-arm64.iso", 3.0 * gb, .large, days: 151)
        large += maker.item("Documents/Projects/dataset-2024.csv", 0.74 * gb, .large, days: 400)
        large += maker.item("Downloads/Docker.dmg", 1.1 * gb, .installer, days: 64)
        large += maker.item("Downloads/Figma-125.4.dmg", 0.42 * gb, .installer, days: 41)
        large += maker.item("Downloads/zoomusInstallerFull.pkg", 0.18 * gb, .installer, days: 92)

        // Duplicates in Downloads.
        var groups: [DuplicateGroup] = []
        func group(_ paths: [String], _ bytes: Double, days: Double) {
            let files = paths.flatMap { maker.item("Downloads/" + $0, bytes, .duplicate, days: days) }
            guard let keeper = files.first, files.count > 1 else { return }
            groups.append(DuplicateGroup(keeper: keeper, copies: Array(files.dropFirst())))
        }
        group(["Wedding playlist.zip", "Old Mac/Wedding playlist.zip"], 860 * mb, days: 300)
        group(["Onboarding deck.key", "Onboarding deck copy.key"], 212 * mb, days: 45)
        group(["Reports/Annual report 2025.pdf", "Annual report 2025.pdf", "Annual report 2025 (1).pdf"], 38 * mb, days: 20)
        group(["node-v22.11.0.pkg", "node-v22.11.0 (1).pkg", "node-v22.11.0 (2).pkg"], 92 * mb, days: 70)
        group(["IMG_2041.HEIC", "AirDrop/IMG_2041.HEIC"], 4.2 * mb, days: 12)

        var report = ScanReport()
        let scanned = Date().addingTimeInterval(-90)
        report.junk = ScanSection(items: junk, scannedAt: scanned)
        report.leftovers = leftovers
        report.large = ScanSection(items: large, scannedAt: scanned)
        report.largeFolder = home
        report.duplicates = ScanSection(items: groups, scannedAt: scanned)
        report.duplicateFolder = home + "/Downloads"
        report.apps = ScanSection(items: installed, scannedAt: scanned)

        return DemoData(home: home,
                        storage: AppModel.Storage(total: 494_380_000_000, available: 121_400_000_000),
                        history: maker.history(),
                        report: report,
                        spaceMap: maker.spaceMap())
    }

    /// Creates the throwaway files and turns them into verified cleanup items.
    private struct Maker {
        let home: String
        let boundary: Boundary

        struct App {
            let path: String
            let name: String
            let identifier: String?
            let version: String?
            let bytes: Double

            func target(bytes: Int64) -> CleanupTarget? {
                let folder = (path as NSString).deletingLastPathComponent
                guard let root = Boundary(pinning: folder), let file = VerifiedFile(path: path, in: root) else { return nil }
                return CleanupTarget(file: file, name: name, kind: .app, bytes: bytes, ownerApp: path)
            }
        }

        /// Up to eight real apps from /Applications, or made-up ones in the throwaway folder.
        func apps() -> [App] {
            let sizes: [String: Double] = ["Xcode": 11.8, "Google Chrome": 1.4, "Microsoft Edge": 1.2, "Firefox": 0.42,
                                           "Visual Studio Code": 0.61, "Android Studio": 2.9, "Safari": 0.21]
            var found: [App] = []
            var seenNames = Set<String>()
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: "/Applications")) ?? []
            for entry in entries.sorted() where entry.hasSuffix(".app") && found.count < 8 {
                let path = "/Applications/" + entry
                guard let real = PathSafety.realPath(path), real == path else { continue }
                var name = (entry as NSString).deletingPathExtension
                if name.hasPrefix("Xcode") { name = "Xcode" }
                guard seenNames.insert(name).inserted else { continue }
                let info = Bundle(path: path)
                let version = info?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                let gigabytes = sizes[name] ?? Double(name.count % 7 + 2) / 10
                found.append(App(path: path, name: name, identifier: info?.bundleIdentifier, version: version,
                                 bytes: gigabytes * DemoData.gb))
            }
            if found.count >= 3 { return found }
            let madeUp: [(String, String, Double)] = [("Figma", "com.figma.Desktop", 0.52), ("Spotify", "com.spotify.client", 0.34),
                                                      ("Slack", "com.tinyspeck.slackmacgap", 0.47), ("Notion", "notion.id", 0.39)]
            for (name, identifier, gigabytes) in madeUp {
                let path = home + "/Applications/\(name).app"
                try? FileManager.default.createDirectory(atPath: path + "/Contents/MacOS", withIntermediateDirectories: true)
                found.append(App(path: path, name: name, identifier: identifier, version: "1.0", bytes: gigabytes * DemoData.gb))
            }
            return found
        }

        /// Makes a small file or folder at `relative` and returns it as an item of the given size.
        func item(_ relative: String, _ bytes: Double, _ kind: ItemKind, days: Double = 4, directory: Bool = false,
                  name: String? = nil, owner: String? = nil) -> [CleanupTarget] {
            let path = home + "/" + relative
            guard make(path, directory: directory), let file = VerifiedFile(path: path, in: boundary) else { return [] }
            return [CleanupTarget(file: file, name: name ?? (relative as NSString).lastPathComponent, kind: kind,
                                  bytes: Int64(bytes), modified: Date().addingTimeInterval(-days * 86_400), ownerApp: owner)]
        }

        @discardableResult
        func make(_ path: String, directory: Bool) -> Bool {
            let manager = FileManager.default
            if manager.fileExists(atPath: path) { return true }
            do {
                if directory {
                    try manager.createDirectory(atPath: path, withIntermediateDirectories: true)
                } else {
                    try manager.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                                withIntermediateDirectories: true)
                    try Data("Airy demo".utf8).write(to: URL(fileURLWithPath: path))
                }
                return true
            } catch {
                return false
            }
        }

        func history() -> [CleanupHistory.Entry] {
            let trash = home + "/.Trash"
            let rows: [(String, ItemKind, Double, String, Double, Bool)] = [
                ("com.spotify.client", .cache, 2.4 * DemoData.gb, "Library/Caches/com.spotify.client", 0.1, true),
                ("Airy build data", .build, 3.9 * DemoData.gb, "Library/Developer/Xcode/DerivedData/Airy-dkqzbnwhx/Build", 0.12, true),
                ("Homebrew", .cache, 1.6 * DemoData.gb, "Library/Caches/Homebrew", 0.13, true),
                ("idea.log.2", .log, 44 * DemoData.mb, "Library/Logs/JetBrains/IntelliJIdea2025.2/idea.log.2", 0.14, true),
                ("Sketch.app", .app, 0.61 * DemoData.gb, "Applications/Sketch.app", 1.2, true),
                ("com.bohemiancoding.sketch3.plist", .preference, 0.1 * DemoData.mb, "Library/Preferences/com.bohemiancoding.sketch3.plist", 1.2, true),
                ("macOS Sequoia installer.dmg", .installer, 14.2 * DemoData.gb, "Downloads/macOS Sequoia installer.dmg", 6.4, false),
                ("Keynote recording.mov", .large, 3.3 * DemoData.gb, "Movies/Keynote recording.mov", 6.5, false),
            ]
            return rows.map { row in
                let (name, kind, bytes, original, days, inTrash) = row
                var trashed: String?
                if inTrash {
                    trashed = trash + "/" + name
                    make(trashed!, directory: kind == .app || kind == .cache || kind == .build)
                }
                var entry = CleanupHistory.Entry(name: name, kind: kind, bytes: Int64(bytes),
                                                 originalPath: home + "/" + original, trashedPath: trashed)
                entry.date = Date().addingTimeInterval(-days * 86_400)
                return entry
            }
        }

        func spaceMap() -> SpaceNode {
            func node(_ relative: String, _ gigabytes: Double, file: Bool = false, _ children: [SpaceNode] = []) -> SpaceNode {
                let path = relative.isEmpty ? home : home + "/" + relative
                make(path, directory: !file)
                let bytes = Int64(gigabytes * DemoData.gb)
                let kept = children.reduce(0) { $0 + $1.bytes }
                return SpaceNode(path: path, name: relative.isEmpty ? "Demo User" : (relative as NSString).lastPathComponent,
                                 bytes: bytes, isDirectory: !file, children: children.sorted { $0.bytes > $1.bytes },
                                 otherBytes: max(0, bytes - kept), isTruncated: children.isEmpty && !file)
            }
            return node("", 214.6, [
                node("Library", 64.2, [
                    node("Library/Application Support", 21.7), node("Library/Containers", 18.4),
                    node("Library/Developer", 12.9), node("Library/Caches", 8.7), node("Library/Group Containers", 1.6),
                ]),
                node("Movies", 38.6, [
                    node("Movies/Final Cut Library.fcpbundle", 24.1),
                    node("Movies/Family trip, Lisbon.mov", 8.4, file: true),
                    node("Movies/Screen Recording 2026-03-02 at 10.14.mov", 2.6, file: true),
                ]),
                node("Pictures", 31.2, [
                    node("Pictures/Photos Library.photoslibrary", 29.8), node("Pictures/Screenshots", 1.4),
                ]),
                node("Documents", 27.4, [
                    node("Documents/Projects", 14.2), node("Documents/Archive", 9.6), node("Documents/Notes", 1.1),
                ]),
                node("Virtual Machines", 13.1, [node("Virtual Machines/Ubuntu 24.04.utm", 12.8)]),
                node("Downloads", 11.9, [
                    node("Downloads/Xcode_16.2.xip", 3.2, file: true), node("Downloads/ubuntu-24.04-desktop-arm64.iso", 3.0, file: true),
                    node("Downloads/Docker.dmg", 1.1, file: true),
                ]),
                node("Developer", 9.8, [node("Developer/web-app", 5.2), node("Developer/airy", 2.1)]),
                node("Music", 8.3, [node("Music/Music", 8.3)]),
                node("Desktop", 4.6),
                node(".docker", 3.4),
            ])
        }
    }
}
#endif
