import Foundation

/// The model of the iPhone the app runs on
enum DeviceModel {
    /// The model identifier such as "iPhone16,1" (on the simulator, that of the simulated model)
    static let identifier: String = {
        #if targetEnvironment(simulator)
        let environment = ProcessInfo.processInfo.environment
        // DEVICE_MODEL: another model to stand in for, passed by the screenshot test
        if let simulated = environment["DEVICE_MODEL"] ?? environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        #endif
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafeBytes(of: &systemInfo.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }()

    /// Whether the model may fold like the iPhone Duo (iPhone19,4), and so have an outer and a wide screen.
    /// Only the models known not to fold say no: a folding iPhone released later then keeps its settings without an update
    /// of the app, and a new iPhone that does not fold only shows settings it has no use for until it is added here
    static func mayFold(_ identifier: String) -> Bool {
        guard identifier.hasPrefix("iPhone") else { return false }
        let numbers = identifier.dropFirst("iPhone".count).split(separator: ",").compactMap { Int($0) }
        guard numbers.count == 2 else { return true }
        // Every iPhone before the generation of the iPhone Duo
        if numbers[0] < 19 { return false }
        return !flatModels.contains(identifier)
    }

    /// iPhone 18 Pro, and the two of the iPhone 18 Pro Max
    private static let flatModels: Set<String> = ["iPhone19,2", "iPhone19,3", "iPhone19,7"]
}
