import ArgumentParser
import Foundation

struct InstallCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "install",
        abstract: "Install a Setapp app."
    )

    @OptionGroup var globals: GlobalOptions

    @Argument(help: "Name of the app to install (e.g. \"Proxyman\").")
    var app: String

    @Flag(name: .long, help: "Remove the non-Setapp version from /Applications after install.")
    var replace: Bool = false

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        if Dependencies.detector.isInstalled(app) {
            Printer.warning(["\(app) is already installed.", "To reinstall \(app), run:", "  setapp-cli reinstall \(app)"]
                .joined(separator: "\n"))
            return
        }

        guard let appInfo = try Dependencies.lookup.getAppByName(app) else {
            throw SetappError.appNotFound(name: app)
        }

        let replacePath: URL? = replace ? Dependencies.detector.findNonSetappApp(named: appInfo.name) : nil
        Printer.oh1("Installing \(Printer.identifier(appInfo.name))")
        try Dependencies.installer.install(appID: appInfo.identifier)
        if let path = replacePath, FileManager.default.fileExists(atPath: path.path) {
            Printer.ohai("Removing App '\(path.path)'")
            try? FileManager.default.removeItem(at: path)
        }
        Printer.log("\(appInfo.name) was successfully installed!")
    }
}
