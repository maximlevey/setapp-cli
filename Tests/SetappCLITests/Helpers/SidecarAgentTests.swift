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

    // MARK: - Download sources

    func testDownloadsFromSetappsServersInOrder() {
        XCTAssertEqual(SidecarAgent.archiveSources(override: nil), SidecarAgent.archiveURLs)
        XCTAssertEqual(SidecarAgent.archiveSources(override: ""), SidecarAgent.archiveURLs)
        XCTAssertGreaterThan(SidecarAgent.archiveURLs.count, 1, "There should be a fallback location")
    }

    func testOverrideReplacesSetappsServers() {
        XCTAssertEqual(SidecarAgent.archiveSources(override: "~/Setapp-146.zip"), ["~/Setapp-146.zip"])
    }

    func testAnArchiveInstalledWithSetappCLIIsTheOnlySource() {
        let bundled: URL = .init(fileURLWithPath: "/opt/homebrew/Cellar/setapp-cli/2.4.0/libexec/Setapp-146.zip")
        let downloaded: URL = .init(fileURLWithPath: "/tmp/Setapp-146.zip")
        XCTAssertEqual(
            SidecarAgent.archiveSources(override: "~/other.zip", bundled: bundled, downloaded: downloaded),
            [bundled.path]
        )
    }

    func testADownloadedArchiveIsTriedBeforeSetappsServers() {
        let downloaded: URL = .init(fileURLWithPath: "/tmp/Setapp-146.zip")
        XCTAssertEqual(
            SidecarAgent.archiveSources(override: nil, downloaded: downloaded),
            [downloaded.path] + SidecarAgent.archiveURLs
        )
    }

    func testEveryDownloadLocationIsTheSameHTTPSArchive() {
        for url in SidecarAgent.archiveURLs {
            XCTAssertTrue(url.hasPrefix("https://"), url)
            XCTAssertTrue(url.hasSuffix("/com.setapp.DesktopClient/146/1778598233/Setapp-146.zip"), url)
        }
    }

    // MARK: - perform

    func testPerformStandsInFirstWhenNeeded() throws {
        var steps: [String] = []
        try SidecarAgent.perform({ steps.append("request") }, isNeeded: true, activate: { steps.append("activate") })
        XCTAssertEqual(steps, ["activate", "request"])
    }

    func testPerformLeavesSetappsAgentAloneWhenNotNeeded() throws {
        var steps: [String] = []
        try SidecarAgent.perform({ steps.append("request") }, isNeeded: false, activate: { steps.append("activate") })
        XCTAssertEqual(steps, ["request"])
    }

    func testPerformStandsInAndRetriesWhenSetappRefuses() throws {
        var steps: [String] = []
        try SidecarAgent.perform(
            {
                steps.append("request")
                if !steps.contains("activate") {
                    throw SetappError.clientRejected
                }
            },
            isNeeded: false,
            activate: { steps.append("activate") }
        )
        XCTAssertEqual(steps, ["request", "activate", "request"])
    }

    func testPerformDoesNotRetryOtherErrors() {
        var activations: Int = 0
        XCTAssertThrowsError(
            try SidecarAgent.perform(
                { throw SetappError.xpcRequestFailed(message: "timed out") },
                isNeeded: false,
                activate: { activations += 1 }
            )
        )
        XCTAssertEqual(activations, 0)
    }

    func testPerformDoesNotRetryWhenAlreadyStandingIn() {
        var requests: Int = 0
        XCTAssertThrowsError(
            try SidecarAgent.perform(
                {
                    requests += 1
                    throw SetappError.clientRejected
                },
                isNeeded: true,
                activate: {}
            )
        )
        XCTAssertEqual(requests, 1)
    }

    // MARK: - Catalog

    func testCatalogIsRestoredWithItsJournal() throws {
        let tmp = TempDirectory()
        let database = tmp.createFile(named: "Databases/Apps.sqlite", content: "new model")
        _ = tmp.createFile(named: "Databases/Apps.sqlite-wal", content: "new journal")
        let saved = tmp.url.appendingPathComponent("catalog")

        try SidecarAgent.saveCatalog(database: database, to: saved)
        try "old model".write(to: database, atomically: true, encoding: .utf8)
        try "old journal".write(
            to: URL(fileURLWithPath: database.path + "-wal"),
            atomically: true,
            encoding: .utf8
        )
        _ = tmp.createFile(named: "Databases/Apps.sqlite-shm", content: "old index")
        try SidecarAgent.restoreCatalog(database: database, from: saved)

        XCTAssertEqual(try String(contentsOf: database, encoding: .utf8), "new model")
        XCTAssertEqual(
            try String(contentsOf: URL(fileURLWithPath: database.path + "-wal"), encoding: .utf8),
            "new journal"
        )
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: database.path + "-shm"),
            "A journal file the saved catalog didn't have must not be left beside it"
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.path))
    }

    func testSavingWithoutACatalogSavesNothing() throws {
        let tmp = TempDirectory()
        let saved = tmp.url.appendingPathComponent("catalog")
        try SidecarAgent.saveCatalog(database: tmp.url.appendingPathComponent("Apps.sqlite"), to: saved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.path))
    }

    func testRestoringWithoutASavedCatalogLeavesTheCatalog() throws {
        let tmp = TempDirectory()
        let database = tmp.createFile(named: "Apps.sqlite", content: "current")
        try SidecarAgent.restoreCatalog(database: database, from: tmp.url.appendingPathComponent("catalog"))
        XCTAssertEqual(try String(contentsOf: database, encoding: .utf8), "current")
    }

    // MARK: - Locations

    func testFindsTheArchiveInstalledNextToTheExecutableThroughASymlink() throws {
        let tmp = TempDirectory()
        let fileManager: FileManager = .default
        let keg: URL = tmp.url.appendingPathComponent("Cellar/setapp-cli/2.3.0")
        let executable: URL = keg.appendingPathComponent("bin/setapp-cli")
        let archive: URL = keg.appendingPathComponent("libexec/Setapp-146.zip")
        try fileManager.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fileManager.createDirectory(at: archive.deletingLastPathComponent(), withIntermediateDirectories: true)
        fileManager.createFile(atPath: executable.path, contents: Data())
        fileManager.createFile(atPath: archive.path, contents: Data())
        let link: URL = tmp.url.appendingPathComponent("bin/setapp-cli")
        try fileManager.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fileManager.createSymbolicLink(at: link, withDestinationURL: executable)

        let found: URL? = SidecarAgent.bundledArchive(nextTo: link)

        XCTAssertEqual(found?.resolvingSymlinksInPath().path, archive.resolvingSymlinksInPath().path)
    }

    func testNoArchiveNextToAnExecutableInstalledWithoutOne() {
        let tmp = TempDirectory()
        let executable: URL = tmp.createFile(named: "setapp-cli", content: "")
        XCTAssertNil(SidecarAgent.bundledArchive(nextTo: executable))
        XCTAssertNil(SidecarAgent.bundledArchive(nextTo: nil))
    }

    func testTheAgentIsUnpackedToTheTemporaryFolder() {
        let temporary: String = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        XCTAssertTrue(SidecarAgent.unpackedAgent.resolvingSymlinksInPath().path.hasPrefix(temporary))
        XCTAssertTrue(SidecarAgent.lockFile.resolvingSymlinksInPath().path.hasPrefix(temporary))
    }

    func testLeftoversKeepADownloadedArchiveWhenNoneWasInstalled() throws {
        let tmp = TempDirectory()
        let directory: URL = tmp.url.appendingPathComponent("setapp-cli/sidecar")
        let earlierAgent: URL = directory.appendingPathComponent("\(SidecarAgent.version)/Setapp.app")
        try FileManager.default.createDirectory(at: earlierAgent, withIntermediateDirectories: true)
        let archive: URL = directory.appendingPathComponent("Setapp-146.zip")
        FileManager.default.createFile(atPath: archive.path, contents: Data())
        FileManager.default.createFile(atPath: directory.appendingPathComponent("agent.lock").path, contents: Data())

        SidecarAgent.removeLeftovers(bundledArchive: nil, directory: directory)

        XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: earlierAgent.deletingLastPathComponent().path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("agent.lock").path))
    }

    func testLeftoversAreAllRemovedWhenTheArchiveWasInstalled() throws {
        let tmp = TempDirectory()
        let support: URL = tmp.url.appendingPathComponent("setapp-cli")
        let directory: URL = support.appendingPathComponent("sidecar")
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent("\(SidecarAgent.version)/Setapp.app"),
            withIntermediateDirectories: true
        )
        FileManager.default.createFile(atPath: directory.appendingPathComponent("agent.lock").path, contents: Data())
        FileManager.default.createFile(atPath: directory.appendingPathComponent("Setapp-146.zip").path, contents: Data())

        SidecarAgent.removeLeftovers(bundledArchive: tmp.url, directory: directory)

        XCTAssertFalse(FileManager.default.fileExists(atPath: support.path))
    }

    func testLeftoversKeepAnInterruptedRunsFiles() throws {
        let tmp = TempDirectory()
        let directory: URL = tmp.url.appendingPathComponent("setapp-cli/sidecar")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let job: URL = directory.appendingPathComponent("\(SidecarAgent.label).plist")
        FileManager.default.createFile(atPath: job.path, contents: Data())

        SidecarAgent.removeLeftovers(bundledArchive: tmp.url, directory: directory)

        XCTAssertTrue(FileManager.default.fileExists(atPath: job.path))
    }
}
