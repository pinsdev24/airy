import Foundation

/// One folder or file in the space map, with its size on disk.
public struct SpaceNode: Identifiable, Sendable {
    public var id: String { path }
    public let path: String
    public let name: String
    public let bytes: Int64
    public let isDirectory: Bool
    /// The biggest children, largest first, measured to `depth` levels. Smaller ones are summed into `otherBytes`.
    public var children: [SpaceNode]
    public var otherBytes: Int64
    /// Children were measured but not kept because the map stops at this depth.
    public var isTruncated: Bool

    public init(path: String, name: String, bytes: Int64, isDirectory: Bool, children: [SpaceNode] = [],
                otherBytes: Int64 = 0, isTruncated: Bool = false) {
        self.path = path
        self.name = name
        self.bytes = bytes
        self.isDirectory = isDirectory
        self.children = children
        self.otherBytes = otherBytes
        self.isTruncated = isTruncated
    }
}

extension DiskScanner {
    public static let spaceMapChildren = 24

    /// Measures `path` (the home folder or a folder inside it) and keeps `depth` levels of its biggest children.
    /// Read-only: the map is for seeing what fills the disk; cleanup always goes through the other scans.
    public func spaceMap(of path: String, depth: Int = 3, activity: ScanActivity? = nil) throws -> SpaceNode? {
        let budget = ScanBudget(activity: activity)
        let walker = Walker(budget: budget)
        try activity?.stage("Measuring folders")
        guard let root = path == home.path ? home : home.child(path),
              let identity = FileIdentity.read(root.path), identity.isDirectory
        else { return nil }
        var seen = Set<UInt64>()
        let entry = Entry(path: root.path, name: (root.path as NSString).lastPathComponent, identity: identity)
        return try measure(entry, level: 0, depth: depth, walker, &seen)
    }

    private func measure(_ entry: Entry, level: Int, depth: Int, _ walker: Walker, _ seen: inout Set<UInt64>) throws -> SpaceNode {
        let identity = entry.identity
        if !identity.isDirectory {
            let counted = identity.linkCount > 1 && !seen.insert(identity.inode).inserted
            return SpaceNode(path: entry.path, name: entry.name, bytes: counted ? 0 : identity.allocatedBytes,
                             isDirectory: false, children: [], otherBytes: 0, isTruncated: false)
        }
        var total = identity.allocatedBytes
        var nodes: [SpaceNode] = []
        let boundary = Boundary(path: entry.path, identity: identity)
        if level < Walker.maxDepth {
            for child in try walker.children(of: boundary) {
                let node = try measure(child, level: level + 1, depth: depth, walker, &seen)
                total += node.bytes
                nodes.append(node)
            }
        } else {
            walker.budget.limited = true
        }
        nodes.sort { $0.bytes > $1.bytes }
        let kept = level < depth ? Array(nodes.prefix(Self.spaceMapChildren)) : []
        let other = nodes.dropFirst(kept.count).reduce(Int64(0)) { $0 + $1.bytes }
        return SpaceNode(path: entry.path, name: CleanupTarget.safeLabel(entry.name), bytes: total, isDirectory: true,
                         children: kept, otherBytes: level < depth ? other : 0,
                         isTruncated: level >= depth && !nodes.isEmpty)
    }
}
