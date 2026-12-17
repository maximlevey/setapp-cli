import ArgumentParser
import Foundation

/// Setapp catalogue category filter values.
enum AppCategory: String, ExpressibleByArgument, CaseIterable {
    /// Developer tools.
    case develop
    /// Productivity and system utilities.
    case optimize
    /// Work and office tools.
    case work
    /// Creative tools.
    case create
    /// AI-powered apps.
    case ai // swiftlint:disable:this identifier_name

    /// The matching ZSETAPPCATEGORY.ZNAME value in the Setapp database.
    var dbName: String {
        switch self {
        case .develop:
            "Develop"
        case .optimize:
            "Optimize"
        case .work:
            "Work"
        case .create:
            "Create"
        case .ai:
            "Solve with AI+"
        }
    }
}

struct SearchCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "search",
        abstract: "Search the Setapp catalogue for text."
    )

    @OptionGroup var globals: GlobalOptions

    /// The search query matched against app name, tagline, and keywords.
    @Argument(help: "Search term.")
    var query: String

    /// Restrict results to a single category.
    @Option(name: .long, help: "Filter by category: \(AppCategory.allCases.map(\.rawValue).joined(separator: ", ")).")
    var category: AppCategory?

    /// Show each app's tagline.
    @Flag(name: .long, help: "Show each app's tagline.")
    var desc: Bool = false

    /// Hide apps that are already installed.
    @Flag(name: .long, help: "Show only apps that are not installed.")
    var notInstalled: Bool = false

    mutating func run() throws {
        globals.apply()
        try Dependencies.verifyEnvironment()

        let results: [SetappApp] = try Dependencies.lookup.searchApps(
            query: query,
            category: category?.dbName
        )

        let installedNames: Set<String> = Set(
            results.compactMap { Dependencies.detector.isInstalled($0.name) ? $0.name : nil }
        )

        let filtered: [SetappApp] = notInstalled
            ? results.filter { !installedNames.contains($0.name) }
            : results

        guard !filtered.isEmpty else {
            throw SetappError.generalError(message: "No apps found for \"\(query)\".")
        }

        let interactive: Bool = isatty(STDOUT_FILENO) != 0
        if interactive {
            Printer.ohai("Apps")
        }
        if desc {
            for app in filtered {
                let name: String = installedNames.contains(app.name) ? Printer.installed(app.name) : Printer.bold(app.name)
                Printer.log(app.tagline.map { "\(name): \($0)" } ?? name)
            }
            return
        }
        Printer.columns(filtered.map { installedNames.contains($0.name) ? Printer.installed($0.name) : $0.name })
    }
}
