import AppKit
import SwiftUI

/// Shown once on first launch: what Full Disk Access is for, and how to turn it on.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var status = FullDiskAccess.Status.unknown

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Theme.homeSky(.light)
                BubbleField(count: 18, speed: 0.8)
                VStack(spacing: Theme.Space.m) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: 88, height: 88)
                        .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
                    Text("Welcome to Airy").font(Theme.display(28, .bold)).foregroundStyle(.white)
                    Text("One step, and Airy can see your whole Mac.")
                        .font(.callout).foregroundStyle(.white.opacity(0.85))
                }
            }
            .frame(height: 230)
            .clipped()

            VStack(alignment: .leading, spacing: Theme.Space.l) {
                Text("macOS protects some of the folders where caches and logs pile up. Full Disk Access lets Airy measure them too. Airy only moves files to the Trash when you ask, and nothing ever leaves your Mac.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    step(1, "Open System Settings", "Privacy & Security, then Full Disk Access") {
                        Button("Open Settings") { FullDiskAccess.openSettings() }
                            .buttonStyle(PillButtonStyle(compact: true))
                    }
                    step(2, "Turn on Airy", "If Airy isn't in the list, click + and choose it in Applications") { EmptyView() }
                    step(3, "Come back here", "Airy notices the change by itself") { EmptyView() }
                }
                HStack(spacing: Theme.Space.s) {
                    if status == .granted {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.safe)
                        Text("Full Disk Access is on. You're all set.").font(.callout.weight(.medium))
                    } else {
                        ProgressView().controlSize(.small)
                        Text("Waiting for access…").font(.callout.weight(.medium))
                        Text("Already on? Quit and reopen Airy.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, Theme.Space.m).padding(.vertical, Theme.Space.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((status == .granted ? Theme.safe : Theme.skyMid).opacity(0.10),
                            in: .rect(cornerRadius: Theme.Radius.small, style: .continuous))
                .animation(Theme.spring, value: status)
            }
            .padding(Theme.Space.xxl)

            Divider()
            HStack {
                Button("Skip for Now") { model.finishOnboarding() }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                Button(status == .granted ? "Start Using Airy" : "Done") { model.finishOnboarding() }
                    .buttonStyle(PillButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Theme.Space.l)
        }
        .frame(width: 560)
        .task {
            while !Task.isCancelled {
                let now = model.isDemo ? .denied : FullDiskAccess.status()
                if now != status { status = now }
                if now == .granted { model.fullDiskAccess = .granted }
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    private func step<Accessory: View>(_ number: Int, _ title: String, _ detail: String,
                                       @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: Theme.Space.m) {
            Text("\(number)")
                .font(Theme.display(15, .bold)).foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Theme.skyMid.gradient, in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: Theme.Space.m)
            accessory()
        }
    }
}
