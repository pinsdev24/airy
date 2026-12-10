import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// Moves an item to the Trash and says where it went.
public protocol Trasher: Sendable {
    func trash(_ path: String) throws -> String?
}

/// Lists the executables of apps that are running now. Returns nil if that cannot be known.
public protocol RunningApps: Sendable {
    func executablePaths() async -> [String]?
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

#if canImport(AppKit)
/// Running apps as seen by NSWorkspace.
public struct WorkspaceRunningApps: RunningApps {
    public init() {}

    public func executablePaths() async -> [String]? {
        await MainActor.run {
            NSWorkspace.shared.runningApplications.compactMap { app in
                app.executableURL.flatMap { PathSafety.realPath($0.path) }
            }
        }
    }
}
#endif
