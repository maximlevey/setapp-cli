import Foundation

// MARK: - Locations

extension SidecarAgent {
    /// Where a package such as setapp-cli's Homebrew formula keeps Setapp 3.52.3, relative to the executable's folder.
    ///
    /// The archive stays packed: package managers rewrite and re-sign executables they
    /// install, which would break Setapp's signature on an unpacked agent.
    static let bundledArchivePath: String = "../libexec/Setapp-146.zip"

    /// Setapp 3.52.3 as installed with setapp-cli, if it came with it.
    static var bundledArchive: URL? {
        bundledArchive(nextTo: Bundle.main.executableURL)
    }

    /// Where the agent is unpacked from the archive: the temporary folder, so only the
    /// archive is kept. If macOS clears it, it is unpacked again.
    static var unpackedAgent: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("setapp-cli-agent-\(version)")
            .appendingPathComponent("Setapp.app")
    }

    /// Where the archive is kept once downloaded, for installs that don't come with it.
    static var downloadedArchive: URL {
        directory.appendingPathComponent("Setapp-146.zip")
    }

    /// The archive installed next to an executable, following symlinks such as the one Homebrew puts in its bin folder.
    static func bundledArchive(nextTo executable: URL?) -> URL? {
        guard let executable else {
            return nil
        }
        let archive: URL = executable.resolvingSymlinksInPath()
            .deletingLastPathComponent()
            .appendingPathComponent(bundledArchivePath)
            .standardizedFileURL
        return FileManager.default.fileExists(atPath: archive.path) ? archive : nil
    }

    /// Remove what a finished command no longer needs, then the folders that held it once they're empty.
    ///
    /// The lock file and unpacked agent that earlier versions kept here always go. When
    /// setapp-cli came with the archive, so does an archive downloaded earlier, so
    /// uninstalling setapp-cli leaves nothing behind. Callers hold the lock file.
    static func removeLeftovers(bundledArchive: URL? = bundledArchive, directory: URL = directory) {
        let fileManager: FileManager = .default
        try? fileManager.removeItem(at: directory.appendingPathComponent("agent.lock"))
        try? fileManager.removeItem(at: directory.appendingPathComponent(version))
        if bundledArchive != nil {
            try? fileManager.removeItem(at: directory.appendingPathComponent("Setapp-146.zip"))
        }
        // rmdir only removes empty folders, so anything another run still needs stays.
        rmdir(directory.path)
        rmdir(directory.deletingLastPathComponent().path)
    }
}
