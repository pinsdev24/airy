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
        /// Which item went to the Trash, so Airy never puts back a different item that later took its name there.
        public let trashedDevice: Int32?
        public let trashedInode: UInt64?

        public init(name: String, kind: ItemKind, bytes: Int64, originalPath: String, trashedPath: String?,
                    trashedDevice: Int32? = nil, trashedInode: UInt64? = nil) {
            self.name = name
            self.kind = kind
            self.bytes = bytes
            self.originalPath = originalPath
            self.trashedPath = trashedPath
            self.trashedDevice = trashedDevice
            self.trashedInode = trashedInode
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

    /// Loads the history stored at `file`. A missing file starts an empty history.
    ///
    /// A file that cannot be read as history is kept next to it under another name before a new history starts,
    /// so the record of what is in the Trash is never overwritten.
    public init(file: URL) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else {
            entries = []
            return
        }
        if let decoded = try? Self.decoder.decode([Entry].self, from: data) {
            entries = decoded
        } else {
            entries = []
            let stamp = Int(Date().timeIntervalSince1970)
            let aside = file.deletingPathExtension().appendingPathExtension("unreadable-\(stamp).json")
            try? FileManager.default.moveItem(at: file, to: aside)
        }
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
        // Only an item still in a Trash folder, reached without links, and the very item Airy moved there.
        guard let trashed = entry.trashedPath, Self.isInTrash(trashed), PathSafety.realPath(trashed) == trashed,
              let now = FileIdentity.read(trashed), now.device == entry.trashedDevice, now.inode == entry.trashedInode
        else { throw .notInTrash }
        guard PathSafety.isNormalizedAbsolute(entry.originalPath) else { throw .moveFailed }
        guard FileIdentity.read(entry.originalPath) == nil else { throw .destinationTaken }
        let parent = URL(fileURLWithPath: entry.originalPath).deletingLastPathComponent().path
        // The folder it goes back to must be reached without links, so it cannot land somewhere else.
        guard FileIdentity.read(parent)?.isDirectory == true, PathSafety.realPath(parent) == parent
        else { throw .destinationFolderMissing }
        // rename(2) refuses to cross volumes and, with RENAME_EXCL, never replaces an existing item.
        guard renamex_np(trashed, entry.originalPath, UInt32(RENAME_EXCL)) == 0 else { throw .moveFailed }
        entries.remove(at: index)
        save()
    }

    /// Inside the user's Trash (`~/.Trash`) or a volume's (`/Volumes/Disk/.Trashes/501`).
    static func isInTrash(_ path: String) -> Bool {
        guard PathSafety.isNormalizedAbsolute(path) else { return false }
        return PathSafety.components(path).dropLast().contains { $0 == ".Trash" || $0 == ".Trashes" }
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
