import Foundation

/// Live implementation of AppInstaller using the Setapp XPC service.
///
/// If the installed Setapp refuses setapp-cli, the agent from an earlier
/// Setapp stands in for it. See ``SidecarAgent``.
struct LiveInstaller: AppInstaller {
    /// Install an app via XPC.
    func install(appID: Int) throws {
        try SidecarAgent.perform { try XPCService.install(appID: appID) }
    }

    /// Uninstall an app via XPC.
    func uninstall(appID: Int) throws {
        try SidecarAgent.perform { try XPCService.uninstall(appID: appID) }
    }
}
