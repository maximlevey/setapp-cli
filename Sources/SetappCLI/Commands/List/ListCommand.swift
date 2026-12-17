import ArgumentParser
import Foundation

struct ListCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "list",
        abstract: "List all installed Setapp apps."
    )

    @OptionGroup var globals: GlobalOptions

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        Printer.debug("Querying available apps from the database")
        let apps: [SetappApp] = try Dependencies.lookup.getAvailableApps()
        Printer.debug("Found \(Printer.count(apps.count, "app")) in the database")
        Printer.columns(apps.map(\.name).filter(Dependencies.detector.isInstalled))
    }
}
