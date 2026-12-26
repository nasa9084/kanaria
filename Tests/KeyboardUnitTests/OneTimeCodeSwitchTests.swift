import XCTest
@testable import KeyboardTestHost

/// Moving to the next keyboard in the fields for one-time codes
final class OneTimeCodeSwitchTests: XCTestCase {
    func testSwitchesOnEnteringACodeField() {
        var decision = OneTimeCodeSwitch()
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true))
    }

    func testStaysWhenTurnedOffOrInOtherFields() {
        var decision = OneTimeCodeSwitch()
        XCTAssertFalse(decision.shouldSwitch(contentType: "one-time-code", isOn: false))
        decision.keyboardClosed()
        for type in [nil, "", "password", "username"] {
            XCTAssertFalse(decision.shouldSwitch(contentType: type, isOn: true), type ?? "nil")
        }
    }

    func testSwitchesWhenFocusMovesToACodeFieldWhileShown() {
        var decision = OneTimeCodeSwitch()
        XCTAssertFalse(decision.shouldSwitch(contentType: nil, isOn: true))
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true))
    }

    /// iOS reports changes of the field also between the switch and the closing
    func testSwitchesOnlyOnceWhileShown() {
        var decision = OneTimeCodeSwitch()
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true))
        XCTAssertFalse(decision.shouldSwitch(contentType: "one-time-code", isOn: true))
    }

    /// iOS brings Kanaria back by itself when the field is chosen again
    func testSwitchesEveryTimeItComesBack() {
        var decision = OneTimeCodeSwitch()
        for _ in 0..<3 {
            XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true))
            decision.keyboardClosed()
        }
    }
}
