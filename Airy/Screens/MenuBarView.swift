import AppKit
import SwiftUI

/// The menu bar card: disk space at a glance and a one-click Smart Scan.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.m) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Airy").font(Theme.display(17, .bold))
                    Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
            }
            if let storage = model.storage {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Label("Macintosh HD", systemImage: "internaldrive.fill").font(.callout.weight(.medium))
                        Spacer()
                        Text(storage.usedFraction.formatted(.percent.precision(.fractionLength(0))) + " full")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    StorageBar(fraction: storage.usedFraction, height: 7)
                    Text("\(storage.available.sizeText) free of \(storage.total.sizeText)")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                .padding(Theme.Space.m)
                .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: 10, style: .continuous))
            }
            if let job = model.runningJob {
                HStack(spacing: Theme.Space.s) {
                    ProgressView().controlSize(.small)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(job == .smart ? "Smart Scan running" : model.progress.phase).font(.callout.weight(.medium))
                        Text("\(model.progress.entries.formatted()) items checked")
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            } else if model.report.reclaimableBytes > 0 {
                Button {
                    show(.smartScan)
                } label: {
                    HStack {
                        Image(systemName: "sparkles").foregroundStyle(Theme.skyMid)
                        Text("Last scan found \(model.report.reclaimableBytes.sizeText)").font(.callout)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            Button {
                show(.smartScan)
                model.scan(.smart)
            } label: {
                Label("Run Smart Scan", systemImage: "bubbles.and.sparkles").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle())
            .disabled(model.runningJob != nil || model.cleaning)
            Divider()
            HStack {
                Button("Open Airy") { show(nil) }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(Theme.Space.l)
        .frame(width: 290)
        .task { await model.refresh() }
    }

    private var status: String {
        if model.runningJob != nil { return "Scanning…" }
        if let freed = model.lastFreed, freed > 0 { return "Freed \(freed.sizeText) last time" }
        return "Ready when you are"
    }

    /// Brings the main window forward, opening it if it was closed.
    private func show(_ destination: Destination?) {
        if let destination { model.destination = destination }
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
        }
    }
}
