import AppKit
import Foundation

/// Whether macOS lets Airy read protected parts of the home folder.
///
/// There is no API to ask directly, so Airy tries to read a folder that macOS always protects.
/// A grant is tied to Airy's code signature, which is why releases are signed with a stable Developer ID.
enum FullDiskAccess {
    enum Status { case unknown, granted, denied }

    static func status() -> Status {
        let home = NSHomeDirectory()
        let probes = [home + "/Library/Safari", home + "/Library/Containers/com.apple.stocks",
                      "/Library/Application Support/com.apple.TCC"]
        var sawProbe = false
        for probe in probes where FileManager.default.fileExists(atPath: probe) {
            sawProbe = true
            if (try? FileManager.default.contentsOfDirectory(atPath: probe)) != nil { return .granted }
        }
        return sawProbe ? .denied : .unknown
    }

    /// Opens System Settings at Privacy & Security, Full Disk Access.
    @MainActor static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
