import AppKit
import CryptoKit
import Foundation
import SwiftData
import os

@MainActor
final class ClipboardMonitor {
    var isPaused: Bool = false
    var historyLimit: Int {
        didSet {
            userDefaults.set(historyLimit, forKey: AppConstants.UserDefaultsKeys.historyLimit)
            pruneIfNeeded()
        }
    }
    var ignoredBundleIDs: Set<String> {
        didSet {
            userDefaults.set(Array(ignoredBundleIDs).sorted(), forKey: AppConstants.UserDefaultsKeys.ignoredBundleIDs)
        }
    }
    var ignoreRemoteClipboard: Bool {
        didSet {
            userDefaults.set(ignoreRemoteClipboard, forKey: AppConstants.UserDefaultsKeys.ignoreRemoteClipboard)
        }
    }
    var retentionPolicy: HistoryRetentionPolicy {
        didSet {
            userDefaults.set(retentionPolicy.rawValue, forKey: AppConstants.UserDefaultsKeys.retentionPolicy)
            pruneExpiredItems()
        }
    }

    var onHistoryChanged: (() -> Void)?

    private let pasteboard: PasteboardProviding
    private let workspace: WorkspaceProviding
    private let modelContext: ModelContext
    private let imageStorage: ImageStorageManager
    private let userDefaults: UserDefaults
    private let logger = Logger(subsystem: AppConstants.bundleID, category: "ClipboardMonitor")

    private var lastChangeCount: Int
    private var ignoredChangeCount: Int?
    private var timer: Timer?
    private var deactivationObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    init(
        pasteboard: PasteboardProviding,
        workspace: WorkspaceProviding,
        modelContext: ModelContext,
        imageStorage: ImageStorageManager,
        userDefaults: UserDefaults = .standard
    ) {
        self.pasteboard = pasteboard
        self.workspace = workspace
        self.modelContext = modelContext
        self.imageStorage = imageStorage
        self.userDefaults = userDefaults

        self.lastChangeCount = pasteboard.changeCount

        let storedLimit = userDefaults.integer(forKey: AppConstants.UserDefaultsKeys.historyLimit)
        self.historyLimit = storedLimit > 0 ? storedLimit : AppConstants.defaultHistoryLimit

        if let storedIgnored = userDefaults.stringArray(forKey: AppConstants.UserDefaultsKeys.ignoredBundleIDs) {
            self.ignoredBundleIDs = Set(storedIgnored)
        } else {
            self.ignoredBundleIDs = AppConstants.defaultIgnoredBundleIDs
        }

        if userDefaults.object(forKey: AppConstants.UserDefaultsKeys.ignoreRemoteClipboard) != nil {
            self.ignoreRemoteClipboard = userDefaults.bool(forKey: AppConstants.UserDefaultsKeys.ignoreRemoteClipboard)
        } else {
            self.ignoreRemoteClipboard = true
        }

        if let storedPolicyRaw = userDefaults.string(forKey: AppConstants.UserDefaultsKeys.retentionPolicy),
           let storedPolicy = HistoryRetentionPolicy(rawValue: storedPolicyRaw) {
            self.retentionPolicy = storedPolicy
        } else {
            self.retentionPolicy = .sevenDays
        }
    }

    func start() {
        guard timer == nil else { return }
        let newTimer = Timer(
            timeInterval: AppConstants.pollingInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.pollOnce()
            }
        }
        newTimer.tolerance = AppConstants.pollingTolerance
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer

        // Poll immediately when an app loses focus so a rapid Cmd+C -> Cmd+Tab
        // attributes the copy to the app that was actually active when copying.
        deactivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didDeactivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            let deactivatedInfo = RunningAppInfo(
                name: app.localizedName ?? app.bundleIdentifier ?? "App",
                bundleID: app.bundleIdentifier,
                pid: app.processIdentifier
            )
            Task { @MainActor [weak self] in
                await self?.pollOnce(overrideSourceApp: deactivatedInfo)
            }
        }

        // Purge expired items immediately when the Mac wakes from sleep.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pruneExpiredItems()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let deactivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(deactivationObserver)
            self.deactivationObserver = nil
        }
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }

    func markNextChangeAsSelfOriginated(expectedChangeCount: Int) {
        ignoredChangeCount = expectedChangeCount
    }

    func pollOnce(overrideSourceApp: RunningAppInfo? = nil) async {
        let currentChangeCount = pasteboard.changeCount
        guard currentChangeCount != lastChangeCount else {
            return
        }
        lastChangeCount = currentChangeCount

        if isPaused {
            return
        }

        if ignoredChangeCount == currentChangeCount {
            ignoredChangeCount = nil
            return
        }

        let types = pasteboard.types
        guard !types.isEmpty else { return }

        // 1. Privacy filter: reject sensitive pasteboard types (password managers, concealed/transient).
        let typeStrings = Set(types.map(\.rawValue))
        if !typeStrings.isDisjoint(with: AppConstants.sensitivePasteboardTypes) {
            return
        }

        // 1b. Universal Clipboard filter (optional, enabled by default).
        if ignoreRemoteClipboard && typeStrings.contains(AppConstants.remoteClipboardPasteboardType) {
            return
        }

        // 2. Finder filter: reject file URL copies BEFORE reading image/text representations.
        if types.contains(.fileURL) {
            return
        }

        // 3. App blacklist filter.
        let appInfo = overrideSourceApp ?? workspace.frontmostAppInfo
        if let bundleID = appInfo?.bundleID, ignoredBundleIDs.contains(bundleID) {
            return
        }

        // 4. Extract raw candidate on MainActor, then hash & process off MainActor.
        let textCandidate = pasteboard.string(forType: .string)
        let hasUsableText = textCandidate.map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
        let hasRichText = types.contains(.rtf) || types.contains(.html)
        let pngIndex = types.firstIndex(of: .png)
        let stringIndex = types.firstIndex(of: .string)
        let pngBeforeString = pngIndex.map { idx in
            stringIndex.map { idx < $0 } ?? true
        } ?? false
        let shouldPreferImage = !hasUsableText || (types.contains(.png) && (!hasRichText || pngBeforeString))

        let imageCandidate: Data? = shouldPreferImage
            ? (pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff))
            : nil
        let useImage = imageCandidate != nil
        let rtfCandidate: Data? = (!useImage && hasUsableText) ? pasteboard.data(forType: .rtf) : nil
        let htmlCandidate: Data? = (!useImage && hasUsableText) ? pasteboard.data(forType: .html) : nil

        guard useImage || hasUsableText else {
            return
        }

        let storage = imageStorage
        let sourceName = appInfo?.name
        let sourceBundleID = appInfo?.bundleID
        let capturedAt = Date()

        let payload: CapturedClipboardPayload? = await Task.detached(priority: .utility) {
            if let imageData = imageCandidate {
                guard imageData.count <= AppConstants.maxImageBytes else {
                    return nil
                }
                let hash = Self.sha256Hex(of: imageData)
                do {
                    let saved = try storage.saveImage(data: imageData)
                    let searchable = ClipboardItem.buildSearchableText(
                        textContent: nil,
                        sourceAppName: sourceName,
                        typeRaw: ClipboardItemType.image.rawValue,
                        imageFilename: saved.filename
                    )
                    return CapturedClipboardPayload(
                        contentHash: hash,
                        type: .image,
                        textContent: nil,
                        rtfData: nil,
                        htmlData: nil,
                        searchableText: searchable,
                        imageFilename: saved.filename,
                        imageDimensions: saved.dimensions,
                        sourceAppName: sourceName,
                        sourceAppBundleID: sourceBundleID,
                        capturedAt: capturedAt
                    )
                } catch {
                    return nil
                }
            }

            if let text = textCandidate, hasUsableText {
                let utf8Data = Data(text.utf8)
                guard utf8Data.count <= AppConstants.maxTextBytes else {
                    return nil
                }
                let combinedRichBytes = utf8Data.count + (rtfCandidate?.count ?? 0) + (htmlCandidate?.count ?? 0)
                let keptRTF = combinedRichBytes <= AppConstants.maxTextBytes ? rtfCandidate : nil
                let keptHTML = combinedRichBytes <= AppConstants.maxTextBytes ? htmlCandidate : nil

                let hash = Self.sha256Hex(of: utf8Data)
                let type = ClipboardClassifier.classify(text: text)
                let searchable = ClipboardItem.buildSearchableText(
                    textContent: text,
                    sourceAppName: sourceName,
                    typeRaw: type.rawValue,
                    imageFilename: nil
                )
                return CapturedClipboardPayload(
                    contentHash: hash,
                    type: type,
                    textContent: text,
                    rtfData: keptRTF,
                    htmlData: keptHTML,
                    searchableText: searchable,
                    imageFilename: nil,
                    imageDimensions: nil,
                    sourceAppName: sourceName,
                    sourceAppBundleID: sourceBundleID,
                    capturedAt: capturedAt
                )
            }

            return nil
        }.value

        guard let payload else { return }
        persist(payload: payload)
    }

    func persist(payload: CapturedClipboardPayload) {
        let targetHash = payload.contentHash
        let descriptor = FetchDescriptor<ClipboardItem>(
            predicate: #Predicate<ClipboardItem> { $0.contentHash == targetHash }
        )

        do {
            let existing = try modelContext.fetch(descriptor)
            if let match = existing.first {
                match.lastUsedAt = payload.capturedAt
                match.sourceAppName = payload.sourceAppName
                match.sourceAppBundleID = payload.sourceAppBundleID
                match.searchableText = payload.searchableText
                if match.type != .image {
                    match.rtfData = payload.rtfData
                    match.htmlData = payload.htmlData
                }
                // If an image duplicate was saved temporarily, remove the extra file.
                if let tempFilename = payload.imageFilename, tempFilename != match.imageFilename {
                    imageStorage.deleteImage(filename: tempFilename)
                }
            } else {
                let item = ClipboardItem(
                    contentHash: payload.contentHash,
                    type: payload.type,
                    textContent: payload.textContent,
                    rtfData: payload.rtfData,
                    htmlData: payload.htmlData,
                    searchableText: payload.searchableText,
                    imageFilename: payload.imageFilename,
                    imageDimensions: payload.imageDimensions,
                    sourceAppName: payload.sourceAppName,
                    sourceAppBundleID: payload.sourceAppBundleID,
                    isPinned: false,
                    createdAt: payload.capturedAt,
                    lastUsedAt: payload.capturedAt
                )
                modelContext.insert(item)
            }

            try modelContext.save()
            pruneIfNeeded()
            onHistoryChanged?()
        } catch {
            if let filename = payload.imageFilename {
                imageStorage.deleteImage(filename: filename)
            }
            logger.error("Failed to persist clipboard entry")
        }
    }

    func pruneExpiredItems(now: Date = Date()) {
        guard let maxAge = retentionPolicy.timeInterval else { return }
        let cutoff = now.addingTimeInterval(-maxAge)

        let descriptor = FetchDescriptor<ClipboardItem>(
            predicate: #Predicate<ClipboardItem> { $0.isPinned == false && $0.lastUsedAt < cutoff }
        )

        do {
            let expired = try modelContext.fetch(descriptor)
            guard !expired.isEmpty else { return }
            for item in expired {
                if let filename = item.imageFilename {
                    imageStorage.deleteImage(filename: filename)
                }
                modelContext.delete(item)
            }
            try modelContext.save()
            onHistoryChanged?()
        } catch {
            logger.error("Failed to prune expired clipboard items")
        }
    }

    func pruneIfNeeded() {
        pruneExpiredItems()

        let descriptor = FetchDescriptor<ClipboardItem>(
            predicate: #Predicate<ClipboardItem> { $0.isPinned == false },
            sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)]
        )

        do {
            let unpinned = try modelContext.fetch(descriptor)
            guard unpinned.count > historyLimit else { return }

            let itemsToRemove = unpinned.dropFirst(historyLimit)
            for item in itemsToRemove {
                if let filename = item.imageFilename {
                    imageStorage.deleteImage(filename: filename)
                }
                modelContext.delete(item)
            }
            try modelContext.save()
        } catch {
            logger.error("Failed to prune clipboard history")
        }
    }

    func clearUnpinned() {
        let descriptor = FetchDescriptor<ClipboardItem>(
            predicate: #Predicate<ClipboardItem> { $0.isPinned == false }
        )

        do {
            let unpinned = try modelContext.fetch(descriptor)
            for item in unpinned {
                if let filename = item.imageFilename {
                    imageStorage.deleteImage(filename: filename)
                }
                modelContext.delete(item)
            }
            try modelContext.save()
            onHistoryChanged?()
        } catch {
            logger.error("Failed to clear unpinned clipboard items")
        }
    }

    func clearAll() {
        let descriptor = FetchDescriptor<ClipboardItem>()
        do {
            let allItems = try modelContext.fetch(descriptor)
            for item in allItems {
                if let filename = item.imageFilename {
                    imageStorage.deleteImage(filename: filename)
                }
                modelContext.delete(item)
            }
            try modelContext.save()
            onHistoryChanged?()
        } catch {
            logger.error("Failed to clear all clipboard items")
        }
    }

    func deleteItem(_ item: ClipboardItem) {
        if let filename = item.imageFilename {
            imageStorage.deleteImage(filename: filename)
        }
        modelContext.delete(item)
        do {
            try modelContext.save()
            onHistoryChanged?()
        } catch {
            logger.error("Failed to delete clipboard item")
        }
    }

    func markItemUsed(_ item: ClipboardItem, at date: Date = Date()) {
        item.lastUsedAt = date
        do {
            try modelContext.save()
            onHistoryChanged?()
        } catch {
            logger.error("Failed to persist lastUsedAt update")
        }
    }

    func togglePin(_ item: ClipboardItem) {
        item.isPinned.toggle()
        do {
            try modelContext.save()
            onHistoryChanged?()
        } catch {
            logger.error("Failed to toggle pin state")
        }
    }

    func cleanupOrphanedImagesOnLaunch() {
        let descriptor = FetchDescriptor<ClipboardItem>()
        guard let items = try? modelContext.fetch(descriptor) else { return }
        let validFilenames = Set(items.compactMap(\.imageFilename))
        imageStorage.cleanupOrphanedImages(validFilenames: validFilenames)
    }

    private nonisolated static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
