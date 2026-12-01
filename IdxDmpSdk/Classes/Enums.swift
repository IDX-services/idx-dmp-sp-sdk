enum EDMPEvent: String, Encodable {
    case PAGE_VIEW
}

enum EDMPStatisticEvent: String, Encodable {
    case AUDIENCE_ENTER, AUDIENCE_EXIT
}

enum EDMPSyncEvent: String, Encodable {
    case AUDIENCE_PING
}

enum EDMPTelemetryEvent: String, Encodable {
    case TELEMETRY
}

enum EDMPTelemetryAction: String, Encodable {
    case GEO_ASK_PERMISSION
}

enum EDefinitionType: String, Decodable {
    case STANDARD, BTA, TEMPLATE, CURRENT_PAGE, LOOK_A_LIKE, CDP
}

enum EDefinitionStatus: String, Decodable {
    case INDEXING, ACTIVATED
}

enum EFrequencyOperator: String, Decodable {
    case EXACTLY,
    BETWEEN,
    AT_MOST,
    AT_LEAST,
    NOT_DEFINED
}

enum EDateTimeUnit: String, Decodable {
    case HOURS,
    DAYS,
    WEEKS,
    MONTHS
}

enum EDurationOperator: String, Decodable {
    case ALL,
    LAST,
    AFTER,
    BEFORE,
    BETWEEN
}

enum EBehaviourType: String, Decodable {
    case MAIN, TRANSITION, CURRENT_PAGE
}

enum EBehaviourOperator: String, Decodable {
    case OR, AND
}

enum EDatabaseAction: String, Decodable {
    case UPDATE, REPLACE
}

enum EDMPError: Error {
    case cannotCreateUrl(from: String)
    case urlIsNil
    case responseIsEmpty
    case setEventsFailed
    case mergeEventsFailed
    case setDefinitionsFailed
    case removeAllEvents
    case removeAllDefinitions
    case removePartialEvents
    case databaseConnectFailed
    case userIdIsEmpty
    case userDataIsEmpty
    case userDataParseError
    case configDataIsEmpty
    case configDataParseError
    case configExpressionError
    case currentPageEventsDataIsEmpty
    case currentPageEventsDataParseError
    case currentPageEventsDataExpressionError
    case webViewDataAlwaysEmpty
    case requestError
}

enum EDataCollectionConfigItemFieldType: String, Decodable {
    case STRING, DOUBLE, LONG, ARRAY_OF_STRING, BOOLEAN, GEO_POINT, ISO_DATETIME, IAB_STRUCT, OBJECT
}

enum EFieldExtractionConfigType: String, Decodable {
    case URL_REGEX, HTML_XPATH, GLOBAL_VARIABLE, META_NAME, META_PROPERTY, JAVASCRIPT, JSON_LD
}

enum EMonitoringVerboseMode: String, Decodable {
    case ALL, WARNINGS, ERRORS
}

enum EProviderExclusionType: String, Decodable {
    case URL_CONTAINS, URL_EXACTLY_MATCH, CATEGORY_EQUALS
}

enum ECurrentPageEventOperator: String, Decodable {
    case WAS_PERFORMED, WAS_NOT_PERFORMED
}

enum ECurrentPageEventCondition: String, Decodable {
  case EQUALS,
       NOT_EQUALS,
       CONTAINS,
       NOT_CONTAINS,
       LIST_CONTAINS,
       LIST_NOT_CONTAINS,
       IN_SEGMENT,
       IN_GEO_AREA,
       IN_GEO_RADIUS,
       IN_SUBTREE
}

enum ECurrentPageEventConditionFieldType: String, Decodable {
    case STRING, DOUBLE, LONG, ARRAY_OF_STRING, BOOLEAN, OBJECT, GEO_POINT, ISO_DATETIME, IAB_STRUCT
}
