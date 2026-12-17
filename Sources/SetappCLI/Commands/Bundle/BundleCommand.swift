import ArgumentParser

struct BundleCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "bundle",
        abstract: "Save and restore your Setapp apps with an AppList.",
        discussion: """
        An AppList is a plain-text list of app names, one per line, like a
        Homebrew Brewfile.
        Use 'bundle dump' on one Mac, then 'bundle install' on another
        to replicate your Setapp app setup.

        Default AppList path: ~/.setapp/AppList
        """,
        subcommands: [
            BundleInstallCommand.self,
            BundleDumpCommand.self,
            BundleListCommand.self,
            BundleCheckCommand.self,
            BundleCleanupCommand.self,
            BundleEditCommand.self
        ]
    )
}
