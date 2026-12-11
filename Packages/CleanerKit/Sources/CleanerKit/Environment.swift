import Darwin
import Foundation

/// Moves an item to the Trash and says where it went.
public protocol Trasher: Sendable {
    func trash(_ path: String) throws -> String?
}

/// What running processes are using right now.
public protocol RunningApps: Sendable {
    /// The executables of running processes. Nil if that cannot be known.
    func executablePaths() async -> [String]?
    /// Files and folders that running processes have open, and their working folders. Nil if that cannot be known.
    func openPaths() async -> [String]?
}

/// The real Trash, through Finder's own mechanism, so Put Back works.
public struct SystemTrash: Trasher {
    public init() {}

    public func trash(_ path: String) throws -> String? {
        var resulting: NSURL?
        try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: &resulting)
        return resulting?.path
    }
}

/// Every process the user can see, read from the kernel.
///
/// Unlike the list of apps in the Dock, this includes helpers, background agents and command line tools,
/// so an app counts as running while any program inside its bundle runs.
public struct SystemProcesses: RunningApps {
    public init() {}

    public func executablePaths() async -> [String]? {
        guard let pids = Self.allProcesses() else { return nil }
        var paths: [String] = []
        var buffer = [CChar](repeating: 0, count: Self.pathCapacity)
        for pid in pids {
            let length = buffer.withUnsafeMutableBufferPointer { proc_pidpath(pid, $0.baseAddress, UInt32($0.count)) }
            guard length > 0 else { continue }
            let path = buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
            paths.append(PathSafety.realPath(path) ?? path)
        }
        return paths
    }

    public func openPaths() async -> [String]? {
        guard let pids = Self.allProcesses() else { return nil }
        var paths: [String] = []
        for pid in pids {
            // Processes of other users cannot be inspected without root; they cannot use the user's files either,
            // except through folders they share, which Airy does not clean.
            var directories = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            if proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &directories, size) == size {
                paths.append(Self.string(directories.pvi_cdir.vip_path))
            }
            paths += Self.openFiles(of: pid)
        }
        return paths.filter { !$0.isEmpty }
    }

    /// PROC_PIDPATHINFO_MAXSIZE.
    static let pathCapacity = 4 * Int(MAXPATHLEN)

    static func allProcesses() -> [pid_t]? {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return nil }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 256)
        let count = pids.withUnsafeMutableBufferPointer {
            proc_listallpids($0.baseAddress, Int32($0.count * MemoryLayout<pid_t>.size))
        }
        guard count > 0 else { return nil }
        return Array(pids.prefix(Int(count))).filter { $0 > 0 }
    }

    static func openFiles(of pid: pid_t) -> [String] {
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 32)
        let used = descriptors.withUnsafeMutableBufferPointer {
            proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count * stride))
        }
        guard used > 0 else { return [] }
        var paths: [String] = []
        for descriptor in descriptors.prefix(Int(used) / stride) where descriptor.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
            var info = vnode_fdinfowithpath()
            let size = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
            guard proc_pidfdinfo(pid, descriptor.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, size) == size else { continue }
            paths.append(string(info.pvip.vip_path))
        }
        return paths
    }

    /// A C string stored in a fixed-size array, which Swift imports as a tuple.
    static func string<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

/// Paths that are open, with every folder that contains them, so a check for an item is one lookup.
struct BusyPaths {
    private var paths = Set<String>()

    init(_ open: [String]) {
        for path in open {
            for variant in Self.variants(of: path) {
                var parts = PathSafety.components(variant)
                while !parts.isEmpty {
                    guard paths.insert("/" + parts.joined(separator: "/")).inserted else { break }
                    parts.removeLast()
                }
            }
        }
    }

    /// The kernel may name a file on the data volume through its firmlink.
    static func variants(of path: String) -> [String] {
        let data = "/System/Volumes/Data"
        guard path.hasPrefix(data + "/") else { return [path] }
        return [path, String(path.dropFirst(data.count))]
    }

    /// True when `path` is open, or holds something that is.
    func contains(_ path: String) -> Bool { paths.contains(path) }
}
