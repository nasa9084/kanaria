import Foundation

/// A setting of the keyboard, declared once: the key it is saved under, its standard value and the values allowed.
/// Saving, the data file (KeyboardBackup), the test host and the tests of every setting all work from the declaration.
///
///     @KeyboardSetting("wideWidth", standard: defaultWideWidth, range: wideWidthRange)
///     static var wideWidth: Double
///
/// Every declaration also has to be in KeyboardSettings.all (.github/scripts/check-settings.sh fails otherwise).
/// Settings are changed in the app and read by the keyboard (App Group UserDefaults)
@propertyWrapper
struct KeyboardSetting<Value: Equatable> {
    /// Where the value is
    struct Place {
        let storage: KanariaStorage
        let name: String

        var defaults: UserDefaults { storage.defaults }
        var key: String { storage.key(name) }
    }

    let key: String
    let standard: Value
    /// What is stored, if it can be used
    private let load: (Place) -> Value?
    private let store: (Value, Place) -> Void
    /// The form in a data file. nil: nothing to carry
    private let toFile: (Value) -> SettingValue?
    /// From a data file, if it is allowed
    private let fromFile: (SettingValue) -> Value?
    /// What to save when a file is read in, given what is set now. nil: leave it as it is
    private let merge: (_ current: Value, _ new: Value) -> Value?
    /// Whether the file has the standard value too. The others are only in it when changed
    private let isAlwaysInFile: Bool
    private let makeSamples: () -> [Value]

    /// For a type the initializers below do not cover
    init(
        _ key: String, standard: Value, isAlwaysInFile: Bool = false,
        load: @escaping (Place) -> Value?, store: @escaping (Value, Place) -> Void,
        toFile: @escaping (Value) -> SettingValue?, fromFile: @escaping (SettingValue) -> Value?,
        merge: @escaping (_ current: Value, _ new: Value) -> Value? = { $1 },
        samples: @escaping () -> [Value] = { [] }
    ) {
        self.key = key
        self.standard = standard
        self.isAlwaysInFile = isAlwaysInFile
        self.load = load
        self.store = store
        self.toFile = toFile
        self.fromFile = fromFile
        self.merge = merge
        makeSamples = samples
    }

    private var place: Place { Place(storage: KanariaStorage(prefix: "keyboard"), name: key) }

    var wrappedValue: Value {
        get { load(place) ?? standard }
        nonmutating set { store(newValue, place) }
    }

    /// The declaration itself (KeyboardSettings.$wideWidth)
    var projectedValue: Self { self }
}

/// A setting whatever its type, for what is done with all of them
protocol AnyKeyboardSetting {
    var key: String { get }
    /// The value now, for a data file. nil: not in the file
    var fileValue: SettingValue? { get }
    /// Values from a file that differ from the standard one, for tests. Empty if they cannot be made from the declaration
    var fileSamples: [SettingValue] { get }
    /// The value as it would be used, or nil if it is not allowed
    func sanitized(_ value: SettingValue) -> SettingValue?
    /// Take over a value from a file. One that is not allowed leaves the setting as it is
    func apply(_ value: SettingValue)
    /// Back to the standard value
    func reset()
}

extension KeyboardSetting: AnyKeyboardSetting {
    var fileValue: SettingValue? {
        let value = wrappedValue
        return value == standard && !isAlwaysInFile ? nil : toFile(value)
    }

    var fileSamples: [SettingValue] { makeSamples().filter { $0 != standard }.compactMap(toFile) }

    func sanitized(_ value: SettingValue) -> SettingValue? { fromFile(value).flatMap(toFile) }

    func apply(_ value: SettingValue) {
        if let new = fromFile(value).flatMap({ merge(wrappedValue, $0) }) { wrappedValue = new }
    }

    func reset() {
        // Through store too, which may keep something elsewhere
        wrappedValue = standard
        place.defaults.removeObject(forKey: place.key)
    }
}

// MARK: - The usual types

extension KeyboardSetting where Value == Bool {
    init(_ key: String, standard: Bool = false) {
        self.init(
            key, standard: standard,
            load: { $0.defaults.object(forKey: $0.key) as? Bool },
            store: { $1.defaults.set($0, forKey: $1.key) },
            toFile: { .bool($0) },
            fromFile: { if case .bool(let value) = $0 { value } else { nil } },
            samples: { [!standard] }
        )
    }
}

extension KeyboardSetting where Value == Double {
    /// A stored value outside the range reads as the standard one. With a step, a value between two steps does too,
    /// and a value being saved is brought to the nearest one
    init(_ key: String, standard: Double, range: ClosedRange<Double>, step: Double? = nil) {
        func nearest(_ value: Double) -> Double {
            guard let step else { return value }
            return min(max((value / step).rounded() * step, range.lowerBound), range.upperBound)
        }
        func allowed(_ value: Double) -> Double? { range.contains(value) && nearest(value) == value ? value : nil }
        self.init(
            key, standard: standard,
            load: { $0.defaults.object(forKey: $0.key) == nil ? nil : allowed($0.defaults.double(forKey: $0.key)) },
            store: { $1.defaults.set(nearest($0), forKey: $1.key) },
            toFile: { .number($0) },
            fromFile: { $0.number.flatMap(allowed) },
            samples: { [range.lowerBound, range.upperBound] }
        )
    }
}

extension KeyboardSetting where Value == Double? {
    /// Not set until chosen
    init(_ key: String, range: ClosedRange<Double>) {
        func allowed(_ value: Double) -> Double? { range.contains(value) ? value : nil }
        self.init(
            key, standard: nil,
            load: { place in
                place.defaults.object(forKey: place.key) == nil ? nil : .some(allowed(place.defaults.double(forKey: place.key)))
            },
            store: { value, place in
                if let value {
                    place.defaults.set(value, forKey: place.key)
                } else {
                    place.defaults.removeObject(forKey: place.key)
                }
            },
            toFile: { $0.map(SettingValue.number) },
            fromFile: { value in value.number.flatMap(allowed).map { .some($0) } },
            samples: { [range.lowerBound, range.upperBound] }
        )
    }
}

extension KeyboardSetting where Value: RawRepresentable, Value.RawValue == String {
    /// One of the choices. A stored value that is not among them (from another version) reads as the standard one
    init(_ key: String, standard: Value, choices: [Value], isAlwaysInFile: Bool = false) {
        func choice(_ text: String) -> Value? { choices.first { $0.rawValue == text } }
        self.init(
            key, standard: standard, isAlwaysInFile: isAlwaysInFile,
            load: { $0.storage.string($0.name).flatMap(choice) },
            store: { $1.storage.set($0.rawValue, $1.name) },
            toFile: { .string($0.rawValue) },
            fromFile: { $0.string.flatMap(choice) },
            samples: { choices }
        )
    }
}

extension KeyboardSetting {
    /// One of the choices, not set until chosen
    init<Choice: RawRepresentable>(_ key: String, choices: [Choice]) where Value == Choice?, Choice.RawValue == String {
        func choice(_ text: String) -> Choice? { choices.first { $0.rawValue == text } }
        self.init(
            key, standard: nil,
            load: { place in place.storage.string(place.name).map(choice) },
            store: { $1.storage.set($0?.rawValue, $1.name) },
            toFile: { value in value.map { .string($0.rawValue) } },
            fromFile: { value in value.string.flatMap(choice).map { .some($0) } },
            samples: { choices.map { .some($0) } }
        )
    }

    /// Saved in the form of another type, as JSON. nil: nothing is changed, so nothing is saved
    init<Saved: Codable>(
        _ key: String, standard: Value, saved: @escaping (Value) -> Saved?, value: @escaping (Saved) -> Value
    ) {
        self.init(
            key, standard: standard,
            load: { $0.storage.decode(Saved.self, $0.name).map(value) },
            store: { new, place in
                if let new = saved(new) {
                    place.storage.encode(new, place.name)
                } else {
                    place.defaults.removeObject(forKey: place.key)
                }
            },
            toFile: { saved($0).flatMap(SettingValue.init(encoding:)) },
            fromFile: { $0.decoded(Saved.self).map(value) }
        )
    }
}

/// The value of a setting in a data file: anything JSON can hold
enum SettingValue: Codable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([SettingValue])
    case object([String: SettingValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([SettingValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: SettingValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    init?<T: Encodable>(encoding value: T) {
        guard let data = try? JSONEncoder().encode(value),
              let decoded = try? JSONDecoder().decode(SettingValue.self, from: data)
        else { return nil }
        self = decoded
    }

    func decoded<T: Decodable>(_ type: T.Type) -> T? {
        (try? JSONEncoder().encode(self)).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    var number: Double? { if case .number(let value) = self { value } else { nil } }
    var string: String? { if case .string(let value) = self { value } else { nil } }
}
