import CleanerKit
import Foundation

extension Array where Element == CleanupTarget {
    var totalBytes: Int64 { reduce(0) { $0 + $1.bytes } }
}

extension ScanReport {
    var junkBytes: Int64? { junk == nil && leftovers.isEmpty ? nil : junkItems.totalBytes }
    var duplicateBytes: Int64 { duplicates?.items.reduce(0) { $0 + $1.reclaimable } ?? 0 }
    var appBytes: Int64 { apps?.items.reduce(0) { $0 + $1.totalBytes } ?? 0 }
    var hasResults: Bool { junk != nil || large != nil || duplicates != nil || apps != nil }
    /// What the Smart Scan could free: junk, duplicate copies and large files, each file once,
    /// because a large file can also be a duplicate copy. Apps are listed apart.
    private var reclaimableItems: [CleanupTarget] {
        var seen = Set<String>()
        let all = junkItems + (duplicates?.items.flatMap(\.copies) ?? []) + (large?.items ?? [])
        return all.filter { seen.insert($0.path).inserted }
    }
    var reclaimableBytes: Int64 { reclaimableItems.totalBytes }
    var reclaimableCount: Int { reclaimableItems.count }
    /// When the oldest section of these results was scanned.
    var scannedAt: Date? { [junk?.scannedAt, large?.scannedAt, duplicates?.scannedAt, apps?.scannedAt].compactMap { $0 }.min() }

    /// Folders macOS refused to open in any section of this report.
    var denied: [String] {
        var all = Set<String>()
        all.formUnion(junk?.denied ?? [])
        all.formUnion(large?.denied ?? [])
        all.formUnion(duplicates?.denied ?? [])
        all.formUnion(apps?.denied ?? [])
        return all.sorted()
    }
}

extension ItemKind {
    var label: String {
        switch self {
        case .cache: "Cache"
        case .log: "Log"
        case .build: "Build data"
        case .installer: "Installer"
        case .large: "Large file"
        case .duplicate: "Copy"
        case .app: "App"
        case .preference: "Preferences"
        case .state: "Saved state"
        case .web: "Web data"
        case .support: "App data"
        case .container: "Container"
        case .script: "Scripts"
        }
    }
}
