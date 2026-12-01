import Foundation

enum SdkResources {
    static func url(forResource name: String, withExtension fileExtension: String) -> URL? {
        return bundles.lazy.compactMap { $0.url(forResource: name, withExtension: fileExtension) }.first
    }

    #if SWIFT_PACKAGE
    private static let packageBundleName = "IdxDmpSdk_IdxDmpSdk.bundle"

    private static var bundles: [Bundle] {
        let containers = [Bundle.main.resourceURL, Bundle(for: Storage.self).resourceURL, Bundle.main.bundleURL]
        return containers
            .compactMap { $0?.appendingPathComponent(packageBundleName) }
            .compactMap { Bundle(url: $0) }
    }
    #else
    private static var bundles: [Bundle] {
        return [Bundle(for: Storage.self)]
    }
    #endif
}
