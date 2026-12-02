import AppKit
import Foundation

struct RunningAppInfo: Sendable, Equatable {
    let name: String
    let bundleID: String?
    let pid: pid_t
}

@MainActor
protocol PasteboardProviding: AnyObject {
    var changeCount: Int { get }
    var types: [NSPasteboard.PasteboardType] { get }
    func string(forType dataType: NSPasteboard.PasteboardType) -> String?
    func data(forType dataType: NSPasteboard.PasteboardType) -> Data?
    func clearContents()
    @discardableResult
    func setString(_ string: String, forType dataType: NSPasteboard.PasteboardType) -> Bool
    @discardableResult
    func setData(_ data: Data?, forType dataType: NSPasteboard.PasteboardType) -> Bool
}

@MainActor
protocol WorkspaceProviding: AnyObject {
    var frontmostAppInfo: RunningAppInfo? { get }
    @discardableResult
    func activateApp(pid: pid_t) -> Bool
}

protocol AccessibilityChecking: Sendable {
    func isTrusted(prompt: Bool) -> Bool
}

protocol KeyEventPosting: Sendable {
    func postCommandV() throws
}

enum KeyEventError: Error, Sendable, Equatable {
    case eventSourceCreationFailed
    case eventCreationFailed
}
