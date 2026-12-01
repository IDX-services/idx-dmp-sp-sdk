import Foundation

final class UserGeneration {
    private let lock = NSLock()
    private var value = 0

    var current: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func advance() {
        lock.lock()
        defer { lock.unlock() }
        value += 1
    }

    func isCurrent(_ generation: Int) -> Bool {
        return current == generation
    }
}
