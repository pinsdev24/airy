import AppKit
import CleanerKit
import SwiftUI

/// The bar under every results list: what is chosen, and the button that moves it to the Trash.
struct CleanupBar: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: Set<UUID>
    @State private var confirming = false

    var body: some View {
        let chosen = model.items(selection)
        VStack(spacing: 8) {
            if let summary = model.cleanupSummary {
                Text(summary).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Text(chosen.isEmpty ? "Nothing selected"
                     : "\(chosen.count) selected, \(chosen.totalBytes.formatted(.byteCount(style: .file)))")
                    .foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if model.cleaning { ProgressView().controlSize(.small) }
                Button("Move to Trash") { confirming = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(chosen.isEmpty || model.cleaning || model.runningJob != nil)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
        .confirmationDialog("Move \(chosen.count) \(chosen.count == 1 ? "item" : "items") to the Trash?",
                            isPresented: $confirming) {
            Button("Move to Trash", role: .destructive) {
                let ids = selection
                Task {
                    await model.clean(ids)
                    selection.removeAll()
                }
            }
        } message: {
            Text("Airy checks each item again first and leaves alone anything that changed or belongs to an open app. You can put items back from History.")
        }
    }
}

/// One row of a results list, with a checkbox.
struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let item: CleanupTarget
    @Binding var selection: Set<UUID>

    var body: some View {
        HStack(spacing: 10) {
            Toggle(isOn: Binding(
                get: { selection.contains(item.id) },
                set: { on in if on { selection.insert(item.id) } else { selection.remove(item.id) } }
            )) { EmptyView() }
            .toggleStyle(.checkbox)
            .labelsHidden()
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).lineLimit(1)
                Text(model.display(item.path)).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            Text(item.kind.label).font(.caption).foregroundStyle(.secondary)
            Text(item.bytes.formatted(.byteCount(style: .file)))
                .monospacedDigit().frame(width: 84, alignment: .trailing)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Show in Finder")
        }
        .contentShape(.rect)
    }
}

/// A scan button, or progress with a Stop button while that scan runs.
struct ScanControl: View {
    @Environment(AppModel.self) private var model
    let job: AppModel.Job
    var title = "Scan"

    var body: some View {
        if model.runningJob == job {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.progress.phase).font(.callout)
                    Text(model.display(model.progress.location)).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: 360, alignment: .leading)
                Button("Stop") { model.stopScan() }
            }
        } else {
            Button(title) { model.scan(job) }
                .disabled(model.runningJob != nil)
        }
    }
}

/// Shown above results when macOS kept Airy out of some folders.
struct DeniedNotice: View {
    @Environment(AppModel.self) private var model
    let denied: [String]

    var body: some View {
        if !denied.isEmpty, model.fullDiskAccess != .granted {
            HStack {
                Image(systemName: "lock.shield").foregroundStyle(.orange)
                Text("macOS kept Airy out of \(denied.count) \(denied.count == 1 ? "folder" : "folders"). Full Disk Access lets Airy check them.")
                    .font(.callout)
                Spacer()
                Button("Open Settings") { FullDiskAccess.openSettings() }
            }
            .padding(10)
            .background(.orange.opacity(0.08), in: .rect(cornerRadius: 8))
        }
    }
}

/// A list of cleanup items with select-all, an empty state and the cleanup bar.
struct ItemList: View {
    @Environment(AppModel.self) private var model
    let destination: Destination
    let items: [CleanupTarget]?
    var denied: [String] = []
    var limited = false
    @Binding var selection: Set<UUID>

    var body: some View {
        VStack(spacing: 0) {
            if let items, !items.isEmpty {
                List {
                    Section {
                        ForEach(items) { ItemRow(item: $0, selection: $selection) }
                    } header: {
                        HStack {
                            Text("\(items.count) items, \(items.totalBytes.formatted(.byteCount(style: .file)))")
                            Spacer()
                            Button(Set(items.map(\.id)).isSubset(of: selection) ? "Deselect All" : "Select All") {
                                let ids = Set(items.map(\.id))
                                if ids.isSubset(of: selection) { selection.subtract(ids) } else { selection.formUnion(ids) }
                            }
                            .buttonStyle(.link)
                        }
                    } footer: {
                        if limited { Text("Showing the biggest \(items.count). Scan a smaller folder to see the rest.") }
                    }
                }
                .safeAreaInset(edge: .top) {
                    if !denied.isEmpty { DeniedNotice(denied: denied).padding(.horizontal, 16).padding(.top, 8) }
                }
                CleanupBar(selection: $selection)
            } else if items != nil {
                ContentUnavailableView("Nothing to clean here", systemImage: "checkmark.circle",
                                       description: Text(model.cleanupSummary ?? "This scan found nothing worth removing."))
            } else {
                ContentUnavailableView {
                    Label(destination.title, systemImage: destination.symbol)
                } description: {
                    Text(destination.summary)
                }
            }
        }
        .onChange(of: items?.map(\.id)) { _, ids in
            selection.formIntersection(ids ?? [])
        }
    }
}
