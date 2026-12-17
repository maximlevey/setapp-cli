import ArgumentParser
import Foundation

struct BundleCleanupCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "cleanup",
        abstract: "Uninstall all Setapp apps not present in the AppList."
    )

    @OptionGroup var globals: GlobalOptions

    @Option(name: .shortAndLong, help: "AppList file path (default: ~/.setapp/AppList).")
    var file: String?

    @Flag(name: .long, help: "Uninstall the apps. Without it, only list what would be uninstalled.")
    var force: Bool = false

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        let path: URL = AppListFile.resolvePath(flagValue: file)
        let names: [String] = try AppListFile.parse(at: path)
        let bundleSet: Set<String> = Set(names.map { $0.lowercased() })

        let installed: [String] = Dependencies.detector.installedAppNames()
        let extras: [String] = installed.filter { !bundleSet.contains($0.lowercased()) }

        guard !extras.isEmpty else {
            return
        }

        guard force else {
            Printer.log("Would uninstall apps:")
            Printer.columns(extras)
            Printer.log("Run `setapp-cli bundle cleanup --force` to make these changes.")
            return
        }

        var uninstalled: Int = 0
        for name in extras {
            do {
                guard let appInfo = try Dependencies.lookup.getAppByName(name) else {
                    throw SetappError.appNotFound(name: name)
                }
                Printer.oh1("Uninstalling \(Printer.identifier(appInfo.name))")
                try Dependencies.installer.uninstall(appID: appInfo.identifier)
                uninstalled += 1
            } catch {
                Printer.error(error.localizedDescription)
            }
        }
        Printer.log("Uninstalled \(Printer.count(uninstalled, "app"))")
    }
}
