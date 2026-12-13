import AppKit
import CleanerKit
import Foundation
import Observation

/// App-wide state the sidebar, every screen and the menu bar share.
@MainActor @Observable
final class AppModel {
    struct Storage: Equatable {
        var total: Int64
        var available: Int64
        var used: Int64 { max(0, total - available) }
        var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
    }

    enum Job: Sendable, Equatable {
        case smart, junk, apps
        case large(String)
        case duplicates(String)
        case spaceMap(String)
    }

    var destination: Destination? = .smartScan
    var storage: Storage?
    var fullDiskAccess: FullDiskAccess.Status = .unknown
    var history: [CleanupHistory.Entry] = []
    var historyError: String?

    var report = ScanReport()
    /// When the space map was measured.
    var spaceMapDate: Date?
    var runningJob: Job?
    var progress = ScanActivity.Progress()
    var scanError: String?
    var cleanupSummary: String?
    /// Bytes freed by the latest cleanup, for the success banner.
    var lastFreed: Int64?
    var cleaning = false
    var showOnboarding = false
    /// Set while capturing screenshots, so nothing touches the real disk.
    let isDemo: Bool
    /// In screenshots, the bundle identifiers to show as open apps.
    var demoRunningApps: Set<String> = []

    let scanner: DiskScanner?
    private let historyStore: CleanupHistory?
    private var scanTask: Task<Void, Never>?

    init() {
        isDemo = false
        scanner = DiskScanner()
        historyStore = (try? CleanupHistory.defaultFile()).map(CleanupHistory.init(file:))
    }

    #if DEBUG
    /// A model filled with sample results, for screenshots. Not part of release builds.
    init(demo: DemoData) {
        isDemo = true
        scanner = DiskScanner(home: demo.home)
        historyStore = nil
        storage = demo.storage
        history = demo.history
        fullDiskAccess = .granted
    }
    #endif

    /// Items the Smart Scan treats as safe to clean in one go: caches, old logs,
    /// build data and leftovers of removed apps. Large files, duplicates and apps always need review.
    var safeItems: [CleanupTarget] { report.junkItems }
    var safeBytes: Int64 { safeItems.totalBytes }

    func cleanSafeItems() async {
        await clean(Set(safeItems.map(\.id)))
    }

    private static let onboardingKey = "onboardingDone"

    /// Shows the Full Disk Access guide once, on first launch, if access is missing.
    func checkOnboarding() {
        guard !isDemo, !UserDefaults.standard.bool(forKey: Self.onboardingKey) else { return }
        if FullDiskAccess.status() != .granted { showOnboarding = true }
    }

    func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: Self.onboardingKey)
        showOnboarding = false
    }

    var home: String { scanner?.home.path ?? NSHomeDirectory() }

    func display(_ path: String) -> String { PathSafety.displayPath(path, home: home) }

    func refresh() async {
        guard !isDemo else { return }
        storage = Self.readStorage()
        fullDiskAccess = FullDiskAccess.status()
        history = await historyStore?.all ?? []
    }

    // MARK: - Scanning

    func scan(_ job: Job) {
        guard !isDemo, !cleaning else { return }
        guard runningJob == nil, let scanner else {
            if scanner == nil { scanError = "Your home folder could not be opened." }
            return
        }
        runningJob = job
        scanError = nil
        cleanupSummary = nil
        lastFreed = nil
        progress = ScanActivity.Progress()
        let activity = ScanActivity()
        scanTask = Task {
            let work = Task.detached(priority: .userInitiated) { try Self.perform(job, scanner, activity) }
            let ticker = Task {
                while !Task.isCancelled {
                    progress = activity.progress
                    try? await Task.sleep(for: .milliseconds(150))
                }
            }
            do {
                let found = try await withTaskCancellationHandler {
                    try await work.value
                } onCancel: {
                    work.cancel()
                }
                merge(found, from: job)
            } catch is CancellationError {
                scanError = "Scan stopped. Your previous results are still here."
            } catch {
                scanError = "The scan could not finish."
            }
            ticker.cancel()
            runningJob = nil
            await refresh()
        }
    }

    func stopScan() { scanTask?.cancel() }

    nonisolated private static func perform(_ job: Job, _ scanner: DiskScanner, _ activity: ScanActivity) throws -> ScanReport {
        var found = ScanReport()
        switch job {
        case .smart:
            found = try scanner.smartScan(activity: activity)
        case .junk:
            found.junk = try scanner.junk(apps: scanner.installedApps(activity: activity), activity: activity)
        case .apps:
            let scan = try scanner.apps(activity: activity)
            found.apps = scan.apps
            found.leftovers = scan.leftovers
        case .large(let folder):
            found.large = try scanner.largeFiles(in: folder, activity: activity)
            found.largeFolder = folder
        case .duplicates(let folder):
            found.duplicates = try scanner.duplicates(in: folder, activity: activity)
            found.duplicateFolder = folder
        case .spaceMap(let folder):
            found.spaceMap = try scanner.spaceMap(of: folder, activity: activity)
        }
        return found
    }

    private func merge(_ found: ScanReport, from job: Job) {
        switch job {
        case .smart:
            let map = report.spaceMap
            report = found
            report.spaceMap = map
        case .spaceMap:
            report.spaceMap = found.spaceMap
            spaceMapDate = Date()
        case .junk: report.junk = found.junk
        case .apps:
            report.apps = found.apps
            report.leftovers = found.leftovers
        case .large:
            report.large = found.large
            report.largeFolder = found.largeFolder
        case .duplicates:
            report.duplicates = found.duplicates
            report.duplicateFolder = found.duplicateFolder
        }
    }

    /// Asks for a personal folder to scan.
    func chooseFolder(startingAt current: String?) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: current ?? home + "/Downloads")
        panel.prompt = "Scan"
        guard panel.runModal() == .OK, let url = panel.url,
              let path = PathSafety.realPath(url.path) else { return nil }
        guard scanner?.isPersonalFolder(path) == true else {
            scanError = "Choose a visible folder in your home folder, outside Library."
            return nil
        }
        return path
    }

    // MARK: - Cleanup

    func items(_ ids: Set<UUID>) -> [CleanupTarget] {
        let targets = report.targets
        return ids.compactMap { targets[$0] }
    }

    func clean(_ ids: Set<UUID>) async {
        guard !cleaning, runningJob == nil, !isDemo else { return }
        lastFreed = nil
        let chosen: [CleanupTarget]
        do {
            chosen = try Selection.resolve(Array(ids), from: report.targets)
        } catch {
            cleanupSummary = switch error {
            case .overlapping: "Some chosen items are inside others. Choose each item once."
            case .removesKeeper: "Keep one copy in each duplicate group."
            case .tooMany(let limit): "Choose at most \(limit) items at a time."
            case .empty, .repeatedID, .unknownItem: "The results changed. Review the items and try again."
            }
            return
        }
        cleaning = true
        defer { cleaning = false }
        let cleaner = Cleaner(runningApps: SystemProcesses(), history: historyStore)
        let outcomes = await cleaner.clean(chosen, apps: report.appBundles)

        let byID = Dictionary(uniqueKeysWithValues: chosen.map { ($0.id, $0) })
        var forgotten = Set<String>()
        var freed: Int64 = 0
        var counts: [CleanupStatus: Int] = [:]
        for outcome in outcomes {
            counts[outcome.status, default: 0] += 1
            guard let target = byID[outcome.id] else { continue }
            if outcome.status == .moved { freed += target.bytes }
            if outcome.status == .moved || outcome.status == .changed { forgotten.insert(target.path) }
        }
        report.forget(forgotten)

        var parts: [String] = []
        if let moved = counts[.moved] {
            parts.append("Moved \(moved) \(moved == 1 ? "item" : "items") to the Trash, \(freed.formatted(.byteCount(style: .file))).")
        }
        if let running = counts[.running] {
            parts.append("Left \(running) alone because \(running == 1 ? "its app is" : "their apps are") open.")
        }
        if let inUse = counts[.inUse] {
            parts.append("Left \(inUse) alone because \(inUse == 1 ? "it is" : "they are") in use by a running program.")
        }
        if let changed = counts[.changed] {
            parts.append("Left \(changed) alone because \(changed == 1 ? "it" : "they") changed since the scan.")
        }
        if let failed = counts[.failed] { parts.append("\(failed) could not be moved.") }
        cleanupSummary = parts.joined(separator: " ")
        lastFreed = freed
        await refresh()
    }

    // MARK: - History

    func restore(_ entry: CleanupHistory.Entry) async {
        guard let historyStore else { return }
        do {
            try await historyStore.restore(entry.id)
            historyError = nil
        } catch {
            historyError = switch error {
            case .notInTrash: "“\(entry.name)” is no longer in the Trash."
            case .destinationTaken: "Something new is already at “\(entry.name)”’s old location."
            case .destinationFolderMissing: "The folder “\(entry.name)” came from no longer exists."
            case .unknownEntry, .moveFailed: "“\(entry.name)” could not be put back."
            }
        }
        history = await historyStore.all
        storage = Self.readStorage()
    }

    private static func readStorage() -> Storage? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? home.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return Storage(total: Int64(total), available: available)
    }
}
