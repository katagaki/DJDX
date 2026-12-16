import UIKit

enum SupportLink {

    @MainActor
    static var url: URL {
        let device = UIDevice.current
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        var components = URLComponents(string: "https://support.ktgk.app/")!
        components.queryItems = [
            URLQueryItem(name: "app", value: "djdx"),
            URLQueryItem(name: "platform", value: device.userInterfaceIdiom == .pad ? "ipad" : "iphone"),
            URLQueryItem(name: "version", value: version),
            URLQueryItem(name: "os", value: "\(device.systemName) \(device.systemVersion)"),
            URLQueryItem(name: "device", value: DeviceCapability.modelIdentifier)
        ]
        return components.url!
    }
}
