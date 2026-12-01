import Foundation

struct BehaviourStruct: Decodable {
    let uuid: String
    let code: String
    let ordinalNum: Int
    let behaviourType: EBehaviourType?
    let frequencyOperator: EFrequencyOperator?
    let frequencyMin: Int?
    let frequencyMax: Int?
    let frequencyValue: Int?
    let durationUnit: EDateTimeUnit?
    let durationOperator: EDurationOperator?
    let durationMinDate: Date?
    let durationMaxDate: Date?
    let durationValue: Int?
}

struct DefinitionStruct: Decodable {
    let defId: String
    let uuid: String
    let code: String
    let revision: Int?
    let type: EDefinitionType?
    let status: EDefinitionStatus
    let behaviours: [BehaviourStruct]
    let behaviourOperators: [EBehaviourOperator]
    let lastModifiedDate: String
    let debugEnabled: Bool?
}

struct EventStruct: Decodable {
    let defId: String
    let behaviourCode: String
    let timestamps: [Int]
}

struct UserStateStruct: Decodable {
    let userId: String
    let lastModifiedTimestamp: Int
    let action: EDatabaseAction
    let definitions: [DefinitionStruct]
    let deletedDefinitionIds: [String]
    let events: [EventStruct]
}

public struct EventRequestPropertiesStruct: Encodable {
    public let url: String
    public let title: String
    public let domain: String
    public let author: String
    public let category: String
    public let description: String
    public let tags: [String]
    public let devicePlatform: String

    public init(
        url: String,
        title: String,
        domain: String,
        author: String,
        category: String,
        description: String,
        tags: [String]
    ) {
        self.url = url
        self.title = title
        self.domain = domain
        self.author = author
        self.category = category
        self.description = description
        self.tags = tags
        self.devicePlatform = "MOBILE_APP"
    }
}

struct DmpSdkWindowDataProperties: Encodable {
    let sdkMetaData: SdkMetaDataStruct
    let idfa: String?
    let idfaType: String?
}

struct DmpSdkWindowData: Encodable {
    let properties: DmpSdkWindowDataProperties
}

public struct SdkMetaDataStruct: Encodable {
    public let sdkName: String
    public let sdkVer: String
    public let appName: String
    public let appVer: String

    public init(
        sdkName: String,
        sdkVer: String,
        appName: String,
        appVer: String
    ) {
        self.sdkName = sdkName
        self.sdkVer = sdkVer
        self.appName = appName
        self.appVer = appVer
    }
}

struct GeoGpsData: Encodable {
    let latitude: Double
    let longitude: Double
}

struct GeoRadius {
    let latitude: Double
    let longitude: Double
    let radius: Int
}

public struct EventRequestStruct: Encodable {
    let event: EDMPEvent
    let userId: String
    let providerId: String
    let dxf: String
    let idfa: String?
    let idfaType: String?
    let properties: EventRequestPropertiesStruct
    let srcMeta: SdkMetaDataStruct
    let geoGps: GeoGpsData?
}

struct EnterAndExitDefinitionIds {
    let enterIds: [String]
    let exitIds: [String]
}

public struct EventRequestAdditionalPropertiesStruct: Encodable {
    public let devicePlatform: String

    public init() {
        self.devicePlatform = "MOBILE_APP"
    }
}

struct StatisticEventRequestStruct: Encodable {
    let event: EDMPStatisticEvent
    let userId: String
    let providerId: String
    let idfa: String?
    let idfaType: String?
    let audienceCode: String
    let actualAudienceCodes: [String]
    let properties: EventRequestAdditionalPropertiesStruct
    let srcMeta: SdkMetaDataStruct

    public init(
        event: EDMPStatisticEvent,
        userId: String,
        providerId: String,
        idfa: String?,
        idfaType: String?,
        audienceCode: String,
        actualAudienceCodes: [String],
        srcMeta: SdkMetaDataStruct
    ) {
        self.event = event
        self.userId = userId
        self.providerId = providerId
        self.idfa = idfa
        self.idfaType = idfaType
        self.audienceCode = audienceCode
        self.actualAudienceCodes = actualAudienceCodes
        self.properties = EventRequestAdditionalPropertiesStruct()
        self.srcMeta = srcMeta
    }
}

struct SyncEventRequestStruct: Encodable {
    let event: EDMPSyncEvent
    let userId: String
    let providerId: String
    let idfa: String?
    let idfaType: String?
    let actualAudienceCodes: [String]
    let properties: EventRequestAdditionalPropertiesStruct
    let srcMeta: SdkMetaDataStruct

    public init(
        event: EDMPSyncEvent,
        userId: String,
        providerId: String,
        idfa: String?,
        idfaType: String?,
        actualAudienceCodes: [String],
        srcMeta: SdkMetaDataStruct
    ) {
        self.event = event
        self.userId = userId
        self.providerId = providerId
        self.idfa = idfa
        self.idfaType = idfaType
        self.actualAudienceCodes = actualAudienceCodes
        self.properties = EventRequestAdditionalPropertiesStruct()
        self.srcMeta = srcMeta
    }
}

struct MonitoringRequestStruct: Encodable {
    let loggerLog: [String]
}

struct DataCollectionConfigItemFieldStruct: Decodable {
    let type: EDataCollectionConfigItemFieldType
    let path: String
    let uuid: String?
    let name: String?
}

struct FieldExtractionConfigStruct: Decodable {
    let uuid: String
    let type: EFieldExtractionConfigType
    let field: DataCollectionConfigItemFieldStruct
    let expression: String
}

struct MonitoringConfigStruct: Decodable {
    let uuid: String
    let enabled: Bool
    let verboseMode: EMonitoringVerboseMode
    let includeDatabase: Bool
    let includeLoggerState: Bool
    let includeLocalStorage: Bool
    let sampling: Double?
    let observedUserId: String?
}

struct ProviderExclusionStruct: Decodable {
    let uuid: String
    let expression: String
    let type: EProviderExclusionType
}

struct EventExclusionStruct: Decodable {
    let uuid: String
    let name: String
    let type: String
}

struct ProviderActivationStruct: Decodable {
    let uuid: String?
    let sdkWebEnabled: Bool?
    let sdkIosEnabled: Bool?
    let sdkAndroidEnabled: Bool?
    let sdkFlutterEnabled: Bool?
    let sdkReactNativeEnabled: Bool?
}

struct ProviderConfigStruct: Decodable {
    let uuid: String
    let fieldExtractions: [FieldExtractionConfigStruct]
    let providerExclusions: [ProviderExclusionStruct]
    let excludedEvents: [EventExclusionStruct]
    let isDataCollectionEnabled: Bool
    let isDFPActivationEnabled: Bool
    let pingFrequencySec: Int
    let providerMonitoring: MonitoringConfigStruct
    let providerSdk: ProviderActivationStruct?
    let geoLocationEnabled: Bool
    let geoLocationAskPermission: Bool
}

struct CurrentPageEventBehaviourConditionField: Decodable {
    let path: String?
    let type: ECurrentPageEventConditionFieldType?
}

struct CurrentPageEventBehaviourCondition: Decodable {
    let values: [String]
    let `operator`: ECurrentPageEventCondition
    let field: CurrentPageEventBehaviourConditionField?
}

struct CurrentPageEventBehaviour: Decodable {
    let ordinalNum: Int
    let conditions: [CurrentPageEventBehaviourCondition]
    let conditionsOperator: EBehaviourOperator?

    private enum CodingKeys: String, CodingKey {
        case ordinalNum, conditions, conditionsOperator
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ordinalNum = try container.decodeIfPresent(Int.self, forKey: .ordinalNum) ?? 0
        conditions = try container.decodeIfPresent([CurrentPageEventBehaviourCondition].self, forKey: .conditions) ?? []
        conditionsOperator = try container.decodeIfPresent(EBehaviourOperator.self, forKey: .conditionsOperator)
    }
}

struct CurrentPageEventConfig: Decodable {
    let code: String?
    let currentRevision: Int?
    let behaviours: [CurrentPageEventBehaviour]
    let behaviourOperators: [EBehaviourOperator]

    private enum CodingKeys: String, CodingKey {
        case code, currentRevision, behaviours, behaviourOperators
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = try container.decodeIfPresent(String.self, forKey: .code)
        currentRevision = try container.decodeIfPresent(Int.self, forKey: .currentRevision)
        behaviours = try container.decodeIfPresent([CurrentPageEventBehaviour].self, forKey: .behaviours) ?? []
        behaviourOperators = try container.decodeIfPresent([EBehaviourOperator].self, forKey: .behaviourOperators) ?? []
    }
}

struct CurrentPageEventConfigResponse: Decodable {
    let pageAudiences: [CurrentPageEventConfig]

    private enum CodingKeys: String, CodingKey {
        case pageAudiences
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pageAudiences = try container.decodeIfPresent([CurrentPageEventConfig].self, forKey: .pageAudiences) ?? []
    }
}

struct TelemetryEventRequestStruct: Encodable {
    let event: EDMPTelemetryEvent
    let actionName: EDMPTelemetryAction
    let userId: String
    let providerId: String
    let idfa: String?
    let idfaType: String?
    let payload: [String: String]

    public init(
        event: EDMPTelemetryEvent,
        actionName: EDMPTelemetryAction,
        userId: String,
        providerId: String,
        idfa: String?,
        idfaType: String?,
        payload: [String: String]
    ) {
        self.event = event
        self.actionName = actionName
        self.userId = userId
        self.providerId = providerId
        self.idfa = idfa
        self.idfaType = idfaType
        self.payload = payload
    }
}

enum ResponseDecoder {
    static func userState(_ data: Data) throws -> UserStateStruct {
        let decoder = JSONDecoder()
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = Config.Date.format
        decoder.dateDecodingStrategy = .formatted(dateFormatter)
        return try decoder.decode(UserStateStruct.self, from: data)
    }

    static func providerConfig(_ data: Data) throws -> ProviderConfigStruct {
        return try JSONDecoder().decode(ProviderConfigStruct.self, from: data)
    }

    static func currentPageEventConfig(_ data: Data) throws -> CurrentPageEventConfigResponse {
        return try JSONDecoder().decode(CurrentPageEventConfigResponse.self, from: data)
    }

    static func userAudiences(_ data: Data) throws -> UserAudiencesResponse {
        return try JSONDecoder().decode(UserAudiencesResponse.self, from: data)
    }
}
