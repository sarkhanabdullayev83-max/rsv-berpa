import SwiftUI

@main
struct RSVBerpaApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("RSV Bərpa", id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 620, minHeight: 460)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    model.stopForQuit()
                }
        }
        .defaultSize(width: 760, height: 620)
    }
}
