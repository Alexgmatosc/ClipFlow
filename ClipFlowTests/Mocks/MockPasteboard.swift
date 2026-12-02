import AppKit
import Foundation
@testable import ClipFlow

@MainActor
final class MockPasteboard: PasteboardProviding {
    private(set) var changeCount: Int = 0
    private var storage: [NSPasteboard.PasteboardType: Data] = [:]
    private var stringStorage: [NSPasteboard.PasteboardType: String] = [:]
    private var explicitTypes: [NSPasteboard.PasteboardType] = []

    var types: [NSPasteboard.PasteboardType] {
        explicitTypes
    }

    func simulateCopy(
        strings: [NSPasteboard.PasteboardType: String] = [:],
        data: [NSPasteboard.PasteboardType: Data] = [:],
        extraTypes: [NSPasteboard.PasteboardType] = []
    ) {
        storage = data
        stringStorage = strings
        var allTypes = Array(strings.keys) + Array(data.keys) + extraTypes
        var seen = Set<NSPasteboard.PasteboardType>()
        allTypes = allTypes.filter { seen.insert($0).inserted }
        explicitTypes = allTypes
        changeCount += 1
    }

    func string(forType dataType: NSPasteboard.PasteboardType) -> String? {
        if let str = stringStorage[dataType] {
            return str
        }
        if let raw = storage[dataType] {
            return String(data: raw, encoding: .utf8)
        }
        return nil
    }

    func data(forType dataType: NSPasteboard.PasteboardType) -> Data? {
        if let raw = storage[dataType] {
            return raw
        }
        if let str = stringStorage[dataType] {
            return Data(str.utf8)
        }
        return nil
    }

    func clearContents() {
        storage.removeAll()
        stringStorage.removeAll()
        explicitTypes.removeAll()
        changeCount += 1
    }

    @discardableResult
    func setString(_ string: String, forType dataType: NSPasteboard.PasteboardType) -> Bool {
        stringStorage[dataType] = string
        if !explicitTypes.contains(dataType) {
            explicitTypes.append(dataType)
        }
        return true
    }

    @discardableResult
    func setData(_ data: Data?, forType dataType: NSPasteboard.PasteboardType) -> Bool {
        if let data {
            storage[dataType] = data
            if !explicitTypes.contains(dataType) {
                explicitTypes.append(dataType)
            }
        } else {
            storage.removeValue(forKey: dataType)
        }
        return true
    }
}
