import Foundation

/// What kind of thing a cleanup item is. Shown in the UI and kept in history.
public enum ItemKind: String, Codable, Sendable, CaseIterable {
    case cache, log, build, installer, large, duplicate, app
    case preference, state, web, support, container, script
}

/// One item a scan offers for cleanup.
///
/// The UI only ever sees and sends back `id`. Everything needed to verify the item again
/// right before it moves stays here, in the engine.
public struct CleanupTarget: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let file: VerifiedFile
    public let name: String
    public let kind: ItemKind
    public let bytes: Int64
    public let modified: Date
    /// The app bundle this item belongs to. Cleanup is refused while that app is running.
    public var ownerApp: String?
    /// For a duplicate copy: the file that is kept. It must still be intact for the copy to move.
    public var keeper: VerifiedFile?

    public init(id: UUID = UUID(), file: VerifiedFile, name: String, kind: ItemKind, bytes: Int64,
                modified: Date? = nil, ownerApp: String? = nil, keeper: VerifiedFile? = nil) {
        self.id = id
        self.file = file
        self.name = Self.safeLabel(name)
        self.kind = kind
        self.bytes = bytes
        self.modified = modified ?? file.identity.modifiedDate
        self.ownerApp = ownerApp
        self.keeper = keeper
    }

    public var path: String { file.path }

    /// Replaces control and bidirectional-override characters so a file name cannot disguise itself.
    public static func safeLabel(_ name: String) -> String {
        var view = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            switch scalar.value {
            case 0x00...0x1F, 0x7F...0x9F, 0x202A...0x202E, 0x2066...0x2069:
                view.append("\u{FFFD}")
            default:
                view.append(scalar)
            }
        }
        return String(view)
    }
}
