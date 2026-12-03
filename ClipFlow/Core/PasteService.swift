import AppKit
import Foundation
import os

enum PasteResult: Sendable, Equatable {
    case pasted
    case copiedWithoutAccessibility
    case failed
}

@MainActor
final class PasteService {
    private let pasteboard: PasteboardProviding
    private let workspace: WorkspaceProviding
    private let accessibilityChecker: AccessibilityChecking
    private let keyEventPoster: KeyEventPosting
    private let imageStorage: ImageStorageManager
    private let userDefaults: UserDefaults
    private let pasteDelay: Duration
    private let logger = Logger(subsystem: AppConstants.bundleID, category: "PasteService")

    /// Called immediately after writing to the pasteboard so ClipboardMonitor can ignore its own write.
    var onDidWritePasteboard: ((Int) -> Void)?

    init(
        pasteboard: PasteboardProviding,
        workspace: WorkspaceProviding,
        accessibilityChecker: AccessibilityChecking,
        keyEventPoster: KeyEventPosting,
        imageStorage: ImageStorageManager,
        userDefaults: UserDefaults = .standard,
        pasteDelay: Duration = .milliseconds(50)
    ) {
        self.pasteboard = pasteboard
        self.workspace = workspace
        self.accessibilityChecker = accessibilityChecker
        self.keyEventPoster = keyEventPoster
        self.imageStorage = imageStorage
        self.userDefaults = userDefaults
        self.pasteDelay = pasteDelay
    }

    var hasAccessibilityPermission: Bool {
        accessibilityChecker.isTrusted(prompt: false)
    }

    func requestAccessibilityOnFirstLaunchIfNeeded() {
        guard !userDefaults.bool(forKey: AppConstants.UserDefaultsKeys.hasPromptedAccessibility) else {
            return
        }
        userDefaults.set(true, forKey: AppConstants.UserDefaultsKeys.hasPromptedAccessibility)
        _ = accessibilityChecker.isTrusted(prompt: true)
    }

    func paste(
        item: ClipboardItem,
        asPlainText: Bool = false,
        previousApp: RunningAppInfo?,
        hidePanel: () -> Void
    ) async -> PasteResult {
        switch item.type {
        case .image where !asPlainText:
            guard let filename = item.imageFilename,
                  let data = imageStorage.imageData(for: filename) else {
                return .failed
            }
            pasteboard.clearContents()
            guard pasteboard.setData(data, forType: .png) else {
                return .failed
            }
            onDidWritePasteboard?(pasteboard.changeCount)
            return await finishPasteFlow(previousApp: previousApp, hidePanel: hidePanel)

        case .text, .url, .code, .image:
            guard let text = item.textContent else {
                return .failed
            }
            if asPlainText || (item.rtfData == nil && item.htmlData == nil) {
                return await pasteString(text, previousApp: previousApp, hidePanel: hidePanel)
            }
            pasteboard.clearContents()
            guard pasteboard.setString(text, forType: .string) else {
                return .failed
            }
            if let rtfData = item.rtfData {
                pasteboard.setData(rtfData, forType: .rtf)
            }
            if let htmlData = item.htmlData {
                pasteboard.setData(htmlData, forType: .html)
            }
            onDidWritePasteboard?(pasteboard.changeCount)
            return await finishPasteFlow(previousApp: previousApp, hidePanel: hidePanel)
        }
    }

    func pasteString(
        _ text: String,
        previousApp: RunningAppInfo?,
        hidePanel: () -> Void
    ) async -> PasteResult {
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            return .failed
        }
        onDidWritePasteboard?(pasteboard.changeCount)
        return await finishPasteFlow(previousApp: previousApp, hidePanel: hidePanel)
    }

    private func finishPasteFlow(
        previousApp: RunningAppInfo?,
        hidePanel: () -> Void
    ) async -> PasteResult {
        hidePanel()

        guard accessibilityChecker.isTrusted(prompt: false) else {
            return .copiedWithoutAccessibility
        }

        if let previousApp, workspace.frontmostAppInfo?.pid != previousApp.pid {
            workspace.activateApp(pid: previousApp.pid)
        }

        if pasteDelay > .zero {
            try? await Task.sleep(for: pasteDelay)
        }

        do {
            try keyEventPoster.postCommandV()
            return .pasted
        } catch {
            logger.error("Failed to post Command+V synthetic key event")
            return .failed
        }
    }
}
