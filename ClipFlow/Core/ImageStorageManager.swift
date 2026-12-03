import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

enum ImageStorageError: Error, Sendable, Equatable {
    case emptyData
    case exceedsSizeLimit
    case corruptedImage
    case writeFailed
}

final class ImageStorageManager: @unchecked Sendable {
    static var defaultDirectoryURL: URL {
        AppStoragePaths.imagesDirectoryURL
    }

    let directoryURL: URL
    private let cache: NSCache<NSString, NSImage>
    private let cacheKeysByFilename = OSAllocatedUnfairLock<[String: Set<String>]>(initialState: [:])
    private let logger = Logger(subsystem: AppConstants.bundleID, category: "ImageStorage")
    private var memoryPressureSource: DispatchSourceMemoryPressure?

    init(directoryURL: URL = ImageStorageManager.defaultDirectoryURL) {
        self.directoryURL = directoryURL

        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 60
        cache.totalCostLimit = 30 * 1024 * 1024 // 30 MB
        self.cache = cache

        ensureDirectoryExistsWithSecurePermissions()

        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            self?.clearCache()
        }
        source.resume()
        self.memoryPressureSource = source
    }

    deinit {
        memoryPressureSource?.cancel()
    }

    func clearCache() {
        cache.removeAllObjects()
        cacheKeysByFilename.withLock { map in
            map.removeAll()
        }
    }

    func ensureDirectoryExistsWithSecurePermissions() {
        let fm = FileManager()
        do {
            if !fm.fileExists(atPath: directoryURL.path) {
                try fm.createDirectory(
                    at: directoryURL,
                    withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
            } else {
                try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryURL.path)
            }
        } catch {
            logger.error("Failed to configure secure image directory permissions")
        }
    }

    func saveImage(data: Data) throws -> (filename: String, dimensions: String) {
        guard !data.isEmpty else {
            throw ImageStorageError.emptyData
        }
        guard data.count <= AppConstants.maxImageBytes else {
            throw ImageStorageError.exceedsSizeLimit
        }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ImageStorageError.corruptedImage
        }

        ensureDirectoryExistsWithSecurePermissions()

        let filename = "\(UUID().uuidString).png"
        let destinationURL = fileURL(for: filename)

        guard let destination = CGImageDestinationCreateWithURL(
            destinationURL as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw ImageStorageError.writeFailed
        }

        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageStorageError.writeFailed
        }

        let dimensions = "\(cgImage.width) × \(cgImage.height)"
        return (filename: filename, dimensions: dimensions)
    }

    func fileURL(for filename: String) -> URL {
        directoryURL.appendingPathComponent(filename, isDirectory: false)
    }

    func imageData(for filename: String) -> Data? {
        try? Data(contentsOf: fileURL(for: filename))
    }

    func cachedThumbnail(for filename: String, maxPixelSize: CGFloat = 320) -> NSImage? {
        let cacheKey = "\(filename)-\(Int(maxPixelSize))"
        return cache.object(forKey: cacheKey as NSString)
    }

    func loadThumbnail(for filename: String, maxPixelSize: CGFloat = 320) async -> NSImage? {
        if let cached = cachedThumbnail(for: filename, maxPixelSize: maxPixelSize) {
            return cached
        }
        return await Task.detached(priority: .userInitiated) { [self] in
            self.thumbnail(for: filename, maxPixelSize: maxPixelSize)
        }.value
    }

    func thumbnail(for filename: String, maxPixelSize: CGFloat = 320) -> NSImage? {
        let cacheKey = "\(filename)-\(Int(maxPixelSize))"
        if let cached = cache.object(forKey: cacheKey as NSString) {
            return cached
        }

        let url = fileURL(for: filename)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]

        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let image = NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
        let cost = cgThumb.width * cgThumb.height * 4
        cache.setObject(image, forKey: cacheKey as NSString, cost: cost)
        _ = cacheKeysByFilename.withLock { map in
            map[filename, default: []].insert(cacheKey)
        }
        return image
    }

    func deleteImage(filename: String) {
        let keysToRemove = cacheKeysByFilename.withLock { map -> Set<String> in
            map.removeValue(forKey: filename) ?? []
        }
        for key in keysToRemove {
            cache.removeObject(forKey: key as NSString)
        }

        let url = fileURL(for: filename)
        let fm = FileManager()
        if fm.fileExists(atPath: url.path) {
            do {
                try fm.removeItem(at: url)
            } catch {
                logger.error("Failed to remove image file from disk")
            }
        }
    }

    func cleanupOrphanedImages(validFilenames: Set<String>) {
        let fm = FileManager()
        guard let contents = try? fm.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for url in contents {
            let filename = url.lastPathComponent
            if !validFilenames.contains(filename) {
                deleteImage(filename: filename)
            }
        }
    }
}
