import Foundation

/// Every cleanup Airy has done, kept so items can be put back while they are still in the Trash.
public actor CleanupHistory {
    public struct Entry: Codable, Identifiable, Hashable, Sendable {
        public var id = UUID()
        public var date = Date()
        public let name: String
        public let kind: ItemKind
        public let bytes: Int64
        public let originalPath: String
        public let trashedPath: String?

        public init(name: String, kind: ItemKind, bytes: Int64, originalPath: String, trashedPath: String?) {
            self.name = name
            self.kind = kind
            self.bytes = bytes
            self.originalPath = originalPath
            self.trashedPath = trashedPath
        }
    }

    public enum RestoreError: Error, Equatable, Sendable {
        case unknownEntry
        case notInTrash
        case destinationTaken
        case destinationFolderMissing
        case moveFailed
    }

    public static let keep = 5_000

    private let file: URL
    private var entries: [Entry]

    /// Loads the history stored at `file`. A missing or unreadable file starts an empty history.
    public init(file: URL) {
        self.file = file
        let data = try? Data(contentsOf: file)
        entries = data.flatMap { try? Self.decoder.decode([Entry].self, from: $0) } ?? []
    }

    /// The default location, in Application Support.
    public static func defaultFile() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        return support.appending(path: "Airy/history.json")
    }

    /// Newest first.
    public var all: [Entry] { entries.reversed() }

    public func record(_ new: [Entry]) {
        entries.append(contentsOf: new)
        if entries.count > Self.keep { entries.removeFirst(entries.count - Self.keep) }
        save()
    }

    /// Moves an item from the Trash back to where it was. Never overwrites anything.
    public func restore(_ id: UUID) throws(RestoreError) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { throw .unknownEntry }
        let entry = entries[index]
        guard let trashed = entry.trashedPath, FileIdentity.read(trashed) != nil else { throw .notInTrash }
        guard FileIdentity.read(entry.originalPath) == nil else { throw .destinationTaken }
        let parent = URL(fileURLWithPath: entry.originalPath).deletingLastPathComponent().path
        guard FileIdentity.read(parent)?.isDirectory == true else { throw .destinationFolderMissing }
        // rename(2) refuses to cross volumes and, with RENAME_EXCL, never replaces an existing item.
        guard renamex_np(trashed, entry.originalPath, UInt32(RENAME_EXCL)) == 0 else { throw .moveFailed }
        entries.remove(at: index)
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoder.encode(entries).write(to: file, options: .atomic)
        } catch {
            // History is a convenience; a failed write must never block cleanup.
        }
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
