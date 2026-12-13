import Darwin

/// What a file looked like when Airy last checked it.
///
/// Two identities match only when device, inode, type, size and both timestamps are the same,
/// so a file that was replaced, edited or swapped for a link between scan and cleanup never matches.
public struct FileIdentity: Hashable, Sendable {
    public let device: Int32
    public let inode: UInt64
    public let mode: UInt16
    public let size: Int64
    public let blocks: Int64
    public let linkCount: UInt16
    public let modified: Timestamp
    public let changed: Timestamp
    /// BSD file flags (`st_flags`).
    public let flags: UInt32

    public struct Timestamp: Hashable, Sendable, Comparable {
        public let seconds: Int
        public let nanoseconds: Int

        public static func < (a: Timestamp, b: Timestamp) -> Bool {
            (a.seconds, a.nanoseconds) < (b.seconds, b.nanoseconds)
        }
    }

    init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
        mode = info.st_mode
        size = info.st_size
        blocks = info.st_blocks
        linkCount = info.st_nlink
        modified = Timestamp(seconds: info.st_mtimespec.tv_sec, nanoseconds: info.st_mtimespec.tv_nsec)
        changed = Timestamp(seconds: info.st_ctimespec.tv_sec, nanoseconds: info.st_ctimespec.tv_nsec)
        flags = info.st_flags
    }

    /// Reads the item at `path` without following a final symbolic link.
    /// Returns nil when it does not exist or cannot be read.
    public static func read(_ path: String) -> FileIdentity? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return FileIdentity(info)
    }

    var type: mode_t { mode_t(mode) & S_IFMT }
    public var isDirectory: Bool { type == S_IFDIR }
    public var isRegularFile: Bool { type == S_IFREG }
    public var isSymbolicLink: Bool { type == S_IFLNK }

    /// Protected by System Integrity Protection (SF_RESTRICTED), so it can never be moved.
    public var isSystemProtected: Bool { flags & 0x0008_0000 != 0 }

    /// Bytes actually allocated on disk, which is what cleaning frees.
    public var allocatedBytes: Int64 { blocks * 512 }

    /// The same item, unchanged since it was scanned.
    public func isSameItem(as other: FileIdentity) -> Bool {
        device == other.device && inode == other.inode && mode == other.mode
            && size == other.size && modified == other.modified && changed == other.changed
    }
}
