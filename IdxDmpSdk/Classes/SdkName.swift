enum SdkName {
    #if SWIFT_PACKAGE
    static let core = "iOS DMP SPM CORE SDK"
    static let webConnector = "iOS DMP SPM WEB CONNECTOR SDK"
    #else
    static let core = "iOS DMP CORE SDK"
    static let webConnector = "iOS DMP WEB CONNECTOR SDK"
    #endif
}
