import Foundation

enum AppStoragePaths {
    static var baseDirectoryURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport.appendingPathComponent(AppConstants.appName, isDirectory: true)
    }

    static var storeURL: URL {
        baseDirectoryURL.appendingPathComponent("\(AppConstants.appName).store", isDirectory: false)
    }

    static var imagesDirectoryURL: URL {
        baseDirectoryURL.appendingPathComponent("Images", isDirectory: true)
    }

    static func ensureSecureDirectory(at url: URL) throws {
        let fm = FileManager()
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(
                at: url,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } else {
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        }
    }

    static func quarantineCorruptedStore(at storeURL: URL) {
        let fm = FileManager()
        let timestamp = Int(Date().timeIntervalSince1970)
        let suffixes = ["", "-shm", "-wal"]
        for suffix in suffixes {
            let sourcePath = storeURL.path + suffix
            guard fm.fileExists(atPath: sourcePath) else { continue }
            let backupPath = "\(storeURL.path).corrupted-\(timestamp)\(suffix)"
            try? fm.moveItem(atPath: sourcePath, toPath: backupPath)
        }
    }
}
