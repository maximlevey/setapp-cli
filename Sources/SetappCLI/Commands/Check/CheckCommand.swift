import ArgumentParser
import Foundation

struct CheckCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "check",
        abstract: "List apps you have that Setapp also offers."
    )

    @OptionGroup var globals: GlobalOptions

    @Flag(name: .shortAndLong, help: "Install each found app via Setapp.")
    var install: Bool = false

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        let scanDirs: [URL] = [
            URL(fileURLWithPath: "/Applications"),
            URL.homeDirectory.appendingPathComponent("Applications")
        ]

        let available: [SetappApp] = try Dependencies.lookup.getAvailableApps()
        let byBundleID: [String: SetappApp] = Dictionary(
            available.map { ($0.bundleIdentifier.replacingOccurrences(of: "-setapp", with: ""), $0) }
        ) { first, _ in first }

        var found: [SetappApp] = []
        for dir in scanDirs {
            guard
                FileManager.default.directoryExists(at: dir.path),
                let contents = try? FileManager.default.contentsOfDirectory(
                    at: dir, includingPropertiesForKeys: nil
                ) else { continue }

            for appURL in contents where appURL.pathExtension == "app" {
                if
                    let bundleID = Dependencies.detector.readBundleID(at: appURL),
                    let match = byBundleID[bundleID],
                    !Dependencies.detector.isInstalled(match.name) {
                    found.append(match)
                }
            }
        }

        guard !found.isEmpty else {
            Printer.verbose("None of the apps in /Applications or ~/Applications are available via Setapp.")
            return
        }

        if isatty(STDOUT_FILENO) != 0 {
            Printer.ohai("Available via Setapp")
        }
        Printer.columns(found.map(\.name))

        guard install else {
            return
        }
        for app in found {
            Printer.oh1("Installing \(Printer.identifier(app.name))")
            try Dependencies.installer.install(appID: app.identifier)
            Printer.log("\(app.name) was successfully installed!")
        }
    }
}
