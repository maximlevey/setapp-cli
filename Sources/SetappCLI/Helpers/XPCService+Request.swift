import CBridge
import Foundation

// MARK: - Request Sending

extension XPCService {
    /// Seconds between checks that the agent is still there while waiting without a timeout.
    private static let agentCheckInterval: TimeInterval = 5

    /// Send a request via the adaptor and wait for a response.
    ///
    /// Runs CFRunLoop to process XPC events until a response arrives or timeout.
    /// If `terminateOnReportClass` is set, also completes when a report of that
    /// class arrives (used for uninstall completion reports). With no timeout,
    /// waits until `agentIsLoaded` reports that the agent has gone.
    static func sendRequest(
        _ request: AnyObject,
        via adaptor: AnyObject,
        timeout: TimeInterval?,
        terminateOnReportClass: String? = nil,
        agentIsLoaded: () -> Bool = { true }
    ) -> AnyObject? {
        var responseValue: AnyObject?
        var completed: Bool = false

        Printer.debug("Sending request...")

        AdaptorPerformRequest(
            adaptor,
            request,
            { report in
                guard let report else {
                    return
                }
                let reportClass: String = .init(cString: object_getClassName(report as AnyObject))
                Printer.debug("Report received: \(reportClass)")

                if let terminateClass: String = terminateOnReportClass, reportClass == terminateClass {
                    Printer.debug("Completion report \(terminateClass) received")
                    responseValue = report as AnyObject
                    completed = true
                    CFRunLoopStop(CFRunLoopGetMain())
                }
            },
            { response in
                responseValue = response as AnyObject?
                completed = true
                CFRunLoopStop(CFRunLoopGetMain())
            }
        )

        let deadline: Date = timeout.map { Date(timeIntervalSinceNow: $0) } ?? .distantFuture
        var nextAgentCheck: Date = .init(timeIntervalSinceNow: agentCheckInterval)
        while !completed, Date() < deadline {
            let remaining: TimeInterval = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                break
            }
            CFRunLoopRunInMode(.defaultMode, min(remaining, 1.0), true)

            if !completed, timeout == nil, Date() >= nextAgentCheck {
                guard agentIsLoaded() else {
                    Printer.debug("The agent is no longer loaded")
                    break
                }
                nextAgentCheck = Date(timeIntervalSinceNow: agentCheckInterval)
            }
        }

        if !completed {
            Printer.debug("No response to the request")
        }

        return responseValue
    }

    /// Whether an error means Setapp does not accept this program as a client.
    ///
    /// Setapp describes this as a missing account, which is misleading.
    static func isClientRejection(_ error: NSError) -> Bool {
        error.userInfo["MPErrorAccessibilityIdentifier"] as? String == "error.system-integrity-violated"
    }

    /// Check an XPC response for errors and throw if found.
    static func checkResponse(_ response: AnyObject) throws {
        let errorSel: Selector = NSSelectorFromString("error")
        if
            response.responds(to: errorSel),
            let error: AnyObject = response.perform(errorSel)?.takeUnretainedValue() {
            if let nsError = error as? NSError, isClientRejection(nsError) {
                throw SetappError.clientRejected
            }
            let desc: String = (error as AnyObject)
                .perform(NSSelectorFromString("localizedDescription"))?
                .takeUnretainedValue() as? String ?? "\(error)"
            throw SetappError.xpcRequestFailed(message: desc)
        }
    }

    /// Fetch an app's catalogue entry by numeric ID.
    static func fetchAppObject(
        id: Int, adaptor: AnyObject, serviceID: AnyObject
    ) throws -> AnyObject {
        guard let reqClass: AnyClass = NSClassFromString("AFXFetchAppByIDRequest") else {
            throw SetappError.xpcRequestFailed(message: "AFXFetchAppByIDRequest class not found")
        }

        guard
            let allocated: AnyObject = (reqClass as AnyObject)
                .perform(NSSelectorFromString("alloc"))?.takeUnretainedValue(),
            let request: AnyObject = allocated
                .perform(NSSelectorFromString("init"))?.takeUnretainedValue()
        else {
            throw SetappError.xpcRequestFailed(
                message: "Failed to instantiate AFXFetchAppByIDRequest"
            )
        }

        _ = request.perform(NSSelectorFromString("setAppID:"), with: NSNumber(value: id))
        _ = request.perform(NSSelectorFromString("setServiceID:"), with: serviceID)
        _ = request.perform(
            NSSelectorFromString("setRequestingTierName:"),
            with: tierName as NSString
        )

        Printer.debug("Fetching app by ID \(id)")

        guard
            let responseRaw: AnyObject = sendRequest(
                request,
                via: adaptor,
                timeout: timeoutFetch
            ) else {
            throw SetappError.xpcRequestTimedOut(seconds: Int(timeoutFetch))
        }

        let responseObj: AnyObject = responseRaw as AnyObject
        try checkResponse(responseObj)

        // Unwrap MPValueOrError if present
        let valueSel: Selector = NSSelectorFromString("value")
        let appSel: Selector = NSSelectorFromString("app")

        if
            responseObj.responds(to: valueSel),
            let value: AnyObject = responseObj.perform(valueSel)?.takeUnretainedValue() {
            let valueObj: AnyObject = value as AnyObject
            if
                valueObj.responds(to: appSel),
                let appObj: AnyObject = valueObj.perform(appSel)?.takeUnretainedValue() {
                return appObj as AnyObject
            }
            return valueObj
        }

        if
            responseObj.responds(to: appSel),
            let appObj: AnyObject = responseObj.perform(appSel)?.takeUnretainedValue() {
            return appObj as AnyObject
        }

        return responseObj
    }
}
