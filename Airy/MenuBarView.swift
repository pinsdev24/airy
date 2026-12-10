import AppKit
import SwiftUI

struct MenuBarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Airy").font(.headline)
            if let storage = model.storage {
                ProgressView(value: storage.usedFraction)
                Text("\(storage.available.formatted(.byteCount(style: .file))) available")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Divider()
            Button("Open Airy") { NSApp.activate() }
            Button("Quit Airy") { NSApp.terminate(nil) }
        }
        .padding(14)
        .frame(width: 240)
        .task { await model.refresh() }
    }
}
