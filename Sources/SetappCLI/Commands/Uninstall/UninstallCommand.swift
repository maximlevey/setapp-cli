import ArgumentParser
import Foundation

struct UninstallCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "uninstall",
        abstract: "Uninstall setapp-cli itself.",
        discussion: """
        Setapp and the apps it installed aren't changed. To remove a Setapp app, use \
        setapp-cli remove <app>.

        Asks before uninstalling unless --force is given. If Homebrew installed \
        setapp-cli, this removes setapp-cli's own files and then shows the Homebrew \
        commands that remove the rest.
        """
    )

    @OptionGroup var globals: GlobalOptions

    @Flag(name: .shortAndLong, help: "Uninstall without asking.")
    var force: Bool = false

    mutating func run() throws {
        globals.apply()
        guard let executable = Bundle.main.executableURL else {
            throw SetappError.generalError(message: "Cannot locate the setapp-cli executable.")
        }
        try uninstall(executable: executable)
    }

    /// Remove setapp-cli's files and, unless Homebrew installed it, the executable.
    func uninstall(executable: URL, dataLocations: [URL] = SelfUninstaller.dataLocations) throws {
        let homebrew: Bool = SelfUninstaller.isInstalledWithHomebrew(executable)
        guard force || Printer.confirm("uninstall") else {
            guard isatty(STDIN_FILENO) != 0 else {
                throw SetappError.generalError(message: "Not uninstalling without confirmation. Run `setapp-cli uninstall --force` to uninstall without asking.")
            }
            throw ExitCode.failure
        }

        Printer.oh1("Uninstalling \(Printer.identifier("setapp-cli"))")
        try SidecarAgent.withoutOtherCommands {
            try SelfUninstaller.remove(dataLocations)
        }
        guard homebrew else {
            try SelfUninstaller.remove(SelfUninstaller.executableLocations(executable))
            return
        }
        Printer.ohai("Caveats", [
            "setapp-cli was installed with Homebrew. To finish uninstalling it, run:",
            "  \(SelfUninstaller.brewUninstall)",
            "  \(SelfUninstaller.brewCleanup)",
            "The second command removes Homebrew's cached download of Setapp 3.52.3."
        ])
    }
}
