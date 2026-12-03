import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import ClipFlow

@MainActor
@Suite("Paste Service Tests")
struct PasteServiceTests {
    private struct Harness {
        let pasteboard: MockPasteboard
        let workspace: MockWorkspace
        let accessibility: MockAccessibilityChecker
        let keyPoster: MockKeyEventPoster
        let tempDir: URL
        let imageStorage: ImageStorageManager
        let userDefaults: UserDefaults
        let suiteName: String
        let service: PasteService

        @MainActor
        init(isTrusted: Bool = true) {
            pasteboard = MockPasteboard()
            workspace = MockWorkspace()
            accessibility = MockAccessibilityChecker(isTrusted: isTrusted)
            keyPoster = MockKeyEventPoster()
            tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("ClipFlowPasteTests-\(UUID().uuidString)", isDirectory: true)
            imageStorage = ImageStorageManager(directoryURL: tempDir)
            suiteName = "dev.alexmatos.clipflow.paste.tests.\(UUID().uuidString)"
            userDefaults = UserDefaults(suiteName: suiteName)!
            service = PasteService(
                pasteboard: pasteboard,
                workspace: workspace,
                accessibilityChecker: accessibility,
                keyEventPoster: keyPoster,
                imageStorage: imageStorage,
                userDefaults: userDefaults,
                pasteDelay: .zero
            )
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: tempDir)
            userDefaults.removePersistentDomain(forName: suiteName)
        }
    }

    @Test("Trusted paste writes to pasteboard, notifies monitor, hides panel, activates app, and posts strict Command+V")
    func trustedPastePostsCleanCommandV() async {
        let harness = Harness(isTrusted: true)
        defer { harness.cleanup() }

        var notifiedChangeCount: Int?
        harness.service.onDidWritePasteboard = { count in
            notifiedChangeCount = count
        }

        let item = ClipboardItem(
            contentHash: "hash-1",
            type: .text,
            textContent: "Hello ClipFlow"
        )
        let targetApp = RunningAppInfo(name: "Safari", bundleID: "com.apple.Safari", pid: 4321)
        var didHidePanel = false

        let result = await harness.service.paste(
            item: item,
            asPlainText: false,
            previousApp: targetApp,
            hidePanel: { didHidePanel = true }
        )

        #expect(result == .pasted)
        #expect(didHidePanel)
        #expect(harness.pasteboard.string(forType: .string) == "Hello ClipFlow")
        #expect(notifiedChangeCount == harness.pasteboard.changeCount)
        #expect(harness.workspace.activatedPIDs == [4321])
        #expect(harness.keyPoster.recordedEvents.count == 1)

        let event = harness.keyPoster.recordedEvents[0]
        #expect(event.keyCode == 9)
        #expect(event.flags == .maskCommand)
        #expect(event.usesPrivateState)
    }

    @Test("Untrusted paste falls back to clipboard copy and posts zero synthetic key events")
    func untrustedPasteFallsBackWithoutCGEvent() async {
        let harness = Harness(isTrusted: false)
        defer { harness.cleanup() }

        let item = ClipboardItem(
            contentHash: "hash-2",
            type: .text,
            textContent: "Fallback text"
        )
        var didHidePanel = false

        let result = await harness.service.paste(
            item: item,
            asPlainText: false,
            previousApp: nil,
            hidePanel: { didHidePanel = true }
        )

        #expect(result == .copiedWithoutAccessibility)
        #expect(didHidePanel)
        #expect(harness.pasteboard.string(forType: .string) == "Fallback text")
        #expect(harness.keyPoster.recordedEvents.isEmpty)
    }

    @Test("Plain text paste clears existing pasteboard types and writes only .string")
    func plainTextPasteWritesOnlyStringType() async {
        let harness = Harness(isTrusted: true)
        defer { harness.cleanup() }

        // Pre-populate pasteboard with rich formats
        harness.pasteboard.simulateCopy(
            strings: [.rtf: "{\\rtf1 rich}", .html: "<b>rich</b>"],
            data: [.png: Data([1, 2, 3])]
        )

        let item = ClipboardItem(
            contentHash: "hash-3",
            type: .text,
            textContent: "Plain only"
        )

        let result = await harness.service.paste(
            item: item,
            asPlainText: true,
            previousApp: nil,
            hidePanel: {}
        )

        #expect(result == .pasted)
        #expect(harness.pasteboard.types == [.string])
        #expect(harness.pasteboard.string(forType: .string) == "Plain only")
    }

    @Test("Rich text paste restores RTF and HTML when asPlainText is false, and strips them when true")
    func richTextPasteRestoresOrStripsFormatting() async {
        let harness = Harness(isTrusted: true)
        defer { harness.cleanup() }

        let rtfPayload = Data("{\\rtf1\\ansi Hello \\b Bold\\b0}".utf8)
        let htmlPayload = Data("<p>Hello <b>Bold</b></p>".utf8)
        let richItem = ClipboardItem(
            contentHash: "hash-rich",
            type: .text,
            textContent: "Hello Bold",
            rtfData: rtfPayload,
            htmlData: htmlPayload
        )

        // Normal paste preserves RTF and HTML
        let richResult = await harness.service.paste(
            item: richItem,
            asPlainText: false,
            previousApp: nil,
            hidePanel: {}
        )
        #expect(richResult == .pasted)
        #expect(harness.pasteboard.string(forType: .string) == "Hello Bold")
        #expect(harness.pasteboard.data(forType: .rtf) == rtfPayload)
        #expect(harness.pasteboard.data(forType: .html) == htmlPayload)

        // Plain text paste strips RTF and HTML
        let plainResult = await harness.service.paste(
            item: richItem,
            asPlainText: true,
            previousApp: nil,
            hidePanel: {}
        )
        #expect(plainResult == .pasted)
        #expect(harness.pasteboard.types == [.string])
        #expect(harness.pasteboard.data(forType: .rtf) == nil)
        #expect(harness.pasteboard.data(forType: .html) == nil)
    }

    @Test("ExternalStorage persists large (>150KB) RTF and HTML on disk and restores or strips them on paste")
    func externalStorageLargeRichTextRoundTripOnDisk() async throws {
        let harness = Harness(isTrusted: true)
        defer { harness.cleanup() }

        let storeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowExtStorage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: storeDir) }

        let storeURL = storeDir.appendingPathComponent("Test.store")
        let schema = Schema(versionedSchema: ClipFlowSchemaV1.self)
        let config = ModelConfiguration(schema: schema, url: storeURL)

        let largeRTF = Data(("{\\rtf1\\ansi " + String(repeating: "ClipFlowRichText ", count: 10_000) + "}").utf8)
        let largeHTML = Data(("<p>" + String(repeating: "<b>ClipFlowHTML</b> ", count: 10_000) + "</p>").utf8)
        #expect(largeRTF.count > 150_000)
        #expect(largeHTML.count > 150_000)

        // Persist in first container instance
        do {
            let container1 = try ModelContainer(
                for: schema,
                migrationPlan: ClipFlowMigrationPlan.self,
                configurations: [config]
            )
            let context1 = ModelContext(container1)
            let item = ClipboardItem(
                contentHash: "large-rich-disk",
                type: .text,
                textContent: "Large rich document",
                rtfData: largeRTF,
                htmlData: largeHTML
            )
            context1.insert(item)
            try context1.save()
        }

        // Reopen from disk in a fresh container and verify round-trip paste
        let container2 = try ModelContainer(
            for: schema,
            migrationPlan: ClipFlowMigrationPlan.self,
            configurations: [config]
        )
        let context2 = ModelContext(container2)
        let fetched = try context2.fetch(FetchDescriptor<ClipboardItem>())
        #expect(fetched.count == 1)
        let restored = fetched[0]

        let richResult = await harness.service.paste(
            item: restored,
            asPlainText: false,
            previousApp: nil,
            hidePanel: {}
        )
        #expect(richResult == .pasted)
        #expect(harness.pasteboard.data(forType: .rtf) == largeRTF)
        #expect(harness.pasteboard.data(forType: .html) == largeHTML)

        let plainResult = await harness.service.paste(
            item: restored,
            asPlainText: true,
            previousApp: nil,
            hidePanel: {}
        )
        #expect(plainResult == .pasted)
        #expect(harness.pasteboard.types == [.string])
        #expect(harness.pasteboard.data(forType: .rtf) == nil)
        #expect(harness.pasteboard.data(forType: .html) == nil)
    }

    @Test("First-launch accessibility prompt is triggered only once")
    func accessibilityPromptOnlyTriggersOnce() {
        let harness = Harness(isTrusted: false)
        defer { harness.cleanup() }

        harness.service.requestAccessibilityOnFirstLaunchIfNeeded()
        harness.service.requestAccessibilityOnFirstLaunchIfNeeded()

        #expect(harness.accessibility.promptHistory == [true])
    }
}
