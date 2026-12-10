import SwiftUI

@main
struct AiryApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Airy") {
            ContentView()
                .environment(model)
                .frame(minWidth: 820, minHeight: 540)
                .task { await model.refresh() }
        }
        .windowToolbarStyle(.unified)

        MenuBarExtra {
            MenuBarView().environment(model)
        } label: {
            Image(systemName: "bubbles.and.sparkles")
        }
        .menuBarExtraStyle(.window)
    }
}
