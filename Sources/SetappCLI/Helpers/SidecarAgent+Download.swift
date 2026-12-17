import CryptoKit
import Foundation
import Security

// MARK: - Download

extension SidecarAgent {
    /// Where to download Setapp 3.52.3, tried in order: Setapp's download server, the storage behind
    /// it, then the Wayback Machine's copy of the same file (`id_` returns the original bytes).
    static let archiveURLs: [String] = [
        "https://dl.devmate.com/com.setapp.DesktopClient/146/1778598233/Setapp-146.zip",
        "https://s3-us-west-2.amazonaws.com/dl.devmate.com/com.setapp.DesktopClient/146/1778598233/Setapp-146.zip",
        "https://web.archive.org/web/20261216223833id_/https://dl.devmate.com/com.setapp.DesktopClient/146/1778598233/Setapp-146.zip"
    ]

    /// SHA-256 of that archive. A copy from anywhere must match it.
    static let archiveSHA256: String = "1f1cf36d9f8cfca27a3f6f59b2932ad02f690f5f53216fca68080ce22dab557e"

    /// Environment variable giving another location for the archive, as a URL or a local path.
    static let archiveSourceVariable: String = "SETAPP_AGENT_SOURCE"

    /// Developer ID team that signs Setapp.
    static let teamIdentifier: String = "MEHY5QF425"

    /// The error for an agent installed with setapp-cli that is missing parts or fails Setapp's signature check.
    static let bundledAgentDamaged: SetappError = .sidecarFailed(
        message: "the agent installed with setapp-cli is damaged. Reinstall setapp-cli, for example with brew reinstall setapp-cli."
    )

    /// Where the agent sits inside the archive.
    private static let agentPathInArchive: String = "Setapp.app/Contents/Library/LaunchServices/Setapp.app"

    /// Whether the 3.52.3 agent has been downloaded.
    static var isInstalled: Bool {
        bundleVersion(at: agentBundle) == version
            && FileManager.default.isExecutableFile(atPath: agentExecutable.path)
    }

    /// Where to get the archive: only the given override, or else Setapp's own URLs in order.
    static func archiveSources(override: String?) -> [String] {
        guard let override, !override.isEmpty else {
            return archiveURLs
        }
        return [override]
    }

    /// Download Setapp 3.52.3, check that it is Setapp's, and keep its agent.
    ///
    /// An agent installed with setapp-cli is never replaced here: it belongs to the
    /// package manager that installed it, so a broken one means reinstalling setapp-cli.
    static func install() throws {
        guard bundledAgent == nil else {
            throw bundledAgentDamaged
        }
        let sources: [String] = archiveSources(override: ProcessInfo.processInfo.environment[archiveSourceVariable])
        if sources.contains(where: isURL) {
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

        let archive: URL = try fetchFirstArchive(from: sources, into: work)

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
            at: downloadedAgent.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if FileManager.default.fileExists(atPath: downloadedAgent.path) {
            try FileManager.default.removeItem(at: downloadedAgent)
        }
        try FileManager.default.moveItem(at: agent, to: downloadedAgent)
    }

    /// Fetch the archive from the first source that has a copy matching the checksum.
    private static func fetchFirstArchive(from sources: [String], into directory: URL) throws -> URL {
        var failures: [String] = []
        for source in sources {
            do {
                let archive: URL = try fetchArchive(from: source, into: directory)
                guard try sha256(of: archive) == archiveSHA256 else {
                    throw SetappError.sidecarFailed(message: "\(source) does not match the expected checksum")
                }
                return archive
            } catch let SetappError.sidecarFailed(message) {
                failures.append(message)
            }
            if source != sources.last {
                Printer.verbose("Could not use \(source); trying the next download location")
            }
        }
        var message: String = failures.joined(separator: "; ")
        if sources == archiveURLs {
            message += ". Set \(archiveSourceVariable) to another copy of Setapp-146.zip to use that instead."
        }
        throw SetappError.sidecarFailed(message: message)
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
