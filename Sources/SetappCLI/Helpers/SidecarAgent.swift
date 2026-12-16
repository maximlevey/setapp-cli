import CBridge
import Foundation

/// Runs the agent from Setapp 3.52.3 in place of the installed agent while setapp-cli changes apps.
///
/// From Setapp 3.53.0, the agent that installs and removes apps only accepts
/// requests from Setapp's own apps. The 3.52.3 agent accepts setapp-cli and works
/// with the installed version's account and database. When the installed agent
/// would refuse setapp-cli, it is stopped, the 3.52.3 agent serves the same Mach
/// services for the rest of the command, and the installed agent is started again
/// when the command ends. Setapp.app itself is never changed.
enum SidecarAgent {
    /// Version of Setapp whose agent is used.
    static let version: String = "3.52.3"

    /// Label of the launchd job that runs the 3.52.3 agent.
    static let label: String = "io.github.maximlevey.setapp-cli.agent"

    /// Label of Setapp's own agent job.
    static let setappLabel: String = "com.setapp.DesktopClient.SetappAgent"

    /// Framework that Setapp 3.53.0 and later use to refuse other apps.
    static let lockdownFramework: String = "XpcSecurity.framework"

    /// Seconds to wait for an agent to stop or start.
    private static let timeout: TimeInterval = 15

    /// Seconds to let Setapp's framework report the stopped agent before output is restored.
    private static let outputDrainInterval: TimeInterval = 0.2

    /// Serialises starting and stopping, which can also happen from a signal handler.
    private static let lock: NSLock = .init()

    /// Whether the 3.52.3 agent is standing in for Setapp's.
    private static var isActive: Bool = false

    /// Whether Setapp's agent was loaded before it was stopped, and so must be started again.
    private static var restartsSetappAgent: Bool = false

    /// Handlers that put Setapp's agent back if the command is interrupted.
    private static var signalSources: [DispatchSourceSignal] = []

    /// Directory holding the 3.52.3 agent and its job definition.
    static var directory: URL {
        URL.setappCLISupportDirectory.appendingPathComponent("sidecar")
    }

    /// The 3.52.3 agent's app bundle.
    static var agentBundle: URL {
        directory.appendingPathComponent(version).appendingPathComponent("Setapp.app")
    }

    /// The 3.52.3 agent's executable.
    static var agentExecutable: URL {
        agentBundle.appendingPathComponent("Contents/MacOS/SetappAgent")
    }

    /// The 3.52.3 agent's launchd job. Kept out of ~/Library/LaunchAgents so it never starts at login.
    static var jobDefinition: URL {
        directory.appendingPathComponent("\(label).plist")
    }
}

// MARK: - Lifecycle

extension SidecarAgent {
    /// Whether the installed agent refuses setapp-cli.
    static func isNeeded(frameworksDirectory: URL = .setappFrameworks) -> Bool {
        FileManager.default.directoryExists(
            at: frameworksDirectory.appendingPathComponent(lockdownFramework).path
        )
    }

    /// Stand in for Setapp's agent if it would refuse setapp-cli. Does nothing if already standing in.
    static func activateIfNeeded() throws {
        lock.lock()
        defer { lock.unlock() }

        guard !isActive, isNeeded() else {
            return
        }

        if !isInstalled {
            try install()
        }
        try start()
    }

    /// Put Setapp's own agent back, if the 3.52.3 agent is standing in.
    static func deactivate() {
        lock.lock()
        defer { lock.unlock() }

        guard isActive else {
            return
        }

        isActive = false
        stop(restartingSetappAgent: restartsSetappAgent)
    }

    /// Put Setapp's agent back after a run that ended before it could, such as one that was killed.
    static func recover() {
        guard Launchd.state(label: label) != nil else {
            return
        }

        Printer.debug("Found the \(version) agent still loaded; restoring Setapp's agent")
        stop(restartingSetappAgent: true)
    }

    /// The 3.52.3 agent's job: Setapp's own Mach services, served by the 3.52.3 executable.
    static func job(executable: String, setappJob: [String: Any]) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": [executable, "-xpcServer"],
            "MachServices": setappJob["MachServices"] ?? [XPCService.appsServiceName: true],
            "ProcessType": "Interactive"
        ]
    }

    /// Stop Setapp's agent and start the 3.52.3 agent in its place.
    private static func start() throws {
        let setappJob: [String: Any] = try readJob(at: .setappAgentJob)
        try writeJob(job(executable: agentExecutable.path, setappJob: setappJob))
        Printer.verbose("Using the agent from Setapp \(version)")

        isActive = true
        restartsSetappAgent = Launchd.state(label: setappLabel) != nil
        handleSignals()

        try Launchd.bootout(label: setappLabel)
        guard Launchd.wait(timeout: timeout, until: { Launchd.state(label: setappLabel) == nil }) else {
            throw SetappError.sidecarFailed(message: "Setapp's agent did not stop")
        }

        try Launchd.bootstrap(plist: jobDefinition)
        try Launchd.kickstart(label: label)
        let started: Bool = Launchd.wait(timeout: timeout) {
            Launchd.state(label: label) == "running" && MachServiceExists(XPCService.appsServiceName)
        }
        guard started else {
            throw SetappError.sidecarFailed(message: "the agent did not start")
        }
    }

    /// Stop the 3.52.3 agent and, if asked, start Setapp's agent again.
    private static func stop(restartingSetappAgent: Bool) {
        var failure: Error?
        discardingFrameworkOutput {
            do {
                try Launchd.bootout(label: label)
                _ = Launchd.wait(timeout: timeout) { Launchd.state(label: label) == nil }
                Thread.sleep(forTimeInterval: outputDrainInterval)

                let setappJobExists: Bool = FileManager.default.fileExists(atPath: URL.setappAgentJob.path)
                if restartingSetappAgent, setappJobExists, Launchd.state(label: setappLabel) == nil {
                    try Launchd.bootstrap(plist: .setappAgentJob)
                }
            } catch {
                failure = error
            }
        }

        if let failure {
            Printer.warning("Could not restart Setapp's agent: \(failure.localizedDescription) Open Setapp to restart it.")
        }
    }

    /// Run a body with stdout and stderr discarded, unless debugging.
    ///
    /// When the 3.52.3 agent stops, Setapp's framework prints a lost-connection
    /// warning to stdout. By then the command's own output is complete.
    private static func discardingFrameworkOutput(_ body: () -> Void) {
        guard !Printer.isDebug else {
            return body()
        }

        fflush(stdout)
        fflush(stderr)
        let savedOut: Int32 = dup(STDOUT_FILENO)
        let savedErr: Int32 = dup(STDERR_FILENO)
        let null: Int32 = open("/dev/null", O_WRONLY)
        dup2(null, STDOUT_FILENO)
        dup2(null, STDERR_FILENO)
        close(null)

        defer {
            fflush(stdout)
            fflush(stderr)
            dup2(savedOut, STDOUT_FILENO)
            dup2(savedErr, STDERR_FILENO)
            close(savedOut)
            close(savedErr)
        }

        body()
    }

    /// Read a launchd job definition.
    private static func readJob(at url: URL) throws -> [String: Any] {
        guard
            let data = FileManager.default.contents(atPath: url.path),
            let job = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else {
            throw SetappError.sidecarFailed(message: "Setapp's agent is not set up. Open Setapp, then try again.")
        }
        return job
    }

    /// Save the 3.52.3 agent's job definition.
    private static func writeJob(_ job: [String: Any]) throws {
        let data: Data = try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: jobDefinition, options: .atomic)
    }

    /// Put Setapp's agent back before exiting on Ctrl-C, SIGTERM or SIGHUP.
    private static func handleSignals() {
        guard signalSources.isEmpty else {
            return
        }

        signalSources = [SIGINT, SIGTERM, SIGHUP].map { number in
            signal(number, SIG_IGN)
            let source: DispatchSourceSignal = DispatchSource.makeSignalSource(signal: number, queue: .global())
            source.setEventHandler {
                deactivate()
                exit(128 + number)
            }
            source.resume()
            return source
        }
    }
}
