import SwiftUI

@main
struct ClipFlowApp: App {
    var body: some Scene {
        MenuBarExtra("ClipFlow", systemImage: "doc.on.clipboard") {
            Button("Salir") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
