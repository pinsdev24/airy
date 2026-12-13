import Foundation
import SwiftUI

@main
struct AiryApp: App {
    @State private var model: AppModel
    @State private var updates = Updates()
    #if DEBUG
    private let snapshots: SnapshotDriver?
    #else
    private let snapshots: NoSnapshots?
    #endif

    init() {
        #if DEBUG
        // AIRY_SNAPSHOTS=<folder> fills Airy with sample results, saves a picture of every screen there, and quits.
        // CI uses it so the design can be reviewed without a Mac at hand. It never touches the real home folder,
        // and it is compiled into debug builds only, so a release ignores the variable.
        if let folder = ProcessInfo.processInfo.environment["AIRY_SNAPSHOTS"], let demo = DemoData.make() {
            let model = AppModel(demo: demo)
            _model = State(initialValue: model)
            snapshots = SnapshotDriver(model: model, demo: demo, output: URL(fileURLWithPath: folder))
            return
        }
        #endif
        _model = State(initialValue: AppModel())
        snapshots = nil
    }

    var body: some Scene {
        WindowGroup("Airy", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 960, minHeight: 620)
                .task {
                    await model.refresh()
                    model.checkOnboarding()
                    await snapshots?.run()
                }
        }
        .defaultSize(width: 1180, height: 760)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updates.check() }
                    .disabled(!updates.canCheck)
            }
        }

        MenuBarExtra {
            MenuBarView().environment(model)
        } label: {
            Image(systemName: "bubbles.and.sparkles")
        }
        .menuBarExtraStyle(.window)
    }
}

#if !DEBUG
/// Release builds have no screenshot mode.
struct NoSnapshots {
    func run() async {}
}
#endif
