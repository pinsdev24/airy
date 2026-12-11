import CleanerKit
import SwiftUI

/// The frame every cleaning tool shares: an intro before the first scan, live progress while
/// scanning, then a header with the total, any notes, and the results.
struct ToolScreen<Actions: View, Results: View>: View {
    @Environment(AppModel.self) private var model
    let destination: Destination
    let isScanning: Bool
    let hasScanned: Bool
    var subtitle: String?
    var total: Int64 = 0
    var totalCaption = "found"
    var denied: [String] = []
    var limited = false
    let intro: ToolIntro
    @ViewBuilder let actions: Actions
    @ViewBuilder let results: Results

    private var showsDenied: Bool { !denied.isEmpty && model.fullDiskAccess != .granted }

    var body: some View {
        Group {
            if isScanning {
                ScanProgressPanel(destination: destination)
                    .transition(.opacity)
            } else if hasScanned {
                VStack(spacing: 0) {
                    ToolHeader(destination: destination, subtitle: subtitle) {
                        HStack(spacing: Theme.Space.l) {
                            HeaderTotal(bytes: total, caption: totalCaption)
                            actions
                        }
                    }
                    if model.cleanupSummary != nil || showsDenied || limited {
                        VStack(spacing: Theme.Space.s) {
                            CleanupNotice()
                            DeniedNotice(denied: denied)
                            if limited {
                                Banner(style: .info, text: "This folder holds more than Airy lists at once, so only the largest items are shown.")
                            }
                        }
                        .padding(.horizontal, Theme.Space.xl)
                        .padding(.bottom, Theme.Space.m)
                    }
                    Divider()
                    results
                }
                .transition(.opacity)
            } else {
                intro.transition(.opacity)
            }
        }
        .animation(Theme.spring, value: isScanning)
        .animation(Theme.spring, value: model.cleanupSummary)
        .navigationTitle(destination.title)
    }
}

/// "Scan Again", in a tool's tint.
struct RescanButton: View {
    @Environment(AppModel.self) private var model
    let destination: Destination
    let job: AppModel.Job

    var body: some View {
        Button {
            model.scan(job)
        } label: {
            Label("Scan Again", systemImage: "arrow.clockwise")
        }
        .buttonStyle(PillButtonStyle(tint: destination.tint, prominent: false))
        .disabled(model.runningJob != nil || model.cleaning)
    }
}

/// "Change Folder…": pick a personal folder, then scan it.
struct ChangeFolderButton: View {
    @Environment(AppModel.self) private var model
    let destination: Destination
    let current: String?
    let job: (String) -> AppModel.Job

    var body: some View {
        Button {
            if let folder = model.chooseFolder(startingAt: current) { model.scan(job(folder)) }
        } label: {
            Label("Change Folder…", systemImage: "folder")
        }
        .buttonStyle(PillButtonStyle(tint: destination.tint, prominent: false))
        .disabled(model.runningJob != nil || model.cleaning)
    }
}

extension AppModel.Job {
    var isLarge: Bool {
        switch self {
        case .large: true
        default: false
        }
    }

    var isDuplicates: Bool {
        switch self {
        case .duplicates: true
        default: false
        }
    }

    var isSpaceMap: Bool {
        switch self {
        case .spaceMap: true
        default: false
        }
    }
}

// MARK: - System Junk

struct JunkView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<UUID> = []

    private var groups: [ItemGroup] {
        let junk = model.report.junkWithoutLeftovers
        return [
            ItemGroup(id: "cache", title: "Caches", symbol: "internaldrive",
                      note: "Apps rebuild these on their own when they need them",
                      items: junk.filter { $0.kind == .cache }),
            ItemGroup(id: "log", title: "Old logs and crash reports", symbol: "doc.text",
                      note: "Not touched for 30 days or more",
                      items: junk.filter { $0.kind == .log }),
            ItemGroup(id: "build", title: "Developer files", symbol: "hammer",
                      note: "Xcode build data, rebuilt on the next build",
                      items: junk.filter { $0.kind == .build }),
            ItemGroup(id: "leftovers", title: "Leftovers of removed apps", symbol: "app.dashed",
                      note: "Caches of apps that are no longer installed",
                      items: model.report.leftovers),
        ].filter { !$0.items.isEmpty }
    }

    var body: some View {
        let report = model.report
        let items = report.junkItems
        let hasScanned = report.junk != nil || !report.leftovers.isEmpty
        ToolScreen(destination: .junk, isScanning: model.runningJob == .junk || model.runningJob == .smart,
                   hasScanned: hasScanned,
                   subtitle: hasScanned ? "\(counted(items.count, "item")) found" + (report.junk.map { ", \($0.scannedAt.shortRelative)" } ?? "") : nil,
                   total: items.totalBytes, totalCaption: "of junk",
                   denied: report.junk?.denied ?? [], limited: report.junk?.limited ?? false,
                   intro: ToolIntro(destination: .junk,
                                    points: ["Caches apps rebuild on their own",
                                             "Logs and crash reports older than 30 days",
                                             "Xcode build data and the npm cache",
                                             "Caches left behind by apps you removed"],
                                    action: "Scan for Junk", run: { model.scan(.junk) },
                                    disabled: model.runningJob != nil)) {
            RescanButton(destination: .junk, job: .junk)
        } results: {
            if items.isEmpty {
                AllClear(destination: .junk, title: "No junk found",
                         message: "Caches and logs are already lean. Check back in a few weeks.")
            } else {
                GroupedResults(destination: .junk, groups: groups, selection: $selection)
                CleanupBar(destination: .junk, selection: $selection, actionTitle: "Clean")
            }
        }
        .onChange(of: report.junk?.scannedAt ?? report.apps?.scannedAt, initial: true) {
            selection = Set(model.report.junkItems.map(\.id))
        }
    }
}

// MARK: - Large & Old Files

struct LargeFilesView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<UUID> = []

    private enum Category: String, CaseIterable {
        case installers, videos, archives, images, other

        var title: String {
            switch self {
            case .installers: "Old installers"
            case .videos: "Videos"
            case .archives: "Archives"
            case .images: "Disk images and virtual machines"
            case .other: "Other large files"
            }
        }

        var symbol: String {
            switch self {
            case .installers: "shippingbox"
            case .videos: "film"
            case .archives: "doc.zipper"
            case .images: "externaldrive"
            case .other: "doc"
            }
        }

        var note: String? {
            switch self {
            case .installers: "Downloaded over a month ago. The apps they installed stay."
            case .videos: "Recordings and movies"
            case .archives: "Zip files and other compressed archives"
            case .images: "Disk images, ISO files and virtual machine disks"
            case .other: nil
            }
        }

        static func of(_ item: CleanupTarget) -> Category {
            if item.kind == .installer { return .installers }
            let ext = (item.name as NSString).pathExtension.lowercased()
            if ["mov", "mp4", "m4v", "mkv", "avi", "webm", "mts"].contains(ext) { return .videos }
            if ["zip", "tar", "gz", "tgz", "rar", "7z", "xip", "bz2", "xz"].contains(ext) { return .archives }
            if ["dmg", "iso", "img", "sparseimage", "sparsebundle", "vmdk", "qcow2", "utm", "vdi"].contains(ext) { return .images }
            return .other
        }
    }

    private var groups: [ItemGroup] {
        let items = model.report.large?.items ?? []
        let byCategory = Dictionary(grouping: items, by: Category.of)
        return Category.allCases.compactMap { category in
            guard let found = byCategory[category], !found.isEmpty else { return nil }
            return ItemGroup(id: category.rawValue, title: category.title, symbol: category.symbol,
                             note: category.note, items: found)
        }
    }

    var body: some View {
        let section = model.report.large
        let folder = model.report.largeFolder
        ToolScreen(destination: .large,
                   isScanning: model.runningJob?.isLarge == true || model.runningJob == .smart,
                   hasScanned: section != nil,
                   subtitle: section.map { "\(counted($0.items.count, "file")) in \(folder.map(model.display) ?? "your home folder"), \($0.scannedAt.shortRelative)" },
                   total: section?.items.totalBytes ?? 0, totalCaption: "in large files",
                   denied: section?.denied ?? [], limited: section?.limited ?? false,
                   intro: ToolIntro(destination: .large,
                                    points: ["Files of 100 MB or more anywhere in your home folder",
                                             "Installers you downloaded more than a month ago",
                                             "Nothing is chosen for you: you pick what goes"],
                                    action: "Scan Home Folder", run: { model.scan(.large(model.home)) },
                                    secondary: (title: "Choose Folder…", run: {
                                        if let folder = model.chooseFolder(startingAt: nil) { model.scan(.large(folder)) }
                                    }),
                                    disabled: model.runningJob != nil)) {
            HStack(spacing: Theme.Space.s) {
                ChangeFolderButton(destination: .large, current: folder) { .large($0) }
                RescanButton(destination: .large, job: .large(folder ?? model.home))
            }
        } results: {
            if (section?.items ?? []).isEmpty {
                AllClear(destination: .large, title: "No large files here",
                         message: "Nothing in this folder is 100 MB or more, and there are no old installers.")
            } else {
                GroupedResults(destination: .large, groups: groups, selection: $selection)
                CleanupBar(destination: .large, selection: $selection)
            }
        }
    }
}

// MARK: - Duplicates

struct DuplicatesView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Set<UUID> = []

    private var groups: [ItemGroup] {
        (model.report.duplicates?.items ?? [])
            .sorted { $0.reclaimable > $1.reclaimable }
            .map { group in
                ItemGroup(id: group.keeper.path, title: group.keeper.name, symbol: "doc.on.doc",
                          note: "\(group.copies.count + 1) identical files, \(group.keeper.bytes.sizeText) each",
                          items: group.copies, keeper: group.keeper)
            }
    }

    var body: some View {
        let section = model.report.duplicates
        let folder = model.report.duplicateFolder
        let downloads = model.home + "/Downloads"
        ToolScreen(destination: .duplicates,
                   isScanning: model.runningJob?.isDuplicates == true || model.runningJob == .smart,
                   hasScanned: section != nil,
                   subtitle: section.map { "\(counted($0.items.count, "group")) in \(folder.map(model.display) ?? "Downloads"), \($0.scannedAt.shortRelative)" },
                   total: model.report.duplicateBytes, totalCaption: "can be freed",
                   denied: section?.denied ?? [], limited: section?.limited ?? false,
                   intro: ToolIntro(destination: .duplicates,
                                    points: ["Files of 1 MB or more with identical content",
                                             "One copy of every file always stays",
                                             "APFS clones are skipped, since removing them frees nothing"],
                                    action: "Scan Downloads", run: { model.scan(.duplicates(downloads)) },
                                    secondary: (title: "Choose Folder…", run: {
                                        if let folder = model.chooseFolder(startingAt: downloads) { model.scan(.duplicates(folder)) }
                                    }),
                                    disabled: model.runningJob != nil)) {
            HStack(spacing: Theme.Space.s) {
                ChangeFolderButton(destination: .duplicates, current: folder ?? downloads) { .duplicates($0) }
                RescanButton(destination: .duplicates, job: .duplicates(folder ?? downloads))
            }
        } results: {
            if (section?.items ?? []).isEmpty {
                AllClear(destination: .duplicates, title: "No duplicates",
                         message: "Every file of 1 MB or more in this folder is one of a kind.")
            } else {
                GroupedResults(destination: .duplicates, groups: groups, selection: $selection,
                               selectAllTitle: "Select All Copies")
                CleanupBar(destination: .duplicates, selection: $selection, actionTitle: "Move Copies to Trash")
            }
        }
    }
}
