import Foundation
import SwiftData

@Model
final class ClipboardItem {
    @Attribute(.unique) var id: UUID
    var contentHash: String
    var typeRaw: String
    var textContent: String?
    var imageFilename: String?
    var imageDimensions: String?
    var sourceAppName: String?
    var sourceAppBundleID: String?
    var isPinned: Bool
    var createdAt: Date
    var lastUsedAt: Date

    var type: ClipboardItemType {
        get { ClipboardItemType(rawValue: typeRaw) ?? .text }
        set { typeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        contentHash: String,
        type: ClipboardItemType,
        textContent: String? = nil,
        imageFilename: String? = nil,
        imageDimensions: String? = nil,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        isPinned: Bool = false,
        createdAt: Date = Date(),
        lastUsedAt: Date = Date()
    ) {
        self.id = id
        self.contentHash = contentHash
        self.typeRaw = type.rawValue
        self.textContent = textContent
        self.imageFilename = imageFilename
        self.imageDimensions = imageDimensions
        self.sourceAppName = sourceAppName
        self.sourceAppBundleID = sourceAppBundleID
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
    }
}
