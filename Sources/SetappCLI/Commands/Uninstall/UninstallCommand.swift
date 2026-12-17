import ArgumentParser
import Foundation

struct UninstallCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "uninstall",
        abstract: "Remove setapp-cli itself and the files it keeps on this Mac.",
        discussion: """
        Setapp and the apps it installed aren't changed. To remove a Setapp app, use \
        setapp-cli remove <app>.

        If Homebrew installed setapp-cli, this removes setapp-cli's own files and then \
        shows the Homebrew commands that remove the rest.
        """
    )

    @OptionGroup var globals: GlobalOptions

    @Flag(name: .shortAndLong, help: "Don't ask for confirmation.")
    var yes: Bool = false

    mutating func run() throws {
        globals.apply()
        guard let executable = Bundle.main.executableURL else {
            throw SetappError.generalError(message: "Cannot locate the setapp-cli executable")
        }
        try uninstall(executable: executable)
    }

    /// Remove setapp-cli's files and, unless Homebrew installed it, the executable.
    func uninstall(executable: URL, dataLocations: [URL] = SelfUninstaller.dataLocations) throws {
        let homebrew: Bool = SelfUninstaller.isInstalledWithHomebrew(executable)
        guard yes || isatty(STDIN_FILENO) != 0 else {
            throw SetappError.generalError(message: "Run setapp-cli uninstall --yes to uninstall without a terminal to confirm on.")
        }
        guard yes || confirmed() else {
            Printer.log("Nothing removed.")
            return
        }

        Printer.info("Uninstalling setapp-cli")
        var removed: [URL] = []
        try SidecarAgent.withoutOtherCommands {
            removed = try SelfUninstaller.remove(dataLocations)
        }
        if !homebrew {
            removed += try SelfUninstaller.remove(SelfUninstaller.executableLocations(executable))
        }
        for location in removed {
            Printer.verbose("Removed \(location.path)")
        }

        guard homebrew else {
            Printer.log("setapp-cli uninstalled. Setapp and its apps are unchanged.")
            return
        }
        Printer.log("setapp-cli's files are removed. Setapp and its apps are unchanged.")
        Printer.info("setapp-cli was installed with Homebrew. To finish, run:")
        Printer.log("  \(SelfUninstaller.brewUninstall)")
        Printer.log("  \(SelfUninstaller.brewCleanup)")
        Printer.log("The second command removes Homebrew's cached download of Setapp 3.52.3 (about 110 MB).")
    }

    /// Ask on the terminal.
    private func confirmed() -> Bool {
        print("Remove setapp-cli and the files it keeps on this Mac? Setapp and its apps aren't changed. [y/N] ", terminator: "")
        fflush(stdout)
        let answer: String = readLine()?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        return answer == "y" || answer == "yes"
    }
}
