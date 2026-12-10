import Foundation
import Synchronization

/// Live progress of one scan, safe to read from the UI while the scan runs on another thread.
public final class ScanActivity: Sendable {
    public struct Progress: Sendable, Equatable {
        public var phase = "Starting scan"
        public var location = ""
        public var entries = 0
        /// The Smart Scan step running now (0 apps, 1 junk, 2 large files, 3 duplicates), or -1 for a single scan.
        public var step = -1

        public init() {}
    }

    private let state = Mutex(Progress())

    public init() {}

    public var progress: Progress { state.withLock { $0 } }

    func stage(_ phase: String) throws {
        try Task.checkCancellation()
        state.withLock {
            $0.phase = phase
            $0.location = ""
        }
    }

    func begin(step: Int) {
        state.withLock { $0.step = step }
    }

    func visiting(_ location: String) {
        state.withLock { $0.location = location }
    }

    func counted(_ entries: Int) {
        state.withLock { $0.entries += entries }
    }
}

/// What one scan could not read, and whether it stopped early.
final class ScanBudget {
    let activity: ScanActivity?
    var denied: [String] = []
    var skipped = 0
    var limited = false
    /// Folder sizes measured during this scan, so tools that share Library folders measure them once.
    var measured: [String: Int64] = [:]

    init(activity: ScanActivity?) {
        self.activity = activity
    }

    func recordUnreadable(_ path: String, error: Error) {
        let code = (error as NSError).underlyingErrors.first.map { ($0 as NSError).code } ?? (error as NSError).code
        if [Int(ENOENT), Int(ENOTDIR), NSFileReadNoSuchFileError].contains(code) { return }
        skipped += 1
        let deniedCodes = [Int(EPERM), Int(EACCES), NSFileReadNoPermissionError]
        if deniedCodes.contains(code), denied.count < 24 { denied.append(path) }
    }
}

/// The result of one scan section.
public struct ScanSection<Item: Sendable>: Sendable {
    public var items: [Item]
    /// How many files or folders could not be read.
    public var skipped: Int
    /// Up to 24 folders macOS refused to open, usually because Full Disk Access is off.
    public var denied: [String]
    /// The scan stopped at a limit, so there may be more.
    public var limited: Bool
    public var scannedAt: Date

    public init(items: [Item], skipped: Int = 0, denied: [String] = [], limited: Bool = false, scannedAt: Date = Date()) {
        self.items = items
        self.skipped = skipped
        self.denied = denied
        self.limited = limited
        self.scannedAt = scannedAt
    }

    init(items: [Item], budget: ScanBudget, limited: Bool? = nil) {
        self.items = items
        skipped = budget.skipped
        denied = budget.denied
        self.limited = limited ?? budget.limited
        scannedAt = Date()
    }
}
