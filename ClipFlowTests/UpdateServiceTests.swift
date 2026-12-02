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
    }

    @Test("Shows banner when newer version is available, hides on dismiss, re-shows on manual check")
    func bannerLifecycle() async {
        let release = AppReleaseInfo(
            version: "1.0.4",
            releasePageURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/tag/v1.0.4")!,
            downloadURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/download/v1.0.4/ClipFlow.zip")!
        )
        let service = UpdateService(
            currentVersion: "1.0.3",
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
            version: "1.0.3",
            releasePageURL: URL(string: "https://github.com/Alexgmatosc/ClipFlow/releases/tag/v1.0.3")!,
            downloadURL: nil
        )
        let service = UpdateService(
            currentVersion: "1.0.3",
            fetcher: MockReleaseFetcher(result: .success(release))
        )

        let found = await service.checkForUpdates(manual: true)
        #expect(found == nil)
        #expect(!service.shouldShowBanner)
    }
}
