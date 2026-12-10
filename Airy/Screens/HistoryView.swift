import CleanerKit
import SwiftUI

/// Everything Airy moved to the Trash, by day, with a way back.
struct HistoryView: View {
    @Environment(AppModel.self) private var model

    private struct Day: Identifiable {
        let id: Date
        let entries: [CleanupHistory.Entry]

        var title: String {
            let calendar = Calendar.current
            if calendar.isDateInToday(id) { return "Today" }
            if calendar.isDateInYesterday(id) { return "Yesterday" }
            return id.formatted(.dateTime.weekday(.wide).day().month(.wide))
        }
    }

    private var days: [Day] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: model.history) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { day in
            Day(id: day, entries: grouped[day, default: []].sorted { $0.date > $1.date })
        }
    }

    var body: some View {
        Group {
            if model.history.isEmpty {
                VStack(spacing: Theme.Space.l) {
                    ZStack {
                        Circle().fill(Destination.history.tint.opacity(0.10)).frame(width: 168, height: 168)
                        Circle().fill(Destination.history.tint.opacity(0.10)).frame(width: 124, height: 124)
                        IconTile(.history, size: 84)
                    }
                    Text("Nothing cleaned yet").font(Theme.display(26))
                    Text("Everything Airy moves to the Trash shows up here, so you can put it back where it was.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    ToolHeader(destination: .history,
                               subtitle: "\(counted(model.history.count, "item")) moved to the Trash by Airy. Put back anything that is still there.") {
                        HeaderTotal(bytes: model.history.reduce(0) { $0 + $1.bytes }, caption: "cleaned in all")
                    }
                    if let error = model.historyError {
                        Banner(style: .warning, text: error, dismiss: { model.historyError = nil })
                            .padding(.horizontal, Theme.Space.xl)
                            .padding(.bottom, Theme.Space.m)
                    }
                    Divider()
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                            ForEach(days) { day in
                                Section {
                                    ForEach(day.entries) { HistoryRow(entry: $0) }
                                } header: {
                                    HStack {
                                        Text(day.title).font(.headline)
                                        Text(counted(day.entries.count, "item")).font(.caption).foregroundStyle(.secondary)
                                        Spacer()
                                        Text(day.entries.reduce(0) { $0 + $1.bytes }.sizeText)
                                            .font(.callout.weight(.semibold)).monospacedDigit()
                                    }
                                    .padding(.horizontal, Theme.Space.xl)
                                    .padding(.vertical, Theme.Space.s)
                                    .background(.bar)
                                    .overlay(alignment: .bottom) { Divider().opacity(0.5) }
                                }
                            }
                        }
                        .padding(.bottom, Theme.Space.l)
                    }
                }
            }
        }
        .navigationTitle(Destination.history.title)
        .task { await model.refresh() }
    }
}

private struct HistoryRow: View {
    @Environment(AppModel.self) private var model
    let entry: CleanupHistory.Entry
    @State private var hovering = false
    @State private var restoring = false

    private var inTrash: Bool {
        guard let trashed = entry.trashedPath else { return false }
        return FileManager.default.fileExists(atPath: trashed)
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            IconTile(symbol: entry.kind.symbol, tint: Destination.history.tintGradient, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name).lineLimit(1)
                Text(model.display(entry.originalPath)).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Theme.Space.m)
            Chip(text: entry.kind.label, tint: Destination.history.tint)
            Text(entry.date.formatted(date: .omitted, time: .shortened))
                .font(.caption).foregroundStyle(.secondary).frame(width: 64, alignment: .trailing)
            Text(entry.bytes.sizeText).font(.callout.weight(.medium)).monospacedDigit()
                .frame(width: 76, alignment: .trailing)
            Group {
                if inTrash {
                    Button {
                        restoring = true
                        Task {
                            await model.restore(entry)
                            restoring = false
                        }
                    } label: {
                        Label("Put Back", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(PillButtonStyle(tint: Theme.skyMid, prominent: false, compact: true))
                    .disabled(restoring)
                } else {
                    Text("Emptied").font(.caption).foregroundStyle(.tertiary)
                        .help("This item is no longer in the Trash.")
                }
            }
            .frame(width: 118, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
                .fill(hovering ? Color.primary.opacity(0.04) : .clear)
                .padding(.horizontal, Theme.Space.s)
        }
        .onHover { hovering = $0 }
    }
}
