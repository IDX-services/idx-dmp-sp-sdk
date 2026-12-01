# IDX Data Manager Provider iOS SDK

This guide provides detailed instructions for integrating and using the IDX Data Manager Provider SDK in your iOS applications.

This SDK is designed to automatically add user audiences (targeting parameters) to ad requests. There are two approaches for audience calculation - native and via WebView connector.

1. The native approach is suitable when you display your content directly in the mobile application and know the required targeting parameters such as title, description, author, and others.

2. The WebView connector helps when you display your content inside a `WebView` and your content resides on a web page. In this case, the content data will be automatically processed by the Web SDK (which must be installed on the page you want to display in the WebView) and passed to the `DMPWebViewConnector`. This way, you can use this data on the native side of your application.

## Table of Contents

- [Requirements](#requirements)
- [Installation](#installation)
- [App configuration](#app-configuration)
- [Integration with DataManagerProvider](#integration-with-datamanagerprovider)
- [Integration with DMPWebViewConnector](#integration-with-dmpwebviewconnector)
- [Author](#author)
- [Support](#support)
- [License](#license)

## Requirements

To integrate this SDK into your project, you need:

- Swift 5.10+
- iOS 15.0+
- Valid ProviderId from IDX

## Installation

Use Swift Package Manager to add this repository as a package:

```
https://github.com/IDX-services/idx-dmp-sp-sdk
```

Add the `DataManagerProvider` or the `DMPWebViewConnector` product to your app target. Both products contain the same module, so the code imports it under one name:

```swift
import IdxDmpSdk
```

## App configuration

The SDK does not show the tracking prompt. It reads the advertising identifier only when the user has already authorized tracking for your app. If your app asks for that permission (for example with `DeviceIdentifier.requestTrackingIfNeeded()`), add the `NSUserTrackingUsageDescription` key to your Info.plist file.

The SDK uses the location only when the permission allows it. It asks for the permission itself only if your provider has opted in to that in the DMP settings; in that case add the `NSLocationWhenInUseUsageDescription` key.

```xml
<key>NSUserTrackingUsageDescription</key>
<string>It makes our adwords more compatibility with your interests</string>

<key>NSLocationWhenInUseUsageDescription</key>
<string>It makes our adwords more compatibility with your location</string>
```

## Integration with DataManagerProvider

To use the SDK in your native app, create a `DataManagerProvider` instance with your `ProviderId` (obtained from `IDX`). You must also specify your app name and version.

The SDK initializes asynchronously. While you can wait for the completion callback, you can immediately use other SDK methods. In this case, audience calculations will be based on previous data.

Audiences are calculated based on Page View events, which you can send when needed (e.g., when a user opens a new article). You control what data to include in each event.

`getCustomAdTargeting` returns an object containing the user id and the collected audiences. To get targeted ads based on this data, set these parameters in your Google ad request.

For integration testing:

- Handle errors in SDK initialization and event callbacks
- The object returned by `getCustomAdTargeting` always contains the keys `dxseg`, `dxu` and `permutive`
- `dxseg` may be empty if no audiences matched. `dxu` and `permutive` hold the user id; they are empty until the SDK has received its first response from the backend (on the first launch, or after `resetState`)

```swift
class ViewController: UIViewController {
    var dmp: DataManagerProvider?
    
    ...

    override func viewDidLoad() {
        super.viewDidLoad()

        self.dmp = DataManagerProvider(providerId: "Your Provider ID goes here", appName: "My app name", appVersion: "1.0.0") { error in
            // Complete callback
        }
    }

    ...

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        let requestProps = EventRequestPropertiesStruct(
            url: "/examplePage", // Replace with the specific page URL or identifier
            title: "Example Page Title", // Replace with the specific page title
            domain: "your-domain.com", // Replace with your domain
            author: "author", // Replace with the author of the page
            category: "category", // Replace with the category of the page
            description: "This is an example page.", // Replace with the description of the page
            tags: ["tag1", "tag2", "tag3"] // Replace with the tags related to the page
        )

        self.dmp?.sendEvent(properties: requestProps) { error in
            // Complete callback
        }
    }

    ...
    
    @IBAction func handleShowAd() {
        guard let dmp = self.dmp else {
            return
        }

        let adRequest: GAMRequest = GAMRequest()
        adRequest.customTargeting = dmp.getCustomAdTargeting()
    }

    ...
}
```

## Integration with DMPWebViewConnector

If your app uses `WebView` to display content but you want to request ads natively, use `DMPWebViewConnector`. Initialize it with:

- The userContentController from your `WKWebView` (which must have our web SDK installed)
- Your app name and version

The connector automatically listens to events from the web page and provides access to audiences calculated by the web SDK. Requesting ads is then the same as with `DataManagerProvider`.

```swift
class ViewController: UIViewController {
    var connector: DMPWebViewConnector?
    
    ...

    override func viewDidLoad() {
        super.viewDidLoad()
        // You have to set your WKWebView instance
        connector = DMPWebViewConnector(yourWebView.configuration.userContentController, "My app name", "1.0.0")
    }

    ...
    
    @IBAction func handleShowAd() {
        guard let connector = self.connector else {
            return
        }

        let adRequest: GAMRequest = GAMRequest()
        adRequest.customTargeting = connector.getCustomAdTargeting()
    }

    ...
}
```

## Author

IDX LTD, https://www.id-x.co.il/

## Support

For support, report issues in the issue tracker or reach out through our designated support channels

## License

IdxDmpSdk is available under the MIT license. See the LICENSE file for more info.
