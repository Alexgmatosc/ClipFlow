import AppKit
import Foundation
import Observation
import SwiftData
import SwiftUI
import os

@MainActor
@Observable
final class AppCoordinator {
    let modelContainer: ModelContainer
    let imageStorage: ImageStorageManager
    let monitor: ClipboardMonitor
    let pasteService: PasteService
    let viewModel: PanelViewModel
    let panelController: FloatingPanelController
    let hotkeyManager: HotkeyManager
    let updateService: UpdateService

    var isPaused: Bool {
        didSet {
            monitor.isPaused = isPaused
        }
    }

    var historyLimit: Int {
        didSet {
            monitor.historyLimit = historyLimit
        }
    }

    var defaultViewMode: ViewMode {
        didSet {
            userDefaults.set(defaultViewMode.rawValue, forKey: AppConstants.UserDefaultsKeys.defaultViewMode)
            if viewModel.viewMode != defaultViewMode {
                viewModel.setViewMode(defaultViewMode, availableItems: cachedItems)
            }
        }
    }

    var ignoredBundleIDs: Set<String> {
        didSet {
            monitor.ignoredBundleIDs = ignoredBundleIDs
        }
    }

    var ignoreRemoteClipboard: Bool {
        didSet {
            monitor.ignoreRemoteClipboard = ignoreRemoteClipboard
        }
    }

    var retentionPolicy: HistoryRetentionPolicy {
        didSet {
            monitor.retentionPolicy = retentionPolicy
        }
    }

    var autoCheckUpdates: Bool {
        didSet {
            userDefaults.set(autoCheckUpdates, forKey: AppConstants.UserDefaultsKeys.autoCheckUpdates)
            guard isStarted else { return }
            if autoCheckUpdates {
                updateService.startPeriodicChecks()
            } else {
                updateService.stop()
            }
        }
    }

    private(set) var storageRecoveryWarning: String?
    private(set) var cachedItems: [ClipboardItem] = []
    private(set) var isPanelVisible: Bool = false
    var focusTrigger: UUID = UUID()
    var searchFocusTrigger: UUID = UUID()

    private let userDefaults: UserDefaults
    private let logger = Logger(subsystem: AppConstants.bundleID, category: "AppCoordinator")
    private let isUsingPersistentStore: Bool
    private var isStarted = false
    private var needsItemsRefresh = true
    private var accessibilityObserver: NSObjectProtocol?
    private var settingsWindow: NSWindow?

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults

        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let storageSetup = Self.makeModelContainer(isRunningTests: isRunningTests, logger: logger)
        self.modelContainer = storageSetup.container
        self.isUsingPersistentStore = storageSetup.isPersistent
        self.storageRecoveryWarning = storageSetup.warning

        let storageDirectory = isRunningTests
            ? FileManager.default.temporaryDirectory.appendingPathComponent("ClipFlowTestHostImages", isDirectory: true)
            : AppStoragePaths.imagesDirectoryURL
        let storage = ImageStorageManager(directoryURL: storageDirectory)
        self.imageStorage = storage

        let pasteboard = SystemPasteboardAdapter()
        let workspace = SystemWorkspaceAdapter()
        let accessibility = SystemAccessibilityChecker()
        let keyPoster = SystemKeyEventPoster()

        let monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            workspace: workspace,
            modelContext: storageSetup.container.mainContext,
            imageStorage: storage,
            userDefaults: userDefaults
        )
        self.monitor = monitor

        let pasteService = PasteService(
            pasteboard: pasteboard,
            workspace: workspace,
            accessibilityChecker: accessibility,
            keyEventPoster: keyPoster,
            imageStorage: storage,
            userDefaults: userDefaults
        )
        pasteService.onDidWritePasteboard = { [weak monitor] changeCount in
            monitor?.markNextChangeAsSelfOriginated(expectedChangeCount: changeCount)
        }
        self.pasteService = pasteService

        let storedModeRaw = userDefaults.string(forKey: AppConstants.UserDefaultsKeys.defaultViewMode)
        let resolvedDefaultMode = storedModeRaw.flatMap(ViewMode.init(rawValue:)) ?? .full
        self.defaultViewMode = resolvedDefaultMode

        self.isPaused = monitor.isPaused
        self.historyLimit = monitor.historyLimit
        self.ignoredBundleIDs = monitor.ignoredBundleIDs
        self.ignoreRemoteClipboard = monitor.ignoreRemoteClipboard
        self.retentionPolicy = monitor.retentionPolicy
        if userDefaults.object(forKey: AppConstants.UserDefaultsKeys.autoCheckUpdates) != nil {
            self.autoCheckUpdates = userDefaults.bool(forKey: AppConstants.UserDefaultsKeys.autoCheckUpdates)
        } else {
            self.autoCheckUpdates = true
        }

        let viewModel = PanelViewModel(
            monitor: monitor,
            pasteService: pasteService,
            imageStorage: storage,
            defaultViewMode: resolvedDefaultMode
        )
        self.viewModel = viewModel

        let panelController = FloatingPanelController(workspace: workspace)
        self.panelController = panelController
        self.hotkeyManager = HotkeyManager()
        let updateService = UpdateService()
        updateService.onUpdateError = { [weak viewModel] message in
            viewModel?.showToast(message, isWarning: true)
        }
        self.updateService = updateService

        monitor.onHistoryChanged = { [weak self] in
            guard let self else { return }
            if self.panelController.isVisible {
                self.refreshCachedItems()
            } else {
                self.needsItemsRefresh = true
            }
        }

        configurePanel()
        refreshCachedItems()
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

        if !isRunningTests {
            if isUsingPersistentStore {
                monitor.pruneExpiredItems()
                monitor.cleanupOrphanedImagesOnLaunch()
            }
            pasteService.requestAccessibilityOnFirstLaunchIfNeeded()
            viewModel.refreshAccessibilityStatus()
            observeAccessibilityChanges()
            monitor.start()
            #if !DEBUG
            if autoCheckUpdates {
                updateService.startPeriodicChecks()
            }
            #endif
            hotkeyManager.register { [weak self] in
                self?.togglePanel()
            }
            if !userDefaults.bool(forKey: AppConstants.UserDefaultsKeys.hasCompletedFirstLaunch) {
                userDefaults.set(true, forKey: AppConstants.UserDefaultsKeys.hasCompletedFirstLaunch)
                openPanel()
            }
        }
    }

    func stop() {
        if let accessibilityObserver {
            DistributedNotificationCenter.default().removeObserver(accessibilityObserver)
            self.accessibilityObserver = nil
        }
        updateService.stop()
        monitor.stop()
        hotkeyManager.unregister()
        panelController.hide()
        isStarted = false
    }

    func checkForUpdatesManually() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let release = await self.updateService.checkForUpdates(manual: true)
            if release != nil {
                if !self.panelController.isVisible {
                    self.openPanel(mode: self.defaultViewMode)
                }
            } else {
                if !self.panelController.isVisible {
                    self.openPanel(mode: self.defaultViewMode)
                }
                self.viewModel.showToast(String(localized: "ClipFlow está actualizado"), isWarning: false)
            }
        }
    }

    private func observeAccessibilityChanges() {
        guard accessibilityObserver == nil else { return }
        accessibilityObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                self?.viewModel.refreshAccessibilityStatus()
            }
        }
    }

    func openPanel(mode: ViewMode? = nil) {
        let targetMode = mode ?? viewModel.viewMode
        if monitor.hasPendingPasteboardChange {
            Task { @MainActor [weak self] in
                await self?.monitor.pollOnce()
            }
        }
        monitor.pruneExpiredItems()
        if needsItemsRefresh {
            refreshCachedItems()
        }
        viewModel.refreshAccessibilityStatus()
        viewModel.setViewMode(targetMode, availableItems: cachedItems)
        focusTrigger = UUID()
        panelController.show(mode: targetMode)
    }

    func togglePanel() {
        if panelController.isVisible {
            panelController.hide()
        } else {
            openPanel(mode: viewModel.viewMode)
        }
    }

    func toggleViewModeFromMenu() {
        if needsItemsRefresh {
            refreshCachedItems()
        }
        viewModel.toggleViewMode(availableItems: cachedItems)
        if !panelController.isVisible {
            openPanel(mode: viewModel.viewMode)
        } else {
            focusTrigger = UUID()
            panelController.resize(for: viewModel.viewMode, animated: true)
        }
    }

    func togglePause() {
        isPaused.toggle()
    }

    func clearAllHistoryIncludingPinned() {
        monitor.clearAll()
        viewModel.selectedIndex = 0
    }

    func restoreDefaultIgnoredBundleIDs() {
        ignoredBundleIDs = AppConstants.defaultIgnoredBundleIDs
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func openSettings() {
        panelController.hide()
        if let settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            settingsWindow.makeKeyAndOrderFront(nil)
            return
        }

        let hostingController = NSHostingController(rootView: SettingsView(coordinator: self))
        let window = NSWindow(contentViewController: hostingController)
        window.title = String(localized: "Ajustes")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 500, height: 420))
        window.center()
        settingsWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func configurePanel() {
        viewModel.onViewModeChanged = { [weak self] newMode in
            guard let self else { return }
            if self.defaultViewMode != newMode {
                self.defaultViewMode = newMode
            }
            self.focusTrigger = UUID()
            self.panelController.resize(for: newMode, animated: true)
        }

        panelController.onVisibilityChanged = { [weak self] isVisible in
            guard let self else { return }
            self.isPanelVisible = isVisible
            if isVisible {
                self.viewModel.refreshAccessibilityStatus()
            } else {
                self.viewModel.clearSearch()
            }
        }

        panelController.onKeyEvent = { [weak self] event in
            guard let self else { return false }
            return self.handleKeyEvent(event)
        }

        let rootView = PanelHostContainerView(coordinator: self)
            .modelContainer(modelContainer)
        panelController.setContentView(rootView)
    }

    private static func makeModelContainer(
        isRunningTests: Bool,
        logger: Logger
    ) -> (container: ModelContainer, isPersistent: Bool, warning: String?) {
        let schema = Schema(versionedSchema: ClipFlowSchemaV1.self)

        if isRunningTests {
            let memConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                let container = try ModelContainer(
                    for: schema,
                    migrationPlan: ClipFlowMigrationPlan.self,
                    configurations: [memConfig]
                )
                return (container, false, nil)
            } catch {
                preconditionFailure("Unable to create in-memory test ModelContainer: \(error.localizedDescription)")
            }
        }

        let storeURL = AppStoragePaths.storeURL
        do {
            try AppStoragePaths.ensureSecureDirectory(at: AppStoragePaths.baseDirectoryURL)
            let diskConfig = ModelConfiguration(schema: schema, url: storeURL)
            let container = try ModelContainer(
                for: schema,
                migrationPlan: ClipFlowMigrationPlan.self,
                configurations: [diskConfig]
            )
            return (container, true, nil)
        } catch {
            logger.error("Primary persistent store failed to open; quarantining and retrying")
            AppStoragePaths.quarantineCorruptedStore(at: storeURL)

            do {
                try AppStoragePaths.ensureSecureDirectory(at: AppStoragePaths.baseDirectoryURL)
                let cleanDiskConfig = ModelConfiguration(schema: schema, url: storeURL)
                let container = try ModelContainer(
                    for: schema,
                    migrationPlan: ClipFlowMigrationPlan.self,
                    configurations: [cleanDiskConfig]
                )
                return (
                    container,
                    true,
                    String(localized: "La base de datos anterior estaba dañada y se reinició limpiamente.")
                )
            } catch {
                logger.error("Persistent store retry failed; falling back to in-memory storage")
                let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                do {
                    let container = try ModelContainer(
                        for: schema,
                        migrationPlan: ClipFlowMigrationPlan.self,
                        configurations: [fallbackConfig]
                    )
                    return (
                        container,
                        false,
                        String(localized: "No se pudo abrir el almacenamiento en disco. El historial es temporal en esta sesión.")
                    )
                } catch {
                    preconditionFailure("Unable to create fallback in-memory ModelContainer: \(error.localizedDescription)")
                }
            }
        }
    }

    private func refreshCachedItems() {
        let descriptor = FetchDescriptor<ClipboardItem>(
            sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)]
        )
        cachedItems = (try? modelContainer.mainContext.fetch(descriptor)) ?? []
        needsItemsRefresh = false
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        guard let action = PanelKeyboardRouter.action(
            keyCode: event.keyCode,
            charactersIgnoringModifiers: event.charactersIgnoringModifiers,
            modifiers: event.modifierFlags,
            viewMode: viewModel.viewMode,
            isPickerTab: viewModel.isPickerTab,
            isSearchQueryEmpty: viewModel.searchQuery.isEmpty
        ) else {
            return false
        }

        let items = cachedItems
        let count = viewModel.activeSelectableCount(from: items)

        switch action {
        case .moveUp:
            viewModel.moveSelectionVertically(direction: -1, totalCount: count)
            return true

        case .moveDown:
            viewModel.moveSelectionVertically(direction: 1, totalCount: count)
            return true

        case .moveLeft:
            viewModel.moveSelection(delta: -1, totalCount: count)
            return true

        case .moveRight:
            viewModel.moveSelection(delta: 1, totalCount: count)
            return true

        case .pasteSelected(let asPlainText):
            let previousApp = panelController.previousApp
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.viewModel.pasteSelected(
                    from: items,
                    asPlainText: asPlainText,
                    previousApp: previousApp,
                    hidePanel: { [weak self] in self?.panelController.hide() }
                )
            }
            return true

        case .pasteShortcutSlot(let slot):
            let previousApp = panelController.previousApp
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.viewModel.pasteByShortcut(
                    slot: slot,
                    from: items,
                    previousApp: previousApp,
                    hidePanel: { [weak self] in self?.panelController.hide() }
                )
            }
            return true

        case .deleteSelected:
            let visible = viewModel.filteredItems(from: items)
            if visible.indices.contains(viewModel.selectedIndex) {
                viewModel.deleteItem(
                    visible[viewModel.selectedIndex],
                    totalCountAfter: max(0, visible.count - 1)
                )
            }
            return true

        case .toggleViewMode:
            viewModel.toggleViewMode(availableItems: items)
            return true

        case .openSettings:
            openSettings()
            return true

        case .focusSearch:
            searchFocusTrigger = UUID()
            return true

        case .escape:
            if !viewModel.searchQuery.isEmpty {
                viewModel.clearSearch()
            } else {
                panelController.hide()
            }
            return true
        }
    }
}

private struct PanelHostContainerView: View {
    @Bindable var coordinator: AppCoordinator

    var body: some View {
        PanelRootView(
            viewModel: coordinator.viewModel,
            updateService: coordinator.updateService,
            storageRecoveryWarning: coordinator.storageRecoveryWarning,
            items: coordinator.cachedItems,
            isPanelVisible: coordinator.isPanelVisible,
            focusTrigger: coordinator.focusTrigger,
            searchFocusTrigger: coordinator.searchFocusTrigger,
            onClose: {
                coordinator.panelController.hide()
            },
            onOpenSettings: {
                coordinator.openSettings()
            },
            onPasteItem: { item, asPlainText in
                let previousApp = coordinator.panelController.previousApp
                Task { @MainActor in
                    await coordinator.viewModel.pasteItem(
                        item,
                        asPlainText: asPlainText,
                        previousApp: previousApp,
                        hidePanel: { coordinator.panelController.hide() }
                    )
                }
            },
            onPasteCharacter: { char in
                let previousApp = coordinator.panelController.previousApp
                Task { @MainActor in
                    await coordinator.viewModel.pasteCharacter(
                        char,
                        previousApp: previousApp,
                        hidePanel: { coordinator.panelController.hide() }
                    )
                }
            },
            onOpenAccessibilitySettings: {
                coordinator.openAccessibilitySettings()
            }
        )
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let coordinator = AppCoordinator()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        coordinator.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
    }
}
