import Foundation

/// Loads, starts and unloads the current user's launchd jobs with launchctl.
enum Launchd {
    /// Path to launchctl.
    private static let launchctl: String = "/bin/launchctl"

    /// The status launchctl exits with when a job isn't loaded ("No such process").
    private static let notLoadedStatus: Int32 = 3

    /// How often to check a condition while waiting.
    private static let pollInterval: TimeInterval = 0.1

    /// The current user's GUI domain, for example `gui/501`.
    static var domain: String {
        "gui/\(getuid())"
    }

    /// Load the job defined by a property list.
    static func bootstrap(plist: URL) throws {
        let result: Subprocess.Result = try Subprocess.run(launchctl, ["bootstrap", domain, plist.path])
        guard result.status == 0 else {
            throw SetappError.sidecarFailed(message: "cannot load \(plist.path): \(result.output.trimmed)")
        }
    }

    /// Unload a job. Returns false, and does nothing, if the job wasn't loaded.
    @discardableResult
    static func bootout(label: String) throws -> Bool {
        let result: Subprocess.Result = try Subprocess.run(launchctl, ["bootout", "\(domain)/\(label)"])
        if result.status == 0 {
            return true
        }
        guard result.status != notLoadedStatus, state(label: label) != nil else {
            return false
        }
        throw SetappError.sidecarFailed(message: "cannot unload \(label): \(result.output.trimmed)")
    }

    /// Start a loaded job now, rather than when a client first connects.
    static func kickstart(label: String) throws {
        let result: Subprocess.Result = try Subprocess.run(launchctl, ["kickstart", "\(domain)/\(label)"])
        guard result.status == 0 else {
            throw SetappError.sidecarFailed(message: "cannot start \(label): \(result.output.trimmed)")
        }
    }

    /// The state launchd reports for a job, such as "running", or nil if the job isn't loaded.
    static func state(label: String) -> String? {
        guard
            let result = try? Subprocess.run(launchctl, ["print", "\(domain)/\(label)"]),
            result.status == 0
        else {
            return nil
        }
        return parseState(result.output) ?? "unknown"
    }

    /// Read a job's state from `launchctl print` output.
    ///
    /// Only the job's own `state` line counts. Nested blocks, such as each
    /// Mach service endpoint, have state lines of their own.
    static func parseState(_ output: String) -> String? {
        let prefix: String = "\tstate = "
        return output
            .split(separator: "\n", omittingEmptySubsequences: false)
            .first { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)).trimmed }
    }

    /// Wait until a condition holds. Returns false if it still doesn't after the timeout.
    static func wait(timeout: TimeInterval, until condition: () -> Bool) -> Bool {
        let deadline: Date = .init(timeIntervalSinceNow: timeout)
        while !condition() {
            guard Date() < deadline else {
                return false
            }
            Thread.sleep(forTimeInterval: pollInterval)
        }
        return true
    }
}

private extension String {
    /// The string without leading or trailing whitespace and newlines.
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
