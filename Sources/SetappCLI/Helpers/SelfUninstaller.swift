import Foundation

/// Removes setapp-cli and the files it keeps on this Mac. Setapp and its apps aren't touched.
enum SelfUninstaller {
    /// The command that removes setapp-cli when Homebrew installed it.
    static let brewUninstall: String = "brew uninstall setapp-cli"

    /// The command that removes Homebrew's cached downloads for setapp-cli, including Setapp 3.52.3.
    ///
    /// Plain `brew cleanup` keeps the cached downloads of a formula's current version even
    /// once it's uninstalled; `--scrub` removes them.
    static let brewCleanup: String = "brew cleanup --scrub setapp-cli"

    /// Files and folders setapp-cli keeps outside its own install: its support folder, the agent
    /// unpacked to the temporary folder, and the lock file.
    static var dataLocations: [URL] {
        [
            URL.setappCLISupportDirectory,
            SidecarAgent.unpackedAgent.deletingLastPathComponent(),
            SidecarAgent.lockFile
        ]
    }

    /// Whether an executable, after following symlinks, is inside Homebrew's install of setapp-cli
    /// (`<prefix>/Cellar/setapp-cli/<version>/bin/setapp-cli`).
    static func isInstalledWithHomebrew(_ executable: URL) -> Bool {
        let components: [String] = executable.resolvingSymlinksInPath().pathComponents
        guard components.count >= 5 else {
            return false
        }
        let keg: ArraySlice<String> = components.suffix(5)
        return Array(keg.prefix(2)) == ["Cellar", "setapp-cli"] && keg.dropFirst(3).first == "bin"
    }

    /// The executable as run and, if that is a symlink, the file it points to.
    static func executableLocations(_ executable: URL) -> [URL] {
        let resolved: URL = executable.resolvingSymlinksInPath()
        return resolved.path == executable.path ? [executable] : [executable, resolved]
    }

    /// Remove each location that exists, returning the ones removed.
    @discardableResult
    static func remove(_ locations: [URL]) throws -> [URL] {
        let fileManager: FileManager = .default
        var removed: [URL] = []
        // attributesOfItem doesn't follow symlinks, so a symlink whose target is gone is still removed.
        for location in locations where (try? fileManager.attributesOfItem(atPath: location.path)) != nil {
            do {
                try fileManager.removeItem(at: location)
                removed.append(location)
            } catch {
                throw SetappError.generalError(message: "Cannot remove \(location.path): \(error.localizedDescription)")
            }
        }
        return removed
    }
}
