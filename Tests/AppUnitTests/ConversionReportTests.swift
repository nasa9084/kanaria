import Conversion
import XCTest
@testable import AppTestHost

@MainActor
final class ConversionReportTests: XCTestCase {
    private func query(_ url: URL) -> [String: String] {
        // As a web form reads it: "+" is a space
        let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery ?? ""
        return Dictionary(uniqueKeysWithValues: raw.split(separator: "&").map { pair in
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map {
                $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
            }
            return (parts[0], parts.count > 1 ? parts[1] : "")
        })
    }

    func testURLCarriesTheReportAndTheEngine() {
        let report = ConversionReport(reading: " きかい ", actual: "機械&1+1=2", expected: "機会", note: "1行目\n2行目")
        let url = report.url(engine: .mozc, zenzai: true)
        XCTAssertEqual(url.host, "tally.so")
        let query = query(url)
        XCTAssertEqual(query["reading"], "きかい")
        XCTAssertEqual(query["actual"], "機械&1+1=2")
        XCTAssertEqual(query["expected"], "機会")
        XCTAssertEqual(query["note"], "1行目\n2行目")
        XCTAssertEqual(query["engine"], "mozc")
        XCTAssertEqual(query["zenzai"], "on")
        XCTAssertEqual(query["app_version"], AboutView.versionText)
        XCTAssertEqual(query["device"], DeviceModel.identifier)
    }

    func testEmptyNoteIsLeftOut() {
        let report = ConversionReport(reading: "あ", actual: "亜", expected: "阿", note: " \n")
        XCTAssertNil(query(report.url(engine: .azooKey, zenzai: false))["note"])
    }

    func testNeedsAllButTheNoteWithinTheLimits() {
        var report = ConversionReport(reading: "きかい", actual: "機械", expected: " ")
        XCTAssertFalse(report.canSend)
        report.expected = "機会"
        XCTAssertTrue(report.canSend)
        report.note = String(repeating: "あ", count: ConversionReport.maxNoteLength + 1)
        XCTAssertTrue(report.isTooLong)
        XCTAssertFalse(report.canSend)
    }

    /// The feedback form still gets the same details as before
    func testFeedbackLinkCarriesTheAppDetails() {
        XCTAssertEqual(Set(query(FeedbackLink.url).keys), ["app", "app_version", "os_version", "device"])
        XCTAssertEqual(query(FeedbackLink.url)["app"], "Kanaria")
    }
}
