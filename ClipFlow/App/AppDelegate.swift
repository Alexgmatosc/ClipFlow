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
        }
    }

    var ignoredBundleIDs: Set<String> {
        didSet {
            monitor.ignoredBundleIDs = ignoredBundleIDs
        }
    }

    var focusTrigger: UUID = UUID()

    private let userDefaults: UserDefaults
    private let logger = Logger(subsystem: AppConstants.bundleID, category: "AppCoordinator")
    private let isUsingPersistentStore: Bool
    private var isStarted = false
    private var accessibilityObserver: NSObjectProtocol?

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults

        let schema = Schema([ClipboardItem.self])
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let container: ModelContainer
        var usingPersistentStore = !isRunningTests
        do {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: isRunningTests)
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            usingPersistentStore = false
            let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            container = try! ModelContainer(for: schema, configurations: [fallbackConfig])
        }
        self.modelContainer = container
        self.isUsingPersistentStore = usingPersistentStore

        let storageDirectory = isRunningTests
            ? FileManager.default.temporaryDirectory.appendingPathComponent("ClipFlowTestHostImages", isDirectory: true)
            : ImageStorageManager.defaultDirectoryURL
        let storage = ImageStorageManager(directoryURL: storageDirectory)
        self.imageStorage = storage

        let pasteboard = SystemPasteboardAdapter()
        let workspace = SystemWorkspaceAdapter()
        let accessibility = SystemAccessibilityChecker()
        let keyPoster = SystemKeyEventPoster()

        let monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            workspace: workspace,
            modelContext: container.mainContext,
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
        self.updateService = UpdateService()

        configurePanel()
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

        if !isRunningTests {
            if isUsingPersistentStore {
                monitor.cleanupOrphanedImagesOnLaunch()
            }
            pasteService.requestAccessibilityOnFirstLaunchIfNeeded()
            viewModel.refreshAccessibilityStatus()
            observeAccessibilityChanges()
            monitor.start()
            updateService.startPeriodicChecks()
            hotkeyManager.register { [weak self] in
                self?.togglePanel()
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
                self.viewModel.showToast("ClipFlow está actualizado", isWarning: false)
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
        let targetMode = mode ?? defaultViewMode
        viewModel.refreshAccessibilityStatus()
        viewModel.setViewMode(targetMode, availableItems: fetchCurrentItems())
        focusTrigger = UUID()
        panelController.show(mode: targetMode)
    }

    func togglePanel() {
        if panelController.isVisible {
            panelController.hide()
        } else {
            openPanel(mode: defaultViewMode)
        }
    }

    func toggleViewModeFromMenu() {
        let items = fetchCurrentItems()
        viewModel.toggleViewMode(availableItems: items)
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

    private func configurePanel() {
        viewModel.onViewModeChanged = { [weak self] newMode in
            guard let self else { return }
            self.focusTrigger = UUID()
            self.panelController.resize(for: newMode, animated: true)
        }

        panelController.onVisibilityChanged = { [weak self] isVisible in
            guard isVisible else { return }
            self?.viewModel.refreshAccessibilityStatus()
        }

        panelController.onKeyEvent = { [weak self] event in
            guard let self else { return false }
            return self.handleKeyEvent(event)
        }

        let rootView = PanelHostContainerView(coordinator: self)
            .modelContainer(modelContainer)
        panelController.setContentView(rootView)
    }

    private func fetchCurrentItems() -> [ClipboardItem] {
        let descriptor = FetchDescriptor<ClipboardItem>(
            sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)]
        )
        return (try? modelContainer.mainContext.fetch(descriptor)) ?? []
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        guard let action = PanelKeyboardRouter.action(
            keyCode: event.keyCode,
            charactersIgnoringModifiers: event.charactersIgnoringModifiers,
            modifiers: event.modifierFlags,
            viewMode: viewModel.viewMode,
            isPickerTab: viewModel.isPickerTab
        ) else {
            return false
        }

        let items = fetchCurrentItems()
        let count = viewModel.activeSelectableCount(from: items)

        switch action {
        case .moveUp:
            viewModel.moveSelection(delta: -1, totalCount: count)
            return true

        case .moveDown:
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
            focusTrigger: coordinator.focusTrigger,
            onClose: {
                coordinator.panelController.hide()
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
