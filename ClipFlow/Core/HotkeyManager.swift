import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let toggleClipFlow = Self("toggleClipFlow", default: .init(.v, modifiers: [.option, .command]))
}

@MainActor
final class HotkeyManager {
    private var isRegistered = false

    func register(onToggle: @escaping @MainActor () -> Void) {
        KeyboardShortcuts.onKeyDown(for: .toggleClipFlow) {
            Task { @MainActor in
                onToggle()
            }
        }
        isRegistered = true
    }

    func unregister() {
        guard isRegistered else { return }
        KeyboardShortcuts.disable(.toggleClipFlow)
        isRegistered = false
    }
}
