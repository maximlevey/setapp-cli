import ArgumentParser
import Foundation

struct BundleCheckCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "check",
        abstract: "Check that all AppList apps are installed (exit 1 if any missing)."
    )

    /// The Setapp apps directories, then the general ones.
    static let defaultSearchDirectories: [URL] = URL.setappAppsDirectories + [
        URL(fileURLWithPath: "/Applications"),
        URL.homeDirectory.appendingPathComponent("Applications")
    ]

    @OptionGroup var globals: GlobalOptions

    @Option(name: .shortAndLong, help: "AppList file path (default: ~/.setapp/AppList).")
    var file: String?

    @Option(name: .shortAndLong, help: "Directory to check for installed apps (default: the Setapp and main Applications folders).")
    var path: String?

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        let listPath: URL = AppListFile.resolvePath(flagValue: file)
        let names: [String] = try AppListFile.parse(at: listPath)
        let missing: [String] = names.filter { !isInstalled($0) }

        if missing.isEmpty {
            Printer.log("All AppList apps are installed.")
            return
        }

        Printer.warning("\(missing.count) app(s) from AppList are not installed:")
        for name in missing {
            Printer.log(name)
        }
        throw ExitCode(1)
    }

    /// Returns true if `name.app` exists in the search path(s) (case-insensitive).
    private func isInstalled(_ name: String) -> Bool {
        let dirs: [URL] = if let path {
            [URL(fileURLWithPath: (path as NSString).expandingTildeInPath)]
        } else {
            Self.defaultSearchDirectories
        }
        return SetappDetector.isInstalled(name, appsDirs: dirs)
    }
}
