import Foundation

/// Formatted terminal output.
///
/// Headlines start with a coloured `==>` and a bold title, cut to the terminal's width
/// unless `--verbose` is set. Warnings and errors go to stderr with a coloured label.
/// Colour is only used on a terminal and can be turned off with `NO_COLOR` or
/// `SETAPP_NO_COLOR`, or forced with `SETAPP_COLOR`. `SETAPP_NO_EMOJI` drops emoji.
enum Printer {
    /// Whether verbose output is enabled.
    static var isVerbose: Bool = false
    /// Whether debug output is enabled.
    static var isDebug: Bool = false

    // MARK: - Headlines

    /// A blue `==>` headline, followed by any lines of body text.
    static func ohai(_ title: String, _ body: [String] = []) {
        writeOut(headline(truncated(title), color: Style.blue))
        body.forEach(writeOut)
    }

    /// A green `==>` headline for the main step of a command.
    static func oh1(_ title: String) {
        writeOut(headline(truncated(title), color: Style.green))
    }

    // MARK: - Messages

    /// Plain text on stdout.
    static func log(_ message: String) {
        writeOut(message)
    }

    /// Green text on stdout, for a step that worked.
    static func success(_ message: String) {
        writeOut(styled(message, Style.green, stream: stdoutStream))
    }

    /// Red text on stderr, for a step that failed.
    static func failure(_ message: String) {
        writeErr(styled(message, Style.red, stream: stderrStream))
    }

    /// A yellow `Warning:` label and the message, on stderr.
    static func warning(_ message: String) {
        writeErr("\(styled("Warning:", Style.yellow, stream: stderrStream)) \(message)")
    }

    /// A red `Error:` label and the message, on stderr.
    static func error(_ message: String) {
        writeErr("\(styled("Error:", Style.red, stream: stderrStream)) \(message)")
    }

    /// Plain text on stdout, only with `--verbose`.
    static func verbose(_ message: String) {
        guard isVerbose else {
            return
        }
        writeOut(message)
    }

    /// A magenta `==>` headline on stderr, only with `--debug`.
    static func debug(_ message: String) {
        guard isDebug else {
            return
        }
        let arrow: String = styled("==>", Style.magenta, stream: stderrStream)
        writeErr("\(arrow) \(styled(message, Style.bold, stream: stderrStream))")
    }

    // MARK: - Lists

    /// Names in columns across the terminal, or one per line when stdout isn't a terminal.
    static func columns(_ items: [String]) {
        guard !items.isEmpty else {
            return
        }
        Columns.lines(items, width: isTerminal(stdoutStream) ? terminalWidth : 0).forEach(writeOut)
    }

    // MARK: - Decorations

    /// A name in green: the app a step acts on.
    static func identifier(_ name: String) -> String {
        styled(name, Style.green, stream: stdoutStream)
    }

    /// A name marked as installed: bold with a green tick on a terminal, plain otherwise.
    static func installed(_ name: String) -> String {
        guard isTerminal(stdoutStream) else {
            return name
        }
        if noEmoji {
            return styled(styled("\(name) (installed)", Style.bold, stream: stdoutStream), Style.green, stream: stdoutStream)
        }
        return "\(styled(name, Style.bold, stream: stdoutStream)) \(styled("✔", Style.green, stream: stdoutStream))"
    }

    /// Text in bold.
    static func bold(_ text: String) -> String {
        styled(text, Style.bold, stream: stdoutStream)
    }

    // MARK: - Asking

    /// Ask before going on: a headline, then one key press.
    ///
    /// Returns false at once without a terminal to ask on, and when the answer is no.
    static func confirm(_ action: String) -> Bool {
        guard isTerminal(stdinStream), isTerminal(stdoutStream) else {
            return false
        }
        ohai("Do you want to proceed with the \(action)? [y/n]")
        while true {
            switch readKey()?.lowercased() {
            case "y":
                return true
            case nil, "n", "\u{1B}", "\u{03}", "\u{04}":
                return false
            default:
                writeOut("Invalid input. Please press 'y' to proceed, or 'n' to abort.")
            }
        }
    }

    // MARK: - Words

    /// "1 app", "2 apps".
    static func count(_ number: Int, _ singular: String, plural: String? = nil) -> String {
        "\(number) \(number == 1 ? singular : plural ?? "\(singular)s")"
    }

    /// A size in decimal units, with one decimal place and no trailing zero: "117MB", "1.5KB".
    static func size(_ bytes: Int64) -> String {
        var size: Double = .init(bytes)
        var unit: String = "B"
        for next in ["KB", "MB", "GB"] {
            guard (abs(size) * 10).rounded() / 10 >= 1_000 else {
                break
            }
            size /= 1_000
            unit = next
        }
        let rounded: Double = (size * 10).rounded() / 10
        return rounded.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(rounded))\(unit)"
            : String(format: "%.1f%@", rounded, unit)
    }
}

// MARK: - Terminal

extension Printer {
    /// ANSI escape sequences.
    enum Style {
        /// Bold.
        static let bold: String = "\u{1B}[1m"
        /// Red.
        static let red: String = "\u{1B}[31m"
        /// Green.
        static let green: String = "\u{1B}[32m"
        /// Yellow.
        static let yellow: String = "\u{1B}[33m"
        /// Blue.
        static let blue: String = "\u{1B}[34m"
        /// Magenta.
        static let magenta: String = "\u{1B}[35m"
        /// Back to normal.
        static let reset: String = "\u{1B}[0m"
    }

    /// File descriptor for stdin.
    private static let stdinStream: Int32 = STDIN_FILENO
    /// File descriptor for stdout.
    private static let stdoutStream: Int32 = STDOUT_FILENO
    /// File descriptor for stderr.
    private static let stderrStream: Int32 = STDERR_FILENO

    /// The environment, read once.
    private static let environment: [String: String] = ProcessInfo.processInfo.environment

    /// Whether emoji are turned off.
    private static var noEmoji: Bool {
        environment["SETAPP_NO_EMOJI"].map { !$0.isEmpty } ?? false
    }

    /// The terminal's width in columns: from the terminal, else `COLUMNS`, else 80.
    static var terminalWidth: Int {
        var size: winsize = .init()
        if ioctl(stdoutStream, TIOCGWINSZ, &size) == 0, size.ws_col > 0 {
            return Int(size.ws_col)
        }
        return environment["COLUMNS"].flatMap(Int.init) ?? 80
    }

    /// Whether a file descriptor is a terminal.
    private static func isTerminal(_ stream: Int32) -> Bool {
        isatty(stream) != 0
    }

    /// Whether to colour what is written to a stream.
    private static func usesColor(_ stream: Int32) -> Bool {
        if environment["NO_COLOR"].map({ !$0.isEmpty }) == true || environment["SETAPP_NO_COLOR"] != nil {
            return false
        }
        return environment["SETAPP_COLOR"] != nil || isTerminal(stream)
    }

    /// Text wrapped in a style, if the stream gets colour.
    private static func styled(_ text: String, _ style: String, stream: Int32) -> String {
        usesColor(stream) ? "\(style)\(text)\(Style.reset)" : text
    }

    /// `==>` in a colour, then the title in bold.
    private static func headline(_ title: String, color: String) -> String {
        "\(styled("==>", color, stream: stdoutStream)) \(styled(title, Style.bold, stream: stdoutStream))"
    }

    /// A title cut to fit the terminal, unless `--verbose` is set.
    private static func truncated(_ title: String) -> String {
        guard isTerminal(stdoutStream), !isVerbose else {
            return title
        }
        return String(title.prefix(max(terminalWidth - 4, 0)))
    }

    /// One line on stdout.
    private static func writeOut(_ line: String) {
        print(line)
    }

    /// One line on stderr, after anything already printed to stdout.
    private static func writeErr(_ line: String) {
        fflush(stdout)
        FileHandle.standardError.write(Data("\(line)\n".utf8))
    }

    /// One key press, without waiting for Return.
    private static func readKey() -> String? {
        var original: termios = .init()
        guard tcgetattr(stdinStream, &original) == 0 else {
            return readLine()
        }
        var raw: termios = original
        raw.c_lflag &= ~tcflag_t(ICANON | ECHO | ISIG)
        tcsetattr(stdinStream, TCSANOW, &raw)
        defer { tcsetattr(stdinStream, TCSANOW, &original) }

        var byte: UInt8 = 0
        guard read(stdinStream, &byte, 1) == 1 else {
            return nil
        }
        return String(UnicodeScalar(byte))
    }
}
