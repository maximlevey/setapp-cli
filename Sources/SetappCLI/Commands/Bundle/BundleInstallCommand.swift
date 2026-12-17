import ArgumentParser
import Foundation

struct BundleInstallCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "install",
        abstract: "Install all apps from the AppList."
    )

    @OptionGroup var globals: GlobalOptions

    @Option(name: .shortAndLong, help: "AppList file path (default: ~/.setapp/AppList).")
    var file: String?

    @Flag(name: .long, help: "Remove the non-Setapp version from /Applications after install.")
    var replace: Bool = false

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        let path: URL = AppListFile.resolvePath(flagValue: file)
        let names: [String] = try AppListFile.parse(at: path)

        var installed: Int = 0
        var failed: Int = 0
        for name in names {
            if Dependencies.detector.isInstalled(name) {
                Printer.log("Using \(name)")
                installed += 1
                continue
            }
            Printer.success("Installing \(name)")
            do {
                guard let appInfo = try Dependencies.lookup.getAppByName(name) else {
                    throw SetappError.appNotFound(name: name)
                }
                let replacePath: URL? = replace ? Dependencies.detector.findNonSetappApp(named: appInfo.name) : nil
                try Dependencies.installer.install(appID: appInfo.identifier)
                if let path = replacePath, FileManager.default.fileExists(atPath: path.path) {
                    Printer.ohai("Removing App '\(path.path)'")
                    try? FileManager.default.removeItem(at: path)
                }
                installed += 1
            } catch {
                Printer.error(error.localizedDescription)
                Printer.failure("Installing \(name) has failed!")
                failed += 1
            }
        }

        guard failed == 0 else {
            Printer.failure("`setapp-cli bundle` failed! \(Printer.count(failed, "AppList app")) failed to install")
            throw ExitCode.failure
        }
        Printer.success("`setapp-cli bundle` complete! \(Printer.count(installed, "AppList app")) now installed.")
    }
}
