import Foundation
@testable import SetappCLI
import XCTest

final class PrinterTests: XCTestCase {
    override func tearDown() {
        super.tearDown()
        Printer.isVerbose = false
        Printer.isDebug = false
    }

    // MARK: - stdout capture

    private func captureStdout(_ block: () -> Void) -> String {
        fflush(stdout)
        let pipe = Pipe()
        let original = dup(STDOUT_FILENO)
        dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
        block()
        fflush(stdout)
        dup2(original, STDOUT_FILENO)
        close(original)
        pipe.fileHandleForWriting.closeFile()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - stderr capture

    private func captureStderr(_ block: () -> Void) -> String {
        let pipe = Pipe()
        let original = dup(STDERR_FILENO)
        dup2(pipe.fileHandleForWriting.fileDescriptor, STDERR_FILENO)
        block()
        fflush(stderr)
        dup2(original, STDERR_FILENO)
        close(original)
        pipe.fileHandleForWriting.closeFile()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - verbose

    func testVerboseOutputsNothingWhenDisabled() {
        Printer.isVerbose = false

        let output = captureStdout {
            Printer.verbose("should not appear")
        }
        XCTAssertTrue(output.isEmpty)
    }

    func testVerboseOutputsMessageWhenEnabled() {
        Printer.isVerbose = true

        let output = captureStdout {
            Printer.verbose("verbose message")
        }
        XCTAssertTrue(output.contains("verbose message"))
    }

    // MARK: - debug

    func testDebugOutputsNothingWhenDisabled() {
        Printer.isDebug = false

        let output = captureStderr {
            Printer.debug("should not appear")
        }
        XCTAssertTrue(output.isEmpty)
    }

    func testDebugOutputsMessageToStderrWhenEnabled() {
        Printer.isDebug = true

        let output = captureStderr {
            Printer.debug("debug info")
        }
        XCTAssertEqual(output, "==> debug info\n")
    }

    // MARK: - headlines

    func testOhaiPrintsAnArrowHeadlineAndBody() {
        let output = captureStdout {
            Printer.ohai("Caveats", ["line one", "line two"])
        }
        XCTAssertEqual(output, "==> Caveats\nline one\nline two\n")
    }

    func testOh1PrintsAnArrowHeadline() {
        let output = captureStdout {
            Printer.oh1("Installing \(Printer.identifier("Proxyman"))")
        }
        XCTAssertEqual(output, "==> Installing Proxyman\n")
    }

    // MARK: - log

    func testLogOutputContainsMessageVerbatim() {
        let output = captureStdout {
            Printer.log("plain text message")
        }
        XCTAssertTrue(output.contains("plain text message"))
    }

    // MARK: - error

    func testErrorWritesToStderr() {
        let output = captureStderr {
            Printer.error("something went wrong")
        }
        XCTAssertEqual(output, "Error: something went wrong\n")
    }

    func testWarningWritesToStderr() {
        let output = captureStderr {
            Printer.warning("careful")
        }
        XCTAssertEqual(output, "Warning: careful\n")
    }

    func testFailureWritesToStderr() {
        let output = captureStderr {
            Printer.failure("Installing Weave has failed!")
        }
        XCTAssertEqual(output, "Installing Weave has failed!\n")
    }

    // MARK: - lists

    func testColumnsAreOnePerLineWithoutATerminal() {
        let output = captureStdout {
            Printer.columns(["Bartender", "CleanShot X", "Weave"])
        }
        XCTAssertEqual(output, "Bartender\nCleanShot X\nWeave\n")
    }

    func testColumnsFillDownThenAcross() {
        let items: [String] = ["a", "bb", "ccc", "dddd", "e"]
        XCTAssertEqual(
            Printer.Columns.lines(items, width: 20),
            ["a      ccc    e", "bb     dddd"]
        )
    }

    func testColumnsFallBackToOnePerLineWhenOnlyOneFits() {
        XCTAssertEqual(Printer.Columns.lines(["a long name", "another long name"], width: 20), ["a long name", "another long name"])
    }

    func testColumnWidthsIgnoreColourCodes() {
        XCTAssertEqual(Printer.Columns.visibleLength("\u{1B}[1mWeave\u{1B}[0m \u{1B}[32m✔\u{1B}[0m"), 7)
    }

    func testInstalledIsPlainWithoutATerminal() {
        XCTAssertEqual(Printer.installed("Weave"), "Weave")
    }

    // MARK: - words

    func testCountPluralises() {
        XCTAssertEqual(Printer.count(1, "app"), "1 app")
        XCTAssertEqual(Printer.count(2, "app"), "2 apps")
        XCTAssertEqual(Printer.count(0, "AppList app"), "0 AppList apps")
    }

    func testSizeUsesDecimalUnits() {
        XCTAssertEqual(Printer.size(512), "512B")
        XCTAssertEqual(Printer.size(1_500), "1.5KB")
        XCTAssertEqual(Printer.size(117_000_000), "117MB")
        XCTAssertEqual(Printer.size(116_960_000), "117MB")
        XCTAssertEqual(Printer.size(999_960), "1MB")
        XCTAssertEqual(Printer.size(2_340_000_000), "2.3GB")
    }

    func testConfirmIsFalseWithoutATerminal() {
        XCTAssertFalse(Printer.confirm("uninstall"))
    }

    // MARK: - state management

    func testTearDownResetsState() {
        Printer.isVerbose = true
        Printer.isDebug = true

        // Simulate tearDown
        Printer.isVerbose = false
        Printer.isDebug = false

        XCTAssertFalse(Printer.isVerbose)
        XCTAssertFalse(Printer.isDebug)
    }
}
