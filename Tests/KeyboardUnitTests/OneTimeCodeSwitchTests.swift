import XCTest
@testable import KeyboardTestHost

/// Moving to the next keyboard in the fields for one-time codes
final class OneTimeCodeSwitchTests: XCTestCase {
    private let suiteName = "OneTimeCodeSwitchTests"
    private var defaults: UserDefaults!
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testSwitchesOnEnteringACodeField() {
        var decision = OneTimeCodeSwitch(defaults: defaults)
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true, now: start))
    }

    func testStaysWhenTurnedOffOrInOtherFields() {
        var decision = OneTimeCodeSwitch(defaults: defaults)
        XCTAssertFalse(decision.shouldSwitch(contentType: "one-time-code", isOn: false, now: start))
        decision.keyboardClosed()
        for type in [nil, "", "password", "username"] {
            XCTAssertFalse(decision.shouldSwitch(contentType: type, isOn: true, now: start), type ?? "nil")
        }
    }

    func testSwitchesWhenFocusMovesToACodeFieldWhileShown() {
        var decision = OneTimeCodeSwitch(defaults: defaults)
        XCTAssertFalse(decision.shouldSwitch(contentType: nil, isOn: true, now: start))
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true, now: start))
    }

    /// The user came back with the globe key. It must stay even in a new process, and however long they then type
    func testStaysWhenTheUserComesRightBack() {
        var decision = OneTimeCodeSwitch(defaults: defaults)
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true, now: start))

        var next = OneTimeCodeSwitch(defaults: defaults)
        XCTAssertFalse(next.shouldSwitch(contentType: "one-time-code", isOn: true, now: start.addingTimeInterval(5)))
        XCTAssertFalse(next.shouldSwitch(contentType: "one-time-code", isOn: true, now: start.addingTimeInterval(300)))
    }

    func testSwitchesAgainInALaterCodeField() {
        var decision = OneTimeCodeSwitch(defaults: defaults)
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true, now: start))
        decision.keyboardClosed()
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true, now: start.addingTimeInterval(61)))
    }

    /// A clock set back must not keep it from switching
    func testATimeInTheFutureIsIgnored() {
        var decision = OneTimeCodeSwitch(defaults: defaults)
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true, now: start))
        decision.keyboardClosed()
        XCTAssertTrue(decision.shouldSwitch(contentType: "one-time-code", isOn: true, now: start.addingTimeInterval(-3600)))
    }
}
