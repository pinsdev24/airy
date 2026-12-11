import SwiftUI

enum Destination: String, CaseIterable, Identifiable {
    case smartScan, junk, large, duplicates, uninstaller, spaceMap, history

    var id: Self { self }

    var title: String {
        switch self {
        case .smartScan: "Smart Scan"
        case .junk: "System Junk"
        case .large: "Large & Old Files"
        case .duplicates: "Duplicates"
        case .uninstaller: "Uninstaller"
        case .spaceMap: "Space Map"
        case .history: "History"
        }
    }

    var symbol: String {
        switch self {
        case .smartScan: "bubbles.and.sparkles"
        case .junk: "trash.circle"
        case .large: "doc.badge.clock"
        case .duplicates: "square.on.square"
        case .uninstaller: "app.badge.checkmark"
        case .spaceMap: "chart.pie"
        case .history: "clock.arrow.circlepath"
        }
    }

    var summary: String {
        switch self {
        case .smartScan: "One scan across junk, app leftovers, large files in your home folder, and duplicates in Downloads."
        case .junk: "User caches, old logs, Xcode build data and the npm cache, plus caches of apps you removed."
        case .large: "Files of 100 MB or more, and installers older than a month."
        case .duplicates: "Identical files of 1 MB or more. APFS clones are skipped, because removing them frees nothing."
        case .uninstaller: "Remove an app together with the files it keeps in your Library."
        case .spaceMap: "See what fills your home folder, and drill into any folder. The map only looks; it never removes anything."
        case .history: "Everything Airy moved to the Trash, ready to put back."
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.destination) {
                Section {
                    row(.smartScan)
                }
                Section("Clean") {
                    row(.junk, bytes: model.report.junkBytes)
                    row(.large, bytes: model.report.large?.items.totalBytes)
                    row(.duplicates, bytes: model.report.duplicates == nil ? nil : model.report.duplicateBytes)
                    row(.uninstaller, bytes: model.report.apps == nil ? nil : model.report.appBytes)
                }
                Section("Explore") {
                    row(.spaceMap)
                    row(.history)
                }
            }
            .safeAreaInset(edge: .bottom) {
                SidebarStorage(storage: model.storage)
                    .padding(Theme.Space.m)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 240)
        } detail: {
            Group {
                switch model.destination ?? .smartScan {
                case .smartScan: HomeView()
                case .junk: JunkView()
                case .large: LargeFilesView()
                case .duplicates: DuplicatesView()
                case .uninstaller: UninstallerView()
                case .history: HistoryView()
                case .spaceMap: SpaceMapView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .sheet(isPresented: $model.showOnboarding) {
            OnboardingView().environment(model)
        }
    }

    private func row(_ destination: Destination, bytes: Int64? = nil) -> some View {
        Label {
            HStack {
                Text(destination.title)
                Spacer()
                if isRunning(destination) {
                    ProgressView().controlSize(.mini)
                } else if let bytes, bytes > 0 {
                    Text(bytes.sizeText)
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        } icon: {
            IconTile(destination, size: 22)
        }
        .tag(destination)
    }

    private func isRunning(_ destination: Destination) -> Bool {
        guard let job = model.runningJob else { return false }
        return switch (destination, job) {
        case (.smartScan, .smart), (.junk, .junk), (.uninstaller, .apps), (.large, .large),
             (.duplicates, .duplicates), (.spaceMap, .spaceMap): true
        default: false
        }
    }
}

/// How full the disk is, at the foot of the sidebar.
private struct SidebarStorage: View {
    let storage: AppModel.Storage?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "internaldrive.fill").foregroundStyle(.secondary)
                Text("Macintosh HD").font(.callout.weight(.semibold))
                Spacer()
                if let storage {
                    Text(storage.usedFraction.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            StorageBar(fraction: storage?.usedFraction ?? 0, height: 6)
            Text(storage.map { "\($0.available.sizeText) free of \($0.total.sizeText)" } ?? "Reading your disk…")
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(Theme.Space.m)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10, style: .continuous))
    }
}
