import Foundation

private enum ELogLevel: Int {
    case None = 0,
    All,
    Warnings,
    Errors
}

final class Monitoring {
    private let stateLock = NSLock()
    private var currentLogLevel: ELogLevel = .None
    private var monitoringConfig: MonitoringConfigStruct?
    private var userId: String?
    private let logHistory = LogHistory()
    private let label: String?
    private let upload: ([String]) throws -> Void
    private let buildNumber: String = SdkVersion.current
    
    init (label: String?, upload: @escaping ([String]) throws -> Void = Monitoring.post) {
        self.label = label
        self.upload = upload
    }

    static func post(_ entries: [String]) throws {
        try Api.post(
            url: Config.Api.monitoringUrl,
            body: MonitoringRequestStruct(loggerLog: entries)
        )
    }

    static func isInSample(_ config: MonitoringConfigStruct, dmpId: String?) -> Bool {
        guard let dmpId = dmpId, !dmpId.isEmpty else {
            return false
        }

        if let observedUserId = config.observedUserId, !observedUserId.isEmpty {
            return observedUserId == dmpId
        }

        let sampling = config.sampling ?? 0
        guard sampling >= 0 && sampling <= 100 else {
            return false
        }
        if sampling == 0 {
            return true
        }

        guard let bucket = sampleBucket(dmpId) else {
            return false
        }
        return Double(bucket) <= sampling
    }

    static func sampleBucket(_ dmpId: String) -> Int? {
        let hex = dmpId.replacingOccurrences(of: "-", with: "")
        guard !hex.isEmpty else {
            return nil
        }

        var bucket = 0
        for character in hex {
            guard let digit = character.hexDigitValue else {
                return nil
            }
            bucket = (bucket * 16 + digit) % 100
        }
        return bucket
    }
    
    private func getLogLevelByVerboseMode(_ monitoringConfig: MonitoringConfigStruct) -> ELogLevel {
        switch monitoringConfig.verboseMode {
        case .ALL:
            return .All
        case .WARNINGS:
            return .Warnings
        case.ERRORS:
            return .Errors
        default:
            return .None
        }
    }
    
    private func setCurrentLevel (_ level: ELogLevel) {
        stateLock.lock()
        defer { stateLock.unlock() }
        if (currentLogLevel.rawValue < level.rawValue) {
            currentLogLevel = level
        }
    }
    
    private func printMessage(_ message: String, _ level: ELogLevel) {
        setCurrentLevel(level)
        record(message)
    }

    private func record(_ message: String) {
        let labelPart = label.map { ", label: \($0)" } ?? ""
        let formattedMessage = "[DMP monitoring, platform: iOS, version: \(buildNumber)\(labelPart)]: \(LogHistory.truncate(message))"

        logHistory.add(formattedMessage)
        NSLog("%@", formattedMessage)
    }
    
    func getBuildNumber () -> String {
        return buildNumber
    }
    
    func setMonitoringConfig (_ monitoringConfig: MonitoringConfigStruct) {
        stateLock.lock()
        defer { stateLock.unlock() }
        self.monitoringConfig = monitoringConfig
    }
    
    func setUserId (_ userId: String?) {
        stateLock.lock()
        defer { stateLock.unlock() }
        self.userId = userId
    }

    func log(_ message: String) {
        self.printMessage(message, ELogLevel.All)
    }
    
    func warning(_ message: String) {
        self.printMessage(message, ELogLevel.Warnings)
    }
    
    func error(_ errorInstance: any Error) {
        switch errorInstance {
        case EDMPError.cannotCreateUrl(let from):
            self.printMessage("Cannot create url form \(from)", ELogLevel.Errors)
        case EDMPError.urlIsNil:
            self.printMessage("Url is nil", ELogLevel.Errors)
        case EDMPError.responseIsEmpty:
            self.printMessage("Api response is empty", ELogLevel.Errors)
        case EDMPError.setEventsFailed:
            self.printMessage("Set events failed", ELogLevel.Errors)
        case EDMPError.mergeEventsFailed:
            self.printMessage("Merge events failed", ELogLevel.Errors)
        case EDMPError.setDefinitionsFailed:
            self.printMessage("Set definitions failed", ELogLevel.Errors)
        case EDMPError.removeAllEvents:
            self.printMessage("Remove all events failed", ELogLevel.Errors)
        case EDMPError.removeAllDefinitions:
            self.printMessage("Remove all definitions failed", ELogLevel.Errors)
        case EDMPError.databaseConnectFailed:
            self.printMessage("Database is not available", ELogLevel.Errors)
        case EDMPError.userIdIsEmpty:
            self.printMessage("User id is empty", ELogLevel.Errors)
        case EDMPError.userDataIsEmpty:
            self.printMessage("User data is empty", ELogLevel.Errors)
        case EDMPError.userDataParseError:
            self.printMessage("User data parse error", ELogLevel.Errors)
        case EDMPError.configDataIsEmpty:
            self.printMessage("Config data is empty", ELogLevel.Errors)
        case EDMPError.configDataParseError:
            self.printMessage("Config data parse error", ELogLevel.Errors)
        case EDMPError.configExpressionError:
            self.printMessage("Config expression error", ELogLevel.Errors)
        case EDMPError.currentPageEventsDataIsEmpty:
            self.printMessage("Current page events data is empty", ELogLevel.Errors)
        case EDMPError.currentPageEventsDataParseError:
            self.printMessage("Current page events data parse error", ELogLevel.Errors)
        case EDMPError.currentPageEventsDataExpressionError:
            self.printMessage("Current page events data expression error", ELogLevel.Errors)
        case EDMPError.webViewDataAlwaysEmpty:
            self.printMessage("[DMPWebViewConnector error] Web view data always empty!", ELogLevel.Errors)
        default:
            self.printMessage("Unknown exception, error: \(errorInstance)", ELogLevel.Errors)
        }
    }
    
    func complete(_ withError: (any Error)? = nil) {
        if let error = withError {
            self.error(error)
        }
        
        stateLock.lock()
        guard let monitoringConfig = self.monitoringConfig,
              monitoringConfig.enabled,
              Monitoring.isInSample(monitoringConfig, dmpId: self.userId),
              getLogLevelByVerboseMode(monitoringConfig).rawValue <= currentLogLevel.rawValue else {
            stateLock.unlock()
            return
        }
        currentLogLevel = .None
        let entries = logHistory.drain()
        stateLock.unlock()

        do {
            try upload(entries)
        } catch {
            logHistory.restore(entries)
            record("Monitoring upload failed: \(error)")
        }
    }
    
    func getLogHistory() -> [String] {
        return logHistory.snapshot()
    }
}
