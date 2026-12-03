import Foundation
import SwiftData
import XCTest
@testable import ClipFlow

@MainActor
final class PerformanceTests: XCTestCase {
    func testIdlePollingOverhead() throws {
        let pasteboard = MockPasteboard()
        let workspace = MockWorkspace()
        let schema = Schema([ClipboardItem.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(container)

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowPerfTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = ImageStorageManager(directoryURL: tempDir)
        let suiteName = "dev.alexmatos.clipflow.perf.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            workspace: workspace,
            modelContext: context,
            imageStorage: storage,
            userDefaults: defaults
        )

        let options = XCTMeasureOptions()
        options.iterationCount = 3

        measure(metrics: [XCTCPUMetric(), XCTMemoryMetric()], options: options) {
            let expectation = expectation(description: "1000 idle poll cycles")
            Task { @MainActor in
                for _ in 0..<1000 {
                    await monitor.pollOnce()
                }
                expectation.fulfill()
            }
            wait(for: [expectation], timeout: 10)
        }
    }

    func testLargeHistorySearchPerformance() {
        let vm = PanelViewModel(defaultViewMode: .full)
        let now = Date()
        let items: [ClipboardItem] = (0..<500).map { index in
            let itemType: ClipboardItemType
            if index % 5 == 0 {
                itemType = .code
            } else if index % 3 == 0 {
                itemType = .url
            } else {
                itemType = .text
            }
            let appName = (index % 2 == 0) ? "Xcode" : "Safari"
            let timestamp = now.addingTimeInterval(Double(-index * 10))
            return ClipboardItem(
                contentHash: "hash-\(index)",
                type: itemType,
                textContent: "Elemento de historial #\(index) con texto de búsqueda Producción SwiftUI \(index * 7)",
                sourceAppName: appName,
                isPinned: index < 10,
                lastUsedAt: timestamp
            )
        }

        let queries = ["produccion", "swiftui", "xcode", "420", "safari"]
        let start = ContinuousClock.now
        var totalMatches = 0

        for query in queries {
            vm.searchQuery = query
            totalMatches += vm.filteredItems(from: items).count
        }

        let elapsed = ContinuousClock.now - start
        let averageMs = Double(elapsed.components.seconds) * 1000.0
            + (Double(elapsed.components.attoseconds) / 1e15)
        let perQueryMs = averageMs / Double(queries.count)

        XCTAssertGreaterThan(totalMatches, 0)
        XCTAssertLessThan(perQueryMs, 10.0, "Search query over 500 items should complete in <10ms (got \(perQueryMs)ms)")
    }

    func testLargePayloadsSearchPerformance() {
        let vm = PanelViewModel(defaultViewMode: .full)
        let now = Date()
        let filler = String(repeating: "lorem ipsum dolor sit amet ", count: 7400) // ~200 KB each
        let items: [ClipboardItem] = (0..<50).map { index in
            ClipboardItem(
                contentHash: "big-\(index)",
                type: .text,
                textContent: "Documento grande #\(index) SwiftData \(filler)",
                sourceAppName: "Notes",
                lastUsedAt: now.addingTimeInterval(Double(-index))
            )
        }

        let start = ContinuousClock.now
        vm.searchQuery = "swiftdata"
        let results = vm.filteredItems(from: items)
        let elapsed = ContinuousClock.now - start
        let elapsedMs = Double(elapsed.components.seconds) * 1000.0
            + (Double(elapsed.components.attoseconds) / 1e15)

        XCTAssertEqual(results.count, 50)
        XCTAssertLessThan(elapsedMs, 10.0, "Search over 50 x 200KB items should complete in <10ms (got \(elapsedMs)ms)")
    }

    func testPanelOpenCloseNoRetainCycles() {
        let workspace = MockWorkspace()
        weak var weakController: FloatingPanelController?

        autoreleasepool {
            let controller = FloatingPanelController(workspace: workspace)
            weakController = controller
            controller.onKeyEvent = { _ in false }
            controller.onVisibilityChanged = { _ in }
            controller.show(mode: .full)
            controller.resize(for: .compact, animated: false)
            controller.hide()
        }

        XCTAssertNil(weakController, "FloatingPanelController should deallocate cleanly without retain cycles")
    }

    func testLongStringPreviewTruncationCapsRenderCost() {
        let longText = String(repeating: "SwiftUI   performance \n ", count: 5000) // >115 KB
        let item = ClipboardItem(
            contentHash: "long-preview",
            type: .text,
            textContent: longText
        )

        XCTAssertLessThanOrEqual(item.singleLinePreview.count, 240)
        XCTAssertLessThanOrEqual(item.cardPreviewText.count, 600)
        XCTAssertFalse(item.singleLinePreview.contains("  "))
    }
}
