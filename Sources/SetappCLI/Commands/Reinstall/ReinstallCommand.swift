import ArgumentParser
import Foundation

struct ReinstallCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "reinstall",
        abstract: "Uninstall and then reinstall a Setapp app."
    )

    @OptionGroup var globals: GlobalOptions

    @Argument(help: "Name of the app to reinstall.")
    var app: String

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        guard let appInfo = try Dependencies.lookup.getAppByName(app) else {
            throw SetappError.appNotFound(name: app)
        }

        if Dependencies.detector.isInstalled(appInfo.name) {
            Printer.oh1("Uninstalling \(Printer.identifier(appInfo.name))")
            try Dependencies.installer.uninstall(appID: appInfo.identifier)
        }
        Printer.oh1("Installing \(Printer.identifier(appInfo.name))")
        try Dependencies.installer.install(appID: appInfo.identifier)
        Printer.log("\(appInfo.name) was successfully installed!")
    }
}
