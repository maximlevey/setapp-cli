import CBridge
import Foundation

/// XPC service helper for communicating with Setapp's AppsManagement service.
///
/// Loads SetappInterface.framework via dlopen, creates an adaptor-based
/// bidirectional XPC connection, and sends install/uninstall requests.
enum XPCService {
    // MARK: - Constants

    /// Path to the SetappInterface framework binary, with a leading tilde.
    static let frameworkPath: String =
        "~/Library/Application Support/Setapp/LaunchAgents/" +
        "Setapp.app/Contents/Frameworks/" +
        "SetappInterface.framework/SetappInterface"

    /// Mach service name for Setapp's apps-management XPC endpoint.
    static let appsServiceName: String = "com.setapp.AppsManagementService"

    /// ObjC class name for the apps-management client.
    static let appsClientClass: String = "AFXAppsManagementClient"

    /// Tier name used by the XPC protocol for the AppsManagement tier.
    static let tierName: String = "AppsManagement"

    /// Timeout in seconds for install requests.
    ///
    /// Setapp replies once the app is fully installed. While the 3.52.3 agent
    /// stands in, setapp-cli waits however long that takes instead, because
    /// giving up would stop the agent and the download with it.
    private static let timeoutInstall: TimeInterval = 180

    /// Timeout in seconds for uninstall requests.
    private static let timeoutUninstall: TimeInterval = 60

    /// Timeout in seconds for fetch-app-by-ID requests.
    static let timeoutFetch: TimeInterval = 30

    // MARK: - Framework Loading

    /// Load SetappInterface.framework via dlopen.
    ///
    /// FrameworkEnvironment prepares the current user's dyld search paths at
    /// startup so sibling frameworks and dylibs resolve in downloaded binaries.
    static func loadFramework() throws {
        let path: String = NSString(string: frameworkPath).expandingTildeInPath
        Printer.debug("Loading framework from: \(path)")

        guard dlopen(path, RTLD_NOW | RTLD_GLOBAL) != nil else {
            throw SetappError.frameworkLoadFailed(message: String(cString: dlerror()))
        }

        Printer.debug("SetappInterface loaded")
    }
}

// MARK: - Adaptor Creation

extension XPCService {
    /// Throw unless the given Setapp service is available.
    ///
    /// Without this check, Setapp reports the missing service as a missing account.
    static func requireService(_ name: String = appsServiceName) throws {
        guard MachServiceExists(name) else {
            throw SetappError.setappNotRunning
        }
    }

    /// Create an AFXRegularInterprocessClientAdaptor for the AppsManagement service.
    private static func createAdaptor() throws -> AnyObject {
        guard let clientClass: AnyClass = NSClassFromString(appsClientClass) else {
            throw SetappError.xpcConnectionFailed(message: "\(appsClientClass) class not found")
        }

        let requestClassesRaw: AnyObject? = (clientClass as AnyObject)
            .perform(NSSelectorFromString("requestClasses"))?
            .takeUnretainedValue()
        guard let requestClasses: Set<AnyHashable> = requestClassesRaw as? Set<AnyHashable> else {
            throw SetappError.xpcConnectionFailed(
                message: "\(appsClientClass).requestClasses returned nil"
            )
        }

        Printer.debug("Request classes: \(requestClasses)")

        guard let adaptor = CreateAdaptor(appsServiceName, tierName, requestClasses, nil) else {
            throw SetappError.xpcConnectionFailed(
                message: "Failed to create adaptor for \(appsServiceName)"
            )
        }

        Printer.debug("Created adaptor: \(adaptor)")
        return adaptor as AnyObject
    }

    /// Create an AFXEnvironmentServiceID for the AppsManagement service.
    private static func createServiceID() throws -> AnyObject {
        // Try AFXEnvironmentServiceID first
        if
            let envIDClass: AnyClass = NSClassFromString("AFXEnvironmentID"),
            let envID: AnyObject = (envIDClass as AnyObject)
                .perform(NSSelectorFromString("defaultEnvironmentID"))?.takeUnretainedValue(),
            let svcIDClass: AnyClass = NSClassFromString("AFXEnvironmentServiceID") {
            guard
                let allocated: AnyObject = (svcIDClass as AnyObject)
                    .perform(NSSelectorFromString("alloc"))?.takeUnretainedValue()
            else {
                throw SetappError.xpcConnectionFailed(
                    message: "Failed to alloc AFXEnvironmentServiceID"
                )
            }

            guard
                let svcID: AnyObject = allocated
                    .perform(
                        NSSelectorFromString("initWithServiceName:environmentID:"),
                        with: appsServiceName as NSString,
                        with: envID
                    )?
                    .takeUnretainedValue()
            else {
                throw SetappError.xpcConnectionFailed(
                    message: "Failed to init AFXEnvironmentServiceID"
                )
            }

            Printer.debug("Created AFXEnvironmentServiceID: \(svcID)")
            return svcID as AnyObject
        }

        // Fallback to AFXGlobalServiceID
        guard let serviceID = CreateGlobalServiceID(appsServiceName) else {
            throw SetappError.xpcConnectionFailed(
                message: "Both AFXEnvironmentServiceID and AFXGlobalServiceID unavailable"
            )
        }

        Printer.debug("Created AFXGlobalServiceID (fallback): \(serviceID)")
        return serviceID as AnyObject
    }
}

// MARK: - Public API

extension XPCService {
    /// Install a Setapp app by its numeric ID.
    static func install(appID: Int) throws {
        try requireService()
        try loadFramework()
        let adaptor: AnyObject = try createAdaptor()
        let serviceID: AnyObject = try createServiceID()
        let appObj: AnyObject = try fetchAppObject(
            id: appID,
            adaptor: adaptor,
            serviceID: serviceID
        )

        guard let reqClass: AnyClass = NSClassFromString("AFXInstallVendorAppRequest") else {
            throw SetappError.xpcRequestFailed(
                message: "AFXInstallVendorAppRequest class not found"
            )
        }

        guard
            let allocated: AnyObject = (reqClass as AnyObject)
                .perform(NSSelectorFromString("alloc"))?.takeUnretainedValue(),
            let request: AnyObject = allocated
                .perform(NSSelectorFromString("init"))?.takeUnretainedValue()
        else {
            throw SetappError.xpcRequestFailed(
                message: "Failed to instantiate AFXInstallVendorAppRequest"
            )
        }

        _ = request.perform(NSSelectorFromString("setApp:"), with: appObj)
        AFXSetScalarBool(request, NSSelectorFromString("setShouldLaunch:"), false)
        _ = request.perform(NSSelectorFromString("setServiceID:"), with: serviceID)
        _ = request.perform(
            NSSelectorFromString("setRequestingTierName:"),
            with: tierName as NSString
        )

        Printer.debug("Sending install request for app ID \(appID)")

        let waitsUntilInstalled: Bool = SidecarAgent.isStandingIn
        guard
            let response: AnyObject = sendRequest(
                request,
                via: adaptor,
                timeout: waitsUntilInstalled ? nil : timeoutInstall,
                agentIsLoaded: SidecarAgent.isLoaded
            ) else {
            if waitsUntilInstalled {
                throw SetappError.sidecarFailed(message: "the agent stopped before the app finished installing")
            }
            throw SetappError.xpcRequestTimedOut(seconds: Int(timeoutInstall))
        }

        try checkResponse(response)
    }

    /// Uninstall a Setapp app by its numeric ID.
    static func uninstall(appID: Int) throws {
        try requireService()
        try loadFramework()
        let adaptor: AnyObject = try createAdaptor()
        let serviceID: AnyObject = try createServiceID()
        let appObj: AnyObject = try fetchAppObject(
            id: appID,
            adaptor: adaptor,
            serviceID: serviceID
        )

        guard let reqClass: AnyClass = NSClassFromString("AFXUninstallVendorAppRequest") else {
            throw SetappError.xpcRequestFailed(
                message: "AFXUninstallVendorAppRequest class not found"
            )
        }

        guard
            let allocated: AnyObject = (reqClass as AnyObject)
                .perform(NSSelectorFromString("alloc"))?.takeUnretainedValue(),
            let request: AnyObject = allocated
                .perform(NSSelectorFromString("init"))?.takeUnretainedValue()
        else {
            throw SetappError.xpcRequestFailed(
                message: "Failed to instantiate AFXUninstallVendorAppRequest"
            )
        }

        _ = request.perform(NSSelectorFromString("setApp:"), with: appObj)
        AFXSetScalarUInt64(request, NSSelectorFromString("setMode:"), 0)
        _ = request.perform(NSSelectorFromString("setServiceID:"), with: serviceID)
        _ = request.perform(
            NSSelectorFromString("setRequestingTierName:"),
            with: tierName as NSString
        )

        Printer.debug("Sending uninstall request for app ID \(appID)")

        guard
            let response: AnyObject = sendRequest(
                request,
                via: adaptor,
                timeout: timeoutUninstall,
                terminateOnReportClass: "AFXUninstallAppsCompletionReport"
            )
        else {
            throw SetappError.xpcRequestTimedOut(seconds: Int(timeoutUninstall))
        }

        try checkResponse(response)
    }
}
