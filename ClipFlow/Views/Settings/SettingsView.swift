import KeyboardShortcuts
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var coordinator: AppCoordinator

    @State private var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String?
    @State private var newBundleID: String = ""
    @State private var showClearAllConfirmation = false

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            privacyTab
                .tabItem {
                    Label("Privacidad", systemImage: "hand.raised")
                }
        }
        .frame(width: 500, height: 420)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            coordinator.viewModel.refreshAccessibilityStatus()
        }
    }

    private var generalTab: some View {
        Form {
            Section {
                Toggle("Abrir ClipFlow al iniciar sesión", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        updateLaunchAtLogin(enabled: enabled)
                    }

                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Colors.destructive)
                }

                Toggle("Buscar actualizaciones automáticamente", isOn: $coordinator.autoCheckUpdates)
            }

            Section {
                HStack {
                    Text("Atajo global")
                    Spacer()
                    KeyboardShortcuts.Recorder(for: .toggleClipFlow)
                }

                Text("Por defecto usa ⌥⌘V. Puedes cambiarlo por cualquier combinación que prefieras.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Límite de historial", selection: $coordinator.historyLimit) {
                    ForEach(AppConstants.availableHistoryLimits, id: \.self) { limit in
                        Text("\(limit) elementos").tag(limit)
                    }
                }

                Picker("Vista por defecto al abrir", selection: $coordinator.defaultViewMode) {
                    Text("Completa (360 × 480)").tag(ViewMode.full)
                    Text("Compacta (Spotlight)").tag(ViewMode.compact)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var privacyTab: some View {
        Form {
            Section("Permiso de Accesibilidad") {
                HStack {
                    Image(
                        systemName: coordinator.viewModel.hasAccessibilityPermission
                            ? "checkmark.shield.fill"
                            : "exclamationmark.shield.fill"
                    )
                    .foregroundStyle(
                        coordinator.viewModel.hasAccessibilityPermission
                            ? DesignTokens.Colors.success
                            : DesignTokens.Colors.warning
                    )

                    Text(
                        coordinator.viewModel.hasAccessibilityPermission
                            ? String(localized: "Accesibilidad activada (pegado automático con ⌘V)")
                            : String(localized: "Accesibilidad desactivada (solo copia manual)")
                    )
                    .font(.callout)

                    Spacer()

                    Button("Comprobar") {
                        coordinator.viewModel.refreshAccessibilityStatus()
                    }

                    Button("Abrir Ajustes") {
                        coordinator.openAccessibilitySettings()
                    }
                }
            }

            Section("Retención y Portapapeles Universal") {
                Toggle(
                    "Ignorar Portapapeles Universal (iPhone / iPad)",
                    isOn: $coordinator.ignoreRemoteClipboard
                )

                Picker("Conservar historial no fijado", selection: $coordinator.retentionPolicy) {
                    Text("24 horas").tag(HistoryRetentionPolicy.oneDay)
                    Text("7 días").tag(HistoryRetentionPolicy.sevenDays)
                    Text("30 días").tag(HistoryRetentionPolicy.thirtyDays)
                    Text("Siempre").tag(HistoryRetentionPolicy.forever)
                }
            }

            Section("Aplicaciones ignoradas (Lista negra)") {
                HStack {
                    TextField("Bundle ID (ej. com.example.app)", text: $newBundleID)
                        .textFieldStyle(.roundedBorder)

                    Button("Añadir") {
                        let trimmed = newBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        coordinator.ignoredBundleIDs.insert(trimmed)
                        newBundleID = ""
                    }
                    .disabled(newBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                List {
                    ForEach(coordinator.ignoredBundleIDs.sorted(), id: \.self) { bundleID in
                        HStack {
                            Text(bundleID)
                                .font(.system(.callout, design: .monospaced))
                            Spacer()
                            Button(role: .destructive) {
                                coordinator.ignoredBundleIDs.remove(bundleID)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .frame(height: 92)

                HStack {
                    Button("Restaurar valores por defecto") {
                        coordinator.restoreDefaultIgnoredBundleIDs()
                    }
                    Spacer()
                }
            }

            Section {
                Button("Borrar todo el historial (incluyendo fijados)", role: .destructive) {
                    showClearAllConfirmation = true
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            "¿Borrar todo el historial de ClipFlow?",
            isPresented: $showClearAllConfirmation,
            titleVisibility: .visible
        ) {
            Button("Borrar todo (incluyendo fijados)", role: .destructive) {
                coordinator.clearAllHistoryIncludingPinned()
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Esta acción eliminará permanentemente todos los textos e imágenes guardados, incluidos los elementos fijados.")
        }
    }

    private func updateLaunchAtLogin(enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLoginError = String(localized: "No se pudo actualizar el inicio automático: \(error.localizedDescription)")
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
