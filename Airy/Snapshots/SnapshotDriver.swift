#if DEBUG
// Screenshot mode exists in debug builds only (see AiryApp).
import AppKit
import CleanerKit
import SwiftUI

/// Steps Airy through every screen with sample results, saves a picture of each, then quits.
///
/// Only runs when AIRY_SNAPSHOTS is set (see AiryApp). CI uses it so the design can be reviewed from a pull request.
@MainActor
final class SnapshotDriver {
    private let model: AppModel
    private let demo: DemoData
    private let output: URL

    init(model: AppModel, demo: DemoData, output: URL) {
        self.model = model
        self.demo = demo
        self.output = output
    }

    private struct Shot {
        let name: String
        var dark = false
        var wait: Duration = .milliseconds(1200)
        let setup: @MainActor (AppModel, DemoData) -> Void
    }

    private static func progress(_ phase: String, _ location: String, _ entries: Int, step: Int = -1) -> ScanActivity.Progress {
        var progress = ScanActivity.Progress()
        progress.phase = phase
        progress.location = location
        progress.entries = entries
        progress.step = step
        return progress
    }

    private var shots: [Shot] {
        [
            Shot(name: "01-home") { model, _ in
                model.report = ScanReport()
                model.fullDiskAccess = .denied
            },
            Shot(name: "02-home-dark", dark: true) { model, _ in model.report = ScanReport() },
            Shot(name: "03-home-scanning", wait: .milliseconds(1800)) { model, demo in
                model.report = ScanReport()
                model.runningJob = .smart
                model.progress = Self.progress("Measuring caches", demo.home + "/Library/Caches/com.pixelfern.Pixelfern/Data", 48_213, step: 1)
            },
            Shot(name: "04-home-results") { _, _ in },
            Shot(name: "05-home-results-dark", dark: true) { _, _ in },
            Shot(name: "06-home-cleaned") { model, demo in
                var report = demo.report
                report.forget(Set(report.junkItems.map(\.path)))
                model.report = report
                model.lastFreed = demo.report.junkItems.totalBytes
                model.cleanupSummary = "Moved \(demo.report.junkItems.count) items to the Trash, \(demo.report.junkItems.totalBytes.sizeText)."
            },
            Shot(name: "07-junk") { model, _ in model.destination = .junk },
            Shot(name: "08-junk-dark", dark: true) { model, _ in model.destination = .junk },
            Shot(name: "09-large") { model, _ in model.destination = .large },
            Shot(name: "10-duplicates") { model, _ in model.destination = .duplicates },
            Shot(name: "11-uninstaller") { model, _ in model.destination = .uninstaller },
            Shot(name: "12-uninstaller-dark", dark: true) { model, _ in model.destination = .uninstaller },
            Shot(name: "12b-uninstaller-open-app") { model, demo in
                // The biggest app, shown first, is open: its warning must not push the window around.
                let biggest = demo.report.apps?.items.max { $0.totalBytes < $1.totalBytes }
                model.demoRunningApps = Set([biggest?.identifier].compactMap { $0 })
                model.destination = .uninstaller
            },
            Shot(name: "13-spacemap") { model, _ in model.destination = .spaceMap },
            Shot(name: "14-spacemap-dark", dark: true) { model, _ in model.destination = .spaceMap },
            Shot(name: "15-spacemap-scanning", wait: .milliseconds(1800)) { model, demo in
                model.destination = .spaceMap
                model.report.spaceMap = nil
                model.runningJob = .spaceMap(demo.home)
                model.progress = Self.progress("Measuring folders", demo.home + "/Library/Containers/com.apple.mail/Data", 182_044)
            },
            Shot(name: "16-spacemap-intro") { model, _ in
                model.destination = .spaceMap
                model.report.spaceMap = nil
            },
            Shot(name: "17-history") { model, _ in model.destination = .history },
            Shot(name: "18-junk-intro") { model, _ in
                model.report = ScanReport()
                model.destination = .junk
            },
            Shot(name: "19-junk-scanning", wait: .milliseconds(1800)) { model, demo in
                model.report = ScanReport()
                model.destination = .junk
                model.runningJob = .junk
                model.progress = Self.progress("Finding old logs", demo.home + "/Library/Logs/DiagnosticReports", 9_412)
            },
            Shot(name: "20-onboarding", wait: .milliseconds(1800)) { model, _ in
                model.report = ScanReport()
                model.destination = .smartScan
                model.showOnboarding = true
            },
        ]
    }

    func run() async {
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try? await Task.sleep(for: .seconds(2))
        log("screen \(NSScreen.main?.frame ?? .zero), scale \(NSScreen.main?.backingScaleFactor ?? 0)")
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else {
            log("no main window among \(NSApp.windows.map { "\(type(of: $0))" })")
            exit(2)
        }
        let room = window.screen?.visibleFrame.size ?? NSScreen.main?.visibleFrame.size ?? NSSize(width: 1180, height: 800)
        window.setContentSize(NSSize(width: min(1180, room.width), height: min(760, room.height - 40)))
        window.center()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Wherever the pointer rests, it must not leave a hover highlight in the pictures.
        window.ignoresMouseEvents = true
        log("window \(window.frame)")

        for (index, shot) in shots.enumerated() {
            NSApp.appearance = NSAppearance(named: shot.dark ? .darkAqua : .aqua)
            // Without animation, each picture shows where a screen settles, not a frame of a transition.
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                reset()
                shot.setup(model, demo)
            }
            try? await Task.sleep(for: index == 0 ? .seconds(3) : shot.wait)
            capture(window, name: shot.name, compare: index == 0)
            if let sheet = window.attachedSheet {
                capture(sheet, name: shot.name + "-sheet", compare: false)
            }
        }
        reset()
        NSApp.appearance = NSAppearance(named: .aqua)
        await captureMenuBar()
        log("done")
        NSApp.terminate(nil)
    }

    private func reset() {
        model.showOnboarding = false
        model.demoRunningApps = []
        model.runningJob = nil
        model.progress = ScanActivity.Progress()
        model.cleanupSummary = nil
        model.lastFreed = nil
        model.fullDiskAccess = .granted
        model.destination = .smartScan
        model.report = demo.report
        model.report.spaceMap = demo.spaceMap
        model.spaceMapDate = Date().addingTimeInterval(-240)
    }

    private func captureMenuBar() async {
        let content = MenuBarView().environment(model).background(.background)
        let hosting = NSHostingView(rootView: content)
        let size = hosting.fittingSize
        let panel = NSWindow(contentRect: NSRect(x: 240, y: 240, width: size.width, height: size.height),
                             styleMask: [.borderless], backing: .buffered, defer: false)
        panel.contentView = hosting
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(1000))
        capture(panel, name: "21-menubar", compare: false)
        panel.orderOut(nil)
    }

    // MARK: - Capture

    /// Saves the window as the window server draws it. With `compare`, also saves the two fallbacks, to check them.
    private func capture(_ window: NSWindow, name: String, compare: Bool) {
        window.displayIfNeeded()
        if let image = Self.windowServerImage(window) {
            save(image, name: name)
        } else if let image = Self.viewImage(window) {
            log("\(name): window server capture failed, used the view instead")
            save(image, name: name)
        } else {
            log("\(name): capture failed")
        }
        guard compare else { return }
        if let image = Self.viewImage(window) { save(image, name: name + "-view") }
        let file = output.appendingPathComponent(name + "-screencapture.png").path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l\(window.windowNumber)", file]
        try? process.run()
        process.waitUntilExit()
    }

    /// CGWindowListCreateImage is gone from the macOS 15 SDK but still in the system; an app may capture its own windows.
    private static func windowServerImage(_ window: NSWindow) -> CGImage? {
        typealias Create = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let create = unsafeBitCast(symbol, to: Create.self)
        let includingWindow: UInt32 = 1 << 3
        let ignoreFramingBestResolution: UInt32 = (1 << 0) | (1 << 3)
        return create(.null, includingWindow, UInt32(window.windowNumber), ignoreFramingBestResolution)?.takeRetainedValue()
    }

    private static func viewImage(_ window: NSWindow) -> CGImage? {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.cgImage
    }

    private func save(_ image: CGImage, name: String) {
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        try? data.write(to: output.appendingPathComponent(name + ".png"))
        log("\(name): \(image.width)×\(image.height)")
    }

    private func log(_ message: String) {
        FileHandle.standardError.write(Data("SNAPSHOT \(message)\n".utf8))
    }
}
#endif
