import SwiftUI

@main
struct ClipFlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private var coordinator: AppCoordinator {
        appDelegate.coordinator
    }

    var body: some Scene {
        MenuBarExtra {
            Button("Abrir ClipFlow") {
                coordinator.openPanel()
            }

            Button(
                coordinator.viewModel.viewMode == .full
                    ? "Cambiar a Vista Compacta"
                    : "Cambiar a Vista Completa"
            ) {
                coordinator.toggleViewModeFromMenu()
            }

            Divider()

            Button(coordinator.isPaused ? "Reanudar historial" : "Pausar historial") {
                coordinator.togglePause()
            }

            Divider()

            SettingsLink {
                Text("Ajustes…")
            }
            .keyboardShortcut(",", modifiers: .command)

            Divider()

            Button("Salir") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            // TODO: Replace temporary SF Symbols with custom template SVG icons in Assets.xcassets
            Image(systemName: coordinator.isPaused ? "pause.circle" : "doc.on.clipboard")
                .accessibilityLabel("ClipFlow")
        }

        Settings {
            SettingsView(coordinator: coordinator)
        }
    }
}
