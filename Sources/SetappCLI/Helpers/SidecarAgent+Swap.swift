import CBridge
import Foundation

// MARK: - Swapping Agents

extension SidecarAgent {
    /// Seconds to let Setapp's framework report the stopped agent before output is restored.
    private static let outputDrainInterval: TimeInterval = 0.2

    /// The 3.52.3 agent's job: Setapp's own Mach services, served by the 3.52.3 executable.
    static func job(executable: String, setappJob: [String: Any]) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": [executable, "-xpcServer"],
            "MachServices": setappJob["MachServices"] ?? [XPCService.appsServiceName: true],
            "ProcessType": "Interactive"
        ]
    }

    /// Save the 3.52.3 agent's job definition, serving the Mach services Setapp's agent defines.
    static func writeJob() throws {
        guard
            let data = FileManager.default.contents(atPath: URL.setappAgentJob.path),
            let setappJob = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else {
            throw SetappError.sidecarFailed(message: "Setapp's agent is not set up. Open Setapp, then try again.")
        }

        let definition: [String: Any] = job(executable: agentExecutable.path, setappJob: setappJob)
        let plist: Data = try PropertyListSerialization.data(fromPropertyList: definition, format: .xml, options: 0)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try plist.write(to: jobDefinition, options: .atomic)
    }

    /// Stop Setapp's agent and start the 3.52.3 agent in its place. Returns whether Setapp's agent was loaded.
    static func swapIn() throws -> Bool {
        try Launchd.bootout(label: label)
        let setappAgentWasLoaded: Bool = try Launchd.bootout(label: setappLabel)
        guard Launchd.wait(timeout: timeout, until: { Launchd.state(label: setappLabel) == nil }) else {
            throw SetappError.sidecarFailed(message: "Setapp's agent did not stop")
        }

        try saveCatalog()
        try Launchd.bootstrap(plist: jobDefinition)
        try Launchd.kickstart(label: label)
        let started: Bool = Launchd.wait(timeout: timeout) {
            Launchd.state(label: label) == "running" && MachServiceExists(XPCService.appsServiceName)
        }
        guard started else {
            throw damagedAgentError() ?? SetappError.sidecarFailed(message: "the agent did not start")
        }
        return setappAgentWasLoaded
    }

    /// Stop the 3.52.3 agent, put Setapp's catalog back and, if asked, start Setapp's agent again.
    static func swapOut(restartingSetappAgent: Bool) {
        var catalogFailure: Error?
        var restartFailure: Error?
        discardingFrameworkOutput {
            do {
                try Launchd.bootout(label: label)
                _ = Launchd.wait(timeout: timeout) { Launchd.state(label: label) == nil }
                Thread.sleep(forTimeInterval: outputDrainInterval)
            } catch {
                restartFailure = error
                return
            }

            // The job definition doubles as the sign of an unfinished run, so remove it once the agent is gone.
            try? FileManager.default.removeItem(at: jobDefinition)

            let setappAgentIsLoaded: Bool = Launchd.state(label: setappLabel) != nil
            if setappAgentIsLoaded {
                discardSavedCatalog()
            } else {
                do { try restoreCatalog() } catch { catalogFailure = error }
            }

            let setappJobExists: Bool = FileManager.default.fileExists(atPath: URL.setappAgentJob.path)
            if restartingSetappAgent, setappJobExists, !setappAgentIsLoaded {
                do { try Launchd.bootstrap(plist: .setappAgentJob) } catch { restartFailure = error }
            }
        }

        if let catalogFailure {
            Printer.warning("Could not restore Setapp's app catalog: \(catalogFailure.localizedDescription)")
        }
        if let restartFailure {
            Printer.warning("Could not restart Setapp's agent: \(restartFailure.localizedDescription) Open Setapp to restart it.")
        }
    }

    /// If the agent is damaged, an error saying so. A downloaded agent is removed, so the next run downloads it again.
    private static func damagedAgentError() -> SetappError? {
        guard (try? verifySignature(of: agentBundle)) == nil else {
            return nil
        }
        guard bundledAgent == nil else {
            return bundledAgentDamaged
        }
        try? FileManager.default.removeItem(at: downloadedAgent)
        return .sidecarFailed(message: "the downloaded agent was damaged, so it has been removed. Run the command again.")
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
}
