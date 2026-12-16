import Foundation

/// Runs command-line tools and captures their output.
enum Subprocess {
    /// The outcome of running a tool.
    struct Result {
        /// The tool's exit status.
        let status: Int32
        /// Everything the tool wrote to stdout and stderr.
        let output: String
    }

    /// Run a tool and wait for it to exit.
    @discardableResult
    static func run(_ executable: String, _ arguments: [String]) throws -> Result {
        let process: Process = .init()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let pipe: Pipe = .init()
        process.standardOutput = pipe
        process.standardError = pipe

        Printer.debug("Running \(executable) \(arguments.joined(separator: " "))")
        try process.run()
        let data: Data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return Result(status: process.terminationStatus, output: String(bytes: data, encoding: .utf8) ?? "")
    }
}
