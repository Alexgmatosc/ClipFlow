import AppKit
import Foundation
import Observation
import os

struct AppReleaseInfo: Sendable, Equatable {
    let version: String
    let releasePageURL: URL
    let downloadURL: URL?
}

enum VersionComparator: Sendable {
    static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            return String(trimmed.dropFirst())
        }
        return trimmed
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let lhs = numericComponents(of: candidate)
        let rhs = numericComponents(of: current)
        guard !lhs.isEmpty, !rhs.isEmpty else { return false }

        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let lVal = index < lhs.count ? lhs[index] : 0
            let rVal = index < rhs.count ? rhs[index] : 0
            if lVal != rVal {
                return lVal > rVal
            }
        }
        return false
    }

    private static func numericComponents(of version: String) -> [Int] {
        let core = normalize(version).split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
        return core.split(separator: ".").compactMap { Int($0) }
    }
}

protocol ReleaseFetching: Sendable {
    func fetchLatestRelease() async throws -> AppReleaseInfo
}

struct GitHubReleaseFetcher: ReleaseFetching {
    private struct GitHubReleaseDTO: Decodable {
        struct AssetDTO: Decodable {
            let name: String
            let browserDownloadURL: String

            enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
            }
        }

        let tagName: String
        let htmlURL: String
        let assets: [AssetDTO]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case assets
        }
    }

    let endpointURL: URL

    init(endpointURL: URL = AppConstants.latestReleaseAPIURL) {
        self.endpointURL = endpointURL
    }

    func fetchLatestRelease() async throws -> AppReleaseInfo {
        var request = URLRequest(url: endpointURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ClipFlow-macOS", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
        guard let pageURL = URL(string: dto.htmlURL) else {
            throw URLError(.cannotParseResponse)
        }

        let zipAsset = dto.assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })
        let downloadURL = zipAsset.flatMap { URL(string: $0.browserDownloadURL) }

        return AppReleaseInfo(
            version: VersionComparator.normalize(dto.tagName),
            releasePageURL: pageURL,
            downloadURL: downloadURL
        )
    }
}

@MainActor
@Observable
final class UpdateService {
    private(set) var availableRelease: AppReleaseInfo?
    private(set) var isChecking: Bool = false
    private(set) var isUpdating: Bool = false
    var isDismissed: Bool = false

    var shouldShowBanner: Bool {
        availableRelease != nil && !isDismissed
    }

    private let currentVersion: String
    private let fetcher: ReleaseFetching
    private let checkInterval: TimeInterval
    private let logger = Logger(subsystem: AppConstants.bundleID, category: "UpdateService")

    private var periodicTimer: Timer?
    private var initialCheckTask: Task<Void, Never>?

    init(
        currentVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0",
        fetcher: ReleaseFetching = GitHubReleaseFetcher(),
        checkInterval: TimeInterval = AppConstants.updateCheckInterval
    ) {
        self.currentVersion = currentVersion
        self.fetcher = fetcher
        self.checkInterval = checkInterval
    }

    func startPeriodicChecks() {
        guard periodicTimer == nil else { return }

        initialCheckTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            _ = await self?.checkForUpdates(manual: false)
        }

        let timer = Timer(timeInterval: checkInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                _ = await self?.checkForUpdates(manual: false)
            }
        }
        timer.tolerance = min(300, checkInterval * 0.1)
        RunLoop.main.add(timer, forMode: .common)
        periodicTimer = timer
    }

    func stop() {
        initialCheckTask?.cancel()
        initialCheckTask = nil
        periodicTimer?.invalidate()
        periodicTimer = nil
    }

    @discardableResult
    func checkForUpdates(manual: Bool = false) async -> AppReleaseInfo? {
        guard !isChecking else { return availableRelease }
        isChecking = true
        defer { isChecking = false }

        do {
            let latest = try await fetcher.fetchLatestRelease()
            if VersionComparator.isNewer(latest.version, than: currentVersion) {
                let previousVersion = availableRelease?.version
                availableRelease = latest
                if manual || previousVersion != latest.version {
                    isDismissed = false
                }
                return latest
            } else {
                availableRelease = nil
                return nil
            }
        } catch {
            logger.error("Failed to check for updates")
            return nil
        }
    }

    func dismissBanner() {
        isDismissed = true
    }

    func installAvailableUpdate() async {
        guard let release = availableRelease, !isUpdating else { return }
        guard let downloadURL = release.downloadURL else {
            NSWorkspace.shared.open(release.releasePageURL)
            return
        }

        isUpdating = true
        defer { isUpdating = false }

        let targetAppURL = Bundle.main.bundleURL
        let canReplaceInPlace = targetAppURL.pathExtension == "app"
            && FileManager.default.isWritableFile(atPath: targetAppURL.deletingLastPathComponent().path)

        guard canReplaceInPlace else {
            NSWorkspace.shared.open(release.releasePageURL)
            return
        }

        do {
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("ClipFlowUpdate-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

            let zipURL = tempDir.appendingPathComponent("ClipFlow.zip")
            let extractedDir = tempDir.appendingPathComponent("extracted", isDirectory: true)

            let (downloadedURL, response) = try await URLSession.shared.download(from: downloadURL)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            try FileManager.default.moveItem(at: downloadedURL, to: zipURL)

            let unzipProcess = Process()
            unzipProcess.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            unzipProcess.arguments = ["-x", "-k", zipURL.path, extractedDir.path]
            try unzipProcess.run()
            unzipProcess.waitUntilExit()
            guard unzipProcess.terminationStatus == 0 else {
                throw URLError(.cannotDecodeContentData)
            }

            let newAppURL = extractedDir.appendingPathComponent("\(AppConstants.appName).app")
            guard FileManager.default.fileExists(atPath: newAppURL.path) else {
                throw URLError(.fileDoesNotExist)
            }

            let currentPID = ProcessInfo.processInfo.processIdentifier
            let script = """
            while kill -0 \(currentPID) 2>/dev/null; do sleep 0.2; done
            rm -rf "$1"
            mv "$2" "$1"
            xattr -dr com.apple.quarantine "$1" 2>/dev/null || true
            tccutil reset Accessibility \(AppConstants.bundleID) 2>/dev/null || true
            rm -rf "$3"
            open "$1"
            """

            let updater = Process()
            updater.executableURL = URL(fileURLWithPath: "/bin/sh")
            updater.arguments = ["-c", script, "--", targetAppURL.path, newAppURL.path, tempDir.path]
            try updater.run()

            NSApplication.shared.terminate(nil)
        } catch {
            logger.error("Automatic update installation failed; opening release page")
            NSWorkspace.shared.open(release.releasePageURL)
        }
    }
}
