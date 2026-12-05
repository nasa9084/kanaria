import XCTest
@testable import KeyboardTestHost

/// Temporary experiment (not merged): prints how typo correction changes the candidates
final class ConversionExperimentTests: XCTestCase {
    func testPrintTypoCorrectionComparison() {
        // Downloads the model and runs many conversions
        executionTimeAllowance = 1800
        let report = ConversionExperiment.run()
        for line in report.split(separator: "\n") {
            print(line)
        }
    }
}
