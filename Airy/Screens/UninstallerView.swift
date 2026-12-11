import AppKit
import CleanerKit
import SwiftUI

/// Apps on the left; the chosen app and every file it keeps in the Library on the right.
struct UninstallerView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<UUID> = []
    @State private var focused: UUID?

    var body: some View {
        let section = model.report.apps
        let apps = section?.items ?? []
        ToolScreen(destination: .uninstaller,
                   isScanning: model.runningJob == .apps || model.runningJob == .smart,
                   hasScanned: section != nil,
                   subtitle: section.map { "\(counted($0.items.count, "app")) found, \($0.scannedAt.shortRelative)" },
                   total: model.report.appBytes, totalCaption: "in apps and their files",
                   denied: section?.denied ?? [], limited: section?.limited ?? false,
                   intro: ToolIntro(destination: .uninstaller,
                                    points: ["Apps in Applications, yours and the Mac's",
                                             "Their caches, preferences, containers and support files",
                                             "Open apps are left alone until you quit them"],
                                    action: "Find Apps", run: { model.scan(.apps) },
                                    disabled: model.runningJob != nil)) {
            RescanButton(destination: .uninstaller, job: .apps)
        } results: {
            if apps.isEmpty {
                AllClear(destination: .uninstaller, title: "No apps found",
                         message: "Airy found no apps it can remove in your Applications folders.")
            } else {
                HStack(spacing: 0) {
                    AppList(apps: apps, focused: $focused, selection: $selection)
                        .frame(width: 280)
                    Divider()
                    if let app = apps.first(where: { $0.id == focused }) {
                        AppDetail(app: app, selection: $selection)
                            .id(app.id)
                    } else {
                        ContentUnavailableView("Choose an app", systemImage: "app.dashed",
                                               description: Text("See everything it keeps on your Mac."))
                    }
                }
                CleanupBar(destination: .uninstaller, selection: $selection, actionTitle: "Uninstall")
            }
        }
        .onChange(of: section?.scannedAt, initial: true) {
            if focused == nil || !apps.contains(where: { $0.id == focused }) {
                focused = apps.max { $0.totalBytes < $1.totalBytes }?.id
            }
        }
    }
}

private enum AppOrder: String, CaseIterable, Identifiable {
    case size = "Size", name = "Name"
    var id: Self { self }
}

private struct AppList: View {
    @Environment(AppModel.self) private var model
    let apps: [InstalledApp]
    @Binding var focused: UUID?
    @Binding var selection: Set<UUID>
    @State private var search = ""
    @State private var order = AppOrder.size

    private var shown: [InstalledApp] {
        let query = search.trimmingCharacters(in: .whitespaces)
        let matching = query.isEmpty ? apps : apps.filter {
            $0.bundle.name.localizedCaseInsensitiveContains(query) || ($0.identifier ?? "").localizedCaseInsensitiveContains(query)
        }
        switch order {
        case .size: return matching.sorted { $0.totalBytes > $1.totalBytes }
        case .name: return matching.sorted { $0.bundle.name.localizedStandardCompare($1.bundle.name) == .orderedAscending }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search apps", text: $search).textFieldStyle(.plain)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: Theme.Radius.small, style: .continuous))
                Picker("Sort by", selection: $order) {
                    ForEach(AppOrder.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu).labelsHidden().fixedSize()
            }
            .padding(Theme.Space.m)
            Divider()
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(shown) { app in
                        AppListRow(app: app, focused: focused == app.id, selection: $selection)
                            .onTapGesture { focused = app.id }
                    }
                }
                .padding(Theme.Space.s)
            }
            if !model.report.leftovers.isEmpty {
                Divider()
                Button {
                    model.destination = .junk
                } label: {
                    HStack(spacing: Theme.Space.m) {
                        IconTile(symbol: "app.dashed", tint: Destination.junk.tintGradient, size: 26)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Leftovers of removed apps").font(.callout.weight(.medium))
                            Text("\(counted(model.report.leftovers.count, "item")), in System Junk")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(model.report.leftovers.totalBytes.sizeText).font(.callout).monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .padding(Theme.Space.m)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .background(.background.secondary)
    }
}

private struct AppListRow: View {
    let app: InstalledApp
    let focused: Bool
    @Binding var selection: Set<UUID>
    @State private var hovering = false

    var body: some View {
        let ids = [app.bundle.id] + app.related.map(\.id)
        HStack(spacing: Theme.Space.m) {
            GroupCheckbox(state: $selection.mark(for: ids)) { $selection.toggle(ids) }
                .tint(Destination.uninstaller.tint)
            FileIcon(path: app.bundle.path, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.bundle.name).font(.body.weight(focused ? .semibold : .regular)).lineLimit(1)
                Text(app.related.isEmpty ? "App only" : "App and \(counted(app.related.count, "file"))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: Theme.Space.s)
            Text(app.totalBytes.sizeText).font(.callout).monospacedDigit()
                .foregroundStyle(focused ? .primary : .secondary)
        }
        .padding(.horizontal, Theme.Space.s)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
                .fill(focused ? Destination.uninstaller.tint.opacity(0.14) : hovering ? Color.primary.opacity(0.05) : .clear)
        }
        .contentShape(.rect)
        .onHover { hovering = $0 }
    }
}

private struct AppDetail: View {
    @Environment(AppModel.self) private var model
    let app: InstalledApp
    @Binding var selection: Set<UUID>

    private var isRunning: Bool {
        guard let identifier = app.identifier else { return false }
        if model.isDemo { return model.demoRunningApps.contains(identifier) }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: identifier).isEmpty
    }

    private var groups: [ItemGroup] {
        let kinds: [(ItemKind, String, String)] = [
            (.preference, "Preferences", "slider.horizontal.3"), (.cache, "Caches", "internaldrive"),
            (.support, "App data", "folder"), (.container, "Containers", "cube"),
            (.state, "Saved state", "macwindow"), (.web, "Web data", "globe"),
            (.log, "Logs", "doc.text"), (.script, "Scripts", "applescript"),
        ]
        let application = ItemGroup(id: "app", title: "Application", symbol: "app", note: "The app itself",
                                    items: [app.bundle])
        let library = kinds.compactMap { entry -> ItemGroup? in
            let (kind, title, symbol) = entry
            let items = app.related.filter { $0.kind == kind }
            // App data and containers can hold documents made in the app, so they say so.
            let note: String? = kind == .support || kind == .container ? "May hold documents and settings you made in this app" : nil
            return items.isEmpty ? nil : ItemGroup(id: kind.rawValue, title: title, symbol: symbol, note: note, items: items)
        }
        return [application] + library
    }

    var body: some View {
        let ids = [app.bundle.id] + app.related.map(\.id)
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: Theme.Space.l) {
                FileIcon(path: app.bundle.path, size: 80)
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.bundle.name).font(Theme.display(26)).lineLimit(1)
                    Text(app.version.map { "Version \($0)" } ?? "Version unknown")
                        .font(.callout).foregroundStyle(.secondary)
                    if let identifier = app.identifier {
                        Text(identifier).font(.caption.monospaced()).foregroundStyle(.tertiary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    HStack(spacing: 6) {
                        Chip(text: "App \(app.bundle.bytes.sizeText)", tint: Destination.uninstaller.tint)
                        Chip(text: app.related.isEmpty ? "No Library files" : "Library \(app.related.totalBytes.sizeText)",
                             tint: .secondary)
                    }
                }
                Spacer(minLength: Theme.Space.l)
                VStack(alignment: .trailing, spacing: Theme.Space.s) {
                    Text(app.totalBytes.sizeText).font(Theme.display(28)).monospacedDigit()
                    Button($selection.mark(for: ids) == .on ? "Deselect All" : "Select Everything") {
                        $selection.toggle(ids)
                    }
                    .buttonStyle(PillButtonStyle(tint: Destination.uninstaller.tint, prominent: false, compact: true))
                }
            }
            .padding(Theme.Space.xl)
            if isRunning {
                Banner(style: .warning, text: "\(app.bundle.name) is open. Quit it before uninstalling, because Airy leaves the files of open apps alone.")
                    .padding(.horizontal, Theme.Space.xl)
                    .padding(.bottom, Theme.Space.m)
            }
            Divider()
            GroupedResults(destination: .uninstaller, groups: groups, selection: $selection, showsToolbar: false,
                           compactRows: true)
        }
    }
}
