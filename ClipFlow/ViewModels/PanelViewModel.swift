import Foundation
import Observation

struct PickerEntry: Codable, Sendable, Equatable, Identifiable {
    let char: String
    let keywords: String

    var id: String { char }
}

@MainActor
@Observable
final class PanelViewModel {
    var viewMode: ViewMode
    var activeTab: FullViewTab = .history
    var searchQuery: String = "" {
        didSet {
            if oldValue != searchQuery {
                selectedIndex = 0
            }
        }
    }
    var selectedIndex: Int = 0
    var keyboardScrollTrigger: Int = 0
    var hasAccessibilityPermission: Bool
    var toastMessage: String?
    var toastIsWarning: Bool = false

    let emojis: [PickerEntry]
    let symbols: [PickerEntry]

    private let monitor: ClipboardMonitor?
    private let pasteService: PasteService?
    let imageStorage: ImageStorageManager?
    private var toastDismissTask: Task<Void, Never>?

    var onViewModeChanged: ((ViewMode) -> Void)?

    init(
        monitor: ClipboardMonitor? = nil,
        pasteService: PasteService? = nil,
        imageStorage: ImageStorageManager? = nil,
        defaultViewMode: ViewMode = .full,
        hasAccessibilityPermission: Bool? = nil,
        emojis: [PickerEntry]? = nil,
        symbols: [PickerEntry]? = nil
    ) {
        self.monitor = monitor
        self.pasteService = pasteService
        self.imageStorage = imageStorage
        self.viewMode = defaultViewMode
        self.hasAccessibilityPermission = hasAccessibilityPermission
            ?? pasteService?.hasAccessibilityPermission
            ?? true
        self.emojis = emojis ?? Self.loadCatalog(named: "emojis", fallback: Self.fallbackEmojis)
        self.symbols = symbols ?? Self.loadCatalog(named: "symbols", fallback: Self.fallbackSymbols)
    }

    var isPickerTab: Bool {
        viewMode == .full && (activeTab == .emojis || activeTab == .symbols)
    }

    var pickerColumnCount: Int {
        switch activeTab {
        case .emojis: return 7
        case .symbols: return 6
        default: return 1
        }
    }

    func refreshAccessibilityStatus() {
        if let pasteService {
            hasAccessibilityPermission = pasteService.hasAccessibilityPermission
        }
    }

    func filteredItems(from items: [ClipboardItem]) -> [ClipboardItem] {
        let query = Self.normalize(searchQuery)

        let filtered = items.filter { item in
            if viewMode == .full {
                if activeTab == .pinned && !item.isPinned { return false }
                if activeTab == .images && item.type != .image { return false }
            }

            guard !query.isEmpty else { return true }

            let haystack: String
            if !item.searchableText.isEmpty {
                haystack = item.searchableText
            } else {
                haystack = ClipboardItem.buildSearchableText(
                    textContent: item.textContent,
                    sourceAppName: item.sourceAppName,
                    typeRaw: item.typeRaw,
                    imageFilename: item.imageFilename
                )
            }
            return haystack.contains(query)
        }

        if viewMode == .compact {
            return Array(filtered.prefix(6))
        }
        return filtered
    }

    func filteredPickerEntries() -> [PickerEntry] {
        let source = activeTab == .emojis ? emojis : symbols
        let query = Self.normalize(searchQuery)
        guard !query.isEmpty else { return source }
        return source.filter { entry in
            entry.char.contains(query) || Self.normalize(entry.keywords).contains(query)
        }
    }

    func activeSelectableCount(from items: [ClipboardItem]) -> Int {
        isPickerTab ? filteredPickerEntries().count : filteredItems(from: items).count
    }

    func clampSelection(totalCount: Int) {
        if totalCount <= 0 {
            selectedIndex = 0
        } else if selectedIndex >= totalCount {
            selectedIndex = totalCount - 1
        } else if selectedIndex < 0 {
            selectedIndex = 0
        }
    }

    func moveSelection(delta: Int, totalCount: Int) {
        guard totalCount > 0 else {
            selectedIndex = 0
            return
        }
        selectedIndex = (selectedIndex + delta % totalCount + totalCount) % totalCount
        keyboardScrollTrigger &+= 1
    }

    func moveSelectionVertically(direction: Int, totalCount: Int) {
        guard totalCount > 0 else {
            selectedIndex = 0
            return
        }
        guard isPickerTab else {
            moveSelection(delta: direction, totalCount: totalCount)
            return
        }
        let step = direction * pickerColumnCount
        selectedIndex = max(0, min(totalCount - 1, selectedIndex + step))
        keyboardScrollTrigger &+= 1
    }

    func toggleViewMode(availableItems: [ClipboardItem] = []) {
        viewMode = (viewMode == .full) ? .compact : .full
        let count = activeSelectableCount(from: availableItems)
        clampSelection(totalCount: count)
        onViewModeChanged?(viewMode)
    }

    func setViewMode(_ mode: ViewMode, availableItems: [ClipboardItem] = []) {
        guard viewMode != mode else { return }
        viewMode = mode
        let count = activeSelectableCount(from: availableItems)
        clampSelection(totalCount: count)
        onViewModeChanged?(viewMode)
    }

    func selectTab(_ tab: FullViewTab) {
        activeTab = tab
        selectedIndex = 0
    }

    func clearSearch() {
        searchQuery = ""
        selectedIndex = 0
    }

    @discardableResult
    func pasteSelected(
        from items: [ClipboardItem],
        asPlainText: Bool = false,
        previousApp: RunningAppInfo? = nil,
        hidePanel: () -> Void = {}
    ) async -> PasteResult? {
        if isPickerTab {
            let entries = filteredPickerEntries()
            guard entries.indices.contains(selectedIndex) else { return nil }
            return await pasteCharacter(
                entries[selectedIndex].char,
                previousApp: previousApp,
                hidePanel: hidePanel
            )
        }

        let visible = filteredItems(from: items)
        guard visible.indices.contains(selectedIndex) else { return nil }
        return await pasteItem(
            visible[selectedIndex],
            asPlainText: asPlainText,
            previousApp: previousApp,
            hidePanel: hidePanel
        )
    }

    @discardableResult
    func pasteItem(
        _ item: ClipboardItem,
        asPlainText: Bool = false,
        previousApp: RunningAppInfo? = nil,
        hidePanel: () -> Void = {}
    ) async -> PasteResult {
        if let monitor {
            monitor.markItemUsed(item)
        } else {
            item.lastUsedAt = Date()
        }
        guard let pasteService else { return .failed }

        let result = await pasteService.paste(
            item: item,
            asPlainText: asPlainText,
            previousApp: previousApp,
            hidePanel: hidePanel
        )
        handlePasteResult(result, asPlainText: asPlainText, previousApp: previousApp)
        return result
    }

    @discardableResult
    func pasteCharacter(
        _ char: String,
        previousApp: RunningAppInfo? = nil,
        hidePanel: () -> Void = {}
    ) async -> PasteResult {
        guard let pasteService else { return .failed }
        let result = await pasteService.pasteString(
            char,
            previousApp: previousApp,
            hidePanel: hidePanel
        )
        handlePasteResult(result, asPlainText: false, previousApp: previousApp)
        return result
    }

    @discardableResult
    func pasteByShortcut(
        slot: Int,
        from items: [ClipboardItem],
        previousApp: RunningAppInfo? = nil,
        hidePanel: () -> Void = {}
    ) async -> PasteResult? {
        guard viewMode == .compact, (1...6).contains(slot) else { return nil }
        let visible = filteredItems(from: items)
        let index = slot - 1
        guard visible.indices.contains(index) else { return nil }
        selectedIndex = index
        return await pasteItem(
            visible[index],
            asPlainText: false,
            previousApp: previousApp,
            hidePanel: hidePanel
        )
    }

    func togglePin(_ item: ClipboardItem, totalCountAfter: Int? = nil) {
        if let monitor {
            monitor.togglePin(item)
        } else {
            item.isPinned.toggle()
        }
        if let totalCountAfter {
            clampSelection(totalCount: totalCountAfter)
        }
        showToast(
            item.isPinned
                ? String(localized: "Elemento fijado (protegido al borrar)")
                : String(localized: "Elemento desfijado")
        )
    }

    func deleteItem(_ item: ClipboardItem, totalCountAfter: Int) {
        monitor?.deleteItem(item)
        clampSelection(totalCount: totalCountAfter)
        showToast(String(localized: "Elemento eliminado"))
    }

    func clearUnpinned() {
        monitor?.clearUnpinned()
        selectedIndex = 0
        showToast(String(localized: "Historial borrado (fijados conservados)"))
    }

    func showToast(_ message: String, isWarning: Bool = false) {
        toastMessage = message
        toastIsWarning = isWarning
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    private func handlePasteResult(_ result: PasteResult, asPlainText: Bool, previousApp: RunningAppInfo?) {
        switch result {
        case .pasted:
            hasAccessibilityPermission = true
            let appName = previousApp?.name ?? String(localized: "la aplicación")
            let message = asPlainText
                ? String(localized: "Pegado como texto plano en \(appName)")
                : String(localized: "Pegado en \(appName)")
            showToast(message, isWarning: false)
        case .copiedWithoutAccessibility:
            hasAccessibilityPermission = false
            showToast(String(localized: "Copiado (sin permiso de Accesibilidad)"), isWarning: true)
        case .failed:
            showToast(String(localized: "No se pudo pegar el elemento"), isWarning: true)
        }
    }

    static func normalize(_ input: String) -> String {
        input
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func loadCatalog(named name: String, fallback: [PickerEntry]) -> [PickerEntry] {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([PickerEntry].self, from: data),
              !decoded.isEmpty else {
            return fallback
        }
        return decoded
    }

    private static let fallbackEmojis: [PickerEntry] = [
        PickerEntry(char: "🚀", keywords: "cohete rocket deploy lanzamiento"),
        PickerEntry(char: "🔥", keywords: "fuego fire hot tendencia"),
        PickerEntry(char: "✨", keywords: "brillos sparkles magia nuevo"),
        PickerEntry(char: "💻", keywords: "mac laptop codigo ordenador"),
        PickerEntry(char: "⚡", keywords: "rayo rapido rendimiento fast"),
        PickerEntry(char: "📌", keywords: "pin chincheta fijar"),
        PickerEntry(char: "📋", keywords: "portapapeles clipboard copiar")
    ]

    private static let fallbackSymbols: [PickerEntry] = [
        PickerEntry(char: "⌘", keywords: "command comando cmd mac"),
        PickerEntry(char: "⌥", keywords: "option opcion alt mac"),
        PickerEntry(char: "⇧", keywords: "shift mayusculas"),
        PickerEntry(char: "⌃", keywords: "control ctrl"),
        PickerEntry(char: "→", keywords: "flecha derecha arrow right"),
        PickerEntry(char: "€", keywords: "euro moneda dinero")
    ]
}
