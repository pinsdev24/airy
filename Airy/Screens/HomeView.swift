import CleanerKit
import SwiftUI

/// Smart Scan: the first screen. A sky with one button, a live view of the scan, then everything it found.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    private var scanning: Bool { model.runningJob == .smart }

    var body: some View {
        ZStack {
            Theme.homeSky(scheme).ignoresSafeArea()
            BubbleField(count: scanning ? 40 : 24, speed: scanning ? 3.2 : 1).ignoresSafeArea()
            Group {
                if scanning {
                    HomeScanning()
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else if model.report.hasResults {
                    HomeResults()
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                } else {
                    HomeIdle()
                        .transition(.opacity)
                }
            }
            .environment(\.colorScheme, .dark)
            .foregroundStyle(.white)
        }
        .animation(Theme.spring, value: scanning)
        .animation(Theme.spring, value: model.report.hasResults)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .navigationTitle(Destination.smartScan.title)
    }
}

// MARK: - Idle

private struct HomeIdle: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            StorageBadge(storage: model.storage)
                .padding(.top, Theme.Space.s)
            Spacer(minLength: Theme.Space.s)
            ScanOrb(title: "Scan") { model.scan(.smart) }
                .disabled(model.runningJob != nil || model.scanner == nil)
            Spacer(minLength: Theme.Space.s).frame(maxHeight: Theme.Space.l)
            VStack(spacing: Theme.Space.s) {
                Text("Give your Mac some air")
                    .font(Theme.display(32, .bold))
                Text("One scan finds caches, old logs, leftovers of removed apps, large files and duplicates. Nothing leaves until you say so, and everything goes to the Trash first.")
                    .font(.body).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 540)
            }
            CoverageRow()
                .padding(.top, Theme.Space.l)
            if model.runningJob != nil {
                Text("Another scan is running. It will finish first.")
                    .font(.callout).foregroundStyle(.secondary).padding(.top, Theme.Space.m)
            }
            if let error = model.scanError {
                Text(error).font(.callout).foregroundStyle(.secondary).padding(.top, Theme.Space.m)
            }
            Spacer(minLength: Theme.Space.m)
            if model.fullDiskAccess == .denied {
                AccessBanner()
            }
            Spacer(minLength: Theme.Space.m).frame(maxHeight: Theme.Space.xl)
        }
        .padding(.horizontal, Theme.Space.hero)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The big glass button in the middle of the sky.
struct ScanOrb: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ZStack {
                PulseRings().frame(width: 240, height: 240).opacity(isEnabled ? 1 : 0)
                Circle()
                    .fill(RadialGradient(colors: [.white.opacity(0.10), .white.opacity(0.32)],
                                         center: UnitPoint(x: 0.5, y: 0.62), startRadius: 10, endRadius: 96))
                    .background(Circle().fill(Theme.skyDeep.opacity(0.25)))
                    .overlay {
                        Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.15)],
                                                             startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                    }
                    .overlay(alignment: .top) {
                        Ellipse().fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.05)],
                                                      startPoint: .top, endPoint: .bottom))
                            .frame(width: 84, height: 34).padding(.top, 10)
                    }
                    .shadow(color: .black.opacity(0.22), radius: 26, y: 12)
                    .frame(width: 164, height: 164)
                Text(title)
                    .font(Theme.display(30, .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            }
            .frame(width: 240, height: 240)
            .scaleEffect(hovering && isEnabled ? 1.04 : 1)
            .opacity(isEnabled ? 1 : 0.55)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Theme.spring) { hovering = inside } }
        .keyboardShortcut(.defaultAction)
        .accessibilityLabel("Start Smart Scan")
    }
}

/// "Macintosh HD, 121 GB free of 494 GB" with a small bar.
private struct StorageBadge: View {
    let storage: AppModel.Storage?

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "internaldrive.fill").foregroundStyle(.white.opacity(0.9))
            if let storage {
                Text("Macintosh HD").font(.callout.weight(.semibold))
                StorageBar(fraction: storage.usedFraction, height: 5, track: .white.opacity(0.2))
                    .frame(width: 90)
                Text("\(storage.available.sizeText) free of \(storage.total.sizeText)")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
            } else {
                Text("Reading your disk…").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .glass(cornerRadius: 100)
    }
}

/// What the Smart Scan looks at, as four small glass chips.
private struct CoverageRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            ForEach([Destination.junk, .large, .duplicates, .uninstaller]) { destination in
                Button {
                    model.destination = destination
                } label: {
                    HStack(spacing: 7) {
                        IconTile(destination, size: 20)
                        Text(destination == .uninstaller ? "App leftovers" : destination.title)
                            .font(.callout.weight(.medium))
                    }
                    .padding(.leading, 6).padding(.trailing, 12).padding(.vertical, 6)
                    .glass(cornerRadius: 100)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Asks for Full Disk Access, on the sky.
private struct AccessBanner: View {
    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "lock.shield.fill").font(.title3).foregroundStyle(Theme.caution)
            VStack(alignment: .leading, spacing: 0) {
                Text("Airy can't see every folder yet").font(.callout.weight(.semibold))
                Text("Full Disk Access lets it include the caches and logs macOS protects.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: Theme.Space.m)
            Button("Give Access") { FullDiskAccess.openSettings() }
                .buttonStyle(GlassButtonStyle())
        }
        .padding(.leading, Theme.Space.l).padding(.trailing, Theme.Space.s).padding(.vertical, Theme.Space.s)
        .frame(maxWidth: 600)
        .glass(cornerRadius: Theme.Radius.large)
    }
}

// MARK: - Scanning

private struct HomeScanning: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Spacer(minLength: 0)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [.white.opacity(0.06), .white.opacity(0.24)],
                                         center: UnitPoint(x: 0.5, y: 0.6), startRadius: 20, endRadius: 115))
                    .background(Circle().fill(Theme.skyDeep.opacity(0.2)))
                    .overlay { Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1) }
                    .frame(width: 210, height: 210)
                Circle().stroke(.white.opacity(0.14), lineWidth: 8).frame(width: 240, height: 240)
                SweepRing(tint: .white, lineWidth: 8).frame(width: 240, height: 240)
                VStack(spacing: 2) {
                    Text(model.progress.entries.formatted())
                        .font(Theme.display(40, .bold)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text("items checked").font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, Theme.Space.m)
            Text(model.progress.phase)
                .font(Theme.display(26, .semibold))
                .contentTransition(.opacity)
                .animation(.easeInOut, value: model.progress.phase)
            Text(model.progress.location.isEmpty ? " " : model.display(model.progress.location))
                .font(.caption.monospaced()).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, Theme.Space.m).padding(.vertical, 5)
                .glass(cornerRadius: 100)
                .frame(maxWidth: 540)
            ScanSteps(current: model.progress.step)
                .padding(.top, Theme.Space.l)
            Button("Stop Scan") { model.stopScan() }
                .buttonStyle(GlassButtonStyle())
                .keyboardShortcut(.cancelAction)
                .padding(.top, Theme.Space.l)
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.hero)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The four parts of a Smart Scan, ticked off as they finish.
private struct ScanSteps: View {
    let current: Int
    private let steps: [(title: String, destination: Destination)] = [
        ("Apps", .uninstaller), ("Junk", .junk), ("Large files", .large), ("Duplicates", .duplicates),
    ]

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                let done = index < current
                let active = index == current
                HStack(spacing: 7) {
                    ZStack {
                        if done {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.safe)
                        } else if active {
                            ProgressView().controlSize(.small).tint(.white)
                        } else {
                            Image(systemName: "circle.dotted").foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 18, height: 18)
                    Text(step.title)
                        .font(.callout.weight(active ? .semibold : .regular))
                        .foregroundStyle(done || active ? .primary : .secondary)
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .glass(cornerRadius: 100)
                .opacity(done || active ? 1 : 0.7)
            }
        }
        .animation(Theme.spring, value: current)
    }
}

// MARK: - Results

private struct HomeResults: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false

    var body: some View {
        let report = model.report
        ScrollView {
            VStack(spacing: Theme.Space.xl) {
                HStack(alignment: .bottom, spacing: Theme.Space.xl) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label {
                            Text("Scan complete" + (report.scannedAt.map { ", \($0.shortRelative)" } ?? ""))
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.safe)
                        }
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                        Text(report.reclaimableBytes.sizeText)
                            .font(Theme.display(56, .bold)).monospacedDigit()
                            .contentTransition(.numericText())
                        Text(report.reclaimableBytes > 0
                             ? "found in \(counted(report.reclaimableCount, "item")) you may not need"
                             : "Nothing to clean up. Your Mac is in good shape.")
                            .font(.title3).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: Theme.Space.l)
                    VStack(alignment: .trailing, spacing: Theme.Space.s) {
                        if model.safeBytes > 0 {
                            Button {
                                confirming = true
                            } label: {
                                Label("Clean \(model.safeBytes.sizeText)", systemImage: "sparkles")
                            }
                            .buttonStyle(HeroButtonStyle())
                            .disabled(model.cleaning || model.runningJob != nil)
                            Text("Caches, old logs, build data and app leftovers")
                                .font(.caption).foregroundStyle(.secondary)
                        } else if report.junk != nil {
                            Label {
                                Text("Junk cleaned")
                            } icon: {
                                Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.safe)
                            }
                            .font(.callout.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .glass(cornerRadius: 100)
                        }
                        Button("Scan Again") { model.scan(.smart) }
                            .buttonStyle(GlassButtonStyle())
                            .disabled(model.runningJob != nil || model.cleaning)
                    }
                }
                if model.cleaning {
                    HStack(spacing: Theme.Space.m) {
                        ProgressView().controlSize(.small)
                        Text("Moving items to the Trash…").font(.callout)
                        Spacer()
                    }
                    .padding(Theme.Space.l).glass()
                } else if let summary = model.cleanupSummary {
                    GlassNote(symbol: (model.lastFreed ?? 0) > 0 ? "checkmark.circle.fill" : "info.circle.fill",
                              tint: (model.lastFreed ?? 0) > 0 ? Theme.safe : Theme.skyTop,
                              text: summary + " You can put anything back from History.",
                              action: ("History", { model.destination = .history }),
                              dismiss: { withAnimation(Theme.spring) { model.cleanupSummary = nil } })
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if !report.denied.isEmpty, model.fullDiskAccess != .granted {
                    GlassNote(symbol: "lock.shield.fill", tint: Theme.caution,
                              text: "macOS kept Airy out of \(counted(report.denied.count, "folder")). Full Disk Access lets Airy include them.",
                              action: ("Open Settings", { FullDiskAccess.openSettings() }))
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.l), GridItem(.flexible(), spacing: Theme.Space.l)],
                          spacing: Theme.Space.l) {
                    ResultCard(destination: .junk, bytes: report.junkBytes ?? 0,
                               caption: counted(report.junkItems.count, "item"),
                               lines: Self.lines(report.junkItems), emptyText: "All clean")
                    ResultCard(destination: .large, bytes: report.large?.items.totalBytes ?? 0,
                               caption: counted(report.large?.items.count ?? 0, "file") + " in " +
                                   (report.largeFolder.map(model.display) ?? "your home folder"),
                               lines: Self.lines(report.large?.items ?? []))
                    ResultCard(destination: .duplicates, bytes: report.duplicateBytes,
                               caption: counted(report.duplicates?.items.count ?? 0, "group") + " in " +
                                   (report.duplicateFolder.map(model.display) ?? "Downloads"),
                               lines: (report.duplicates?.items ?? []).sorted { $0.reclaimable > $1.reclaimable }.prefix(3).map {
                                   CardLine(path: $0.keeper.path, name: "\($0.keeper.name)  ×\($0.copies.count + 1)", bytes: $0.reclaimable)
                               })
                    ResultCard(destination: .uninstaller, bytes: report.appBytes,
                               caption: counted(report.apps?.items.count ?? 0, "app") + " with their Library files",
                               lines: (report.apps?.items ?? []).sorted { $0.totalBytes > $1.totalBytes }.prefix(3).map {
                                   CardLine(path: $0.bundle.path, name: $0.bundle.name, bytes: $0.totalBytes)
                               },
                               emptyText: "No apps found")
                }
            }
            .padding(.horizontal, Theme.Space.hero)
            .padding(.top, Theme.Space.xl)
            .padding(.bottom, Theme.Space.hero)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .animation(Theme.spring, value: model.cleanupSummary)
        .confirmationDialog("Move \(counted(model.safeItems.count, "item")), \(model.safeBytes.sizeText), to the Trash?",
                            isPresented: $confirming) {
            Button("Clean \(model.safeBytes.sizeText)") {
                Task { await model.cleanSafeItems() }
            }
        } message: {
            Text("These are caches, old logs, build data and leftovers of removed apps. Airy checks each item again first and skips anything an open app is using. You can put everything back from History.")
        }
    }

    static func lines(_ items: [CleanupTarget]) -> [CardLine] {
        items.sorted { $0.bytes > $1.bytes }.prefix(3).map { CardLine(path: $0.path, name: $0.name, bytes: $0.bytes) }
    }
}

struct CardLine: Identifiable {
    var id: String { path }
    let path: String
    let name: String
    let bytes: Int64
}

/// One tool's share of the Smart Scan: its total and its three biggest finds.
private struct ResultCard: View {
    @Environment(AppModel.self) private var model
    let destination: Destination
    let bytes: Int64
    let caption: String
    let lines: [CardLine]
    var emptyText = "Nothing found"
    @State private var hovering = false

    var body: some View {
        Button {
            model.destination = destination
        } label: {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(spacing: Theme.Space.m) {
                    IconTile(destination, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(destination.title).font(.headline)
                        Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: Theme.Space.s)
                    Text(bytes.sizeText).font(Theme.display(22)).monospacedDigit()
                        .foregroundStyle(bytes > 0 ? .primary : .secondary)
                }
                Divider().overlay(.white.opacity(0.12))
                VStack(spacing: 7) {
                    if lines.isEmpty {
                        HStack(spacing: Theme.Space.s) {
                            Image(systemName: "checkmark.circle").foregroundStyle(Theme.safe)
                            Text(emptyText).foregroundStyle(.secondary)
                            Spacer()
                        }
                        .font(.callout)
                        .frame(height: 20)
                    }
                    ForEach(lines) { line in
                        HStack(spacing: Theme.Space.s) {
                            FileIcon(path: line.path, size: 18)
                            Text(line.name).font(.callout).lineLimit(1)
                            Spacer(minLength: Theme.Space.s)
                            Text(line.bytes.sizeText).font(.callout).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(minHeight: 74, alignment: .top)
                HStack {
                    Spacer()
                    Text("Review").font(.callout.weight(.semibold))
                    Image(systemName: "chevron.right").font(.caption.weight(.bold))
                }
                .foregroundStyle(destination.tint.mix(with: .white, by: 0.35))
            }
            .padding(Theme.Space.l)
            .glass(cornerRadius: Theme.Radius.large)
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                    .strokeBorder(destination.tint.opacity(hovering ? 0.7 : 0), lineWidth: 1.5)
            }
            .scaleEffect(hovering ? 1.01 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Theme.spring) { hovering = inside } }
    }
}

/// A note on the sky, after a cleanup or when something needs attention.
private struct GlassNote: View {
    let symbol: String
    let tint: Color
    let text: String
    var action: (String, () -> Void)?
    var dismiss: (() -> Void)?

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: symbol).font(.title3).foregroundStyle(tint)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Theme.Space.s)
            if let action {
                Button(action.0, action: action.1).buttonStyle(GlassButtonStyle())
            }
            if let dismiss {
                Button(action: dismiss) { Image(systemName: "xmark").font(.caption.weight(.bold)) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel("Dismiss")
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .glass()
    }
}
