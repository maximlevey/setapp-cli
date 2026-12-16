import ArgumentParser
import Foundation

struct DiagCommand: ParsableCommand {
    static let configuration: CommandConfiguration = .init(
        commandName: "diag",
        abstract: "Print diagnostics about the connection to Setapp as JSON."
    )

    @OptionGroup var globals: GlobalOptions

    mutating func run() throws {
        globals.apply()
        try Printer.log(XPCService.diag())
    }
}
