import CoreGraphics
import Foundation
import os
@testable import ClipFlow

struct RecordedKeyEvent: Sendable, Equatable {
    let keyCode: CGKeyCode
    let flags: CGEventFlags
    let usesPrivateState: Bool
}

final class MockKeyEventPoster: KeyEventPosting, @unchecked Sendable {
    private struct State {
        var events: [RecordedKeyEvent] = []
        var shouldThrow: Error?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var recordedEvents: [RecordedKeyEvent] {
        state.withLock { $0.events }
    }

    var shouldThrow: Error? {
        get { state.withLock { $0.shouldThrow } }
        set { state.withLock { $0.shouldThrow = newValue } }
    }

    func postCommandV() throws {
        try state.withLock { s in
            if let error = s.shouldThrow {
                throw error
            }
            s.events.append(
                RecordedKeyEvent(
                    keyCode: SystemKeyEventPoster.commandVKeyCode,
                    flags: SystemKeyEventPoster.commandVFlags,
                    usesPrivateState: SystemKeyEventPoster.eventSourceStateID == .privateState
                )
            )
        }
    }
}
