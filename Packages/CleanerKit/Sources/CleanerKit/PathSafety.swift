import Darwin

/// Path rules shared by every scanner and by cleanup.
public enum PathSafety {
    /// The canonical form of `path`, with every symbolic link resolved, or nil if it does not exist.
    public static func realPath(_ path: String) -> String? {
        guard let resolved = Darwin.realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Absolute, with no empty, `.` or `..` components and no trailing slash.
    public static func isNormalizedAbsolute(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        if path == "/" { return true }
        guard !path.hasSuffix("/") else { return false }
        return path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
            .allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    static func components(_ path: String) -> [Substring] {
        path.split(separator: "/", omittingEmptySubsequences: true)
    }

    /// True when `target` is strictly inside `root`. Both must be normalized absolute paths.
    public static func isInside(_ root: String, _ target: String) -> Bool {
        guard isNormalizedAbsolute(root), isNormalizedAbsolute(target) else { return false }
        let base = components(root)
        let full = components(target)
        return full.count > base.count && Array(full.prefix(base.count)) == base
    }

    /// The components of `target` below `root`, or nil when it is not inside.
    static func relativeComponents(from root: String, to target: String) -> [Substring]? {
        guard isInside(root, target) else { return nil }
        return Array(components(target).dropFirst(components(root).count))
    }

    /// True when any parent folder of `path` is in `paths`.
    public static func hasAncestor(in paths: Set<String>, _ path: String) -> Bool {
        var parts = components(path)
        while !parts.isEmpty {
            parts.removeLast()
            if paths.contains("/" + parts.joined(separator: "/")) { return true }
        }
        return false
    }

    /// `~/Downloads/file` for paths in the home folder, the full path otherwise, with unsafe characters replaced.
    public static func displayPath(_ path: String, home: String) -> String {
        if path == home { return "~/" }
        let shown = isInside(home, path) ? "~" + String(path.dropFirst(home.count)) : path
        return CleanupTarget.safeLabel(shown)
    }
}
