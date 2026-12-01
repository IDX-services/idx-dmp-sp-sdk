import WebKit

public final class DMPWebViewConnector: NSObject, WKScriptMessageHandler {
    private let jsNameSendDataToDmpNativeSdk: String = "sendDataToDmpNativeSdk"

    private var monitoring: Monitoring?

    private var errorCounter: Int = 0
    private var userId: String = ""
    private var definitionIds: String = ""
    
    private func windowDataToJson(_ windowData: DmpSdkWindowData) -> String {
        do {
            let data = try JSONEncoder().encode(windowData)
            return String(data: data, encoding: .utf8) ?? "{}"
        } catch {
            return "{}"
        }
    }

    public init(_ controller: WKUserContentController, _ appName: String, _ appVersion: String) {
        super.init()

        self.monitoring = Monitoring(label: appName)

        controller.removeScriptMessageHandler(forName: jsNameSendDataToDmpNativeSdk)
        controller.add(WeakScriptMessageHandler(self), name: jsNameSendDataToDmpNativeSdk)

        let sdkMetaData = SdkMetaDataStruct(
            sdkName: SdkName.webConnector,
            sdkVer: monitoring?.getBuildNumber() ?? "Unknown version",
            appName: appName,
            appVer: appVersion
        )

        let advertisingId = DeviceIdentifier.getAdvertisingId()
        let windowData = DmpSdkWindowData(
            properties: DmpSdkWindowDataProperties(
                sdkMetaData: sdkMetaData,
                idfa: advertisingId,
                idfaType: advertisingId != nil ? "ios" : nil
            )
        )
        let javaScriptSource = "window.dmpsdk = \(windowDataToJson(windowData))"
        let sdkMetaDataScript = WKUserScript(
            source: javaScriptSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        controller.addUserScript(sdkMetaDataScript)
    }
    
    private func handleSendDataToDmpNativeSdk (message: WKScriptMessage) {
        guard let data = message.body as? [String : String] else {
            errorCounter = errorCounter + 1
            return
        }
        
        userId = data.first(where: { (key: String, value: String) in
            key == "userId"
        })?.value ?? ""

        definitionIds = data.first(where: { (key: String, value: String) in
            key == "definitionIdsAsString"
        })?.value ?? ""
        
        if (userId.isEmpty || definitionIds.isEmpty) {
            errorCounter = errorCounter + 1
        }
        
        if (errorCounter > 9) {
            errorCounter = 0
            monitoring?.complete(EDMPError.webViewDataAlwaysEmpty)
        }
    }
    
    public func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        switch message.name {
        case jsNameSendDataToDmpNativeSdk:
            return handleSendDataToDmpNativeSdk(message: message)
        default:
            return
        }
    }
    
    public func getUserId() -> String {
        return userId
    }
    
    public func getDefinitionIds() -> String {
        return definitionIds
    }
    
    public func getCustomAdTargeting() -> [String: String] {
        return ["dxseg": definitionIds, "dxu": userId, "permutive": userId]
    }
}

final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
