import Foundation

enum ViewMode: String, Codable, Sendable, CaseIterable {
    case full
    case compact
}

enum FullViewTab: String, Codable, Sendable, CaseIterable {
    case history
    case pinned
    case images
    case emojis
    case symbols
}
