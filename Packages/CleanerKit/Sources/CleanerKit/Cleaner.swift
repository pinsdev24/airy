import Foundation

/// What happened to one item.
public enum CleanupStatus: String, Codable, Sendable {
    /// Moved to the Trash.
    case moved
    /// It changed since the scan, so it was left alone.
    case changed
    /// Its app is running, so it was left alone.
    case running
    /// A running program has it open, or has something inside it open, so it was left alone.
    case inUse
    /// The move failed, or Airy could not tell whether its app was running.
    case failed
}

public struct CleanupOutcome: Sendable, Equatable {
    public let id: UUID
    public let status: CleanupStatus
    public let trashedPath: String?
}

/// Moves chosen items to the Trash, checking each one again immediately before it moves.
///
/// This is the only code in Airy that moves user files. It never deletes: everything goes to the Trash
/// and is recorded in the history so it can be put back.
public actor Cleaner {
    private let trasher: any Trasher
    private let runningApps: any RunningApps
    private let history: CleanupHistory?

    public init(trasher: any Trasher = SystemTrash(), runningApps: any RunningApps, history: CleanupHistory?) {
        self.trasher = trasher
        self.runningApps = runningApps
        self.history = history
    }

    /// `apps` are the app bundles from the same scan, used to check that an owner app is itself unchanged.
    public func clean(_ chosen: [CleanupTarget], apps: [String: VerifiedFile] = [:]) async -> [CleanupOutcome] {
        let needsRunningCheck = chosen.contains { $0.ownerApp != nil }
        let running: [String]? = needsRunningCheck ? await runningApps.executablePaths() : []
        // Read once, before anything moves. Nil means Airy cannot tell what is in use, so nothing moves.
        let busy = await runningApps.openPaths().map(BusyPaths.init)

        // An app whose bundle changed since the scan blocks all of its files.
        var blocked: [String: CleanupStatus] = [:]
        for owner in Set(chosen.compactMap(\.ownerApp)) {
            if let bundle = apps[owner], !bundle.isUnchanged { blocked[owner] = .changed }
        }

        // Bundles go last, so an app stays in place if one of its own files could not move.
        let ordered = chosen.enumerated().sorted { a, b in
            let aApp = a.element.kind == .app, bApp = b.element.kind == .app
            return aApp == bApp ? a.offset < b.offset : !aApp
        }.map(\.element)

        var held: [String: CleanupStatus] = [:]
        var results: [UUID: CleanupOutcome] = [:]
        var moved: [CleanupHistory.Entry] = []

        for target in ordered {
            var status: CleanupStatus
            var trashedPath: String?
            if let owner = target.ownerApp, let reason = blocked[owner] {
                status = reason
            } else if let reason = held[target.path] {
                status = reason
            } else {
                (status, trashedPath) = commit(target, running: running, busy: busy)
            }
            if let owner = target.ownerApp, target.path != owner, status != .moved {
                held[owner] = status == .running || status == .inUse ? status : .failed
            }
            results[target.id] = CleanupOutcome(id: target.id, status: status, trashedPath: trashedPath)
            if status == .moved {
                // Moving to the Trash is a rename on the same volume, so the item keeps its device and inode.
                moved.append(.init(name: target.name, kind: target.kind, bytes: target.bytes,
                                   originalPath: target.path, trashedPath: trashedPath,
                                   trashedDevice: target.file.identity.device, trashedInode: target.file.identity.inode))
            }
        }
        if let history, !moved.isEmpty { await history.record(moved) }
        return chosen.compactMap { results[$0.id] }
    }

    private func commit(_ target: CleanupTarget, running: [String]?, busy: BusyPaths?) -> (CleanupStatus, String?) {
        if let owner = target.ownerApp {
            guard let running else { return (.failed, nil) }
            if running.contains(where: { PathSafety.isInside(owner, $0) }) { return (.running, nil) }
        }
        guard let busy else { return (.failed, nil) }
        if busy.contains(target.path) { return (.inUse, nil) }
        if let keeper = target.keeper, !keeper.isUnchanged { return (.changed, nil) }
        guard target.file.isUnchanged else { return (.changed, nil) }
        do {
            return (.moved, try trasher.trash(target.path))
        } catch {
            return (.failed, nil)
        }
    }
}
