import Foundation

final class LogHistory {
    static let maxEntries = 200
    static let maxEntryLength = 1024

    private let lock = NSLock()
    private var entries: [String] = []

    static func truncate(_ message: String) -> String {
        if message.utf8.count <= maxEntryLength {
            return message
        }
        let length = message.count
        if length <= maxEntryLength {
            return message
        }
        return String(message.prefix(maxEntryLength)) + "... [\(length) chars]"
    }

    func add(_ entry: String) {
        lock.lock()
        defer { lock.unlock() }
        entries.append(entry)
        trimToBound()
    }

    func drain() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        let drained = entries
        entries = []
        return drained
    }

    func restore(_ unsent: [String]) {
        lock.lock()
        defer { lock.unlock() }
        entries = unsent + entries
        trimToBound()
    }

    func snapshot() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    private func trimToBound() {
        let overflow = entries.count - LogHistory.maxEntries
        if overflow > 0 {
            entries.removeFirst(overflow)
        }
    }
}
