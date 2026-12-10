import CleanerKit
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.history.isEmpty {
                ContentUnavailableView("Nothing cleaned yet", systemImage: Destination.history.symbol,
                                       description: Text(Destination.history.summary))
            } else {
                List(model.history) { entry in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(entry.name)
                            Text(entry.originalPath).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text(entry.bytes.formatted(.byteCount(style: .file))).monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text(entry.date, format: .relative(presentation: .named))
                            .foregroundStyle(.secondary).frame(width: 110, alignment: .trailing)
                        Button("Put Back") { Task { await model.restore(entry) } }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let error = model.historyError {
                Text(error).padding(10).frame(maxWidth: .infinity).background(.bar)
            }
        }
        .navigationTitle("History")
        .task { await model.refresh() }
    }
}
