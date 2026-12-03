import AppKit
import CryptoKit
import Foundation
import Observation
import os

struct AppReleaseInfo: Sendable, Equatable {
    let version: String
    let releasePageURL: URL
    let downloadURL: URL?
    let signatureURL: URL?

    init(
        version: String,
        releasePageURL: URL,
        downloadURL: URL?,
        signatureURL: URL? = nil
    ) {
        self.version = version
        self.releasePageURL = releasePageURL
        self.downloadURL = downloadURL
        self.signatureURL = signatureURL
    }
}

enum UpdateURLValidator: Sendable {
    static func isAllowed(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https",
              let host = url.host?.lowercased() else {
            return false
        }
        return AppConstants.allowedUpdateHosts.contains(host)
    }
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
        let lhs = parse(candidate)
        let rhs = parse(current)
        guard !lhs.numeric.isEmpty, !rhs.numeric.isEmpty else { return false }

        let count = max(lhs.numeric.count, rhs.numeric.count)
        for index in 0..<count {
            let lVal = index < lhs.numeric.count ? lhs.numeric[index] : 0
            let rVal = index < rhs.numeric.count ? rhs.numeric[index] : 0
            if lVal != rVal {
                return lVal > rVal
            }
        }

        switch (lhs.preRelease, rhs.preRelease) {
        case (nil, nil):
            return false
        case (nil, .some):
            return true
        case (.some, nil):
            return false
        case let (.some(lhsPre), .some(rhsPre)):
            return lhsPre.compare(rhsPre, options: .numeric) == .orderedDescending
        }
    }

    private static func parse(_ version: String) -> (numeric: [Int], preRelease: String?) {
        let normalized = normalize(version)
        let parts = normalized.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let core = parts.first.map(String.init) ?? ""
        let numeric = core.split(separator: ".").compactMap { Int($0) }
        let preRelease: String? = parts.count > 1 && !parts[1].isEmpty ? String(parts[1]) : nil
        return (numeric, preRelease)
    }
}

protocol ReleaseSignatureVerifying: Sendable {
    func verify(archiveData: Data, signatureBase64: String) -> Bool
}

struct Ed25519SignatureVerifier: ReleaseSignatureVerifying {
    let publicKeyBase64: String

    init(publicKeyBase64: String = AppConstants.updateSigningPublicKeyBase64) {
        self.publicKeyBase64 = publicKeyBase64
    }

    func verify(archiveData: Data, signatureBase64: String) -> Bool {
        let trimmedKey = publicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSig = signatureBase64.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty,
              let keyData = Data(base64Encoded: trimmedKey),
              let sigData = Data(base64Encoded: trimmedSig),
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else {
            return false
        }

        let digest = Data(SHA256.hash(data: archiveData))
        return publicKey.isValidSignature(sigData, for: digest)
    }
}

final class StrictHostRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let url = request.url, UpdateURLValidator.isAllowed(url) else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

private enum UpdateNetworkSession {
    static let strict: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        return URLSession(configuration: config, delegate: StrictHostRedirectDelegate(), delegateQueue: nil)
    }()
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

        let (data, response) = try await UpdateNetworkSession.strict.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
        guard let pageURL = URL(string: dto.htmlURL), UpdateURLValidator.isAllowed(pageURL) else {
            throw URLError(.unsupportedURL)
        }

        let zipAsset = dto.assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })
        let rawDownloadURL = zipAsset.flatMap { URL(string: $0.browserDownloadURL) }
        let validatedDownloadURL = rawDownloadURL.flatMap { UpdateURLValidator.isAllowed($0) ? $0 : nil }

        let sigAsset = dto.assets.first(where: { $0.name.lowercased().hasSuffix(".zip.sig") })
        let rawSignatureURL = sigAsset.flatMap { URL(string: $0.browserDownloadURL) }
        let validatedSignatureURL = rawSignatureURL.flatMap { UpdateURLValidator.isAllowed($0) ? $0 : nil }

        return AppReleaseInfo(
            version: VersionComparator.normalize(dto.tagName),
            releasePageURL: pageURL,
            downloadURL: validatedDownloadURL,
            signatureURL: validatedSignatureURL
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

    var onUpdateError: ((String) -> Void)?

    var shouldShowBanner: Bool {
        availableRelease != nil && !isDismissed
    }

    private let currentVersion: String
    private let fetcher: ReleaseFetching
    private let signatureVerifier: ReleaseSignatureVerifying
    private let checkInterval: TimeInterval
    private let logger = Logger(subsystem: AppConstants.bundleID, category: "UpdateService")

    private var periodicTimer: Timer?
    private var initialCheckTask: Task<Void, Never>?

    init(
        currentVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0",
        fetcher: ReleaseFetching = GitHubReleaseFetcher(),
        signatureVerifier: ReleaseSignatureVerifying = Ed25519SignatureVerifier(),
        checkInterval: TimeInterval = AppConstants.updateCheckInterval
    ) {
        self.currentVersion = currentVersion
        self.fetcher = fetcher
        self.signatureVerifier = signatureVerifier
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
        guard let downloadURL = release.downloadURL,
              let signatureURL = release.signatureURL,
              UpdateURLValidator.isAllowed(downloadURL),
              UpdateURLValidator.isAllowed(signatureURL) else {
            logger.error("Update aborted: missing or untrusted download/signature URL")
            onUpdateError?(String(localized: "Actualización bloqueada: firma criptográfica ausente o URL no autorizada."))
            return
        }

        isUpdating = true
        defer { isUpdating = false }

        let targetAppURL = Bundle.main.bundleURL
        let canReplaceInPlace = targetAppURL.pathExtension == "app"
            && FileManager.default.isWritableFile(atPath: targetAppURL.deletingLastPathComponent().path)

        guard canReplaceInPlace else {
            if UpdateURLValidator.isAllowed(release.releasePageURL) {
                NSWorkspace.shared.open(release.releasePageURL)
            }
            return
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipFlowUpdate-\(UUID().uuidString)", isDirectory: true)
        var shouldCleanupTempDir = true
        defer {
            if shouldCleanupTempDir {
                try? FileManager.default.removeItem(at: tempDir)
            }
        }

        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

            let zipURL = tempDir.appendingPathComponent("ClipFlow.zip")
            let extractedDir = tempDir.appendingPathComponent("extracted", isDirectory: true)

            // 1. Download archive and detached Ed25519 signature (strict redirect host validation)
            let (downloadedZipURL, zipResponse) = try await UpdateNetworkSession.strict.download(from: downloadURL)
            guard let zipHTTP = zipResponse as? HTTPURLResponse,
                  (200...299).contains(zipHTTP.statusCode),
                  let finalZipURL = zipHTTP.url,
                  UpdateURLValidator.isAllowed(finalZipURL) else {
                throw URLError(.badServerResponse)
            }
            try FileManager.default.moveItem(at: downloadedZipURL, to: zipURL)

            let (sigData, sigResponse) = try await UpdateNetworkSession.strict.data(from: signatureURL)
            guard let sigHTTP = sigResponse as? HTTPURLResponse,
                  (200...299).contains(sigHTTP.statusCode),
                  let finalSigURL = sigHTTP.url,
                  UpdateURLValidator.isAllowed(finalSigURL),
                  let sigString = String(data: sigData, encoding: .utf8) else {
                throw URLError(.badServerResponse)
            }

            // 2. Cryptographically verify archive BEFORE extracting or touching quarantine
            let archiveData = try Data(contentsOf: zipURL)
            guard signatureVerifier.verify(archiveData: archiveData, signatureBase64: sigString) else {
                logger.error("Security alert: Ed25519 signature verification failed for downloaded update")
                onUpdateError?(String(localized: "Actualización cancelada: la firma Ed25519 no es válida."))
                return
            }

            // 3. Extract verified archive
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

            // 4. Hand off atomic replacement (with backup & rollback) to detached shell script
            let currentPID = ProcessInfo.processInfo.processIdentifier
            let script = """
            set -eu
            while kill -0 "$5" 2>/dev/null; do sleep 0.2; done
            BACKUP="$1.backup"
            rm -rf "$BACKUP"
            if [ -e "$1" ]; then
                mv "$1" "$BACKUP"
            fi
            if ! mv "$2" "$1"; then
                if [ -e "$BACKUP" ]; then
                    mv "$BACKUP" "$1" 2>/dev/null || true
                fi
                rm -rf "$3"
                exit 1
            fi
            xattr -dr com.apple.quarantine "$1" 2>/dev/null || true
            tccutil reset Accessibility "$4" 2>/dev/null || true
            rm -rf "$BACKUP" "$3"
            open "$1"
            """

            let updater = Process()
            updater.executableURL = URL(fileURLWithPath: "/bin/sh")
            updater.arguments = [
                "-c",
                script,
                "--",
                targetAppURL.path,
                newAppURL.path,
                tempDir.path,
                AppConstants.bundleID,
                String(currentPID)
            ]
            try updater.run()
            shouldCleanupTempDir = false

            NSApplication.shared.terminate(nil)
        } catch {
            logger.error("Automatic update installation failed")
            onUpdateError?(String(localized: "No se pudo completar la actualización automática."))
        }
    }
}
