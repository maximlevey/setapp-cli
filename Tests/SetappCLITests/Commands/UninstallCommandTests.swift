@testable import SetappCLI
import XCTest

final class UninstallCommandTests: XCTestCase {
    // MARK: - Homebrew

    func testRecognisesHomebrewsInstall() {
        let keg: URL = .init(fileURLWithPath: "/opt/homebrew/Cellar/setapp-cli/2.4.0/bin/setapp-cli")
        XCTAssertTrue(SelfUninstaller.isInstalledWithHomebrew(keg))
    }

    func testRecognisesHomebrewsInstallThroughItsBinSymlink() throws {
        let tmp = TempDirectory()
        let executable: URL = tmp.url.appendingPathComponent("Cellar/setapp-cli/2.4.0/bin/setapp-cli")
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: executable.path, contents: Data())
        let link: URL = tmp.url.appendingPathComponent("bin/setapp-cli")
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: executable)

        XCTAssertTrue(SelfUninstaller.isInstalledWithHomebrew(link))
    }

    func testOtherInstallsAreNotHomebrews() {
        for path in [
            "/Users/me/.local/bin/setapp-cli",
            "/usr/local/bin/setapp-cli",
            "/opt/homebrew/Cellar/other-tool/1.0/bin/setapp-cli",
            "/setapp-cli"
        ] {
            XCTAssertFalse(SelfUninstaller.isInstalledWithHomebrew(URL(fileURLWithPath: path)), path)
        }
    }

    // MARK: - Removing

    func testRemovesTheExecutableAndItsFiles() throws {
        let tmp = TempDirectory()
        let executable: URL = tmp.createFile(named: "setapp-cli", content: "")
        let data: [URL] = try makeData(in: tmp)
        let command: UninstallCommand = try .parse(["--force"])

        try command.uninstall(executable: executable, dataLocations: data)

        XCTAssertFalse(FileManager.default.fileExists(atPath: executable.path))
        for location in data {
            XCTAssertFalse(FileManager.default.fileExists(atPath: location.path), location.path)
        }
    }

    func testKeepsHomebrewsExecutableForBrewToRemove() throws {
        let tmp = TempDirectory()
        let executable: URL = tmp.url.appendingPathComponent("Cellar/setapp-cli/2.4.0/bin/setapp-cli")
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: executable.path, contents: Data())
        let data: [URL] = try makeData(in: tmp)
        let command: UninstallCommand = try .parse(["--force"])

        try command.uninstall(executable: executable, dataLocations: data)

        XCTAssertTrue(FileManager.default.fileExists(atPath: executable.path))
        for location in data {
            XCTAssertFalse(FileManager.default.fileExists(atPath: location.path), location.path)
        }
    }

    func testRemovesASymlinkAndTheExecutableItPointsTo() throws {
        let tmp = TempDirectory()
        let executable: URL = tmp.createFile(named: "setapp-cli", content: "")
        let link: URL = tmp.url.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: executable)

        let removed: [URL] = try SelfUninstaller.remove(SelfUninstaller.executableLocations(link))

        XCTAssertEqual(removed.count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: executable.path))
        XCTAssertNil(try? FileManager.default.destinationOfSymbolicLink(atPath: link.path))
    }

    func testMissingLocationsAreSkipped() throws {
        let tmp = TempDirectory()
        let removed: [URL] = try SelfUninstaller.remove([tmp.url.appendingPathComponent("missing")])
        XCTAssertEqual(removed, [])
    }

    func testTakesNoAppName() {
        XCTAssertThrowsError(try UninstallCommand.parse(["Weave"]))
    }

    // MARK: - Helpers

    /// A support folder with a file in it, an unpacked agent folder and a lock file.
    private func makeData(in tmp: TempDirectory) throws -> [URL] {
        let support: URL = tmp.url.appendingPathComponent("Application Support/setapp-cli")
        try FileManager.default.createDirectory(at: support.appendingPathComponent("sidecar"), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: support.appendingPathComponent("sidecar/Setapp-146.zip").path, contents: Data())
        let agent: URL = tmp.url.appendingPathComponent("setapp-cli-agent-3.52.3")
        try FileManager.default.createDirectory(at: agent.appendingPathComponent("Setapp.app"), withIntermediateDirectories: true)
        let lock: URL = tmp.createFile(named: "setapp-cli-agent.lock", content: "")
        return [support, agent, lock]
    }
}
