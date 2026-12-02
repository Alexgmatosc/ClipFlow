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

    var sfSymbolName: String {
        switch type {
        case .url: return "link"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .image: return "photo"
        case .text: return "text.alignleft"
        }
    }

    var displayText: String {
        if let textContent, !textContent.isEmpty {
            return textContent
        }
        if type == .image {
            return imageFilename ?? "Imagen"
        }
        return ""
    }

    var singleLinePreview: String {
        displayText
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    func relativeTimeLabel(now: Date = Date()) -> String {
        let diffSec = max(0, Int(now.timeIntervalSince(lastUsedAt)))
        if diffSec < 45 { return "ahora mismo" }
        let mins = diffSec / 60
        if mins < 60 { return "hace \(mins) min" }
        let hours = mins / 60
        if hours < 24 { return "hace \(hours) h" }
        return "hace \(hours / 24) d"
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
