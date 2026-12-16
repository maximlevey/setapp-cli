@testable import SetappCLI
import XCTest

final class SidecarAgentTests: XCTestCase {
    // MARK: - isNeeded

    func testNeededWhenSetappHasTheLockdownFramework() throws {
        let tmp = TempDirectory()
        try FileManager.default.createDirectory(
            at: tmp.url.appendingPathComponent("XpcSecurity.framework"),
            withIntermediateDirectories: true
        )
        XCTAssertTrue(SidecarAgent.isNeeded(frameworksDirectory: tmp.url))
    }

    func testNotNeededWithoutTheLockdownFramework() {
        let tmp = TempDirectory()
        XCTAssertFalse(SidecarAgent.isNeeded(frameworksDirectory: tmp.url))
    }

    // MARK: - job

    func testJobServesSetappsMachServices() {
        let services: [String: Bool] = [
            "com.setapp.AppsManagementService": true,
            "com.setapp.CommandLineService": true
        ]
        let setappJob: [String: Any] = [
            "Label": "com.setapp.DesktopClient.SetappAgent",
            "MachServices": services,
            "KeepAlive": ["Crashed": true]
        ]

        let job = SidecarAgent.job(executable: "/tmp/SetappAgent", setappJob: setappJob)

        XCTAssertEqual(job["Label"] as? String, SidecarAgent.label)
        XCTAssertEqual(job["ProgramArguments"] as? [String], ["/tmp/SetappAgent", "-xpcServer"])
        XCTAssertEqual(job["MachServices"] as? [String: Bool], services)
        XCTAssertNil(job["KeepAlive"], "The stand-in agent must not restart itself after the command ends")
    }

    func testJobFallsBackToTheAppsService() {
        let job = SidecarAgent.job(executable: "/tmp/SetappAgent", setappJob: [:])
        XCTAssertEqual(job["MachServices"] as? [String: Bool], [XPCService.appsServiceName: true])
    }

    func testJobDefinitionIsOutsideLaunchAgents() {
        XCTAssertFalse(SidecarAgent.jobDefinition.path.contains("/Library/LaunchAgents/"))
    }

    // MARK: - Verification

    func testSHA256OfFile() throws {
        let tmp = TempDirectory()
        let file = tmp.createFile(named: "archive.zip", content: "abc")
        XCTAssertEqual(
            try SidecarAgent.sha256(of: file),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    func testAcceptsBundleSignedBySetapp() throws {
        let setapp = URL(fileURLWithPath: "/Applications/Setapp.app")
        guard FileManager.default.fileExists(atPath: setapp.path) else {
            throw XCTSkip("Setapp is not installed")
        }
        XCTAssertNoThrow(try SidecarAgent.verifySignature(of: setapp))
    }

    func testRejectsBundleNotSignedBySetapp() {
        XCTAssertThrowsError(
            try SidecarAgent.verifySignature(of: URL(fileURLWithPath: "/System/Applications/Calculator.app"))
        )
    }

    func testRejectsUnsignedBundle() {
        let tmp = TempDirectory()
        let app = tmp.createFakeApp(named: "Setapp", bundleID: "com.setapp.DesktopClient.SetappAgent")
        XCTAssertThrowsError(try SidecarAgent.verifySignature(of: app))
    }
}
