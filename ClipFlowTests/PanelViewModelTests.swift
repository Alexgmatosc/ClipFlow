import Foundation
import SwiftData
import Testing
@testable import ClipFlow

@MainActor
@Suite("Panel ViewModel Tests")
struct PanelViewModelTests {
    private static func makeSampleItems() -> [ClipboardItem] {
        let now = Date()
        return [
            ClipboardItem(
                contentHash: "h1",
                type: .text,
                textContent: "Código de producción para autenticación",
                sourceAppName: "Notas",
                isPinned: true,
                lastUsedAt: now
            ),
            ClipboardItem(
                contentHash: "h2",
                type: .code,
                textContent: "func hello() -> String { return \"hola\" }",
                sourceAppName: "Xcode",
                isPinned: false,
                lastUsedAt: now.addingTimeInterval(-60)
            ),
            ClipboardItem(
                contentHash: "h3",
                type: .url,
                textContent: "https://developer.apple.com",
                sourceAppName: "Safari",
                isPinned: true,
                lastUsedAt: now.addingTimeInterval(-120)
            ),
            ClipboardItem(
                contentHash: "h4",
                type: .image,
                textContent: "Captura.png",
                imageFilename: "shot.png",
                imageDimensions: "1920 × 1080",
                sourceAppName: "Captura de pantalla",
                isPinned: false,
                lastUsedAt: now.addingTimeInterval(-180)
            )
        ]
    }

    @Test("Filters case-insensitively and diacritic-insensitively (e.g. 'codigo' matches 'Código')")
    func diacriticAndCaseInsensitiveSearch() {
        let vm = PanelViewModel()
        let items = Self.makeSampleItems()

        vm.searchQuery = "codigo"
        let results = vm.filteredItems(from: items)
        #expect(results.count == 1)
        #expect(results[0].contentHash == "h1")

        vm.searchQuery = "AUTENTICACION"
        #expect(vm.filteredItems(from: items).count == 1)
    }

    @Test("Filters accurately by tab (history, pinned, images, emojis, symbols)")
    func filtersByTab() {
        let vm = PanelViewModel()
        let items = Self.makeSampleItems()

        vm.selectTab(.history)
        #expect(vm.filteredItems(from: items).count == 4)

        vm.selectTab(.pinned)
        let pinned = vm.filteredItems(from: items)
        #expect(pinned.count == 2)
        #expect(pinned.allSatisfy { $0.isPinned })

        vm.selectTab(.images)
        let images = vm.filteredItems(from: items)
        #expect(images.count == 1)
        #expect(images[0].type == .image)

        vm.selectTab(.emojis)
        #expect(vm.isPickerTab)
        vm.searchQuery = "cohete"
        #expect(vm.filteredPickerEntries().contains(where: { $0.char == "🚀" }))

        vm.selectTab(.symbols)
        #expect(vm.isPickerTab)
        vm.searchQuery = "flecha"
        #expect(!vm.filteredPickerEntries().isEmpty)
    }

    @Test("Keyboard navigation wraps cleanly on normal, filtered, and empty lists without crashing")
    func keyboardNavigationBoundsAndWrap() {
        let vm = PanelViewModel()

        // Empty list
        vm.moveSelection(delta: 1, totalCount: 0)
        #expect(vm.selectedIndex == 0)
        vm.moveSelection(delta: -1, totalCount: 0)
        #expect(vm.selectedIndex == 0)

        // Normal list of 3
        vm.moveSelection(delta: 1, totalCount: 3)
        #expect(vm.selectedIndex == 1)
        vm.moveSelection(delta: 1, totalCount: 3)
        #expect(vm.selectedIndex == 2)
        vm.moveSelection(delta: 1, totalCount: 3)
        #expect(vm.selectedIndex == 0)
        vm.moveSelection(delta: -1, totalCount: 3)
        #expect(vm.selectedIndex == 2)

        // Clamping when list shrinks after filter
        vm.clampSelection(totalCount: 1)
        #expect(vm.selectedIndex == 0)
    }

    @Test("togglePin, deleteItem, and clearUnpinned update state and clamp selectedIndex")
    func actionsAdjustSelectionAndState() throws {
        let schema = Schema([ClipboardItem.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(container)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowVMTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = ImageStorageManager(directoryURL: tempDir)
        let suiteName = "dev.alexmatos.clipflow.vm.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let monitor = ClipboardMonitor(
            pasteboard: MockPasteboard(),
            workspace: MockWorkspace(),
            modelContext: context,
            imageStorage: storage,
            userDefaults: defaults
        )
        let vm = PanelViewModel(monitor: monitor, imageStorage: storage)

        let item1 = ClipboardItem(contentHash: "a", type: .text, textContent: "One", isPinned: false)
        let item2 = ClipboardItem(contentHash: "b", type: .text, textContent: "Two", isPinned: false)
        context.insert(item1)
        context.insert(item2)
        try context.save()

        vm.selectedIndex = 1
        vm.togglePin(item1)
        #expect(item1.isPinned)

        vm.deleteItem(item2, totalCountAfter: 1)
        #expect(vm.selectedIndex == 0)

        let item3 = ClipboardItem(contentHash: "c", type: .text, textContent: "Three", isPinned: false)
        context.insert(item3)
        try context.save()

        vm.clearUnpinned()
        let remaining = try context.fetch(FetchDescriptor<ClipboardItem>())
        #expect(remaining.count == 1)
        #expect(remaining[0].isPinned)
        #expect(vm.selectedIndex == 0)
    }

    @Test("Compact shortcuts Cmd+1..6 paste the filtered slot and ignore out-of-range slots")
    func compactShortcutsRespectFilteredSlots() async {
        let pasteboard = MockPasteboard()
        let workspace = MockWorkspace()
        let accessibility = MockAccessibilityChecker(isTrusted: true)
        let keyPoster = MockKeyEventPoster()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowCompactShortcutTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = ImageStorageManager(directoryURL: tempDir)
        let suiteName = "dev.alexmatos.clipflow.compact.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let pasteService = PasteService(
            pasteboard: pasteboard,
            workspace: workspace,
            accessibilityChecker: accessibility,
            keyEventPoster: keyPoster,
            imageStorage: storage,
            userDefaults: defaults,
            pasteDelay: .zero
        )
        let vm = PanelViewModel(
            pasteService: pasteService,
            imageStorage: storage,
            defaultViewMode: .compact
        )

        let items = [
            ClipboardItem(contentHash: "1", type: .text, textContent: "Alpha Swift"),
            ClipboardItem(contentHash: "2", type: .text, textContent: "Beta Python"),
            ClipboardItem(contentHash: "3", type: .text, textContent: "Gamma Swift")
        ]

        // Apply filter -> only 2 matching items ("Alpha Swift", "Gamma Swift")
        vm.searchQuery = "swift"

        // Slot 2 should paste "Gamma Swift"
        let result2 = await vm.pasteByShortcut(slot: 2, from: items)
        #expect(result2 == .pasted)
        #expect(pasteboard.string(forType: .string) == "Gamma Swift")

        // Slot 3 is out of range for filtered list -> nil, no extra paste event
        let result3 = await vm.pasteByShortcut(slot: 3, from: items)
        #expect(result3 == nil)
        #expect(keyPoster.recordedEvents.count == 1)
    }

    @Test("Toggling between full and compact preserves search query and clamps selection to max 6 rows")
    func toggleViewModePreservesSearchAndClampsSelection() {
        let vm = PanelViewModel(defaultViewMode: .full)
        let items = (1...10).map { i in
            ClipboardItem(contentHash: "h-\(i)", type: .text, textContent: "Nota \(i)")
        }

        vm.searchQuery = "Nota"
        vm.selectedIndex = 8

        vm.toggleViewMode(availableItems: items)
        #expect(vm.viewMode == .compact)
        #expect(vm.searchQuery == "Nota")
        #expect(vm.filteredItems(from: items).count == 6)
        #expect(vm.selectedIndex == 5)

        vm.toggleViewMode(availableItems: items)
        #expect(vm.viewMode == .full)
        #expect(vm.searchQuery == "Nota")
        #expect(vm.filteredItems(from: items).count == 10)
    }

    @Test("pasteSelected supports plain text vs default paste")
    func pasteSelectedPlainTextVsNormal() async {
        let pasteboard = MockPasteboard()
        let workspace = MockWorkspace()
        let accessibility = MockAccessibilityChecker(isTrusted: true)
        let keyPoster = MockKeyEventPoster()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowPlainPasteTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = ImageStorageManager(directoryURL: tempDir)
        let suiteName = "dev.alexmatos.clipflow.plainpaste.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let pasteService = PasteService(
            pasteboard: pasteboard,
            workspace: workspace,
            accessibilityChecker: accessibility,
            keyEventPoster: keyPoster,
            imageStorage: storage,
            userDefaults: defaults,
            pasteDelay: .zero
        )
        let vm = PanelViewModel(pasteService: pasteService, imageStorage: storage)
        let items = [ClipboardItem(contentHash: "x", type: .text, textContent: "Texto limpio")]

        // Plain text paste
        let plainResult = await vm.pasteSelected(from: items, asPlainText: true)
        #expect(plainResult == .pasted)
        #expect(pasteboard.types == [.string])
        #expect(pasteboard.string(forType: .string) == "Texto limpio")

        // Normal paste
        let normalResult = await vm.pasteSelected(from: items, asPlainText: false)
        #expect(normalResult == .pasted)
        #expect(keyPoster.recordedEvents.count == 2)
    }

    @Test("PanelKeyboardRouter maps all navigation and shortcut keys accurately")
    func keyboardRouterMapping() {
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 126,
                charactersIgnoringModifiers: nil,
                modifiers: [],
                viewMode: .compact,
                isPickerTab: false
            ) == .moveUp
        )
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 36,
                charactersIgnoringModifiers: "\r",
                modifiers: [.option],
                viewMode: .full,
                isPickerTab: false
            ) == .pasteSelected(asPlainText: true)
        )
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 18,
                charactersIgnoringModifiers: "1",
                modifiers: [.command],
                viewMode: .compact,
                isPickerTab: false
            ) == .pasteShortcutSlot(1)
        )
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 18,
                charactersIgnoringModifiers: "1",
                modifiers: [.command],
                viewMode: .full,
                isPickerTab: false
            ) == nil
        )
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 51,
                charactersIgnoringModifiers: nil,
                modifiers: [.command],
                viewMode: .full,
                isPickerTab: true
            ) == nil
        )
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 51,
                charactersIgnoringModifiers: nil,
                modifiers: [.command],
                viewMode: .full,
                isPickerTab: false
            ) == .deleteSelected
        )
    }

    @Test("pasteItem persists updated lastUsedAt in ModelContext and promotes item to top on refetch")
    func pasteItemPersistsLastUsedAt() async throws {
        let schema = Schema(versionedSchema: ClipFlowSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(container)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowPersistLastUsed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = ImageStorageManager(directoryURL: tempDir)
        let suiteName = "dev.alexmatos.clipflow.persistlastused.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let pasteboard = MockPasteboard()
        let workspace = MockWorkspace()
        let monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            workspace: workspace,
            modelContext: context,
            imageStorage: storage,
            userDefaults: defaults
        )
        let pasteService = PasteService(
            pasteboard: pasteboard,
            workspace: workspace,
            accessibilityChecker: MockAccessibilityChecker(isTrusted: true),
            keyEventPoster: MockKeyEventPoster(),
            imageStorage: storage,
            userDefaults: defaults,
            pasteDelay: .zero
        )

        let older = ClipboardItem(
            contentHash: "older",
            type: .text,
            textContent: "Older item",
            lastUsedAt: Date().addingTimeInterval(-3600)
        )
        let newer = ClipboardItem(
            contentHash: "newer",
            type: .text,
            textContent: "Newer item",
            lastUsedAt: Date().addingTimeInterval(-60)
        )
        context.insert(older)
        context.insert(newer)
        try context.save()

        let vm = PanelViewModel(monitor: monitor, pasteService: pasteService, imageStorage: storage)
        let result = await vm.pasteItem(older)
        #expect(result == .pasted)

        let refetched = try context.fetch(
            FetchDescriptor<ClipboardItem>(sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)])
        )
        #expect(refetched.first?.contentHash == "older")
    }

    @Test("moveSelection increments keyboardScrollTrigger for keyboard-only scrolling")
    func keyboardScrollTriggerIncrementsOnMove() {
        let vm = PanelViewModel()
        let initial = vm.keyboardScrollTrigger
        vm.moveSelection(delta: 1, totalCount: 5)
        #expect(vm.keyboardScrollTrigger == initial + 1)
    }

    @Test("PanelKeyboardRouter maps Cmd+, to openSettings and Cmd+F to focusSearch in both views")
    func settingsAndSearchShortcuts() {
        for mode in [ViewMode.full, ViewMode.compact] {
            #expect(
                PanelKeyboardRouter.action(
                    keyCode: 43, // kVK_ANSI_Comma
                    charactersIgnoringModifiers: ",",
                    modifiers: [.command],
                    viewMode: mode,
                    isPickerTab: false
                ) == .openSettings
            )
            #expect(
                PanelKeyboardRouter.action(
                    keyCode: 3, // kVK_ANSI_F
                    charactersIgnoringModifiers: "f",
                    modifiers: [.command],
                    viewMode: mode,
                    isPickerTab: false
                ) == .focusSearch
            )
        }
    }

    @Test("2D picker navigation jumps by row count (7 emojis, 6 symbols) and left/right respects search")
    func picker2DNavigation() {
        // Left/Right arrows only intercepted in picker tab when search is empty
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 123, // kVK_LeftArrow
                charactersIgnoringModifiers: nil,
                modifiers: [],
                viewMode: .full,
                isPickerTab: true,
                isSearchQueryEmpty: true
            ) == .moveLeft
        )
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 124, // kVK_RightArrow
                charactersIgnoringModifiers: nil,
                modifiers: [],
                viewMode: .full,
                isPickerTab: true,
                isSearchQueryEmpty: true
            ) == .moveRight
        )
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 123,
                charactersIgnoringModifiers: nil,
                modifiers: [],
                viewMode: .full,
                isPickerTab: true,
                isSearchQueryEmpty: false
            ) == nil
        )
        #expect(
            PanelKeyboardRouter.action(
                keyCode: 124,
                charactersIgnoringModifiers: nil,
                modifiers: [],
                viewMode: .full,
                isPickerTab: false,
                isSearchQueryEmpty: true
            ) == nil
        )

        let vm = PanelViewModel(defaultViewMode: .full)
        vm.selectTab(.emojis)
        #expect(vm.pickerColumnCount == 7)
        vm.moveSelectionVertically(direction: 1, totalCount: 20)
        #expect(vm.selectedIndex == 7)
        vm.moveSelectionVertically(direction: 1, totalCount: 20)
        #expect(vm.selectedIndex == 14)
        vm.moveSelectionVertically(direction: 1, totalCount: 20)
        #expect(vm.selectedIndex == 19)
        vm.moveSelectionVertically(direction: -1, totalCount: 20)
        #expect(vm.selectedIndex == 12)
        vm.selectedIndex = 2
        vm.moveSelectionVertically(direction: -1, totalCount: 20)
        #expect(vm.selectedIndex == 0)

        vm.selectTab(.symbols)
        #expect(vm.pickerColumnCount == 6)
        vm.selectedIndex = 1
        vm.moveSelectionVertically(direction: 1, totalCount: 15)
        #expect(vm.selectedIndex == 7)
        vm.moveSelectionVertically(direction: 1, totalCount: 15)
        #expect(vm.selectedIndex == 13)
        vm.moveSelectionVertically(direction: 1, totalCount: 15)
        #expect(vm.selectedIndex == 14)
    }
}
