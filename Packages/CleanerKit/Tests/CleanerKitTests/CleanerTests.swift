import Testing
import Foundation
@testable import CleanerKit

@Suite struct CleanerTests {
    func cleaner(_ box: Sandbox, running: [String]? = [], history: CleanupHistory? = nil) throws -> Cleaner {
        let trash = try box.folder(".Trash")
        return Cleaner(trasher: FolderTrash(folder: trash), runningApps: FixedRunningApps(paths: running), history: history)
    }

    @Test func movesAnUnchangedItem() async throws {
        let box = try Sandbox()
        let path = try box.file("Caches/blob")
        let target = box.target(path)
        let outcomes = try await cleaner(box).clean([target])
        #expect(outcomes.map(\.status) == [.moved])
        #expect(FileIdentity.read(path) == nil)
        #expect(FileIdentity.read(box.root + "/.Trash/blob") != nil)
    }

    @Test func leavesAnItemThatChanged() async throws {
        let box = try Sandbox()
        let path = try box.file("Caches/blob", "before")
        let target = box.target(path)
        try FileManager.default.removeItem(atPath: path)
        try box.file("Caches/blob", "after, and longer")
        let outcomes = try await cleaner(box).clean([target])
        #expect(outcomes.map(\.status) == [.changed])
        #expect(FileIdentity.read(path) != nil)
    }

    @Test func leavesAnItemSwappedForALink() async throws {
        let box = try Sandbox()
        let outside = try Sandbox()
        let precious = try outside.folder("Documents")
        try outside.file("Documents/thesis.txt")
        let path = try box.folder("Caches/app")
        let target = box.target(path)
        try FileManager.default.removeItem(atPath: path)
        try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: precious)
        let outcomes = try await cleaner(box).clean([target])
        #expect(outcomes.map(\.status) == [.changed])
        #expect(FileIdentity.read(precious + "/thesis.txt") != nil)
    }

    @Test func leavesCachesOfARunningApp() async throws {
        let box = try Sandbox()
        let app = try box.folder("Applications/Example.app")
        let cache = try box.file("Library/Caches/com.example/blob")
        let target = box.target(cache, ownerApp: app)
        let running = [app + "/Contents/MacOS/Example"]
        let outcomes = try await cleaner(box, running: running).clean([target])
        #expect(outcomes.map(\.status) == [.running])
        #expect(FileIdentity.read(cache) != nil)
    }

    @Test func failsClosedWhenRunningAppsAreUnknown() async throws {
        let box = try Sandbox()
        let app = try box.folder("Applications/Example.app")
        let cache = try box.file("Library/Caches/com.example/blob")
        let outcomes = try await cleaner(box, running: nil).clean([box.target(cache, ownerApp: app)])
        #expect(outcomes.map(\.status) == [.failed])
    }

    @Test func keepsTheAppWhenOneOfItsFilesCannotMove() async throws {
        let box = try Sandbox()
        let app = try box.folder("Applications/Example.app")
        try box.file("Applications/Example.app/Contents/Info.plist")
        let support = try box.file("Library/Application Support/Example/data")
        let bundle = box.target(app, kind: .app)
        let related = box.target(support, kind: .support, ownerApp: app)
        try "edited after the scan".write(toFile: support, atomically: false, encoding: .utf8)
        let outcomes = try await cleaner(box).clean([bundle, related])
        #expect(outcomes.map(\.status) == [.failed, .changed])
        #expect(FileIdentity.read(app) != nil)
    }

    @Test func recordsAndRestores() async throws {
        let box = try Sandbox()
        let history = CleanupHistory(file: URL(fileURLWithPath: box.root + "/history.json"))
        let path = try box.file("Downloads/Installer.dmg")
        let outcomes = try await cleaner(box, history: history).clean([box.target(path, kind: .installer)])
        #expect(outcomes.map(\.status) == [.moved])

        let entry = try #require(await history.all.first)
        #expect(entry.originalPath == path)
        try await history.restore(entry.id)
        #expect(FileIdentity.read(path) != nil)
        #expect(await history.all.isEmpty)

        let reloaded = CleanupHistory(file: URL(fileURLWithPath: box.root + "/history.json"))
        #expect(await reloaded.all.isEmpty)
    }

    @Test func restoreNeverOverwrites() async throws {
        let box = try Sandbox()
        let history = CleanupHistory(file: URL(fileURLWithPath: box.root + "/history.json"))
        let path = try box.file("Downloads/notes.txt")
        _ = try await cleaner(box, history: history).clean([box.target(path)])
        try box.file("Downloads/notes.txt", "a new file with the same name")
        let entry = try #require(await history.all.first)
        await #expect(throws: CleanupHistory.RestoreError.destinationTaken) { try await history.restore(entry.id) }
    }
}
