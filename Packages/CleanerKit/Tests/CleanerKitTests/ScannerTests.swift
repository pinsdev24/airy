import Testing
import Foundation
@testable import CleanerKit

@Suite struct ScannerTests {
    let box: Sandbox
    let home: String
    let scanner: DiskScanner

    init() throws {
        box = try Sandbox()
        home = try box.folder("home")
        try box.folder("Applications")
        scanner = try #require(DiskScanner(home: home, systemApps: box.root + "/Applications"))
    }

    func age(_ path: String, days: Double) throws {
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-days * 86_400)],
                                              ofItemAtPath: path)
    }

    func makeApp(_ name: String, id: String) throws -> String {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleIdentifier</key><string>\(id)</string>
        <key>CFBundleShortVersionString</key><string>2.1</string>
        </dict></plist>
        """
        try box.file("Applications/\(name).app/Contents/Info.plist", plist)
        try box.file("Applications/\(name).app/Contents/MacOS/\(name)", String(repeating: "x", count: 5000))
        return box.root + "/Applications/\(name).app"
    }

    @Test func junkFindsCachesAndOnlyOldLogs() throws {
        try box.file("home/Library/Caches/com.example.tool/blob", String(repeating: "c", count: 9000))
        try box.file("home/Library/Caches/\(DiskScanner.ownBundleIdentifier)/mine", "keep")
        let old = try box.file("home/Library/Logs/tool/old.log")
        try age(old, days: 45)
        try box.file("home/Library/Logs/tool/new.log")
        try box.file("home/Library/Logs/tool/notes.txt")
        try age(box.root + "/home/Library/Logs/tool/notes.txt", days: 45)

        let junk = try scanner.junk()
        let names = Set(junk.items.map(\.name))
        #expect(names == ["com.example.tool", "old.log"])
        #expect(junk.items.first { $0.kind == .cache }?.ownerApp == nil)
    }

    @Test func junkTagsCachesWithTheirApp() throws {
        let app = try makeApp("Example", id: "com.example.Example")
        try box.file("home/Library/Caches/com.example.Example/blob", "cache")
        let installed = try scanner.installedApps()
        #expect(installed.complete)
        let junk = try scanner.junk(apps: installed)
        #expect(junk.items.first?.ownerApp == app)
    }

    @Test func logNames() {
        for name in ["a.log", "a.log.1", "a.log.gz", "a.log.2.gz", "Thing.ips", "x.crash"] {
            #expect(DiskScanner.isLogName(name), "\(name)")
        }
        for name in ["a.txt", "catalog", "a.log.old", "a.logs"] {
            #expect(!DiskScanner.isLogName(name), "\(name)")
        }
    }

    @Test func oldInstallersCountAsLarge() throws {
        let dmg = try box.file("home/Downloads/Tool.dmg", "installer")
        try age(dmg, days: 60)
        try box.file("home/Downloads/Fresh.dmg", "installer")
        try box.file("home/Library/Caches/Hidden.dmg", "not personal")
        let large = try scanner.largeFiles(in: home)
        #expect(large.items.map(\.name) == ["Tool.dmg"])
        #expect(large.items.first?.kind == .installer)
    }

    @Test func personalFoldersExcludeLibraryAndPackages() {
        #expect(scanner.isPersonalFolder(home + "/Documents"))
        #expect(!scanner.isPersonalFolder(home + "/Library"))
        #expect(!scanner.isPersonalFolder(home + "/Documents/Book.pages"))
        #expect(!scanner.isPersonalFolder(home + "/.ssh"))
        #expect(!scanner.isPersonalFolder(box.root))
    }

    @Test func duplicatesKeepTheOldestAndSkipClones() throws {
        let content = String(repeating: "airy", count: 400_000)
        let original = try box.file("home/Downloads/photo.raw", content)
        try age(original, days: 10)
        let copy = try box.file("home/Downloads/photo copy.raw", content)
        try box.file("home/Downloads/other.raw", String(repeating: "yria", count: 400_000))
        let clone = home + "/Downloads/photo clone.raw"
        #expect(clonefile(original, clone, 0) == 0)
        try age(clone, days: 1)

        let result = try scanner.duplicates(in: home + "/Downloads")
        let group = try #require(result.items.first)
        #expect(result.items.count == 1)
        #expect(group.keeper.path == original)
        #expect(group.copies.map(\.path) == [copy])
        #expect(group.copies.first?.keeper?.path == original)
        #expect(group.reclaimable > 1_000_000)
    }

    @Test func appsComeWithTheirFilesAndLeftoversAreFound() throws {
        let app = try makeApp("Example", id: "com.example.Example")
        try box.file("home/Library/Caches/com.example.Example/blob", "cache")
        try box.file("home/Library/Preferences/com.example.Example.plist", "prefs")
        try box.file("home/Library/Caches/com.gone.OldApp/blob", "left behind")
        try box.file("home/Library/Caches/com.example.Example.helper/blob", "family")
        try box.file("home/Library/Caches/com.apple.Safari/blob", "apple")

        let scan = try scanner.apps()
        let found = try #require(scan.apps.items.first)
        #expect(found.bundle.path == app)
        #expect(found.bundle.ownerApp == app)
        #expect(found.version == "2.1")
        #expect(Set<ItemKind>(found.related.map(\.kind)) == [.cache, .preference])
        #expect(found.related.allSatisfy { $0.ownerApp == app })
        #expect(scan.leftovers.map(\.name) == ["com.gone.OldApp"])
    }

    @Test func reportForgetsWhatMoved() throws {
        try box.file("home/Library/Caches/com.example.tool/blob", "cache")
        var report = ScanReport()
        report.junk = try scanner.junk()
        let item = try #require(report.junk?.items.first)
        #expect(report.targets[item.id] != nil)
        report.forget([item.path])
        #expect(report.targets.isEmpty)
    }

    @Test func anUnreadableFolderDoesNotHideAppFiles() throws {
        let app = try makeApp("Example", id: "com.example.Example")
        try box.file("home/Library/Preferences/com.example.Example.plist", "prefs")
        try box.file("home/Library/Caches/com.gone.OldApp/blob", "left behind")
        let locked = try box.folder("Applications/Locked")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked) }

        let scan = try scanner.apps()
        let found = try #require(scan.apps.items.first { $0.bundle.path == app })
        #expect(found.related.map(\.kind) == [.preference])
        // An app may hide in the folder that could not be read, so nothing is called a leftover.
        #expect(scan.leftovers.isEmpty)
        #expect(!scan.installed.complete)
    }

    @Test func spaceMapSumsFoldersAndKeepsTheBiggest() throws {
        try box.file("home/Movies/film.mov", String(repeating: "m", count: 300_000))
        try box.file("home/Documents/a/note.txt", String(repeating: "d", count: 20_000))
        try box.file("home/Documents/b/deep/c/file.txt", "deep")
        let map = try #require(try scanner.spaceMap(of: home, depth: 2))
        #expect(map.children.first?.name == "Movies")
        let documents = try #require(map.children.first { $0.name == "Documents" })
        #expect(documents.children.map(\.name).contains("a"))
        let b = try #require(documents.children.first { $0.name == "b" })
        #expect(b.children.isEmpty && b.isTruncated)
        #expect(map.bytes == map.children.reduce(FileIdentity.read(home)!.allocatedBytes) { $0 + $1.bytes } + map.otherBytes)
        #expect(try scanner.spaceMap(of: box.root) == nil)
    }

    @Test func smartScanReportsEachStep() throws {
        try box.folder("home/Downloads")
        let activity = ScanActivity()
        #expect(activity.progress.step == -1)
        let report = try scanner.smartScan(activity: activity)
        #expect(activity.progress.step == 3)
        #expect(report.apps != nil && report.junk != nil && report.large != nil && report.duplicates != nil)
    }

    @Test func smartScanListsEachLeftoverOnceSoAllJunkCanBeCleaned() throws {
        _ = try makeApp("Example", id: "com.example.Example")
        try box.file("home/Library/Caches/com.example.Example/blob", "cache")
        try box.file("home/Library/Caches/com.gone.OldApp/blob", "left behind")
        let report = try scanner.smartScan()
        #expect(report.leftovers.map(\.name) == ["com.gone.OldApp"])
        let paths = report.junkItems.map(\.path)
        #expect(Set(paths).count == paths.count)
        #expect(paths.filter { $0.hasSuffix("/com.gone.OldApp") }.count == 1)
        let chosen = try Selection.resolve(report.junkItems.map(\.id), from: report.targets)
        #expect(chosen.count == report.junkItems.count)
    }
}
