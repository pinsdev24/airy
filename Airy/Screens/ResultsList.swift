import AppKit
import CleanerKit
import SwiftUI

/// A titled group of cleanup items, such as "Old logs".
struct ItemGroup: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var note: String?
    var items: [CleanupTarget]
    /// For a duplicate group: the copy that stays. Shown first, never selectable.
    var keeper: CleanupTarget?
}

enum SortOrder: String, CaseIterable, Identifiable {
    case size = "Size", name = "Name", date = "Oldest First"
    var id: Self { self }

    func sorted(_ items: [CleanupTarget]) -> [CleanupTarget] {
        switch self {
        case .size: items.sorted { $0.bytes > $1.bytes }
        case .name: items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .date: items.sorted { $0.modified < $1.modified }
        }
    }
}

/// Toggles a set of IDs in a selection as one.
extension Binding where Value == Set<UUID> {
    func mark(for ids: [UUID]) -> GroupCheckbox.Mark {
        let chosen = ids.filter(wrappedValue.contains).count
        return chosen == 0 ? .off : chosen == ids.count ? .on : .mixed
    }

    func toggle(_ ids: [UUID]) {
        if mark(for: ids) == .on { wrappedValue.subtract(ids) } else { wrappedValue.formUnion(ids) }
    }
}

/// Search, sort and select controls above a results list.
struct ResultsToolbar: View {
    @Binding var search: String
    @Binding var order: SortOrder
    let allIDs: [UUID]
    @Binding var selection: Set<UUID>
    var selectAllTitle = "Select All"

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $search).textFieldStyle(.plain)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: Theme.Radius.small, style: .continuous))
            .frame(maxWidth: 280)
            Spacer()
            Picker("Sort by", selection: $order) {
                ForEach(SortOrder.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu).fixedSize()
            Button($selection.mark(for: allIDs) == .on ? "Deselect All" : selectAllTitle) {
                $selection.toggle(allIDs)
            }
            .disabled(allIDs.isEmpty)
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, Theme.Space.s)
    }
}

/// Groups of items with collapsible, pinned headers.
struct GroupedResults: View {
    let destination: Destination
    let groups: [ItemGroup]
    @Binding var selection: Set<UUID>
    var showsToolbar = true
    var selectAllTitle = "Select All"
    /// Narrow rows without the date, for a results list in a side pane.
    var compactRows = false
    @State private var search = ""
    @State private var order = SortOrder.size
    @State private var collapsed: Set<String> = []

    private var visibleGroups: [ItemGroup] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return groups.compactMap { group in
            var group = group
            let matches = { (item: CleanupTarget) in
                item.name.localizedCaseInsensitiveContains(query) || item.path.localizedCaseInsensitiveContains(query)
            }
            let keeperMatches = group.keeper.map(matches) ?? false
            let matching = query.isEmpty || keeperMatches ? group.items : group.items.filter(matches)
            group.items = order.sorted(matching)
            return group.items.isEmpty ? nil : group
        }
    }

    var body: some View {
        let shown = visibleGroups
        VStack(spacing: 0) {
            if showsToolbar {
                ResultsToolbar(search: $search, order: $order, allIDs: shown.flatMap { $0.items.map(\.id) },
                               selection: $selection, selectAllTitle: selectAllTitle)
                Divider()
            }
            if shown.isEmpty {
                ContentUnavailableView.search(text: search)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(shown) { group in
                            Section {
                                if !collapsed.contains(group.id) {
                                    let mixedKinds = Set(group.items.map(\.kind)).count > 1
                                    if let keeper = group.keeper {
                                        ResultRow(item: keeper, tint: destination.tint, selection: $selection,
                                                  selectable: false, badge: (text: "Keep", tint: Theme.safe),
                                                  showsKind: false, showsDate: !compactRows)
                                    }
                                    ForEach(group.items) { item in
                                        ResultRow(item: item, tint: destination.tint, selection: $selection,
                                                  showsKind: mixedKinds && !compactRows, showsDate: !compactRows)
                                    }
                                }
                            } header: {
                                GroupHeader(group: group, tint: destination.tint, selection: $selection,
                                            collapsed: collapsed.contains(group.id)) {
                                    withAnimation(Theme.spring) {
                                        if collapsed.contains(group.id) { collapsed.remove(group.id) } else { collapsed.insert(group.id) }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.bottom, Theme.Space.l)
                }
            }
        }
    }
}

struct GroupHeader: View {
    let group: ItemGroup
    let tint: Color
    @Binding var selection: Set<UUID>
    let collapsed: Bool
    let toggleCollapsed: () -> Void

    var body: some View {
        let ids = group.items.map(\.id)
        HStack(spacing: Theme.Space.m) {
            GroupCheckbox(state: $selection.mark(for: ids)) { $selection.toggle(ids) }
                .tint(tint)
            IconTile(symbol: group.symbol, tint: LinearGradient(colors: [tint.mix(with: .white, by: 0.2), tint],
                                                               startPoint: .top, endPoint: .bottom), size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(group.title).font(.headline)
                if let note = group.note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            Text("\(group.items.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(.quaternary, in: .capsule)
            Spacer()
            Text(group.items.totalBytes.sizeText).font(.callout.weight(.semibold)).monospacedDigit()
            Button(action: toggleCollapsed) {
                Image(systemName: "chevron.down").rotationEffect(.degrees(collapsed ? -90 : 0))
                    .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(collapsed ? "Show items" : "Hide items")
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, Theme.Space.s)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider().opacity(0.5) }
    }
}

/// One item: checkbox, Finder icon, name and place, kind, age and size.
struct ResultRow: View {
    @Environment(AppModel.self) private var model
    let item: CleanupTarget
    let tint: Color
    @Binding var selection: Set<UUID>
    var selectable = true
    var badge: (text: String, tint: Color)?
    var showsKind = true
    var showsDate = true
    /// Items inside a group sit further in, under the group's icon, with a line in the group's colour.
    var nested = true
    @State private var hovering = false

    private var selected: Bool { selection.contains(item.id) }
    /// Lines an item's checkbox up under its group's icon.
    static let indent: CGFloat = 27

    /// A cache that belongs to an installed app shows that app's name and icon.
    private var ownerApp: String? { item.kind == .cache ? item.ownerApp : nil }

    private var title: String {
        guard let ownerApp else { return item.name }
        return ((ownerApp as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            if selectable {
                GroupCheckbox(state: selected ? .on : .off) {
                    if selected { selection.remove(item.id) } else { selection.insert(item.id) }
                }
                .tint(tint)
            } else {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 14)).foregroundStyle(Theme.safe)
                    .frame(width: 15).help("Airy keeps this copy")
            }
            FileIcon(path: ownerApp ?? item.path, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1)
                Text(model.display(item.path)).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Theme.Space.m)
            if let badge { Chip(text: badge.text, tint: badge.tint) }
            if showsKind { Chip(text: item.kind.label, tint: tint) }
            if showsDate {
                Text(item.modified.shortRelative).font(.caption).foregroundStyle(.secondary)
                    .frame(width: 92, alignment: .trailing).lineLimit(1)
            }
            Text(item.bytes.sizeText).monospacedDigit().font(.callout.weight(.medium))
                .frame(width: 76, alignment: .trailing)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
            } label: {
                Image(systemName: "arrow.forward.circle.fill").font(.title3)
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .opacity(hovering ? 1 : 0)
            .help("Show in Finder")
        }
        .padding(.leading, Theme.Space.xl + (nested ? Self.indent : 0))
        .padding(.trailing, Theme.Space.xl)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
                .fill(selected ? tint.opacity(0.07) : hovering ? Color.primary.opacity(0.04) : .clear)
                .padding(.leading, nested ? Theme.Space.xl + Self.indent - Theme.Space.s : Theme.Space.s)
                .padding(.trailing, Theme.Space.s)
        }
        .overlay(alignment: .leading) {
            if nested {
                Rectangle().fill(tint.opacity(0.35)).frame(width: 2)
                    .padding(.leading, Theme.Space.xl + 6.5)
            }
        }
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .onTapGesture {
            guard selectable else { return }
            if selected { selection.remove(item.id) } else { selection.insert(item.id) }
        }
    }
}

/// The bar under every results list: what is chosen, and the button that moves it to the Trash.
struct CleanupBar: View {
    @Environment(AppModel.self) private var model
    let destination: Destination
    @Binding var selection: Set<UUID>
    var actionTitle = "Move to Trash"
    @State private var confirming = false

    var body: some View {
        let chosen = model.items(selection)
        HStack(spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: 0) {
                Text(chosen.isEmpty ? "Nothing selected" : "\(chosen.count) selected")
                    .font(.caption).foregroundStyle(.secondary)
                Text(chosen.totalBytes.sizeText).font(Theme.display(20)).monospacedDigit()
                    .contentTransition(.numericText())
            }
            Spacer()
            if model.cleaning { ProgressView().controlSize(.small) }
            Button(actionTitle) { confirming = true }
                .buttonStyle(PillButtonStyle(tint: destination.tint))
                .disabled(chosen.isEmpty || model.cleaning || model.runningJob != nil)
                .keyboardShortcut(.delete, modifiers: .command)
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, Theme.Space.m)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .animation(Theme.spring, value: chosen.count)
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
            Text("Airy checks each item again first, and leaves alone anything that changed, is in use, or belongs to an open app. You can put items back from History.")
        }
    }
}

/// The outcome of the latest cleanup, shown above results.
struct CleanupNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let summary = model.cleanupSummary {
            Banner(style: (model.lastFreed ?? 0) > 0 ? .success : .info, text: summary,
                   action: model.lastFreed.map { _ in (title: "History", run: { model.destination = .history }) },
                   dismiss: { withAnimation(Theme.spring) { model.cleanupSummary = nil } })
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

/// Shown above results when macOS kept Airy out of some folders.
struct DeniedNotice: View {
    @Environment(AppModel.self) private var model
    let denied: [String]

    var body: some View {
        if !denied.isEmpty, model.fullDiskAccess != .granted {
            Banner(style: .warning,
                   text: "macOS kept Airy out of \(denied.count) \(denied.count == 1 ? "folder" : "folders"). With Full Disk Access, Airy can check them too.",
                   action: (title: "Open Settings", run: { FullDiskAccess.openSettings() }))
        }
    }
}

/// A finished scan that found nothing.
struct AllClear: View {
    let destination: Destination
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            ZStack {
                Circle().fill(Theme.safe.opacity(0.12)).frame(width: 120, height: 120)
                Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(Theme.safe.gradient)
            }
            Text(title).font(Theme.display(24))
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
