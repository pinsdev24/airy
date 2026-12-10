import Testing
import Foundation
@testable import CleanerKit

@Suite struct SelectionTests {
    let box: Sandbox
    let parent: CleanupTarget
    let child: CleanupTarget
    let other: CleanupTarget

    init() throws {
        box = try Sandbox()
        try box.file("Caches/app/blob")
        try box.file("Logs/old.log")
        parent = box.target(box.root + "/Caches/app")
        child = box.target(box.root + "/Caches/app/blob")
        other = box.target(box.root + "/Logs/old.log")
    }

    var all: [UUID: CleanupTarget] {
        Dictionary(uniqueKeysWithValues: [parent, child, other].map { ($0.id, $0) })
    }

    @Test func acceptsDistinctItems() throws {
        let chosen = try Selection.resolve([parent.id, other.id], from: all)
        #expect(chosen.map(\.id) == [parent.id, other.id])
    }

    @Test func refusesBadRequests() {
        #expect(throws: SelectionError.empty) { try Selection.resolve([], from: all) }
        #expect(throws: SelectionError.repeatedID) { try Selection.resolve([other.id, other.id], from: all) }
        #expect(throws: SelectionError.unknownItem) { try Selection.resolve([UUID()], from: all) }
        #expect(throws: SelectionError.overlapping) { try Selection.resolve([parent.id, child.id], from: all) }
        let tooMany = (0...Selection.maximum).map { _ in UUID() }
        #expect(throws: SelectionError.tooMany(limit: Selection.maximum)) { try Selection.resolve(tooMany, from: all) }
    }

    @Test func refusesTheKeptDuplicate() throws {
        try box.file("a/photo.jpg", "same")
        try box.file("b/photo.jpg", "same")
        let keeperTarget = box.target(box.root + "/a/photo.jpg", kind: .duplicate)
        let copy = box.target(box.root + "/b/photo.jpg", kind: .duplicate, keeper: keeperTarget.file)
        let items = [keeperTarget.id: keeperTarget, copy.id: copy]
        #expect(throws: SelectionError.removesKeeper) { try Selection.resolve([keeperTarget.id, copy.id], from: items) }
        #expect(try Selection.resolve([copy.id], from: items).count == 1)
    }
}
