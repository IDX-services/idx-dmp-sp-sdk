import Foundation

extension Date {
    func getCurrentTimestamp() -> Int64 {
        return Int64(self.timeIntervalSince1970 * 1000)
    }
}

final class PeriodicActions {
    static let localStorage = UserDefaults.standard
    
    private static func getLocalStorageKey(_ actionName: String) -> String {
        return "palt-\(actionName)"
    }

    private static func getPeriodicActionLastTimestamp(_ actionName: String) -> Int64 {
        let lastTimestamp = localStorage.integer(forKey: getLocalStorageKey(actionName))

        return Int64(lastTimestamp)
    }

    static func isDue(intervalSec: Int?, actionName: String) -> Bool {
        guard let interval = intervalSec, interval > 0 else {
            return false
        }

        let (intervalMs, intervalOverflow) = Int64(interval).multipliedReportingOverflow(by: 1000)
        let (nextRun, nextRunOverflow) = getPeriodicActionLastTimestamp(actionName).addingReportingOverflow(intervalMs)

        if (intervalOverflow || nextRunOverflow) {
            return false
        }

        return Date().getCurrentTimestamp() >= nextRun
    }

    static func markRun(actionName: String) {
        localStorage.set(Date().getCurrentTimestamp(), forKey: getLocalStorageKey(actionName))
    }

    static func runAction(intervalSec: Int?, actionName: String, action: () -> Void, errorHandler: ((Error?) -> Void)? = { _ in }) {
        if isDue(intervalSec: intervalSec, actionName: actionName) {
            action()
            markRun(actionName: actionName)
        }
    }
}
