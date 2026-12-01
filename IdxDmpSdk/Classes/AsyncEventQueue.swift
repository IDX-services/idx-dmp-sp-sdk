import Foundation

public final class AsyncEventQueue {
    private let serialQueue = DispatchQueue(label: "sdk.dmp.idx", qos: .utility)

    func addTask(_ task: @escaping (@escaping () -> Void) -> Void) {
        serialQueue.async {
            let completion = DispatchSemaphore(value: 0)
            task { completion.signal() }
            completion.wait()
        }
    }
}
