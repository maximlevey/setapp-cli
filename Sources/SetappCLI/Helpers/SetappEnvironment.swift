import AppKit
import Foundation

/// Verifies that Setapp is installed and the user is logged in.
enum SetappEnvironment {
    /// Environment variable naming the location of Setapp.app.
    static let appPathVariable: String = "SETAPP_APP_PATH"

    /// Location of Setapp.app given with `--setapp-path`. Takes precedence over the environment variable.
    static var appPathOverride: String?

    /// Bundle identifier of Setapp.app.
    private static let bundleIdentifier: String = "com.setapp.DesktopClient"

    /// Standard locations of Setapp.app.
    static let defaultAppPaths: [URL] = [
        URL(fileURLWithPath: "/Applications/Setapp.app"),
        URL.homeDirectory.appendingPathComponent("Applications/Setapp.app")
    ]

    /// Throws a descriptive error if Setapp is not installed or the user is not logged in.
    static func verify() throws {
        _ = try locateApp(
            explicitPath: appPathOverride ?? ProcessInfo.processInfo.environment[appPathVariable]
        )

        guard FileManager.default.fileExists(atPath: URL.setappDatabase.path) else {
            throw SetappError.generalError(
                message: "Setapp is installed but you are not logged in." +
                    " Open Setapp and sign in to continue."
            )
        }
    }

    /// Find Setapp.app.
    ///
    /// An explicit path is used as is. Otherwise the standard locations are
    /// checked, then wherever macOS has Setapp registered.
    static func locateApp(
        explicitPath: String?,
        defaultPaths: [URL] = defaultAppPaths,
        registeredApp: () -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) }
    ) throws -> URL {
        if let explicitPath, !explicitPath.isEmpty {
            let url: URL = .init(fileURLWithPath: (explicitPath as NSString).expandingTildeInPath)
            guard FileManager.default.directoryExists(at: url.path) else {
                throw SetappError.generalError(message: "Setapp not found at \(url.path)")
            }
            return url
        }

        if let url = defaultPaths.first(where: { FileManager.default.directoryExists(at: $0.path) }) {
            return url
        }

        if let url = registeredApp(), FileManager.default.directoryExists(at: url.path) {
            return url
        }

        throw SetappError.generalError(
            message: "Setapp is not installed. Download it at setapp.com.\n" +
                "If it is installed somewhere else, set \(appPathVariable) or pass --setapp-path."
        )
    }
}
