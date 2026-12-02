import Foundation

enum ClipboardItemType: String, Codable, Sendable, CaseIterable {
    case text
    case url
    case code
    case image
}
