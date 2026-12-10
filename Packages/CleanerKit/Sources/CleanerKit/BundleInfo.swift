import Foundation

/// The identifier and version from an app's Info.plist, read defensively.
public struct BundleInfo: Sendable, Equatable {
    public var identifier: String?
    public var version: String?

    static let maxPlistBytes: Int64 = 512 * 1024

    /// Reads `Contents/Info.plist` inside `app`, refusing links, oversized files and files that change while read.
    static func read(app: String, in boundary: Boundary) -> BundleInfo {
        let plist = app + "/Contents/Info.plist"
        guard let before = boundary.inspect(plist), before.isRegularFile, before.size <= maxPlistBytes,
              PathSafety.realPath(plist) == plist,
              let handle = FileHandle(forReadingAtPath: plist)
        else { return BundleInfo() }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: Int(maxPlistBytes) + 1),
              Int64(data.count) == before.size,
              let after = FileIdentity.read(plist), after.isSameItem(as: before)
        else { return BundleInfo() }
        return parse(data)
    }

    static func parse(_ data: Data) -> BundleInfo {
        guard data.count <= maxPlistBytes,
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return BundleInfo() }
        let identifier = plist["CFBundleIdentifier"] as? String
        let version = plist["CFBundleShortVersionString"] as? String
        return BundleInfo(identifier: identifier.flatMap { isBundleIdentifier($0) ? $0 : nil },
                          version: version.flatMap { isVersion($0) ? $0 : nil })
    }

    static let identifierCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")

    /// Two or more dot-separated parts of letters, digits and hyphens. `minimumParts` 3 matches cache folder names.
    static func isBundleIdentifier(_ value: String, minimumParts: Int = 2) -> Bool {
        guard value.count <= 255 else { return false }
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count >= minimumParts && parts.allSatisfy { part in
            !part.isEmpty && part.unicodeScalars.allSatisfy(identifierCharacters.contains)
        }
    }

    static func isVersion(_ value: String) -> Bool {
        let allowed = identifierCharacters.union(CharacterSet(charactersIn: ".+ _"))
        return (1...35).contains(value.count) && value.unicodeScalars.allSatisfy(allowed.contains)
    }
}
