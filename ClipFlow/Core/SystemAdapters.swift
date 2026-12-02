import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation

@MainActor
final class SystemPasteboardAdapter: PasteboardProviding {
    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    var changeCount: Int {
        pasteboard.changeCount
    }

    var types: [NSPasteboard.PasteboardType] {
        pasteboard.types ?? []
    }

    func string(forType dataType: NSPasteboard.PasteboardType) -> String? {
        pasteboard.string(forType: dataType)
    }

    func data(forType dataType: NSPasteboard.PasteboardType) -> Data? {
        pasteboard.data(forType: dataType)
    }

    func clearContents() {
        pasteboard.clearContents()
    }

    @discardableResult
    func setString(_ string: String, forType dataType: NSPasteboard.PasteboardType) -> Bool {
        pasteboard.setString(string, forType: dataType)
    }

    @discardableResult
    func setData(_ data: Data?, forType dataType: NSPasteboard.PasteboardType) -> Bool {
        pasteboard.setData(data, forType: dataType)
    }
}

@MainActor
final class SystemWorkspaceAdapter: WorkspaceProviding {
    private let workspace: NSWorkspace

    init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    var frontmostAppInfo: RunningAppInfo? {
        guard let app = workspace.frontmostApplication else { return nil }
        return RunningAppInfo(
            name: app.localizedName ?? app.bundleIdentifier ?? "App",
            bundleID: app.bundleIdentifier,
            pid: app.processIdentifier
        )
    }

    @discardableResult
    func activateApp(pid: pid_t) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid) else {
            return false
        }
        return app.activate(options: [])
    }
}

struct SystemAccessibilityChecker: AccessibilityChecking {
    func isTrusted(prompt: Bool) -> Bool {
        if prompt {
            let promptKey = "AXTrustedCheckOptionPrompt"
            let options = [promptKey: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }
}

struct SystemKeyEventPoster: KeyEventPosting {
    func postCommandV() throws {
        guard let source = CGEventSource(stateID: .privateState) else {
            throw KeyEventError.eventSourceCreationFailed
        }

        let vKeyCode = CGKeyCode(kVK_ANSI_V) // 9
        guard
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        else {
            throw KeyEventError.eventCreationFailed
        }

        // Explicitly restrict flags to Command only so held modifiers (e.g. Option) don't corrupt paste.
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
