@testable import SetappCLI
import XCTest

final class SetappEnvironmentTests: XCTestCase {
    override func tearDown() {
        Dependencies.reset()
        super.tearDown()
    }

    /// Verifies that Dependencies.reset() restores verifyEnvironment to the live implementation.
    func testResetRestoresVerifyEnvironmentToLive() {
        // Install a sentinel so we can detect if it's called
        var sentinelRan = false
        Dependencies.verifyEnvironment = { sentinelRan = true }

        // Reset should replace the sentinel with the live implementation
        Dependencies.reset()

        // Call the restored verifier — the sentinel must NOT run
        _ = try? Dependencies.verifyEnvironment()
        XCTAssertFalse(sentinelRan, "Dependencies.reset() did not restore the live verifyEnvironment")
    }

    // MARK: - locateApp

    func testLocateAppUsesExplicitPath() throws {
        let tmp = TempDirectory()
        let app = tmp.createFakeApp(named: "Setapp", bundleID: "com.setapp.DesktopClient")

        let found = try SetappEnvironment.locateApp(explicitPath: app.path, defaultPaths: [], registeredApp: { nil })
        XCTAssertEqual(found.path, app.path)
    }

    func testLocateAppRejectsMissingExplicitPathWithoutFallingBack() {
        let tmp = TempDirectory()
        let app = tmp.createFakeApp(named: "Setapp", bundleID: "com.setapp.DesktopClient")

        XCTAssertThrowsError(
            try SetappEnvironment.locateApp(explicitPath: "/nonexistent/Setapp.app", defaultPaths: [app], registeredApp: { app })
        ) { error in
            XCTAssertEqual(error as? SetappError, .generalError(message: "Setapp not found at /nonexistent/Setapp.app"))
        }
    }

    func testLocateAppPrefersDefaultPaths() throws {
        let tmp = TempDirectory()
        let app = tmp.createFakeApp(named: "Setapp", bundleID: "com.setapp.DesktopClient")

        let found = try SetappEnvironment.locateApp(explicitPath: nil, defaultPaths: [app], registeredApp: {
            XCTFail("Should not look further")
            return nil
        })
        XCTAssertEqual(found.path, app.path)
    }

    func testLocateAppFallsBackToRegisteredApp() throws {
        let tmp = TempDirectory()
        let app = tmp.createFakeApp(named: "Setapp", bundleID: "com.setapp.DesktopClient")

        let found = try SetappEnvironment.locateApp(explicitPath: nil, defaultPaths: [], registeredApp: { app })
        XCTAssertEqual(found.path, app.path)
    }

    func testLocateAppThrowsWhenNotFoundAnywhere() {
        XCTAssertThrowsError(try SetappEnvironment.locateApp(explicitPath: nil, defaultPaths: [], registeredApp: { nil }))
    }

    /// Verifies that substituting a throwing closure propagates the error.
    func testSubstitutedVerifierCanThrow() {
        let expected = SetappError.generalError(message: "not installed")
        Dependencies.verifyEnvironment = { throw expected }

        XCTAssertThrowsError(try Dependencies.verifyEnvironment()) { error in
            XCTAssertEqual(error as? SetappError, expected)
        }
    }
}
