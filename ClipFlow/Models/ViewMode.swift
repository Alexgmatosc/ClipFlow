import Foundation

enum ViewMode: String, Codable, Sendable, CaseIterable {
    case full
    case compact
}

enum FullViewTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case history
    case pinned
    case images
    case emojis
    case symbols

    var id: String { rawValue }

    var label: String {
        switch self {
        case .history: return "Historial"
        case .pinned: return "Fijados"
        case .images: return "Imágenes"
        case .emojis: return "Emojis"
        case .symbols: return "Símbolos"
        }
    }

    var sectionTitle: String {
        switch self {
        case .history: return "Portapapeles"
        case .pinned: return "Elementos fijados"
        case .images: return "Imágenes"
        case .emojis: return "Emojis"
        case .symbols: return "Símbolos"
        }
    }

    var sfSymbol: String {
        switch self {
        case .history: return "clock"
        case .pinned: return "pin"
        case .images: return "photo"
        case .emojis: return "face.smiling"
        case .symbols: return "command"
        }
    }

    func sfSymbol(isActive: Bool) -> String {
        if self == .pinned && isActive {
            return "pin.fill"
        }
        return sfSymbol
    }

    var searchPlaceholder: String {
        switch self {
        case .emojis: return "Buscar emojis..."
        case .symbols: return "Buscar símbolos (cmd, flecha, euro)..."
        case .history, .pinned, .images: return "Buscar en el portapapeles..."
        }
    }
}
