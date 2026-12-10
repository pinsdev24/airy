import Foundation

/// One file or folder found while walking.
public struct Entry: Sendable {
    public let path: String
    public let name: String
    public let identity: FileIdentity
}

/// Walks folders without following symbolic links or leaving the volume, re-checking each folder before reading it.
struct Walker {
    static let maxDepth = 64
    let budget: ScanBudget

    /// The visible children of `directory` that are regular files or folders on the same volume.
    func children(of directory: Boundary, include: (String) -> Bool = { _ in true }) throws -> [Entry] {
        try Task.checkCancellation()
        budget.activity?.visiting(directory.path)
        guard directory.isIntact, PathSafety.realPath(directory.path) == directory.path else { return [] }
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        } catch {
            budget.recordUnreadable(directory.path, error: error)
            return []
        }
        budget.activity?.counted(names.count)
        var entries: [Entry] = []
        entries.reserveCapacity(names.count)
        for name in names where include(name) {
            let path = directory.path == "/" ? "/" + name : directory.path + "/" + name
            guard let identity = FileIdentity.read(path) else { continue }
            guard identity.device == directory.device, identity.isRegularFile || identity.isDirectory else { continue }
            entries.append(Entry(path: path, name: name, identity: identity))
        }
        return entries
    }

    /// Visits every entry below `directory`, descending into folders for which `descend` is true.
    func walk(_ directory: Boundary, include: (String) -> Bool = { _ in true },
              descend: (Entry) -> Bool = { _ in true }, depth: Int = 0,
              visit: (Entry, Boundary) throws -> Void) throws {
        for entry in try children(of: directory, include: include) {
            try visit(entry, directory)
            guard entry.identity.isDirectory, descend(entry) else { continue }
            guard depth < Self.maxDepth else {
                budget.limited = true
                continue
            }
            let pinned = Boundary(path: entry.path, identity: entry.identity)
            try walk(pinned, include: include, descend: descend, depth: depth + 1, visit: visit)
        }
    }

    /// Bytes allocated on disk by a file, or by a folder and everything in it. Hard links count once.
    func bytes(of entry: Entry) throws -> Int64 {
        guard entry.identity.isDirectory else { return entry.identity.allocatedBytes }
        if let cached = budget.measured[entry.path] { return cached }
        let skippedBefore = budget.skipped
        var total = entry.identity.allocatedBytes
        var seen = Set<UInt64>()
        try walk(Boundary(path: entry.path, identity: entry.identity)) { child, _ in
            if child.identity.isRegularFile, child.identity.linkCount > 1 {
                guard seen.insert(child.identity.inode).inserted else { return }
            }
            total += child.identity.allocatedBytes
        }
        if !budget.limited, budget.skipped == skippedBefore { budget.measured[entry.path] = total }
        return total
    }
}

/// Keeps only the biggest results, even when the walk finds them last.
struct LargestItems {
    static let maximum = 1_000
    private(set) var items: [CleanupTarget] = []
    private(set) var limited = false

    mutating func add(_ target: CleanupTarget) {
        items.append(target)
        if items.count >= Self.maximum * 2 { trim() }
    }

    mutating func finish() -> [CleanupTarget] {
        trim()
        return items
    }

    private mutating func trim() {
        items.sort(by: CleanupTarget.biggestFirst)
        if items.count > Self.maximum {
            limited = true
            items.removeLast(items.count - Self.maximum)
        }
    }
}

extension CleanupTarget {
    static func biggestFirst(_ a: CleanupTarget, _ b: CleanupTarget) -> Bool {
        a.bytes != b.bytes ? a.bytes > b.bytes : a.name.localizedStandardCompare(b.name) == .orderedAscending
    }
}
