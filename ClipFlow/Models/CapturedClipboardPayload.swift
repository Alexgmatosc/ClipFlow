import Foundation

/// Immutable Sendable DTO crossing the boundary from background processing to @MainActor persistence.
struct CapturedClipboardPayload: Sendable, Equatable {
    let contentHash: String
    let type: ClipboardItemType
    let textContent: String?
    let imageFilename: String?
    let imageDimensions: String?
    let sourceAppName: String?
    let sourceAppBundleID: String?
    let capturedAt: Date
}
