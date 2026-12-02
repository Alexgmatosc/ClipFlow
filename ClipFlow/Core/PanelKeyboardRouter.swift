import AppKit
import Carbon.HIToolbox
import Foundation

/// Pure keyboard action mapping for the floating panel so local NSEvent monitoring
/// intercepts navigation and shortcuts even while a search TextField has focus.
enum PanelKeyAction: Sendable, Equatable {
    case moveUp
    case moveDown
    case pasteSelected(asPlainText: Bool)
    case pasteShortcutSlot(Int)
    case deleteSelected
    case toggleViewMode
    case escape
}

enum PanelKeyboardRouter {
    static func action(
        keyCode: UInt16,
        charactersIgnoringModifiers: String?,
        modifiers: NSEvent.ModifierFlags,
        viewMode: ViewMode,
        isPickerTab: Bool
    ) -> PanelKeyAction? {
        let relevantModifiers = modifiers.intersection([.command, .option, .control, .shift])

        switch Int(keyCode) {
        case kVK_UpArrow:
            return .moveUp

        case kVK_DownArrow:
            return .moveDown

        case kVK_Return, kVK_ANSI_KeypadEnter:
            return .pasteSelected(asPlainText: relevantModifiers.contains(.option))

        case kVK_Tab where !relevantModifiers.contains(.command):
            return .toggleViewMode

        case kVK_Escape:
            return .escape

        case kVK_Delete where relevantModifiers.contains(.command) && !isPickerTab:
            return .deleteSelected

        default:
            break
        }

        if viewMode == .compact,
           relevantModifiers == .command,
           let chars = charactersIgnoringModifiers,
           chars.count == 1,
           let digit = Int(chars),
           (1...6).contains(digit) {
            return .pasteShortcutSlot(digit)
        }

        return nil
    }
}
