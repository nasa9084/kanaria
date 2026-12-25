/// Names a conversion engine in the settings and the logs
public struct EngineID: RawRepresentable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// What an app needs to know about an engine to offer it in the settings. How to make one is known only to the keyboard
public struct EngineDescriptor: Identifiable, Sendable {
    public let id: EngineID
    /// The name shown in the settings
    public let name: String
    /// What Zenzai does with this engine, for the settings (nil: the engine does not use it)
    public let zenzaiDescription: String?
    /// The settings only this engine has
    public let options: [EngineOption]

    public var usesZenzai: Bool { zenzaiDescription != nil }

    public init(id: EngineID, name: String, zenzaiDescription: String? = nil, options: [EngineOption] = []) {
        self.id = id
        self.name = name
        self.zenzaiDescription = zenzaiDescription
        self.options = options
    }
}

/// A setting that only one engine has: on or off, off unless turned on
public struct EngineOption: Identifiable, Hashable, Sendable {
    /// The key it is saved under
    public let id: String
    public let title: String
    public let explanation: String

    public init(id: String, title: String, explanation: String) {
        self.id = id
        self.title = title
        self.explanation = explanation
    }
}

/// Which options are on
public struct EngineSettings: Equatable, Sendable {
    private var enabled: Set<String> = []

    public init() {}

    public subscript(option: EngineOption) -> Bool {
        get { enabled.contains(option.id) }
        set {
            if newValue {
                enabled.insert(option.id)
            } else {
                enabled.remove(option.id)
            }
        }
    }
}
