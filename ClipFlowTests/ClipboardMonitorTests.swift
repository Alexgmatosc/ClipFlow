import AppKit
import Foundation
import SwiftData
import Testing
@testable import ClipFlow

@MainActor
@Suite("Clipboard Monitor Tests")
struct ClipboardMonitorTests {
    @MainActor
    private struct TestHarness {
        let pasteboard: MockPasteboard
        let workspace: MockWorkspace
        let container: ModelContainer
        let context: ModelContext
        let tempDir: URL
        let imageStorage: ImageStorageManager
        let monitor: ClipboardMonitor
        let userDefaults: UserDefaults
        let suiteName: String

        init() throws {
            pasteboard = MockPasteboard()
            workspace = MockWorkspace()
            let schema = Schema([ClipboardItem.self])
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            container = try ModelContainer(for: schema, configurations: [config])
            context = ModelContext(container)

            tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("ClipFlowMonitorTests-\(UUID().uuidString)", isDirectory: true)
            imageStorage = ImageStorageManager(directoryURL: tempDir)

            suiteName = "dev.alexmatos.clipflow.monitor.tests.\(UUID().uuidString)"
            userDefaults = UserDefaults(suiteName: suiteName)!
            monitor = ClipboardMonitor(
                pasteboard: pasteboard,
                workspace: workspace,
                modelContext: context,
                imageStorage: imageStorage,
                userDefaults: userDefaults
            )
        }

        func fetchSortedByLastUsed() throws -> [ClipboardItem] {
            try context.fetch(
                FetchDescriptor<ClipboardItem>(
                    sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)]
                )
            )
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: tempDir)
            userDefaults.removePersistentDomain(forName: suiteName)
        }
    }

    private static func makeValidPNGData(width: Int = 12, height: Int = 12) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        return rep.representation(using: .png, properties: [:])!
    }

    @Test("Deduplicates A, B, A leaving 2 items with A promoted to top")
    func deduplicationPromotesMostRecent() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.pasteboard.simulateCopy(strings: [.string: "A"])
        await harness.monitor.pollOnce()
        try await Task.sleep(for: .milliseconds(15))

        harness.pasteboard.simulateCopy(strings: [.string: "B"])
        await harness.monitor.pollOnce()
        try await Task.sleep(for: .milliseconds(15))

        harness.pasteboard.simulateCopy(strings: [.string: "A"])
        await harness.monitor.pollOnce()

        let items = try harness.fetchSortedByLastUsed()
        #expect(items.count == 2)
        #expect(items[0].textContent == "A")
        #expect(items[1].textContent == "B")
        #expect(items[0].lastUsedAt > items[1].lastUsedAt)
    }

    @Test("clearUnpinned preserves 100% of pinned items and removes all unpinned")
    func clearUnpinnedPreservesPinned() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        for value in ["One", "Two", "Three", "Four"] {
            harness.pasteboard.simulateCopy(strings: [.string: value])
            await harness.monitor.pollOnce()
        }

        let all = try harness.fetchSortedByLastUsed()
        harness.monitor.togglePin(all[0])
        harness.monitor.togglePin(all[2])

        harness.monitor.clearUnpinned()

        let remaining = try harness.fetchSortedByLastUsed()
        #expect(remaining.count == 2)
        #expect(remaining.allSatisfy { $0.isPinned })
    }

    @Test("Automatic pruning respects pinned items and retains newest unpinned up to limit")
    func automaticPruningRespectsPinnedItems() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.monitor.historyLimit = 5

        // Add 2 items and pin them
        for pinnedValue in ["Pinned-1", "Pinned-2"] {
            harness.pasteboard.simulateCopy(strings: [.string: pinnedValue])
            await harness.monitor.pollOnce()
            try await Task.sleep(for: .milliseconds(5))
        }
        for item in try harness.fetchSortedByLastUsed() {
            harness.monitor.togglePin(item)
        }

        // Insert 8 unpinned items
        for index in 1...8 {
            harness.pasteboard.simulateCopy(strings: [.string: "Unpinned-\(index)"])
            await harness.monitor.pollOnce()
            try await Task.sleep(for: .milliseconds(5))
        }

        let remaining = try harness.fetchSortedByLastUsed()
        let pinned = remaining.filter(\.isPinned)
        let unpinned = remaining.filter { !$0.isPinned }

        #expect(pinned.count == 2)
        #expect(unpinned.count == 5)
        let unpinnedTexts = Set(unpinned.compactMap(\.textContent))
        #expect(unpinnedTexts == Set(["Unpinned-4", "Unpinned-5", "Unpinned-6", "Unpinned-7", "Unpinned-8"]))
    }

    @Test("Self-originated paste changes are ignored")
    func selfOriginatedChangesAreIgnored() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.pasteboard.simulateCopy(strings: [.string: "Self pasted"])
        harness.monitor.markNextChangeAsSelfOriginated(expectedChangeCount: harness.pasteboard.changeCount)
        await harness.monitor.pollOnce()

        #expect(try harness.fetchSortedByLastUsed().isEmpty)
    }

    @Test("Classifies URL, code, plain text, and image entries accurately")
    func classifiesAllClipboardItemTypes() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.pasteboard.simulateCopy(strings: [.string: "https://developer.apple.com/documentation/swift"])
        await harness.monitor.pollOnce()

        harness.pasteboard.simulateCopy(strings: [.string: "func greet(name: String) -> String {\n    return \"Hello \\(name)\"\n}"])
        await harness.monitor.pollOnce()

        harness.pasteboard.simulateCopy(strings: [.string: "Comprar leche y pan antes de las 7"])
        await harness.monitor.pollOnce()

        harness.pasteboard.simulateCopy(data: [.png: Self.makeValidPNGData(width: 16, height: 12)])
        await harness.monitor.pollOnce()

        let items = try harness.fetchSortedByLastUsed()
        let types = Set(items.map(\.type))
        #expect(types == Set([.url, .code, .text, .image]))

        let imageItem = items.first(where: { $0.type == .image })
        #expect(imageItem?.imageDimensions == "16 × 12")
        #expect(imageItem?.imageFilename != nil)
    }

    @Test("Rapid app switch attributes copy to deactivated source app instead of newly focused app")
    func rapidAppSwitchAttributesToDeactivatedApp() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        // User copies in WhatsApp, then immediately switches to Chrome before the 0.5s timer fires.
        let whatsapp = RunningAppInfo(name: "WhatsApp", bundleID: "net.whatsapp.WhatsApp", pid: 500)
        harness.workspace.frontmostAppInfo = RunningAppInfo(name: "Google Chrome", bundleID: "com.google.Chrome", pid: 501)

        harness.pasteboard.simulateCopy(strings: [.string: "Mensaje desde WhatsApp"])
        await harness.monitor.pollOnce(overrideSourceApp: whatsapp)

        let items = try harness.fetchSortedByLastUsed()
        #expect(items.count == 1)
        #expect(items[0].sourceAppName == "WhatsApp")
        #expect(items[0].sourceAppBundleID == "net.whatsapp.WhatsApp")
    }

    @Test("Deduplication updates sourceAppName when same content is re-copied from a different app")
    func deduplicationUpdatesSourceAppName() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.workspace.frontmostAppInfo = RunningAppInfo(name: "Google Chrome", bundleID: "com.google.Chrome", pid: 501)
        harness.pasteboard.simulateCopy(strings: [.string: "Mismo enlace"])
        await harness.monitor.pollOnce()

        harness.workspace.frontmostAppInfo = RunningAppInfo(name: "WhatsApp", bundleID: "net.whatsapp.WhatsApp", pid: 500)
        harness.pasteboard.simulateCopy(strings: [.string: "Mismo enlace"])
        await harness.monitor.pollOnce()

        let items = try harness.fetchSortedByLastUsed()
        #expect(items.count == 1)
        #expect(items[0].sourceAppName == "WhatsApp")
    }

    @Test("Plain-text deduplication clears stale RTF and HTML payloads from previous rich copy")
    func plainTextDeduplicationClearsStaleRichData() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        let rtfPayload = Data("{\\rtf1\\ansi Bold Text}".utf8)
        let htmlPayload = Data("<b>Bold Text</b>".utf8)
        harness.pasteboard.simulateCopy(
            strings: [.string: "Bold Text"],
            data: [.rtf: rtfPayload, .html: htmlPayload]
        )
        await harness.monitor.pollOnce()

        var items = try harness.fetchSortedByLastUsed()
        #expect(items.count == 1)
        #expect(items[0].rtfData == rtfPayload)
        #expect(items[0].htmlData == htmlPayload)

        // Re-copy the same text as plain text only (e.g. from Terminal)
        harness.pasteboard.simulateCopy(strings: [.string: "Bold Text"])
        await harness.monitor.pollOnce()

        items = try harness.fetchSortedByLastUsed()
        #expect(items.count == 1)
        #expect(items[0].rtfData == nil)
        #expect(items[0].htmlData == nil)
    }

    @Test("Image pasteboard with PNG and auxiliary string metadata (no fileURL) is captured as image")
    func pngWithAuxiliaryStringCapturedAsImage() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        let pngData = Self.makeValidPNGData(width: 24, height: 18)
        harness.pasteboard.simulateCopy(
            strings: [.string: "https://example.com/image.png"],
            data: [.png: pngData]
        )
        await harness.monitor.pollOnce()

        let items = try harness.fetchSortedByLastUsed()
        #expect(items.count == 1)
        #expect(items[0].type == .image)
        #expect(items[0].imageFilename != nil)
        #expect(items[0].imageDimensions == "24 × 18")
    }

    @Test("pruneIfNeeded with fetchOffset removes oldest unpinned items beyond limit while preserving pinned")
    func pruneIfNeededWithFetchOffsetPreservesPinned() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.monitor.historyLimit = 2

        let now = Date()
        let pinnedOld = ClipboardItem(
            contentHash: "pinned-old",
            type: .text,
            textContent: "Pinned forever",
            isPinned: true,
            lastUsedAt: now.addingTimeInterval(-1000)
        )
        harness.context.insert(pinnedOld)

        for index in 1...4 {
            let item = ClipboardItem(
                contentHash: "unpinned-\(index)",
                type: .text,
                textContent: "Note \(index)",
                isPinned: false,
                lastUsedAt: now.addingTimeInterval(Double(-index * 10))
            )
            harness.context.insert(item)
        }
        try harness.context.save()

        harness.monitor.pruneIfNeeded()

        let remaining = try harness.fetchSortedByLastUsed()
        let hashes = Set(remaining.map(\.contentHash))
        #expect(hashes == Set(["unpinned-1", "unpinned-2", "pinned-old"]))
    }

    @Test("Toggling isPaused syncs changeCount on resume so items copied while paused are ignored")
    func pauseSyncsChangeCountOnResume() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.monitor.isPaused = true
        harness.pasteboard.simulateCopy(strings: [.string: "secret-while-paused"])
        #expect(harness.monitor.hasPendingPasteboardChange)

        harness.monitor.isPaused = false
        #expect(!harness.monitor.hasPendingPasteboardChange)

        await harness.monitor.pollOnce()
        #expect(try harness.fetchSortedByLastUsed().isEmpty)
    }
}
