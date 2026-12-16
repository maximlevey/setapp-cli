import CryptoKit
import Foundation
import Security

// MARK: - Download

extension SidecarAgent {
    /// Setapp 3.52.3 on Setapp's own download server.
    static let archiveURL: String = "https://dl.devmate.com/com.setapp.DesktopClient/146/1778598233/Setapp-146.zip"

    /// SHA-256 of that archive. A copy from anywhere else must match it.
    static let archiveSHA256: String = "1f1cf36d9f8cfca27a3f6f59b2932ad02f690f5f53216fca68080ce22dab557e"

    /// Environment variable giving another location for the archive, as a URL or a local path.
    static let archiveSourceVariable: String = "SETAPP_AGENT_SOURCE"

    /// Developer ID team that signs Setapp.
    static let teamIdentifier: String = "MEHY5QF425"

    /// Where the agent sits inside the archive.
    private static let agentPathInArchive: String = "Setapp.app/Contents/Library/LaunchServices/Setapp.app"

    /// Whether the 3.52.3 agent has been downloaded.
    static var isInstalled: Bool {
        bundleVersion(at: agentBundle) == version
            && FileManager.default.isExecutableFile(atPath: agentExecutable.path)
    }

    /// Download Setapp 3.52.3, check that it is Setapp's, and keep its agent.
    static func install() throws {
        let override: String? = ProcessInfo.processInfo.environment[archiveSourceVariable]
        let source: String = override.flatMap { $0.isEmpty ? nil : $0 } ?? archiveURL
        if isURL(source) {
            Printer.info("Downloading the agent from Setapp \(version) (about 110 MB, only needed once)")
        } else {
            Printer.info("Unpacking the agent from Setapp \(version)")
        }

        // Work next to the agent's final location, so moving it into place is a rename.
        // Anything left here was interrupted, and is safe to discard: callers hold the lock file.
        let work: URL = directory.appendingPathComponent("download")
        try? FileManager.default.removeItem(at: work)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let archive: URL = try fetchArchive(from: source, into: work)
        guard try sha256(of: archive) == archiveSHA256 else {
            throw SetappError.sidecarFailed(message: "\(source) does not match the expected checksum")
        }

        // The checksum and Setapp's signature are checked instead of quarantine, so a
        // copy downloaded with a browser doesn't leave the agent quarantined.
        let extracted: URL = work.appendingPathComponent("extracted")
        let unzip: Subprocess.Result = try Subprocess.run(
            "/usr/bin/ditto",
            ["-x", "-k", "--noqtn", archive.path, extracted.path]
        )
        guard unzip.status == 0 else {
            throw SetappError.sidecarFailed(message: "cannot unpack \(archive.lastPathComponent): \(unzip.output)")
        }

        let agent: URL = extracted.appendingPathComponent(agentPathInArchive)
        try verifySignature(of: agent)
        guard bundleVersion(at: agent) == version else {
            throw SetappError.sidecarFailed(message: "the archive does not contain the agent from Setapp \(version)")
        }

        try FileManager.default.createDirectory(
            at: agentBundle.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if FileManager.default.fileExists(atPath: agentBundle.path) {
            try FileManager.default.removeItem(at: agentBundle)
        }
        try FileManager.default.moveItem(at: agent, to: agentBundle)
    }

    /// Hex SHA-256 of a file, read in chunks.
    static func sha256(of url: URL) throws -> String {
        let handle: FileHandle = try .init(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher: SHA256 = .init()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Throw unless the bundle is intact and signed with Setapp's Developer ID.
    static func verifySignature(of bundle: URL, teamIdentifier: String = teamIdentifier) throws {
        let failure: SetappError = .sidecarFailed(message: "\(bundle.lastPathComponent) is not signed by Setapp")

        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &code) == errSecSuccess, let code else {
            throw failure
        }

        let text: String = "anchor apple generic and certificate leaf[subject.OU] = \"\(teamIdentifier)\""
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess else {
            throw failure
        }

        let flags: SecCSFlags = .init(
            rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode
        )
        guard SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else {
            throw failure
        }
    }

    /// The archive at a local path, or downloaded from a URL into a directory.
    private static func fetchArchive(from source: String, into directory: URL) throws -> URL {
        guard isURL(source) else {
            let url: URL = .init(fileURLWithPath: (source as NSString).expandingTildeInPath)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw SetappError.sidecarFailed(message: "no such file: \(url.path)")
            }
            return url
        }

        // Show curl's progress bar on a terminal; the download takes a while on slower connections.
        let showsProgress: Bool = isatty(STDERR_FILENO) != 0
        let archive: URL = directory.appendingPathComponent("Setapp.zip")
        let download: Subprocess.Result = try Subprocess.run(
            "/usr/bin/curl",
            [
                "--fail", "--location", showsProgress ? "--progress-bar" : "--silent", "--show-error",
                "--retry", "2", "--output", archive.path, source
            ],
            showingProgress: showsProgress
        )
        guard download.status == 0 else {
            let detail: String = download.output.trimmingCharacters(in: .whitespacesAndNewlines)
            throw SetappError.sidecarFailed(message: "cannot download \(source)" + (detail.isEmpty ? "" : ": \(detail)"))
        }
        return archive
    }

    /// Whether a source is a web address rather than a local path.
    private static func isURL(_ source: String) -> Bool {
        source.hasPrefix("https://") || source.hasPrefix("http://")
    }

    /// CFBundleShortVersionString of an app bundle.
    private static func bundleVersion(at bundle: URL) -> String? {
        let plist: URL = bundle.appendingPathComponent("Contents/Info.plist")
        guard
            let data = FileManager.default.contents(atPath: plist.path),
            let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else {
            return nil
        }
        return info["CFBundleShortVersionString"] as? String
    }
}
