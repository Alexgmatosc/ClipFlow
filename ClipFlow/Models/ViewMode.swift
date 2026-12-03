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
        case .history: return String(localized: "Historial")
        case .pinned: return String(localized: "Fijados")
        case .images: return String(localized: "Imágenes")
        case .emojis: return String(localized: "Emojis")
        case .symbols: return String(localized: "Símbolos")
        }
    }

    var sectionTitle: String {
        switch self {
        case .history: return String(localized: "Portapapeles")
        case .pinned: return String(localized: "Elementos fijados")
        case .images: return String(localized: "Imágenes")
        case .emojis: return String(localized: "Emojis")
        case .symbols: return String(localized: "Símbolos")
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
        case .emojis: return String(localized: "Buscar emojis...")
        case .symbols: return String(localized: "Buscar símbolos (cmd, flecha, euro)...")
        case .history, .pinned, .images: return String(localized: "Buscar en el portapapeles...")
        }
    }
}
