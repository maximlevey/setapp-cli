import ArgumentParser
import Foundation

struct BundleDumpCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "dump",
        abstract: "Write all installed Setapp apps into the AppList."
    )

    @OptionGroup var globals: GlobalOptions

    @Option(name: .shortAndLong, help: "AppList file path (default: ~/.setapp/AppList).")
    var file: String?

    @Flag(name: .shortAndLong, help: "Print app names to stdout instead of writing a file.")
    var list: Bool = false

    @Flag(name: .long, help: "Overwrite an existing AppList.")
    var force: Bool = false

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        let installed: [String] = try AppListFile.fetchInstalledNames()
        if installed.isEmpty {
            return
        }

        if list {
            for name in installed {
                Printer.log(name)
            }
            return
        }

        let path: URL = AppListFile.resolvePath(flagValue: file)
        guard force || !FileManager.default.fileExists(atPath: path.path) else {
            throw SetappError.generalError(message: "An AppList already exists at \(path.path). Use `--force` to overwrite.")
        }
        try AppListFile.write(names: installed, to: path)
    }
}
