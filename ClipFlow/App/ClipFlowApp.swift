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
                    ? String(localized: "Cambiar a Vista Compacta")
                    : String(localized: "Cambiar a Vista Completa")
            ) {
                coordinator.toggleViewModeFromMenu()
            }

            Divider()

            Button(coordinator.isPaused ? String(localized: "Reanudar historial") : String(localized: "Pausar historial")) {
                coordinator.togglePause()
            }

            Divider()

            Button(
                coordinator.updateService.availableRelease.map { String(localized: "Actualizar a v\($0.version)…") }
                    ?? String(localized: "Buscar actualizaciones…")
            ) {
                if coordinator.updateService.availableRelease != nil {
                    Task { @MainActor in
                        await coordinator.updateService.installAvailableUpdate()
                    }
                } else {
                    coordinator.checkForUpdatesManually()
                }
            }

            Button("Ajustes…") {
                coordinator.openSettings()
            }
            .keyboardShortcut(",", modifiers: .command)

            Divider()

            Button("Salir") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            Image(coordinator.isPaused ? "MenuBarIconPaused" : "MenuBarIcon")
                .renderingMode(.template)
                .accessibilityLabel(coordinator.isPaused ? String(localized: "ClipFlow (pausado)") : "ClipFlow")
        }
    }
}
