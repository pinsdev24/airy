import CleanerKit
import Foundation
import Observation

/// App-wide state the sidebar, the overview and the menu bar share.
@MainActor @Observable
final class AppModel {
    struct Storage: Equatable {
        var total: Int64
        var available: Int64
        var used: Int64 { max(0, total - available) }
        var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
    }

    var storage: Storage?
    var fullDiskAccess: FullDiskAccess.Status = .unknown
    var history: [CleanupHistory.Entry] = []
    var historyError: String?

    private let historyStore: CleanupHistory?

    init() {
        historyStore = (try? CleanupHistory.defaultFile()).map(CleanupHistory.init(file:))
    }

    func refresh() async {
        storage = Self.readStorage()
        fullDiskAccess = FullDiskAccess.status()
        history = await historyStore?.all ?? []
    }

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
