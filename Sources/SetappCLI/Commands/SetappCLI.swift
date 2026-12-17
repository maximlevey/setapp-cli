import ArgumentParser
import Foundation

@main
struct SetappCLI: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "setapp-cli",
        abstract: "Install and manage Setapp apps from the command line.",
        discussion: """
        Common usage:
            setapp-cli install <app>         Install a single app
            setapp-cli search <query>        Search the Setapp catalogue
            setapp-cli list                  List installed apps
            setapp-cli bundle dump           Save installed apps to a AppList file
            setapp-cli bundle install        Install all apps from a AppList file
            setapp-cli check                 Find apps available via Setapp
            setapp-cli uninstall             Remove setapp-cli itself
        """,
        version: "2.3.0",
        subcommands: [
            InstallCommand.self,
            RemoveCommand.self,
            ReinstallCommand.self,
            ListCommand.self,
            SearchCommand.self,
            CheckCommand.self,
            BundleCommand.self,
            DiagCommand.self,
            UninstallCommand.self
        ]
    )

    /// Parse first so help and argument errors work without loading Setapp frameworks.
    ///
    /// Setapp's own agent is always put back before exiting, in case the agent
    /// from an earlier Setapp stood in for it. See ``SidecarAgent``.
    static func main() {
        do {
            var command: ParsableCommand = try parseAsRoot()
            try FrameworkEnvironment.prepare(frameworkPath: XPCService.frameworkPath)
            SidecarAgent.recover()
            try command.run()
            SidecarAgent.deactivate()
        } catch let error as SetappError {
            // A red "Error:" label on stderr, without the usage text ArgumentParser adds.
            SidecarAgent.deactivate()
            Printer.error(error.description)
            exit(withError: ExitCode.failure)
        } catch {
            SidecarAgent.deactivate()
            exit(withError: error)
        }
    }
}
