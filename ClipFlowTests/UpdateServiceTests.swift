import CryptoKit
import Foundation
import Testing
@testable import ClipFlow

private struct MockReleaseFetcher: ReleaseFetching {
    let result: Result<AppReleaseInfo, Error>

    func fetchLatestRelease() async throws -> AppReleaseInfo {
        try result.get()
    }
}

@MainActor
@Suite("Update Service Tests")
struct UpdateServiceTests {
    @Test("VersionComparator compares semantic versions accurately with or without 'v' prefix")
    func semanticVersionComparison() {
        #expect(VersionComparator.isNewer("1.0.4", than: "1.0.3"))
        #expect(VersionComparator.isNewer("v1.0.10", than: "1.0.9"))
        #expect(VersionComparator.isNewer("2.0.0", than: "1.9.9"))
        #expect(VersionComparator.isNewer("1.1", than: "1.0.9"))

        #expect(!VersionComparator.isNewer("v1.0.3", than: "1.0.3"))
        #expect(!VersionComparator.isNewer("1.0.2", than: "1.0.3"))
        #expect(!VersionComparator.isNewer("0.9.9", than: "1.0.0"))

        // SemVer pre-release ordering
        #expect(VersionComparator.isNewer("1.0.0", than: "1.0.0-beta.1"))
        #expect(VersionComparator.isNewer("1.0.0-beta.2", than: "1.0.0-beta.1"))
        #expect(!VersionComparator.isNewer("1.0.0-beta.1", than: "1.0.0"))
        #expect(!VersionComparator.isNewer("1.0.0-beta.1", than: "1.0.0-beta.1"))
    }

    @Test("Shows banner when newer version is available, hides on dismiss, re-shows on manual check")
    func bannerLifecycle() async {
        let release = AppReleaseInfo(
            version: "0.6.0",
            releasePageURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/tag/v0.6.0")!,
            downloadURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/download/v0.6.0/ClipFlow.zip")!,
            signatureURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/download/v0.6.0/ClipFlow.zip.sig")!
        )
        let service = UpdateService(
            currentVersion: "0.5.0",
            fetcher: MockReleaseFetcher(result: .success(release))
        )

        #expect(!service.shouldShowBanner)

        let found = await service.checkForUpdates(manual: false)
        #expect(found == release)
        #expect(service.shouldShowBanner)

        service.dismissBanner()
        #expect(!service.shouldShowBanner)

        // Periodic check for same version keeps banner dismissed
        _ = await service.checkForUpdates(manual: false)
        #expect(!service.shouldShowBanner)

        // Manual check re-shows banner
        _ = await service.checkForUpdates(manual: true)
        #expect(service.shouldShowBanner)
    }

    @Test("Does not show banner when current version is already up to date")
    func noBannerWhenUpToDate() async {
        let release = AppReleaseInfo(
            version: "0.5.0",
            releasePageURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/tag/v0.5.0")!,
            downloadURL: nil,
            signatureURL: nil
        )
        let service = UpdateService(
            currentVersion: "0.5.0",
            fetcher: MockReleaseFetcher(result: .success(release))
        )

        let found = await service.checkForUpdates(manual: true)
        #expect(found == nil)
        #expect(!service.shouldShowBanner)
    }

    @Test("Ed25519SignatureVerifier accepts valid signature and rejects tampered archive or corrupted signature")
    func ed25519Verification() throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicKeyBase64 = privateKey.publicKey.rawRepresentation.base64EncodedString()
        let verifier = Ed25519SignatureVerifier(publicKeyBase64: publicKeyBase64)

        let payload = Data("ClipFlow release archive bytes".utf8)
        let digest = Data(SHA256.hash(data: payload))
        let signature = try privateKey.signature(for: digest)
        let signatureBase64 = signature.base64EncodedString()

        // Valid archive + signature
        #expect(verifier.verify(archiveData: payload, signatureBase64: signatureBase64))

        // Tampered by 1 byte
        var tampered = payload
        tampered[0] ^= 0xFF
        #expect(!verifier.verify(archiveData: tampered, signatureBase64: signatureBase64))

        // Corrupted signature
        #expect(!verifier.verify(archiveData: payload, signatureBase64: "not-a-valid-signature"))
        #expect(!verifier.verify(archiveData: payload, signatureBase64: Data(repeating: 0, count: 64).base64EncodedString()))
    }

    @Test("UpdateURLValidator enforces HTTPS and allowed GitHub hosts only")
    func updateURLValidatorWhitelist() {
        #expect(UpdateURLValidator.isAllowed(URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/download/v0.6.0/ClipFlow.zip")!))
        #expect(UpdateURLValidator.isAllowed(URL(string: "https://objects.githubusercontent.com/some/asset.zip")!))
        #expect(UpdateURLValidator.isAllowed(URL(string: "https://release-assets.githubusercontent.com/some/asset.zip")!))

        // Reject HTTP
        #expect(!UpdateURLValidator.isAllowed(URL(string: "http://github.com/Alexgmatosc/ClipFlow/releases/download/v0.6.0/ClipFlow.zip")!))
        // Reject unauthorized host
        #expect(!UpdateURLValidator.isAllowed(URL(string: "https://evil.example.com/ClipFlow.zip")!))
        #expect(!UpdateURLValidator.isAllowed(URL(string: "https://github.com.evil.example/ClipFlow.zip")!))
    }

    @Test("installAvailableUpdate aborts and reports security error when signatureURL is missing")
    func installAbortsWithoutSignature() async {
        let unsignedRelease = AppReleaseInfo(
            version: "0.6.0",
            releasePageURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/tag/v0.6.0")!,
            downloadURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/download/v0.6.0/ClipFlow.zip")!,
            signatureURL: nil
        )
        let service = UpdateService(
            currentVersion: "0.5.0",
            fetcher: MockReleaseFetcher(result: .success(unsignedRelease))
        )

        var reportedError: String?
        service.onUpdateError = { reportedError = $0 }

        _ = await service.checkForUpdates(manual: true)
        await service.installAvailableUpdate()

        #expect(reportedError != nil)
    }

    @Test("StrictHostRedirectDelegate allows trusted GitHub hosts and cancels untrusted redirects")
    func strictRedirectValidation() {
        let delegate = StrictHostRedirectDelegate()
        let originURL = URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/download/v0.8.0/ClipFlow.zip")!
        let task = URLSession.shared.dataTask(with: originURL)
        let response = HTTPURLResponse(url: originURL, statusCode: 302, httpVersion: nil, headerFields: nil)!

        let allowedURL = URL(string: "https://objects.githubusercontent.com/clipflow/ClipFlow.zip")!
        var allowedResult: URLRequest?
        delegate.urlSession(
            URLSession.shared,
            task: task,
            willPerformHTTPRedirection: response,
            newRequest: URLRequest(url: allowedURL)
        ) { req in
            allowedResult = req
        }
        #expect(allowedResult?.url == allowedURL)

        let untrustedURL = URL(string: "https://evil.example.com/ClipFlow.zip")!
        var blockedResult: URLRequest? = URLRequest(url: untrustedURL)
        delegate.urlSession(
            URLSession.shared,
            task: task,
            willPerformHTTPRedirection: response,
            newRequest: URLRequest(url: untrustedURL)
        ) { req in
            blockedResult = req
        }
        #expect(blockedResult == nil)
    }
}
