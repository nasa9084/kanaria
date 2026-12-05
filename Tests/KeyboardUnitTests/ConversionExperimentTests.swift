import XCTest
@testable import KeyboardTestHost

/// Temporary experiment (not merged): prints how typo correction changes the candidates
final class ConversionExperimentTests: XCTestCase {
    func testPrintTypoCorrectionComparison() {
        let report = ConversionExperiment.run()
        for line in report.split(separator: "\n") {
            print(line)
        }
    }
}
