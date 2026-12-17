import Foundation

enum SetappError: LocalizedError, CustomStringConvertible, Equatable {
    case appNotFound(name: String)
    case appNotInstalled(name: String)
    case appAlreadyInstalled(name: String)
    case databaseNotFound(path: String)
    case databaseQueryFailed(message: String)
    case appListFileNotFound(path: String)
    case appListFileEmpty
    case xpcConnectionFailed(message: String)
    case xpcRequestTimedOut(seconds: Int)
    case xpcRequestFailed(message: String)
    case clientRejected
    case setappNotRunning
    case sidecarFailed(message: String)
    case frameworkLoadFailed(message: String)
    case setappAppsDirectoryNotFound(path: String)
    case installFailed(app: String, message: String)
    case uninstallFailed(app: String, message: String)
    case generalError(message: String)

    var description: String {
        switch self {
        case let .appNotFound(name):
            "No available app with the name \"\(name)\"."
        case let .appNotInstalled(name):
            "\(name) is not installed."
        case let .appAlreadyInstalled(name):
            "\(name) is already installed."
        case let .databaseNotFound(path):
            "Setapp's database was not found at \(path).\nIs Setapp installed?"
        case let .databaseQueryFailed(message):
            "Querying Setapp's database failed: \(message)"
        case let .appListFileNotFound(path):
            "No AppList found at \(path)."
        case .appListFileEmpty:
            "The AppList is empty."
        case let .xpcConnectionFailed(message):
            "Connecting to Setapp failed: \(message)\nIs Setapp running? Run `setapp-cli diag` for details."
        case let .xpcRequestTimedOut(seconds):
            "Setapp did not respond within \(seconds) seconds."
        case let .xpcRequestFailed(message):
            "Setapp refused the request: \(message)"
        case .clientRejected:
            "Setapp refused the connection. This version of Setapp only accepts requests from its own apps," +
                " so setapp-cli cannot install or remove apps with it.\n" +
                "Your Setapp account is not the problem. Use the Setapp app instead."
        case .setappNotRunning:
            "Setapp is not running. Open Setapp, then try again."
        case let .sidecarFailed(message):
            "Cannot use the agent from Setapp 3.52.3: \(message)"
        case let .frameworkLoadFailed(message):
            "Cannot load SetappInterface: \(message)\nRun `setapp-cli diag` for details."
        case let .setappAppsDirectoryNotFound(path):
            "No Setapp apps folder found at \(path)."
        case let .installFailed(app, message):
            "Installing \(app) failed: \(message)"
        case let .uninstallFailed(app, message):
            "Uninstalling \(app) failed: \(message)"
        case let .generalError(message):
            message
        }
    }

    var errorDescription: String? {
        description
    }
}
