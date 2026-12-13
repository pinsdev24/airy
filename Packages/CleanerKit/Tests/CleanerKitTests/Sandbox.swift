import Foundation
@testable import CleanerKit

/// A throwaway folder with a canonical path (on macOS the temp folder sits behind the /var link).
final class Sandbox {
    let root: String

    init() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "airy-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        root = PathSafety.realPath(url.path)!
    }

    deinit { try? FileManager.default.removeItem(atPath: root) }

    var boundary: Boundary { Boundary(pinning: root)! }

    @discardableResult
    func file(_ relative: String, _ contents: String = "data") throws -> String {
        let path = root + "/" + relative
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                                withIntermediateDirectories: true)
        try contents.write(toFile: path, atomically: false, encoding: .utf8)
        return path
    }

    @discardableResult
    func folder(_ relative: String) throws -> String {
        let path = root + "/" + relative
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    func target(_ path: String, kind: ItemKind = .cache, ownerApp: String? = nil, keeper: VerifiedFile? = nil) -> CleanupTarget {
        let file = VerifiedFile(path: path, in: boundary)!
        return CleanupTarget(file: file, name: (path as NSString).lastPathComponent, kind: kind,
                             bytes: file.identity.allocatedBytes, ownerApp: ownerApp, keeper: keeper)
    }
}

/// Moves items into a folder inside the sandbox instead of the real Trash.
struct FolderTrash: Trasher {
    let folder: String

    func trash(_ path: String) throws -> String? {
        let destination = folder + "/" + (path as NSString).lastPathComponent
        try FileManager.default.moveItem(atPath: path, toPath: destination)
        return destination
    }
}

struct FixedRunningApps: RunningApps {
    let paths: [String]?
    var open: [String]? = []
    func executablePaths() async -> [String]? { paths }
    func openPaths() async -> [String]? { open }
}
