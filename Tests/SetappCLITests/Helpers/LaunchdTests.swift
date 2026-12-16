@testable import SetappCLI
import XCTest

final class LaunchdTests: XCTestCase {
    func testParseStateReadsTheJobState() {
        let output = """
        gui/501/com.example.agent = {
        \tactive count = 1
        \tstate = running

        \tendpoints = {
        \t\t"com.example.service" = {
        \t\t\tstate = active
        \t\t}
        \t}
        }
        """
        XCTAssertEqual(Launchd.parseState(output), "running")
    }

    func testParseStateIgnoresNestedStates() {
        let output = """
        gui/501/com.example.agent = {
        \tendpoints = {
        \t\tstate = active
        \t}
        \tstate = not running
        }
        """
        XCTAssertEqual(Launchd.parseState(output), "not running")
    }

    func testParseStateWithoutStateLine() {
        XCTAssertNil(Launchd.parseState("Bad request."))
    }

    func testStateOfMissingJobIsNil() {
        XCTAssertNil(Launchd.state(label: "com.example.does-not-exist"))
    }

    func testWaitReturnsOnceConditionHolds() {
        var calls = 0
        XCTAssertTrue(Launchd.wait(timeout: 1) {
            calls += 1
            return calls == 3
        })
        XCTAssertEqual(calls, 3)
    }

    func testWaitGivesUpAfterTimeout() {
        XCTAssertFalse(Launchd.wait(timeout: 0.2) { false })
    }

    func testBootoutOfMissingJobReportsItWasNotLoaded() throws {
        XCTAssertFalse(try Launchd.bootout(label: "io.github.maximlevey.setapp-cli.missing-test-job"))
    }
}
