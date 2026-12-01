import Foundation

public final class DataManagerProvider {
    let providerId: String
    let localStorage = UserDefaults.standard
    let monitoring: Monitoring
    let databaseStorage: Storage?
    let sdkMetaData: SdkMetaDataStruct
    
    let asyncEventsQueue = AsyncEventQueue()

    var providerConfig: ProviderConfigStruct?
    var currentPage: CurrentPage?
    private let definitionIdsLock = NSLock()
    private var lockedDefinitionIds: [String] = []
    var definitionIds: [String] {
        get {
            definitionIdsLock.lock()
            defer { definitionIdsLock.unlock() }
            return lockedDefinitionIds
        }
        set {
            definitionIdsLock.lock()
            defer { definitionIdsLock.unlock() }
            lockedDefinitionIds = newValue
        }
    }
    var outsideAudiences: [OutsideAudience] = []
    let outsideAudienceStore = OutsideAudienceStore(storage: UserDefaults.standard)
    private var hasProcessedEvent = false
    var geoData: GeoGpsData? = nil
    private let userGeneration = UserGeneration()
    
    public init(providerId: String, appName: String, appVersion: String, completionHandler: @escaping (Any?) -> Void = {_ in}) {
        self.providerId = providerId
        self.monitoring = Monitoring(label: appName)
        self.sdkMetaData = SdkMetaDataStruct(
            sdkName: SdkName.core,
            sdkVer: monitoring.getBuildNumber(),
            appName: appName,
            appVer: appVersion
        )
        
        self.monitoring.log("Init with provider id: \(providerId)")
        do {
            databaseStorage = try Storage(monitoring: self.monitoring)
            let generation = userGeneration.current

            self.getConfig()
            self.getGeolocation()
            self.getState(requestedFor: generation, completionHandler: completionHandler)
            self.fetchOutsideAudiences(requestedFor: generation)
            self.getCurrentPageEvents(completionHandler: completionHandler)
        } catch {
            databaseStorage = nil
            self.monitoring.complete(EDMPError.databaseConnectFailed)
        }
    }
    
    private func setUserId(userId: String) {
        localStorage.set(userId, forKey: "userId")
        monitoring.setUserId(userId)
    }
    
    public func getUserId() -> String? {
        return localStorage.string(forKey: "userId")
    }
    
    private func setTimestamp(ts: String) {
        localStorage.set(ts, forKey: "ts")
    }
    
    public func getTimestamp() -> String? {
        return localStorage.string(forKey: "ts")
    }
    
    private func setPrevDefinitionIds(_ definitionIds: [String]) {
        localStorage.set(definitionIds, forKey: "prevDefinitionids")
    }
    
    private func getPrevDefinitionIds() -> [String] {
        return localStorage.stringArray(forKey: "prevDefinitionids") ?? []
    }
    
    public func getProviderId() -> String {
        return providerId
    }
    
    public func getDeviceId() -> String {
        return DeviceIdentifier.getDeviceId()
    }
    
    private func updateUserState(data: Data?) {
        guard let userData = data else {
            monitoring.error(EDMPError.userDataIsEmpty)
            return
        }
        
        guard let userState: UserStateStruct = try? ResponseDecoder.userState(userData) else {
            monitoring.error(EDMPError.userDataParseError)
            return
        }
        
        self.setUserId(userId: userState.userId)
        self.setTimestamp(ts: String(userState.lastModifiedTimestamp))
        
        guard let databaseConnection = self.databaseStorage else {
            monitoring.error(EDMPError.databaseConnectFailed)
            return
        }
        
        if (userState.action == .REPLACE) {
            databaseConnection.removeAllDefinitions()
        }
        databaseConnection.setDefinitions(definitions: userState.definitions)
        databaseConnection.mergeEvents(newEvents: userState.events)
        databaseConnection.removeDefinitions(userState.deletedDefinitionIds)
        databaseConnection.removeEventsByDefinitions(userState.deletedDefinitionIds)
    }
    
    private func removeOneTimeEvents() {
        do {
            guard let databaseConnection = self.databaseStorage else {
                monitoring.error(EDMPError.databaseConnectFailed)
                return
            }

            try databaseConnection.removeOneTimeEvents()
        } catch {
            monitoring.complete(error)
        }
    }
    
    private func isStillTheUser(of generation: Int, for work: String) -> Bool {
        if userGeneration.isCurrent(generation) {
            return true
        }
        logDropped(work)
        return false
    }

    private func isStillStored(_ userId: String?, for work: String) -> Bool {
        if getUserId() == userId {
            return true
        }
        logDropped(work)
        return false
    }

    private func logDropped(_ work: String) {
        monitoring.log("\(work) dropped: the user was reset after it was requested")
    }

    private var outsideAudienceCodes: [String] {
        return activeOutsideAudiences(outsideAudiences, nowMs: currentTimeMs()).map { $0.audienceCode }
    }

    private func calculateAudiences(_ eventBody: EventRequestStruct, requestedFor generation: Int) {
        self.databaseStorage?.getEvents({ events in
            self.databaseStorage?.getDefinitions({ definitions in
                let match = matchDefinitions(events: Array(events), definitions: Array(definitions))
                let localDefinitionIds = match.allCodes
                let serverDefinitionIds = self.outsideAudienceCodes
                let currentPageDefinitionIds = self.currentPage?.calculateCurrentPageDefinitionIds(eventBody) ?? []

                self.monitoring.log("matchedDefinitionIds: \(localDefinitionIds), serverDefinitionIds: \(serverDefinitionIds), currentPageDefinitionIds: \(currentPageDefinitionIds)")

                let enterAndExitDefinitionIds = getEnterAndExitDefinitionIds(
                    oldDefinitionIds: self.definitionIds,
                    newDefinitionIds: localDefinitionIds,
                    serverDefinitionIds: serverDefinitionIds,
                    definitions: Array(definitions)
                )

                self.definitionIds = uniqueIds(localDefinitionIds + serverDefinitionIds + currentPageDefinitionIds)
                self.hasProcessedEvent = true
                self.setPrevDefinitionIds(localDefinitionIds)

                let userId = self.getUserId()
                self.sendStatisticEvent(enterAndExitDefinitionIds, actualAudienceCodes: self.definitionIds, for: userId)
                self.syncOutsideAudiences(match.persistent, for: userId, requestedFor: generation)

                self.removeOneTimeEvents()
            })
        })
    }
    
    public func getDefinitionIds() -> String {
        return definitionIds.joined(separator: ",")
    }
    
    public func getCustomAdTargeting() -> [String: String] {
        let userId: String = getUserId() ?? ""
        return ["dxseg": getDefinitionIds(), "dxu": userId, "permutive": userId]
    }
    
    private func isSdkEnabled() -> Bool {
        return providerConfig?.providerSdk?.sdkIosEnabled ?? true
    }
    
    private func isEventDisabled(_ event: String) -> Bool {
        return self.providerConfig != nil && self.providerConfig?.excludedEvents.first {rule in
            return rule.type == event
        } != nil
    }
    
    private func isIgnoreEvents(properties: EventRequestPropertiesStruct) -> Bool {
        do {
            return try self.providerConfig?.providerExclusions.first {rule in
                switch rule.type {
                case .URL_CONTAINS:
                    return try NSRegularExpression(pattern: rule.expression).firstMatch(
                        in: properties.url,
                        range: NSRange(properties.url.startIndex..., in: properties.url)
                    ) != nil
                case .URL_EXACTLY_MATCH:
                    return properties.url.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == rule.expression.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                case .CATEGORY_EQUALS:
                    return properties.category.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == rule.expression.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                }
            } != nil
        } catch {
            self.monitoring.error(EDMPError.configExpressionError)
            return false
        }
    }
    
    private func getConfig() {
        asyncEventsQueue.addTask { taskCompletion in
            do {
                self.monitoring.log("getConfig start")
                try Api.get(
                    url: Config.Api.configUrl,
                    pathParams: ["providerId": self.providerId]
                ) {(data, error) in
                    guard let configData = data else {
                        self.monitoring.error(EDMPError.configDataIsEmpty)
                        return taskCompletion()
                    }

                    guard let providerConfig: ProviderConfigStruct = try? ResponseDecoder.providerConfig(configData) else {
                        self.monitoring.error(EDMPError.configDataParseError)
                        return taskCompletion()
                    }
                    
                    self.providerConfig = providerConfig
                    self.monitoring.setMonitoringConfig(providerConfig.providerMonitoring)
                    self.monitoring.log("getConfig end")

                    taskCompletion()
                }
            } catch {
                self.monitoring.complete(error)

                taskCompletion()
            }
        }
    }

    private func getGeolocation() {
        asyncEventsQueue.addTask { taskCompletion in
            DispatchQueue.main.async {
                let isEnabled = self.providerConfig?.geoLocationEnabled ?? false
                let shouldAsk = self.providerConfig?.geoLocationAskPermission ?? false
                LocationManager.shared.getGeoGpsData(
                    isEnabled,
                    shouldAsk,
                    handleAsk: self.sendGeoTelemetryEvent
                ) { geoData in
                    self.geoData = geoData
                    taskCompletion()
                }
            }
        }
    }
    
    private func takeLatestGeolocation() {
        asyncEventsQueue.addTask { taskCompletion in
            guard self.providerConfig?.geoLocationEnabled ?? false else {
                return taskCompletion()
            }
            DispatchQueue.main.async {
                if let latest = LocationManager.shared.latest {
                    self.geoData = latest
                }
                taskCompletion()
            }
        }
    }

    private func getState(requestedFor generation: Int, completionHandler: @escaping (Any?) -> Void = {_ in }) {
        asyncEventsQueue.addTask { taskCompletion in
            do {
                self.monitoring.log("getState start")

                guard self.isStillTheUser(of: generation, for: "getState") else {
                    completionHandler(nil)
                    return taskCompletion()
                }

                if (!self.isSdkEnabled()) {
                    self.monitoring.warning("Stop initialization! SDK is disabled, provider id: \(self.providerId)")
                    completionHandler(nil)
                    
                    return taskCompletion()
                }
                
                self.outsideAudiences = self.outsideAudienceStore.load()
                self.definitionIds = uniqueIds(self.getPrevDefinitionIds() + self.outsideAudienceCodes)

                try Api.get(
                    url: Config.Api.stateUrl,
                    queryItems: ["ts": self.getTimestamp(), "dmpid": self.getUserId()]
                ) {(data, error) in
                    if self.isStillTheUser(of: generation, for: "getState response") {
                        self.updateUserState(data: data)
                        self.runPeriodicPing()
                    }

                    completionHandler(error)
                    
                    self.monitoring.log("getState end")

                    taskCompletion()
                }
            } catch {
                completionHandler(error)
                self.monitoring.complete(error)
                
                taskCompletion()
            }
        }
    }
    
    private func fetchOutsideAudiences(requestedFor generation: Int) {
        asyncEventsQueue.addTask { taskCompletion in
            if (!self.isSdkEnabled()) {
                return taskCompletion()
            }

            guard self.isStillTheUser(of: generation, for: "fetchOutsideAudiences") else {
                return taskCompletion()
            }

            guard let userId = self.getUserId() else {
                self.monitoring.log("fetchOutsideAudiences skipped: no user id yet")
                return taskCompletion()
            }

            do {
                self.monitoring.log("fetchOutsideAudiences start")
                try Api.get(url: Config.Api.userAudiencesUrl, pathParams: ["dmpId": userId]) {(data, error) in
                    guard let data = data, let response = try? ResponseDecoder.userAudiences(data) else {
                        self.monitoring.warning("fetchOutsideAudiences failed, keeping \(self.outsideAudiences.count) cached entries")
                        return taskCompletion()
                    }

                    guard self.isStillTheUser(of: generation, for: "fetchOutsideAudiences response") else {
                        return taskCompletion()
                    }

                    self.outsideAudiences = activeOutsideAudiences(response.audiences, nowMs: currentTimeMs())
                    self.outsideAudienceStore.save(self.outsideAudiences)

                    if (!self.hasProcessedEvent) {
                        self.definitionIds = uniqueIds(self.getPrevDefinitionIds() + self.outsideAudienceCodes)
                    }

                    self.monitoring.log("fetchOutsideAudiences end: \(self.outsideAudienceCodes)")
                    taskCompletion()
                }
            } catch {
                self.monitoring.error(error)
                taskCompletion()
            }
        }
    }

    private func syncOutsideAudiences(_ persistentMatches: [PersistentMatch], for capturedUserId: String?, requestedFor generation: Int) {
        asyncEventsQueue.addTask { taskCompletion in
            guard self.isStillStored(capturedUserId, for: "syncOutsideAudiences") else {
                return taskCompletion()
            }

            let current = activeOutsideAudiences(self.outsideAudiences, nowMs: currentTimeMs())
            let merged = mergeOutsideAudiences(current: current, persistentMatches: persistentMatches)

            if (!merged.hasChanges) {
                self.monitoring.log("no changes for outside audiences")
                return taskCompletion()
            }

            guard let userId = capturedUserId else {
                self.monitoring.error(EDMPError.userIdIsEmpty)
                return taskCompletion()
            }

            do {
                self.monitoring.log("syncOutsideAudiences start: \(merged.audiences.map { $0.audienceCode })")
                try Api.put(
                    url: Config.Api.userAudiencesUrl,
                    pathParams: ["dmpId": userId],
                    body: UserAudiencesRequest(audiences: merged.audiences)
                ) {(_, error) in
                    if (error != nil) {
                        self.monitoring.warning("syncOutsideAudiences failed")
                    } else if self.isStillTheUser(of: generation, for: "syncOutsideAudiences response") {
                        self.outsideAudiences = merged.audiences
                        self.outsideAudienceStore.save(merged.audiences)
                        self.monitoring.log("syncOutsideAudiences end")
                    }
                    taskCompletion()
                }
            } catch {
                self.monitoring.error(error)
                taskCompletion()
            }
        }
    }

    private func getCurrentPageEvents(completionHandler: @escaping (Any?) -> Void = {_ in }) {
        asyncEventsQueue.addTask { taskCompletion in
            do {
                self.monitoring.log("getCurrentPageEvents start")
                try Api.get(url: Config.Api.currentPageEventsUrl) {(data, error) in
                    guard let response = data else {
                        self.monitoring.error(EDMPError.currentPageEventsDataIsEmpty)
                        return taskCompletion()
                    }

                    guard let currentPageEventsConfig: CurrentPageEventConfigResponse = try? ResponseDecoder.currentPageEventConfig(response) else {
                        self.monitoring.error(EDMPError.configDataParseError)
                        return taskCompletion()
                    }
                    
                    self.currentPage = CurrentPage(
                        currentPageEventsConfig: currentPageEventsConfig,
                        monitoring: self.monitoring
                    )
                    self.monitoring.log("getCurrentPageEvents end")

                    taskCompletion()
                }
            } catch {
                self.monitoring.complete(error)
                taskCompletion()
            }
        }
    }
    
    private static let pingActionName = "SEND_SYNC_EVENT"

    private func isPingDue() -> Bool {
        return PeriodicActions.isDue(intervalSec: providerConfig?.pingFrequencySec, actionName: Self.pingActionName)
    }

    private func runPeriodicPing() {
        if isPingDue() {
            sendSyncEvent()
        }
    }

    private func sendSyncEvent() {
        asyncEventsQueue.addTask { taskCompletion in
            guard self.isPingDue() else {
                return taskCompletion()
            }

            self.monitoring.log("start sending sync event")
            
            if (self.isEventDisabled(EDMPSyncEvent.AUDIENCE_PING.rawValue)) {
                self.monitoring.log("sync event is disabled by config")
                return taskCompletion()
            }
            
            guard let userId = self.getUserId() else {
                self.monitoring.log("sync event skipped: no user id yet")
                
                return taskCompletion()
            }

            PeriodicActions.markRun(actionName: Self.pingActionName)
            
            do {
                let advertisingId = DeviceIdentifier.getAdvertisingId()
                let eventBody = SyncEventRequestStruct(
                    event: EDMPSyncEvent.AUDIENCE_PING,
                    userId: userId,
                    providerId: self.providerId,
                    idfa: advertisingId,
                    idfaType: advertisingId != nil ? "ios" : nil,
                    actualAudienceCodes: self.definitionIds,
                    srcMeta: self.sdkMetaData
                )
                
                try Api.post(
                    url: Config.Api.eventUrl,
                    queryItems: ["ts": self.getTimestamp(), "dmpid": userId],
                    body: eventBody
                ) {_,_ in 
                    self.monitoring.log("end sending sync event")
                    
                    taskCompletion()
                }
            } catch {
                self.monitoring.error(error)
                
                taskCompletion()
            }
        }
    }
    
    private func sendStatisticEvent(_ enterAndExitDefinitionIds: EnterAndExitDefinitionIds, actualAudienceCodes: [String], for capturedUserId: String?) {
        asyncEventsQueue.addTask { taskCompletion in
            guard self.isStillStored(capturedUserId, for: "statistic events") else {
                return taskCompletion()
            }

            guard let userId = capturedUserId else {
                self.monitoring.error(EDMPError.userIdIsEmpty)
                
                return taskCompletion()
            }
            
            
            self.monitoring.log("enterDefinitionIds: \(enterAndExitDefinitionIds.enterIds), exitDefinitionIds: \(enterAndExitDefinitionIds.exitIds)")
            
            let disabledAudienceEnter = self.isEventDisabled(EDMPStatisticEvent.AUDIENCE_ENTER.rawValue)
            let disabledAudienceExit = self.isEventDisabled(EDMPStatisticEvent.AUDIENCE_EXIT.rawValue)
            
            if (disabledAudienceEnter) {
                self.monitoring.log("statistic enter event is disabled by config");
            }
            
            if (disabledAudienceExit) {
                self.monitoring.log("statistic exit event is disabled by config");
            }
            
            let statisticAdvertisingId = DeviceIdentifier.getAdvertisingId()
            let statisticIdfaType: String? = statisticAdvertisingId != nil ? "ios" : nil

            let enterEventRequest: [StatisticEventRequestStruct] = disabledAudienceEnter ? [] : enterAndExitDefinitionIds.enterIds.map { id in
                return StatisticEventRequestStruct(
                    event: EDMPStatisticEvent.AUDIENCE_ENTER,
                    userId: userId,
                    providerId: self.providerId,
                    idfa: statisticAdvertisingId,
                    idfaType: statisticIdfaType,
                    audienceCode: id,
                    actualAudienceCodes: actualAudienceCodes,
                    srcMeta: self.sdkMetaData
                )
            }

            let exitEventRequest: [StatisticEventRequestStruct] = disabledAudienceExit ? [] : enterAndExitDefinitionIds.exitIds.map { id in
                return StatisticEventRequestStruct(
                    event: EDMPStatisticEvent.AUDIENCE_EXIT,
                    userId: userId,
                    providerId: self.providerId,
                    idfa: statisticAdvertisingId,
                    idfaType: statisticIdfaType,
                    audienceCode: id,
                    actualAudienceCodes: actualAudienceCodes,
                    srcMeta: self.sdkMetaData
                )
            }
            
            let events = enterEventRequest + exitEventRequest
            
            if (events.isEmpty) {
                self.monitoring.log("Event statistic requests skipped: event data is empty")

                return taskCompletion()
            }
            
            do {
                try Api.post(
                    url: Config.Api.eventUrl,
                    queryItems: ["ts": self.getTimestamp(), "dmpid": userId],
                    body: events
                ) {_,_ in 
                    taskCompletion()
                }
            } catch {
                self.monitoring.error(error)

                taskCompletion()
            }
        }
    }
    
    private func sendGeoTelemetryEvent(status: String) -> Void {
        asyncEventsQueue.addTask { taskCompletion in
            self.monitoring.log("sendGeoTelemetryEvent begin with status \(status)")

            guard let userId = self.getUserId() else {
                self.monitoring.error(EDMPError.userIdIsEmpty)

                return taskCompletion()
            }

            do {
                let telemetryAdvertisingId = DeviceIdentifier.getAdvertisingId()
                let eventBody = TelemetryEventRequestStruct(
                    event: EDMPTelemetryEvent.TELEMETRY,
                    actionName: EDMPTelemetryAction.GEO_ASK_PERMISSION,
                    userId: userId,
                    providerId: self.providerId,
                    idfa: telemetryAdvertisingId,
                    idfaType: telemetryAdvertisingId != nil ? "ios" : nil,
                    payload: ["geoPermissionResult": status]
                )
                
                self.monitoring.log("sendGeoTelemetryEvent request start")
        
                try Api.post(
                    url: Config.Api.eventUrl,
                    queryItems: ["ts": self.getTimestamp(), "dmpid": userId],
                    body: eventBody
                ) {_,_ in
                    self.monitoring.log("sendGeoTelemetryEvent request end")
        
                    taskCompletion()
                }
            } catch {
                self.monitoring.error(error)
        
                taskCompletion()
            }
        }
    }
    
    public func sendEvent(properties: EventRequestPropertiesStruct, completionHandler: @escaping (Any?) -> Void = {_ in}) {
        let generation = userGeneration.current
        fetchOutsideAudiences(requestedFor: generation)
        takeLatestGeolocation()

        asyncEventsQueue.addTask { taskCompletion in
            guard self.isStillTheUser(of: generation, for: "page view") else {
                completionHandler(nil)
                return taskCompletion()
            }

            self.monitoring.log("getGeoGpsData: \(String(describing: self.geoData?.latitude)) \(String(describing: self.geoData?.longitude))")

            if (!self.isSdkEnabled()) {
                self.monitoring.warning("Event sending has been ignored! SDK is disabled, provider id: \(self.providerId)")
                completionHandler(nil)

                return taskCompletion()
            }
            
            if (self.isEventDisabled(EDMPEvent.PAGE_VIEW.rawValue)) {
                self.monitoring.warning("page view event is disabled by config")
                completionHandler(nil)

                return taskCompletion()
            }

            if (self.isIgnoreEvents(properties: properties)) {
                self.monitoring.warning("Event sending is disabled: \(properties)")
                completionHandler(nil)
                
                return taskCompletion()
            }
            
            let userId = self.getUserId()
            if (userId == nil) {
                self.monitoring.log("no dmpId yet, the page view gets one from the BE")
            }

            let pageViewAdvertisingId = DeviceIdentifier.getAdvertisingId()
            let eventBody = EventRequestStruct(
                event: EDMPEvent.PAGE_VIEW,
                userId: userId ?? "",
                providerId: self.providerId,
                dxf: self.getDeviceId(),
                idfa: pageViewAdvertisingId,
                idfaType: pageViewAdvertisingId != nil ? "ios" : nil,
                properties: properties,
                srcMeta: self.sdkMetaData,
                geoGps: self.geoData
            )

            do {
                try Api.post(
                    url: Config.Api.eventUrl,
                    queryItems: ["ts": self.getTimestamp(), "dmpid": userId],
                    body: eventBody
                ) {(data, error) in
                    if self.isStillTheUser(of: generation, for: "page view response") {
                        self.updateUserState(data: data)
                        self.calculateAudiences(eventBody, requestedFor: generation)
                        self.runPeriodicPing()
                    }
                    completionHandler(error)
                    self.monitoring.complete()
                    
                    taskCompletion()
                }
            } catch {
                completionHandler(error)
                self.monitoring.complete(error)
                
                taskCompletion()
            }
        }
    }
    
    public func resetState () -> Void {
        asyncEventsQueue.addTask { taskCompletion in
            do {
                self.localStorage.removeObject(forKey: "userId")
                self.monitoring.setUserId(nil)
                self.localStorage.removeObject(forKey: "ts")
                self.localStorage.removeObject(forKey: "prevDefinitionids")
                self.definitionIds = []
                self.outsideAudiences = []
                self.outsideAudienceStore.clear()
                self.hasProcessedEvent = false
                try self.databaseStorage?.removeStorageData()
                
                taskCompletion()
            } catch {
                self.monitoring.complete(error)
                
                taskCompletion()
            }
        }
        userGeneration.advance()
    }
    
    public func getLogHistory() -> [String] {
        return self.monitoring.getLogHistory()
    }
}
