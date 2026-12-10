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
                    row(.duplicates, bytes: model.report.duplicates?.items.reduce(0) { $0 + $1.reclaimable })
                    row(.uninstaller, bytes: model.report.apps == nil ? nil : model.report.appBytes)
                }
                Section("Explore") {
                    row(.spaceMap)
                    row(.history)
                }
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } detail: {
            switch model.destination ?? .smartScan {
            case .smartScan: OverviewView()
            case .junk: JunkView()
            case .large: LargeFilesView()
            case .duplicates: DuplicatesView()
            case .uninstaller: UninstallerView()
            case .history: HistoryView()
            case .spaceMap: SpaceMapView()
            }
        }
    }

    private func row(_ destination: Destination, bytes: Int64? = nil) -> some View {
        Label {
            HStack {
                Text(destination.title)
                Spacer()
                if let bytes, bytes > 0 {
                    Text(bytes.formatted(.byteCount(style: .file)))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        } icon: {
            Image(systemName: destination.symbol)
        }
        .tag(destination)
    }
}

struct ComingSoonView: View {
    let destination: Destination

    var body: some View {
        ContentUnavailableView {
            Label(destination.title, systemImage: destination.symbol)
        } description: {
            Text(destination.summary)
            Text("Coming in the first beta.").foregroundStyle(.secondary)
        }
        .navigationTitle(destination.title)
    }
}
