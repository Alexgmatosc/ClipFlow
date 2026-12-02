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
        let suiteName = "com.clipflow.vm.tests.\(UUID().uuidString)"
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
}
