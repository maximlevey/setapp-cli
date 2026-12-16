@testable import SetappCLI
import XCTest

final class XPCServiceTests: XCTestCase {
    private func makeError(identifier: String?) -> NSError {
        NSError(
            domain: "com.setapp.default-error-domain",
            code: -401_010,
            userInfo: identifier.map { ["MPErrorAccessibilityIdentifier": $0] } ?? [:]
        )
    }

    func testRecognisesClientRejection() {
        XCTAssertTrue(XPCService.isClientRejection(makeError(identifier: "error.system-integrity-violated")))
    }

    func testRequireServiceThrowsWhenServiceIsMissing() {
        XCTAssertThrowsError(try XPCService.requireService("com.setapp.does-not-exist")) { error in
            XCTAssertEqual(error as? SetappError, .setappNotRunning)
        }
    }

    func testRequireServiceAcceptsExistingService() {
        XCTAssertNoThrow(try XPCService.requireService("com.apple.cfprefsd.agent"))
    }

    func testOtherErrorsAreNotClientRejections() {
        XCTAssertFalse(XPCService.isClientRejection(makeError(identifier: "error.network")))
        XCTAssertFalse(XPCService.isClientRejection(makeError(identifier: nil)))
    }
}
