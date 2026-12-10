import CleanerKit
import Foundation

extension Array where Element == CleanupTarget {
    var totalBytes: Int64 { reduce(0) { $0 + $1.bytes } }
}

extension ScanReport {
    var junkItems: [CleanupTarget] { (junk?.items ?? []) + leftovers }
    var junkBytes: Int64? { junk == nil && leftovers.isEmpty ? nil : junkItems.totalBytes }
    var duplicateBytes: Int64 { duplicates?.items.reduce(0) { $0 + $1.reclaimable } ?? 0 }
    var appBytes: Int64 { apps?.items.reduce(0) { $0 + $1.totalBytes } ?? 0 }
    var hasResults: Bool { junk != nil || large != nil || duplicates != nil || apps != nil }
    /// What the Smart Scan could free: junk, large files and duplicate copies. Apps are listed apart.
    var reclaimableBytes: Int64 { (junkBytes ?? 0) + (large?.items.totalBytes ?? 0) + duplicateBytes }
    var reclaimableCount: Int {
        junkItems.count + (large?.items.count ?? 0) + (duplicates?.items.reduce(0) { $0 + $1.copies.count } ?? 0)
    }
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
