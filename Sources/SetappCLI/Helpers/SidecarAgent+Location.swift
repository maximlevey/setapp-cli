import Foundation

// MARK: - Locations

extension SidecarAgent {
    /// Where a package such as setapp-cli's Homebrew formula installs the agent, relative to the executable's folder.
    static let bundledAgentPath: String = "../libexec/sidecar/\(version)/Setapp.app"

    /// The 3.52.3 agent installed with setapp-cli, if it came with one.
    static var bundledAgent: URL? {
        bundledAgent(nextTo: Bundle.main.executableURL)
    }

    /// The 3.52.3 agent once downloaded, for installs that don't come with one.
    static var downloadedAgent: URL {
        directory.appendingPathComponent(version).appendingPathComponent("Setapp.app")
    }

    /// The agent installed next to an executable, following symlinks such as the one Homebrew puts in its bin folder.
    static func bundledAgent(nextTo executable: URL?) -> URL? {
        guard let executable else {
            return nil
        }
        let agent: URL = executable.resolvingSymlinksInPath()
            .deletingLastPathComponent()
            .appendingPathComponent(bundledAgentPath)
            .standardizedFileURL
        return FileManager.default.directoryExists(at: agent.path) ? agent : nil
    }

    /// Remove what a finished command no longer needs, then the folders that held it once they're empty.
    ///
    /// The lock file from earlier versions always goes. With an agent installed alongside
    /// setapp-cli, so does a copy downloaded earlier, so uninstalling setapp-cli leaves
    /// nothing behind. Callers hold the lock file.
    static func removeLeftovers(bundledAgent: URL? = bundledAgent, directory: URL = directory) {
        let fileManager: FileManager = .default
        try? fileManager.removeItem(at: directory.appendingPathComponent("agent.lock"))
        if bundledAgent != nil {
            try? fileManager.removeItem(at: directory.appendingPathComponent(version))
        }
        // rmdir only removes empty folders, so anything another run still needs stays.
        rmdir(directory.path)
        rmdir(directory.deletingLastPathComponent().path)
    }
}
