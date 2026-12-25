import Foundation
import UIKit

/// The forms (Tally) that the app opens in the browser. The app itself sends nothing.
/// A link carries the app's version, iOS version and device model in the form's hidden fields,
/// so a report says which build it came from without the user typing it
@MainActor
enum FeedbackLink {
    /// The feedback form, shared by nasa9084's apps
    static let formURL = URL(string: "https://tally.so/r/4a2Arr")!

    /// The form's app choice; it must match the form's option exactly
    static let appName = "Kanaria"

    static var url: URL { url(form: formURL, appName: appName) }

    /// The form's address with the app's details and `items` in its query
    static func url(form: URL, appName: String, items: [URLQueryItem] = []) -> URL {
        guard var components = URLComponents(url: form, resolvingAgainstBaseURL: false) else { return form }
        components.queryItems = [
            URLQueryItem(name: "app", value: appName),
            URLQueryItem(name: "app_version", value: AboutView.versionText),
            URLQueryItem(name: "os_version", value: "iOS \(UIDevice.current.systemVersion)"),
            URLQueryItem(name: "device", value: DeviceModel.identifier),
        ] + items
        // URLQueryItem leaves "+" as is, which a form would read as a space
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        return components.url ?? form
    }
}
