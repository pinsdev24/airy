import CleanerKit
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                if model.fullDiskAccess == .denied { FullDiskAccessBanner() }
                StorageRing(storage: model.storage)
                    .frame(width: 230, height: 230)
                if model.runningJob == .smart {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text(model.progress.phase).font(.headline)
                        Text(model.display(model.progress.location)).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle).frame(maxWidth: 420)
                        Button("Stop") { model.stopScan() }
                    }
                } else {
                    Button {
                        model.scan(.smart)
                    } label: {
                        Text(model.report.hasResults ? "Scan Again" : "Scan").font(.title3.weight(.semibold)).frame(minWidth: 140)
                    }
                    .controlSize(.extraLarge)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.runningJob != nil || model.scanner == nil)
                }
                if let error = model.scanError { Text(error).foregroundStyle(.secondary) }
                if model.report.hasResults {
                    ResultsGrid()
                } else {
                    Text(Destination.smartScan.summary)
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .padding(40)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Smart Scan")
        .task { await model.refresh() }
    }
}

/// What the Smart Scan found, one tile per screen.
struct ResultsGrid: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let report = model.report
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
                tile(.junk, bytes: report.junkBytes ?? 0, detail: junkDetail)
                tile(.large, bytes: report.large?.items.totalBytes ?? 0, detail: largeDetail)
                tile(.duplicates, bytes: report.duplicateBytes, detail: duplicatesDetail)
                tile(.uninstaller, bytes: report.appBytes, detail: appsDetail)
            }
            .frame(maxWidth: 860)
            DeniedNotice(denied: report.denied).frame(maxWidth: 860)
        }
    }

    private var junkDetail: String { Self.count(model.report.junkItems.count, "item") }

    private var largeDetail: String {
        let folder = model.report.largeFolder.map(model.display) ?? "your home folder"
        return Self.count(model.report.large?.items.count ?? 0, "file") + " in " + folder
    }

    private var duplicatesDetail: String {
        let folder = model.report.duplicateFolder.map(model.display) ?? "Downloads"
        return Self.count(model.report.duplicates?.items.count ?? 0, "group") + " in " + folder
    }

    private var appsDetail: String {
        Self.count(model.report.apps?.items.count ?? 0, "app") + ", with their Library files"
    }

    static func count(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }

    private func tile(_ destination: Destination, bytes: Int64, detail: String) -> some View {
        Button {
            model.destination = destination
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(destination.title, systemImage: destination.symbol).font(.headline)
                Text(bytes > 0 ? bytes.formatted(.byteCount(style: .file)) : "Nothing found")
                    .font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(bytes > 0 ? .primary : .secondary)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct StorageRing: View {
    let storage: AppModel.Storage?

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 18)
            Circle()
                .trim(from: 0, to: storage?.usedFraction ?? 0)
                .stroke(AngularGradient(colors: [Color("AccentColor"), .cyan, Color("AccentColor")], center: .center),
                        style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.smooth, value: storage)
            VStack(spacing: 4) {
                if let storage {
                    Text(storage.available.formatted(.byteCount(style: .file)))
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                    Text("available of \(storage.total.formatted(.byteCount(style: .file)))")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("Reading disk…").foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct FullDiskAccessBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "lock.shield").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Give Airy Full Disk Access").font(.headline)
                Text("Without it, Airy skips the folders macOS protects and tells you which ones. Airy never sends anything off your Mac.")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Button("Open System Settings") { FullDiskAccess.openSettings() }
        }
        .padding(16)
        .background(.orange.opacity(0.08), in: .rect(cornerRadius: 12))
        .frame(maxWidth: 680)
    }
}
