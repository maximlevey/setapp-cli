import ArgumentParser
import Foundation

struct GlobalOptions: ParsableArguments {
    @Flag(name: .shortAndLong, help: "Enable verbose output.")
    var verbose: Bool = false

    @Flag(name: .shortAndLong, help: "Enable debug output (or set SETAPP_DEBUG=1).")
    var debug: Bool = false

    @Option(name: .long, help: "Location of Setapp.app, if not found automatically (or set SETAPP_APP_PATH).")
    var setappPath: String?

    /// Apply these options to the global Printer and SetappEnvironment state.
    func apply() {
        SetappEnvironment.appPathOverride = setappPath
        Printer.isVerbose = verbose
        Printer.isDebug = debug || ProcessInfo.processInfo.environment["SETAPP_DEBUG"] == "1"
    }
}
