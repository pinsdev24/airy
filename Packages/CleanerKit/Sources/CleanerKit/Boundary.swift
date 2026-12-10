/// A folder that a scan is allowed to touch, pinned to the exact directory that was opened.
///
/// If the folder is later replaced (for example by a symbolic link to somewhere else),
/// its device and inode no longer match and every check inside it fails closed.
public struct Boundary: Hashable, Sendable {
    public let path: String
    public let device: Int32
    public let inode: UInt64

    public init?(pinning path: String) {
        guard PathSafety.isNormalizedAbsolute(path),
              let identity = FileIdentity.read(path), identity.isDirectory,
              PathSafety.realPath(path) == path
        else { return nil }
        self.path = path
        device = identity.device
        inode = identity.inode
    }

    init(path: String, identity: FileIdentity) {
        self.path = path
        device = identity.device
        inode = identity.inode
    }

    /// Still the same directory that was pinned.
    public var isIntact: Bool {
        guard let now = FileIdentity.read(path), now.isDirectory else { return false }
        return now.device == device && now.inode == inode
    }

    /// Walks from the boundary down to `target` one component at a time and returns the target's identity.
    ///
    /// Fails if the boundary moved, if any step is a symbolic link, if a step crosses onto another
    /// volume, or if anything but the last step is not a directory.
    public func inspect(_ target: String) -> FileIdentity? {
        guard let steps = PathSafety.relativeComponents(from: path, to: target), isIntact else { return nil }
        var current = path
        for (index, step) in steps.enumerated() {
            current = current == "/" ? "/" + String(step) : current + "/" + String(step)
            guard let identity = FileIdentity.read(current),
                  !identity.isSymbolicLink, identity.device == device
            else { return nil }
            if index == steps.count - 1 { return identity }
            guard identity.isDirectory else { return nil }
        }
        return nil
    }

    /// Pins a folder inside this boundary.
    public func child(_ target: String) -> Boundary? {
        guard let identity = inspect(target), identity.isDirectory else { return nil }
        return Boundary(path: target, identity: identity)
    }
}

/// A file or folder found by a scan, with the boundary it was found in and how it looked then.
public struct VerifiedFile: Hashable, Sendable {
    public let path: String
    public let boundary: Boundary
    public let identity: FileIdentity

    public init?(path: String, in boundary: Boundary) {
        guard let identity = boundary.inspect(path) else { return nil }
        self.path = path
        self.boundary = boundary
        self.identity = identity
    }

    init(path: String, boundary: Boundary, identity: FileIdentity) {
        self.path = path
        self.boundary = boundary
        self.identity = identity
    }

    /// Still at the same canonical path, reached without links, and the same item as when scanned.
    public var isUnchanged: Bool {
        guard PathSafety.realPath(path) == path, let now = boundary.inspect(path) else { return false }
        return identity.isSameItem(as: now)
    }
}
