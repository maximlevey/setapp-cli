import ArgumentParser
import Foundation

struct BundleCheckCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "check",
        abstract: "Check if all apps in the AppList are installed."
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

        guard !missing.isEmpty else {
            Printer.log("The AppList's apps are all installed.")
            return
        }

        Printer.failure("setapp-cli bundle can't satisfy your AppList's apps.")
        if Printer.isVerbose {
            for name in missing {
                Printer.failure("→ App \(name) needs to be installed.")
            }
        } else {
            Printer.failure("Run `setapp-cli bundle check --verbose` to list missing apps.")
        }
        Printer.failure("Satisfy missing apps with `setapp-cli bundle install`.")
        throw ExitCode.failure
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
