import AppKit
import CleanerKit
import SwiftUI

struct JunkView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<UUID> = []

    var body: some View {
        ItemList(destination: .junk, items: model.report.junk == nil && model.report.leftovers.isEmpty ? nil : model.report.junkItems,
                 denied: model.report.junk?.denied ?? [], limited: model.report.junk?.limited ?? false,
                 selection: $selection)
            .navigationTitle(Destination.junk.title)
            .toolbar { ToolbarItem { ScanControl(job: .junk) } }
    }
}

struct LargeFilesView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<UUID> = []

    var body: some View {
        ItemList(destination: .large, items: model.report.large?.items, denied: model.report.large?.denied ?? [],
                 limited: model.report.large?.limited ?? false, selection: $selection)
            .navigationTitle(Destination.large.title)
            .navigationSubtitle(model.report.largeFolder.map(model.display) ?? "")
            .toolbar {
                ToolbarItem {
                    FolderScanControl(current: model.report.largeFolder) { .large($0) }
                }
            }
    }
}

/// Choose a folder, then scan it.
struct FolderScanControl: View {
    @Environment(AppModel.self) private var model
    let current: String?
    let job: (String) -> AppModel.Job

    var body: some View {
        if let running = model.runningJob, running == job(current ?? "") || isSameKind(running) {
            ScanControl(job: running)
        } else {
            Button("Choose Folder…") {
                if let folder = model.chooseFolder(startingAt: current) { model.scan(job(folder)) }
            }
            .disabled(model.runningJob != nil)
        }
    }

    private func isSameKind(_ running: AppModel.Job) -> Bool {
        switch (running, job("")) {
        case (.large, .large), (.duplicates, .duplicates), (.spaceMap, .spaceMap): true
        default: false
        }
    }
}

struct DuplicatesView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<UUID> = []

    var body: some View {
        let groups = model.report.duplicates?.items
        VStack(spacing: 0) {
            if let groups, !groups.isEmpty {
                List {
                    ForEach(groups) { group in
                        Section {
                            HStack {
                                Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Keep: \(group.keeper.name)")
                                    Text(model.display(group.keeper.path)).font(.caption).foregroundStyle(.secondary)
                                        .lineLimit(1).truncationMode(.middle)
                                }
                            }
                            ForEach(group.copies) { ItemRow(item: $0, selection: $selection) }
                        } header: {
                            Text("\(group.copies.count + 1) copies, \(group.reclaimable.formatted(.byteCount(style: .file))) to free")
                        }
                    }
                }
                CleanupBar(selection: $selection)
            } else if groups != nil {
                ContentUnavailableView("No duplicates", systemImage: "checkmark.circle",
                                       description: Text("Every file of 1 MB or more in this folder is unique."))
            } else {
                ContentUnavailableView {
                    Label(Destination.duplicates.title, systemImage: Destination.duplicates.symbol)
                } description: {
                    Text(Destination.duplicates.summary)
                }
            }
        }
        .navigationTitle(Destination.duplicates.title)
        .navigationSubtitle(model.report.duplicateFolder.map(model.display) ?? "")
        .toolbar {
            ToolbarItem {
                FolderScanControl(current: model.report.duplicateFolder) { .duplicates($0) }
            }
            ToolbarItem {
                Button("Select All Copies") {
                    selection.formUnion((groups ?? []).flatMap(\.copies).map(\.id))
                }
                .disabled(groups?.isEmpty ?? true)
            }
        }
    }
}

struct UninstallerView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<UUID> = []

    var body: some View {
        let apps = model.report.apps?.items
        VStack(spacing: 0) {
            if let apps, !apps.isEmpty {
                List {
                    ForEach(apps) { app in
                        AppRow(app: app, selection: $selection)
                    }
                }
                CleanupBar(selection: $selection)
            } else {
                ContentUnavailableView {
                    Label(Destination.uninstaller.title, systemImage: Destination.uninstaller.symbol)
                } description: {
                    Text(Destination.uninstaller.summary)
                }
            }
        }
        .navigationTitle(Destination.uninstaller.title)
        .toolbar { ToolbarItem { ScanControl(job: .apps, title: "Find Apps") } }
    }
}

struct AppRow: View {
    @Environment(AppModel.self) private var model
    let app: InstalledApp
    @Binding var selection: Set<UUID>
    @State private var expanded = false

    private var allIDs: Set<UUID> { Set([app.bundle.id] + app.related.map(\.id)) }

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            ForEach(app.related) { ItemRow(item: $0, selection: $selection) }
            if app.related.isEmpty {
                Text("No Library files matched this app.").font(.caption).foregroundStyle(.secondary)
            }
        } label: {
            HStack(spacing: 10) {
                Toggle(isOn: Binding(
                    get: { allIDs.isSubset(of: selection) },
                    set: { on in if on { selection.formUnion(allIDs) } else { selection.subtract(allIDs) } }
                )) { EmptyView() }
                .toggleStyle(.checkbox).labelsHidden()
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.bundle.path))
                    .resizable().frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.bundle.name)
                    Text([app.version.map { "Version \($0)" }, app.related.isEmpty ? nil : "\(app.related.count) Library items"]
                        .compactMap { $0 }.joined(separator: ", "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(app.totalBytes.formatted(.byteCount(style: .file))).monospacedDigit()
            }
        }
    }
}
