import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                if model.fullDiskAccess == .denied { FullDiskAccessBanner() }
                StorageRing(storage: model.storage)
                    .frame(width: 240, height: 240)
                Button {
                } label: {
                    Text("Scan").font(.title3.weight(.semibold)).frame(minWidth: 140)
                }
                .controlSize(.extraLarge)
                .buttonStyle(.borderedProminent)
                .disabled(true)
                .help("Scanning arrives with the first beta.")
                Text(Destination.smartScan.summary)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(40)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Smart Scan")
        .task { await model.refresh() }
    }
}

struct StorageRing: View {
    let storage: AppModel.Storage?

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 18)
            Circle()
                .trim(from: 0, to: storage?.usedFraction ?? 0)
                .stroke(AngularGradient(colors: [Color("AccentColor"), .cyan, Color("AccentColor")], center: .center),
                        style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 4) {
                if let storage {
                    Text(storage.available.formatted(.byteCount(style: .file)))
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                    Text("available of \(storage.total.formatted(.byteCount(style: .file)))")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("Reading disk…").foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct FullDiskAccessBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "lock.shield").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Give Airy Full Disk Access").font(.headline)
                Text("Without it, Airy skips the folders macOS protects and tells you which ones. Airy never sends anything off your Mac.")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Button("Open System Settings") { FullDiskAccess.openSettings() }
        }
        .padding(16)
        .background(.orange.opacity(0.08), in: .rect(cornerRadius: 12))
        .frame(maxWidth: 680)
    }
}
