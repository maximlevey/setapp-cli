import Foundation

/// Runs the agent from Setapp 3.52.3 in place of the installed agent while setapp-cli changes apps.
///
/// From Setapp 3.53.0, the agent that installs and removes apps only accepts
/// requests from Setapp's own apps. The 3.52.3 agent accepts setapp-cli and works
/// with the installed version's account and database. When the installed agent
/// would refuse setapp-cli, it is stopped, the 3.52.3 agent serves the same Mach
/// services for the rest of the command, and the installed agent is started again
/// when the command ends. Setapp.app itself is never changed.
///
/// Only one setapp-cli process at a time uses the 3.52.3 agent. Others wait for it.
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
    static let timeout: TimeInterval = 15

    /// Serialises standing in and stepping back within this process, which can also happen from a signal handler.
    private static let stateLock: NSLock = .init()

    /// Whether the 3.52.3 agent is standing in for Setapp's.
    private static var isActive: Bool = false

    /// Whether Setapp's agent was loaded before it was stopped, and so must be started again.
    private static var restartsSetappAgent: Bool = false

    /// The open lock file while this process holds it, or -1.
    private static var lockDescriptor: Int32 = -1

    /// Handlers that put Setapp's agent back if the command is interrupted.
    private static var signalSources: [DispatchSourceSignal] = []

    /// Directory holding Setapp 3.52.3 once downloaded, and the files a run needs while the agent stands in.
    static var directory: URL {
        URL.setappCLISupportDirectory.appendingPathComponent("sidecar")
    }

    /// The 3.52.3 agent's app bundle, unpacked from Setapp 3.52.3's archive.
    static var agentBundle: URL {
        unpackedAgent
    }

    /// The 3.52.3 agent's executable.
    static var agentExecutable: URL {
        agentBundle.appendingPathComponent("Contents/MacOS/SetappAgent")
    }

    /// The 3.52.3 agent's launchd job. Kept out of ~/Library/LaunchAgents so it never starts at login.
    static var jobDefinition: URL {
        directory.appendingPathComponent("\(label).plist")
    }

    /// Whether the 3.52.3 agent is standing in for Setapp's in this process.
    static var isStandingIn: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return isActive
    }

    /// Held by whichever setapp-cli process is using the 3.52.3 agent. Kept in the temporary folder, so it leaves nothing behind.
    static var lockFile: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("setapp-cli-agent.lock")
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

    /// Whether the 3.52.3 agent's job is loaded.
    static func isLoaded() -> Bool {
        Launchd.state(label: label) != nil
    }

    /// Send a request to Setapp's agent, with the 3.52.3 agent standing in if Setapp's would refuse it.
    ///
    /// Usually the lockdown framework shows in advance that Setapp's agent will
    /// refuse setapp-cli. If it refuses anyway, the 3.52.3 agent stands in and
    /// the request is sent again. A refused request hasn't changed anything, so
    /// sending it twice is safe.
    static func perform(_ request: () throws -> Void) throws {
        try perform(request, isNeeded: isNeeded(), activate: activate)
    }

    /// Send a request, standing in first if `isNeeded`, or after Setapp's agent refuses it.
    static func perform(_ request: () throws -> Void, isNeeded: Bool, activate: () throws -> Void) throws {
        if isNeeded {
            try activate()
        }

        do {
            try request()
        } catch SetappError.clientRejected where !isNeeded {
            Printer.debug("Setapp refused setapp-cli; trying the agent from Setapp \(version)")
            try activate()
            try request()
        }
    }

    /// Stand in for Setapp's agent. Does nothing if already standing in.
    static func activate() throws {
        stateLock.lock()
        defer { stateLock.unlock() }

        guard !isActive else {
            return
        }

        if try !acquireLock(waiting: false) {
            Printer.ohai("Waiting for another setapp-cli command to finish")
            _ = try acquireLock(waiting: true)
        }

        do {
            if !isInstalled {
                try install()
            }
            try writeJob()

            // Until the swap shows otherwise, assume Setapp's agent was running and must be started again.
            isActive = true
            restartsSetappAgent = true
            handleSignals()
            restartsSetappAgent = try swapIn()
        } catch {
            if !isActive {
                releaseLock()
            }
            throw error
        }
    }

    /// Put Setapp's own agent back, if the 3.52.3 agent is standing in.
    static func deactivate() {
        stateLock.lock()
        defer { stateLock.unlock() }

        guard isActive else {
            return
        }

        isActive = false
        swapOut(restartingSetappAgent: restartsSetappAgent)
        removeLeftovers()
        releaseLock()
    }

    /// Put Setapp's agent and catalog back after a run that ended before it could, such as one that was killed.
    ///
    /// Every command calls this, so it only asks launchd once files show a run didn't finish:
    /// the job definition, which exists while the 3.52.3 agent is in use, or a saved catalog.
    /// Does nothing while another setapp-cli process is using the 3.52.3 agent.
    static func recover() {
        let fileManager: FileManager = .default
        let interrupted: Bool = fileManager.fileExists(atPath: jobDefinition.path)
            || fileManager.fileExists(atPath: savedCatalog.path)
        guard
            interrupted,
            (try? acquireLock(waiting: false)) == true
        else {
            return
        }
        defer { releaseLock() }

        Printer.debug("Found the \(version) agent still loaded; restoring Setapp's agent")
        swapOut(restartingSetappAgent: true)
        removeLeftovers()
    }

    /// Take the lock file. Returns false if another process holds it and `waiting` is false.
    private static func acquireLock(waiting: Bool) throws -> Bool {
        guard lockDescriptor < 0 else {
            return true
        }

        let descriptor: Int32 = open(lockFile.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else {
            throw SetappError.sidecarFailed(message: "cannot open \(lockFile.path)")
        }

        guard flock(descriptor, LOCK_EX | (waiting ? 0 : LOCK_NB)) == 0 else {
            close(descriptor)
            return false
        }

        lockDescriptor = descriptor
        return true
    }

    /// Run `body` holding the lock file, so no other setapp-cli command uses the 3.52.3 agent meanwhile.
    /// Throws instead of waiting when another command holds it.
    static func withoutOtherCommands(_ body: () throws -> Void) throws {
        guard try acquireLock(waiting: false) else {
            throw SetappError.generalError(message: "Another setapp-cli command is running. Try again once it finishes.")
        }
        defer { releaseLock() }
        try body()
    }

    /// Let other setapp-cli processes use the 3.52.3 agent.
    private static func releaseLock() {
        guard lockDescriptor >= 0 else {
            return
        }
        flock(lockDescriptor, LOCK_UN)
        close(lockDescriptor)
        lockDescriptor = -1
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
                if isStandingIn {
                    Printer.warning("Stopped. Restoring Setapp's agent; any install in progress won't finish.")
                }
                deactivate()
                exit(128 + number)
            }
            source.resume()
            return source
        }
    }
}
