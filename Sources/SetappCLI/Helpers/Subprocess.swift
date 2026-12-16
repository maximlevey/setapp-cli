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
    ///
    /// With `showingProgress`, the tool writes stderr to the terminal, for a
    /// progress bar, and only stdout is captured.
    @discardableResult
    static func run(_ executable: String, _ arguments: [String], showingProgress: Bool = false) throws -> Result {
        let process: Process = .init()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let pipe: Pipe = .init()
        process.standardOutput = pipe
        process.standardError = showingProgress ? FileHandle.standardError : pipe

        Printer.debug("Running \(executable) \(arguments.joined(separator: " "))")
        try process.run()
        let data: Data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return Result(status: process.terminationStatus, output: String(bytes: data, encoding: .utf8) ?? "")
    }
}
