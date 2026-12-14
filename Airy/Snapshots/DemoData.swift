#if DEBUG
// Screenshot mode exists in debug builds only (see AiryApp).
import AppKit
import CleanerKit
import Foundation

/// Sample results for design screenshots.
///
/// Builds a throwaway home folder in the temporary folder with tiny real files, so every item is a real,
/// verified file, then labels them with realistic sizes. The apps are made-up samples with drawn icons, never
/// the apps installed on the Mac taking the pictures, and file names avoid real products other than Apple's own
/// and the developer tools Airy cleans for. Nothing outside the throwaway folder is ever written.
struct DemoData {
    let home: String
    let storage: AppModel.Storage
    let history: [CleanupHistory.Entry]
    let report: ScanReport
    let spaceMap: SpaceNode

    private static let gb: Double = 1_000_000_000
    private static let mb: Double = 1_000_000

    @MainActor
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
        junk += maker.item("Library/Logs/DiagnosticReports/Wavelet-2026-09-14-083011.ips", 1.4 * mb, .log, days: 87)
        junk += maker.item("Library/Logs/Codepine/codepine.log.3", 48 * mb, .log, days: 41)
        junk += maker.item("Library/Logs/Orbit Chat/orbit-chat.log", 12 * mb, .log, days: 120)
        junk += maker.item("Library/Developer/Xcode/DerivedData/Airy-dkqzbnwhx/Build", 4.2 * gb, .build,
                           directory: true, name: "Airy build data")
        junk += maker.item("Library/Developer/Xcode/DerivedData/Weather-fhwwjelq/Build", 1.8 * gb, .build,
                           directory: true, name: "Weather build data")
        junk += maker.item("Library/Developer/Xcode/DerivedData/Sandbox-bmaxyzqt/Build", 0.76 * gb, .build,
                           directory: true, name: "Sandbox build data")
        var leftovers: [CleanupTarget] = []
        leftovers += maker.item("Library/Caches/com.lumenframe.Lumenframe", 1.1 * gb, .cache, directory: true)
        leftovers += maker.item("Library/Caches/com.inkwell.Inkwell", 0.48 * gb, .cache, directory: true)
        leftovers += maker.item("Library/Caches/com.tidecast.Tidecast", 0.22 * gb, .cache, directory: true)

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
        large += maker.item("Downloads/Pixelfern-3.0.dmg", 1.1 * gb, .installer, days: 64)
        large += maker.item("Downloads/HarborMail-6.1.dmg", 0.42 * gb, .installer, days: 41)
        large += maker.item("Downloads/OrbitChatInstaller.pkg", 0.18 * gb, .installer, days: 92)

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

    /// A plain app icon for the sample apps: a rounded square in two colours with a white symbol.
    @MainActor
    private static func icon(symbol: String, top: NSColor, bottom: NSColor) -> NSImage? {
        let side = 512
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        // The macOS icon grid, at half size: an 824 pt square with 185 pt corners on a 1024 pt canvas.
        let tile = NSRect(x: 50, y: 56, width: 412, height: 412)
        let shape = NSBezierPath(roundedRect: tile, xRadius: 92, yRadius: 92)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
        shadow.shadowBlurRadius = 16
        shadow.shadowOffset = NSSize(width: 0, height: -8)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        bottom.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: top, ending: bottom)?.draw(in: shape, angle: -90)
        let configuration = NSImage.SymbolConfiguration(pointSize: 190, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) {
            let size = glyph.size
            glyph.draw(in: NSRect(x: tile.midX - size.width / 2, y: tile.midY - size.height / 2,
                                  width: size.width, height: size.height))
        }
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: side / 2, height: side / 2))
        image.addRepresentation(rep)
        return image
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

        /// Sample apps, made in the throwaway folder with drawn icons. Never the apps on the Mac taking the
        /// pictures: screenshots end up on the website, and what someone has installed is their business.
        @MainActor
        func apps() -> [App] {
            func rgb(_ red: Double, _ green: Double, _ blue: Double) -> NSColor {
                NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
            }
            let samples: [(name: String, identifier: String, version: String, gigabytes: Double, symbol: String,
                           top: NSColor, bottom: NSColor)] = [
                ("Codepine", "com.codepine.Codepine", "4.2", 3.1, "chevron.left.forwardslash.chevron.right",
                 rgb(0.27, 0.82, 0.68), rgb(0.04, 0.50, 0.46)),
                ("Pixelfern", "com.pixelfern.Pixelfern", "2.8.1", 1.6, "camera.aperture",
                 rgb(1.00, 0.56, 0.62), rgb(0.85, 0.22, 0.42)),
                ("Harbor Mail", "com.harbormail.HarborMail", "6.0", 0.62, "paperplane.fill",
                 rgb(0.42, 0.74, 1.00), rgb(0.11, 0.40, 0.90)),
                ("Wavelet", "com.wavelet.Wavelet", "3.4", 0.48, "waveform",
                 rgb(0.74, 0.56, 1.00), rgb(0.44, 0.24, 0.88)),
                ("Orbit Chat", "com.orbitchat.OrbitChat", "5.12", 0.39, "bubble.left.and.bubble.right.fill",
                 rgb(0.56, 0.62, 1.00), rgb(0.29, 0.32, 0.90)),
                ("Fieldmap", "com.fieldmap.Fieldmap", "2.0", 0.28, "map.fill",
                 rgb(0.52, 0.86, 0.46), rgb(0.16, 0.60, 0.30)),
                ("Quillnote", "com.quillnote.Quillnote", "1.9", 0.21, "pencil.line",
                 rgb(1.00, 0.81, 0.36), rgb(0.94, 0.53, 0.12)),
            ]
            return samples.map { sample in
                let path = home + "/Applications/\(sample.name).app"
                try? FileManager.default.createDirectory(atPath: path + "/Contents/MacOS", withIntermediateDirectories: true)
                if let icon = DemoData.icon(symbol: sample.symbol, top: sample.top, bottom: sample.bottom) {
                    NSWorkspace.shared.setIcon(icon, forFile: path, options: [])
                }
                return App(path: path, name: sample.name, identifier: sample.identifier, version: sample.version,
                           bytes: sample.gigabytes * DemoData.gb)
            }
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
                ("com.wavelet.Wavelet", .cache, 2.4 * DemoData.gb, "Library/Caches/com.wavelet.Wavelet", 0.1, true),
                ("Airy build data", .build, 3.9 * DemoData.gb, "Library/Developer/Xcode/DerivedData/Airy-dkqzbnwhx/Build", 0.12, true),
                ("Homebrew", .cache, 1.6 * DemoData.gb, "Library/Caches/Homebrew", 0.13, true),
                ("codepine.log.2", .log, 44 * DemoData.mb, "Library/Logs/Codepine/codepine.log.2", 0.14, true),
                ("Lumenframe.app", .app, 0.61 * DemoData.gb, "Applications/Lumenframe.app", 1.2, true),
                ("com.lumenframe.Lumenframe.plist", .preference, 0.1 * DemoData.mb, "Library/Preferences/com.lumenframe.Lumenframe.plist", 1.2, true),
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
                    node("Downloads/Pixelfern-3.0.dmg", 1.1, file: true),
                ]),
                node("Developer", 9.8, [node("Developer/web-app", 5.2), node("Developer/airy", 2.1)]),
                node("Music", 8.3, [node("Music/Music", 8.3)]),
                node("Desktop", 4.6),
                node(".cache", 3.4),
            ])
        }
    }
}
#endif
