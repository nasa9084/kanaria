import Foundation

/// How long the engine takes for the candidates of each character typed. Every `batch` conversions, writes a line to the
/// keyboard log (which adds the memory in use), to compare the engines on a real iPhone.
struct ConversionTimes {
    static let batch = 100

    private var engine: KeyboardSettings.ConversionEngineKind?
    private var times: [TimeInterval] = []

    /// The line to log once there is a batch. Times of different engines are not mixed
    mutating func add(_ time: TimeInterval, engine: KeyboardSettings.ConversionEngineKind) -> String? {
        if engine != self.engine {
            self.engine = engine
            times = []
        }
        times.append(time)
        guard times.count == Self.batch else { return nil }
        defer { times = [] }
        times.sort()
        func milliseconds(at ratio: Double) -> String {
            String(format: "%.1f", times[Int(Double(times.count - 1) * ratio)] * 1000)
        }
        return "\(engine.rawValue) の変換\(Self.batch)回: 中央値\(milliseconds(at: 0.5))ms、95%が\(milliseconds(at: 0.95))ms以内、最大\(milliseconds(at: 1))ms"
    }
}
