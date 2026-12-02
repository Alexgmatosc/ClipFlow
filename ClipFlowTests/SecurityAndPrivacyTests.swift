import AppKit
import Foundation
import SwiftData
import Testing
@testable import ClipFlow

@MainActor
@Suite("Security and Privacy Tests")
struct SecurityAndPrivacyTests {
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
                .appendingPathComponent("ClipFlowTests-\(UUID().uuidString)", isDirectory: true)
            imageStorage = ImageStorageManager(directoryURL: tempDir)

            suiteName = "com.clipflow.tests.\(UUID().uuidString)"
            userDefaults = UserDefaults(suiteName: suiteName)!
            monitor = ClipboardMonitor(
                pasteboard: pasteboard,
                workspace: workspace,
                modelContext: context,
                imageStorage: imageStorage,
                userDefaults: userDefaults
            )
        }

        func fetchAllItems() throws -> [ClipboardItem] {
            try context.fetch(FetchDescriptor<ClipboardItem>())
        }

        func diskImageFiles() -> [String] {
            (try? FileManager.default.contentsOfDirectory(atPath: tempDir.path)) ?? []
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: tempDir)
            userDefaults.removePersistentDomain(forName: suiteName)
        }
    }

    private static func makeValidPNGData(width: Int = 8, height: Int = 8) -> Data {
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

    @Test("Rejects all 5 sensitive pasteboard types individually")
    func rejectsAllSensitiveTypesIndividually() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        for sensitiveType in AppConstants.sensitivePasteboardTypes {
            harness.pasteboard.simulateCopy(
                strings: [.string: "super-secret-password"],
                extraTypes: [NSPasteboard.PasteboardType(sensitiveType)]
            )
            await harness.monitor.pollOnce()
        }

        #expect(try harness.fetchAllItems().isEmpty)
        #expect(harness.diskImageFiles().isEmpty)
    }

    @Test("Rejects mixed string + ConcealedType")
    func rejectsStringWithConcealedType() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.pasteboard.simulateCopy(
            strings: [.string: "s3cr3t!"],
            extraTypes: [NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")]
        )
        await harness.monitor.pollOnce()

        #expect(try harness.fetchAllItems().isEmpty)
    }

    @Test("Rejects Finder fileURL copies even when string and TIFF are present")
    func rejectsFinderFileURLCopies() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        let pngData = Self.makeValidPNGData()
        harness.pasteboard.simulateCopy(
            strings: [.string: "Document.pdf"],
            data: [.tiff: pngData],
            extraTypes: [.fileURL]
        )
        await harness.monitor.pollOnce()

        #expect(try harness.fetchAllItems().isEmpty)
        #expect(harness.diskImageFiles().isEmpty)
    }

    @Test("Rejects copies from default and custom ignored bundle IDs")
    func rejectsIgnoredBundleIDs() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        // Default ignored app: Keychain Access
        harness.workspace.frontmostAppInfo = RunningAppInfo(
            name: "Keychain Access",
            bundleID: "com.apple.keychainaccess",
            pid: 100
        )
        harness.pasteboard.simulateCopy(strings: [.string: "keychain-secret"])
        await harness.monitor.pollOnce()

        // Custom added app
        harness.monitor.ignoredBundleIDs.insert("com.example.vault")
        harness.workspace.frontmostAppInfo = RunningAppInfo(
            name: "Vault",
            bundleID: "com.example.vault",
            pid: 101
        )
        harness.pasteboard.simulateCopy(strings: [.string: "vault-secret"])
        await harness.monitor.pollOnce()

        #expect(try harness.fetchAllItems().isEmpty)
    }

    @Test("Does not retroactively capture items copied while paused")
    func pausedMonitorDoesNotCaptureRetroactively() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        harness.monitor.isPaused = true
        harness.pasteboard.simulateCopy(strings: [.string: "copied-while-paused"])
        await harness.monitor.pollOnce()

        harness.monitor.isPaused = false
        await harness.monitor.pollOnce()

        #expect(try harness.fetchAllItems().isEmpty)
    }

    @Test("Rejects oversized text (>5MB), corrupted images, and oversized images (>25MB)")
    func rejectsOversizedAndCorruptedPayloads() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        // > 5 MB text
        let hugeText = String(repeating: "a", count: AppConstants.maxTextBytes + 1)
        harness.pasteboard.simulateCopy(strings: [.string: hugeText])
        await harness.monitor.pollOnce()

        // Corrupted image
        harness.pasteboard.simulateCopy(data: [.png: Data("not-a-valid-png".utf8)])
        await harness.monitor.pollOnce()

        // > 25 MB image
        let hugeImage = Data(repeating: 0x42, count: AppConstants.maxImageBytes + 1)
        harness.pasteboard.simulateCopy(data: [.png: hugeImage])
        await harness.monitor.pollOnce()

        #expect(try harness.fetchAllItems().isEmpty)
        #expect(harness.diskImageFiles().isEmpty)
    }

    @Test("Image storage directory enforces POSIX 0o700 permissions")
    func enforces0700PermissionsOnImageDirectory() throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        let attrs = try FileManager.default.attributesOfItem(atPath: harness.tempDir.path)
        let posix = attrs[.posixPermissions] as? NSNumber
        #expect(posix?.intValue == 0o700)
    }

    @Test("Deleting an image item or clearing unpinned removes files physically from disk")
    func physicalDiskDeletionOnDeleteAndClearUnpinned() async throws {
        let harness = try TestHarness()
        defer { harness.cleanup() }

        let img1 = Self.makeValidPNGData(width: 10, height: 10)
        harness.pasteboard.simulateCopy(data: [.png: img1])
        await harness.monitor.pollOnce()

        let img2 = Self.makeValidPNGData(width: 20, height: 20)
        harness.pasteboard.simulateCopy(data: [.png: img2])
        await harness.monitor.pollOnce()

        var items = try harness.fetchAllItems()
        #expect(items.count == 2)
        #expect(harness.diskImageFiles().count == 2)

        // Delete first item directly
        harness.monitor.deleteItem(items[0])
        #expect(harness.diskImageFiles().count == 1)

        // Clear remaining unpinned item
        harness.monitor.clearUnpinned()
        items = try harness.fetchAllItems()
        #expect(items.isEmpty)
        #expect(harness.diskImageFiles().isEmpty)
    }
}
