import Foundation
import SwiftData

@Model
final class ClipboardItem {
    @Attribute(.unique) var id: UUID
    var contentHash: String
    var typeRaw: String
    var textContent: String?
    @Attribute(.externalStorage) var rtfData: Data?
    @Attribute(.externalStorage) var htmlData: Data?
    var searchableText: String = ""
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
            return imageFilename ?? String(localized: "Imagen")
        }
        return ""
    }

    var singleLinePreview: String {
        displayText
            .prefix(240)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    var cardPreviewText: String {
        String(displayText.prefix(600))
    }

    @MainActor
    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    @MainActor
    func relativeTimeLabel(now: Date = Date()) -> String {
        let diffSec = max(0, Int(now.timeIntervalSince(lastUsedAt)))
        if diffSec < 45 {
            return String(localized: "ahora mismo")
        }
        return Self.relativeFormatter.localizedString(for: lastUsedAt, relativeTo: now)
    }

    nonisolated static func buildSearchableText(
        textContent: String?,
        sourceAppName: String?,
        typeRaw: String,
        imageFilename: String?,
        maxCharacters: Int = 16_384
    ) -> String {
        let textPrefix: String
        if let textContent {
            textPrefix = String(textContent.prefix(maxCharacters))
        } else {
            textPrefix = ""
        }

        let combined = [textPrefix, sourceAppName ?? "", typeRaw, imageFilename ?? ""]
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        return combined
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    init(
        id: UUID = UUID(),
        contentHash: String,
        type: ClipboardItemType,
        textContent: String? = nil,
        rtfData: Data? = nil,
        htmlData: Data? = nil,
        searchableText: String? = nil,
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
        self.rtfData = rtfData
        self.htmlData = htmlData
        self.searchableText = searchableText ?? Self.buildSearchableText(
            textContent: textContent,
            sourceAppName: sourceAppName,
            typeRaw: type.rawValue,
            imageFilename: imageFilename
        )
        self.imageFilename = imageFilename
        self.imageDimensions = imageDimensions
        self.sourceAppName = sourceAppName
        self.sourceAppBundleID = sourceAppBundleID
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
    }
}
