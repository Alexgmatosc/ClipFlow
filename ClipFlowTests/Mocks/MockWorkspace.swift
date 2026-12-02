import Foundation
@testable import ClipFlow

@MainActor
final class MockWorkspace: WorkspaceProviding {
    var frontmostAppInfo: RunningAppInfo? = RunningAppInfo(
        name: "Notes",
        bundleID: "com.apple.Notes",
        pid: 1234
    )

    private(set) var activatedPIDs: [pid_t] = []

    @discardableResult
    func activateApp(pid: pid_t) -> Bool {
        activatedPIDs.append(pid)
        return true
    }
}
