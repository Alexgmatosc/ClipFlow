import Foundation
import os
@testable import ClipFlow

final class MockAccessibilityChecker: AccessibilityChecking, @unchecked Sendable {
    private struct State {
        var isTrustedValue: Bool
        var promptHistory: [Bool] = []
    }

    private let state: OSAllocatedUnfairLock<State>

    init(isTrusted: Bool = true) {
        self.state = OSAllocatedUnfairLock(initialState: State(isTrustedValue: isTrusted))
    }

    var isTrustedValue: Bool {
        get { state.withLock { $0.isTrustedValue } }
        set { state.withLock { $0.isTrustedValue = newValue } }
    }

    var promptHistory: [Bool] {
        state.withLock { $0.promptHistory }
    }

    func isTrusted(prompt: Bool) -> Bool {
        state.withLock { s in
            s.promptHistory.append(prompt)
            return s.isTrustedValue
        }
    }
}
