import Testing
import Foundation
@testable import CleanerKit

@Suite struct PathSafetyTests {
    @Test func insideNeedsAStrictChild() {
        #expect(PathSafety.isInside("/Users/a", "/Users/a/Library"))
        #expect(!PathSafety.isInside("/Users/a", "/Users/a"))
        #expect(!PathSafety.isInside("/Users/a", "/Users/ab/Library"))
        #expect(!PathSafety.isInside("/Users/a", "/Users/a/../b"))
        #expect(!PathSafety.isInside("/Users/a", "Users/a/x"))
        #expect(!PathSafety.isInside("/Users/a/", "/Users/a/x"))
    }

    @Test func ancestorCheck() {
        let chosen: Set = ["/Users/a/Library/Caches"]
        #expect(PathSafety.hasAncestor(in: chosen, "/Users/a/Library/Caches/com.example"))
        #expect(!PathSafety.hasAncestor(in: chosen, "/Users/a/Library/Caches"))
        #expect(!PathSafety.hasAncestor(in: chosen, "/Users/a/Library"))
    }

    @Test func pinningRefusesLinks() throws {
        let box = try Sandbox()
        let real = try box.folder("real")
        let link = box.root + "/link"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: real)
        #expect(Boundary(pinning: real) != nil)
        #expect(Boundary(pinning: link) == nil)
    }

    @Test func inspectRefusesALinkOnTheWay() throws {
        let box = try Sandbox()
        let outside = try Sandbox()
        let secret = try outside.file("secret.txt")
        try FileManager.default.createSymbolicLink(atPath: box.root + "/escape", withDestinationPath: outside.root)
        #expect(box.boundary.inspect(box.root + "/escape/secret.txt") == nil)
        #expect(box.boundary.inspect(secret) == nil)
    }

    @Test func boundaryFailsClosedWhenReplaced() throws {
        let box = try Sandbox()
        let folder = try box.folder("Caches")
        try box.file("Caches/item")
        let pinned = try #require(box.boundary.child(folder))
        try FileManager.default.removeItem(atPath: folder)
        try box.folder("Caches")
        try box.file("Caches/item")
        #expect(pinned.inspect(folder + "/item") == nil)
    }

    @Test func labelsCannotHideBidiTricks() {
        #expect(CleanupTarget.safeLabel("invoice\u{202E}gpj.exe") == "invoice\u{FFFD}gpj.exe")
        #expect(CleanupTarget.safeLabel("plain name") == "plain name")
    }
}
