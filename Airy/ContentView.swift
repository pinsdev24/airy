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
        case .smartScan: "One scan across junk, large files, duplicates and app leftovers."
        case .junk: "User caches and logs, Xcode build data, package manager caches and old installers."
        case .large: "Files over 100 MB, or untouched for a year, grouped by folder."
        case .duplicates: "Identical files, with APFS clones counted as already free."
        case .uninstaller: "Remove an app together with the files it left in your Library."
        case .spaceMap: "See what fills your disk, and drill into any folder."
        case .history: "Everything Airy moved to the Trash, ready to put back."
        }
    }
}

struct ContentView: View {
    @State private var selection: Destination? = .smartScan

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    row(.smartScan)
                }
                Section("Clean") {
                    ForEach([Destination.junk, .large, .duplicates, .uninstaller]) { row($0) }
                }
                Section("Explore") {
                    row(.spaceMap)
                    row(.history)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            switch selection ?? .smartScan {
            case .smartScan: OverviewView()
            case .history: HistoryView()
            case let other: ComingSoonView(destination: other)
            }
        }
    }

    private func row(_ destination: Destination) -> some View {
        Label(destination.title, systemImage: destination.symbol).tag(destination)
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
