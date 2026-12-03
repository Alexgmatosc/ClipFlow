import AppKit
import Foundation
import Testing
@testable import ClipFlow

@Suite("Image Storage Tests")
struct ImageStorageTests {
    private static func makeValidPNGData(width: Int = 32, height: Int = 24) -> Data {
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

    @Test("Saves image, loads cached thumbnail, deletes file, and cleans orphans")
    func saveThumbnailDeleteAndCleanupOrphans() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowImageStorageTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = ImageStorageManager(directoryURL: tempDir)

        // Save valid image
        let data = Self.makeValidPNGData(width: 64, height: 48)
        let saved1 = try storage.saveImage(data: data)
        #expect(saved1.dimensions == "64 × 48")
        #expect(FileManager.default.fileExists(atPath: storage.fileURL(for: saved1.filename).path))

        // Thumbnail load & cache hit
        let thumb1 = storage.thumbnail(for: saved1.filename, maxPixelSize: 32)
        let thumb2 = storage.thumbnail(for: saved1.filename, maxPixelSize: 32)
        #expect(thumb1 != nil)
        #expect(thumb1 === thumb2)

        // Save second image and keep only second as valid during orphan cleanup
        let saved2 = try storage.saveImage(data: data)
        storage.cleanupOrphanedImages(validFilenames: [saved2.filename])

        #expect(!FileManager.default.fileExists(atPath: storage.fileURL(for: saved1.filename).path))
        #expect(FileManager.default.fileExists(atPath: storage.fileURL(for: saved2.filename).path))

        // Explicit delete
        storage.deleteImage(filename: saved2.filename)
        #expect(!FileManager.default.fileExists(atPath: storage.fileURL(for: saved2.filename).path))
        #expect(storage.thumbnail(for: saved2.filename, maxPixelSize: 32) == nil)
    }

    @Test("Throws appropriate errors on empty, oversized, or corrupted image data")
    func rejectsInvalidImageData() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowImageErrors-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = ImageStorageManager(directoryURL: tempDir)

        #expect(throws: ImageStorageError.emptyData) {
            try storage.saveImage(data: Data())
        }
        #expect(throws: ImageStorageError.corruptedImage) {
            try storage.saveImage(data: Data("corrupt-bytes".utf8))
        }
        #expect(throws: ImageStorageError.exceedsSizeLimit) {
            try storage.saveImage(data: Data(repeating: 0x01, count: AppConstants.maxImageBytes + 1))
        }
    }

    @Test("clearCache evicts in-memory thumbnails while preserving disk file for async reload")
    func clearCacheEvictsAndReloadsFromDisk() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowClearCacheTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = ImageStorageManager(directoryURL: tempDir)
        let saved = try storage.saveImage(data: Self.makeValidPNGData(width: 48, height: 36))

        let loaded = await storage.loadThumbnail(for: saved.filename, maxPixelSize: 64)
        #expect(loaded != nil)
        #expect(storage.cachedThumbnail(for: saved.filename, maxPixelSize: 64) != nil)

        storage.clearCache()
        #expect(storage.cachedThumbnail(for: saved.filename, maxPixelSize: 64) == nil)

        let reloaded = await storage.loadThumbnail(for: saved.filename, maxPixelSize: 64)
        #expect(reloaded != nil)
        #expect(storage.cachedThumbnail(for: saved.filename, maxPixelSize: 64) != nil)
    }
}
