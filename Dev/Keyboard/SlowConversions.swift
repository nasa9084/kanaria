import Darwin
import Foundation

/// Tells why a few of Syrinx's conversions are slow on an iPhone: every `batch` of them, a line for the keyboard log about
/// the slowest ones. Time not spent on the CPU is waiting (for storage or for other threads). Has no text in it, only lengths.
struct SlowConversions {
    static let batch = 100
    static let shown = 5

    struct Usage {
        var time: TimeInterval
        /// The time this thread ran on the CPU
        var cpu: TimeInterval
        /// Pages the process touched for the first time: read from storage, and already in memory
        var reads: Int
        var faults: Int

        static var now: Usage {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Usage(
                time: seconds(CLOCK_UPTIME_RAW), cpu: seconds(CLOCK_THREAD_CPUTIME_ID), reads: usage.ru_majflt, faults: usage.ru_minflt)
        }

        private static func seconds(_ clock: clockid_t) -> TimeInterval { TimeInterval(clock_gettime_nsec_np(clock)) / 1e9 }
    }

    struct Conversion {
        var length: Int
        /// Since the end of the conversion before
        var idle: TimeInterval
        var time: TimeInterval
        var cpu: TimeInterval
        var reads: Int
        var faults: Int
    }

    private var conversions: [Conversion] = []
    private var lastEnd: TimeInterval?

    /// The line to log once there is a batch
    mutating func add(length: Int, from start: Usage, to end: Usage) -> String? {
        conversions.append(
            Conversion(
                length: length, idle: lastEnd.map { start.time - $0 } ?? 0, time: end.time - start.time, cpu: end.cpu - start.cpu,
                reads: end.reads - start.reads, faults: end.faults - start.faults))
        lastEnd = end.time
        guard conversions.count == Self.batch else { return nil }
        defer { conversions = [] }
        return "syrinx の遅い変換: " + conversions.sorted { $0.time > $1.time }.prefix(Self.shown).map {
            String(
                format: "%d文字 %.1fms（CPU %.1fms、読み込み%d、フォールト%d、間隔%.1f秒）",
                $0.length, $0.time * 1000, $0.cpu * 1000, $0.reads, $0.faults, $0.idle)
        }.joined(separator: "、")
    }
}
