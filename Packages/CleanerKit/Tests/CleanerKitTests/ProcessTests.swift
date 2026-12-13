import Testing
import Foundation
@testable import CleanerKit

@Suite struct ProcessTests {
    @Test func seesThisTestProcess() async throws {
        let paths = try #require(await SystemProcesses().executablePaths())
        let me = try #require(Bundle.main.executablePath.flatMap(PathSafety.realPath))
        #expect(paths.contains(me))
    }

    @Test func seesAFileThisProcessHasOpen() async throws {
        let box = try Sandbox()
        let path = try box.file("Caches/com.example.tool/index.db")
        let handle = try #require(FileHandle(forReadingAtPath: path))
        defer { try? handle.close() }
        let open = try #require(await SystemProcesses().openPaths())
        #expect(open.contains(path))
        #expect(BusyPaths(open).contains(box.root + "/Caches/com.example.tool"))
    }

    @Test func busyPathsCoverFoldersThatHoldAnOpenFile() {
        let busy = BusyPaths(["/Users/me/Library/Caches/Tool/db/index", "/System/Volumes/Data/Users/me/Downloads/a.dmg"])
        #expect(busy.contains("/Users/me/Library/Caches/Tool/db/index"))
        #expect(busy.contains("/Users/me/Library/Caches/Tool"))
        #expect(busy.contains("/Users/me/Downloads/a.dmg"))
        #expect(!busy.contains("/Users/me/Library/Caches/Other"))
        #expect(!busy.contains("/Users/me/Library/Caches/Tool/db/index/inside"))
        #expect(!busy.contains("/Users/me/Library/Caches/Too"))
    }
}
