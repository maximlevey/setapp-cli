import Foundation

extension URL {
    /// The user's home directory.
    static var homeDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
    }

    /// The Setapp config directory (~/.setapp/).
    static var setappDirectory: URL {
        homeDirectory.appendingPathComponent(".setapp")
    }

    /// The default AppList file path (~/.setapp/AppList).
    static var defaultAppListPath: URL {
        setappDirectory.appendingPathComponent("AppList")
    }

    /// Setapp apps directories — admin (/Applications/Setapp/) and
    /// standard user (~/Applications/Setapp/).
    static var setappAppsDirectories: [URL] {
        [
            URL(fileURLWithPath: "/Applications/Setapp"),
            homeDirectory.appendingPathComponent("Applications/Setapp")
        ]
    }

    /// The Setapp SQLite database path.
    static var setappDatabase: URL {
        homeDirectory.appendingPathComponent(
            "Library/Application Support/Setapp/Default/Databases/Apps.sqlite"
        )
    }

    /// The Setapp frameworks directory.
    static var setappFrameworks: URL {
        homeDirectory.appendingPathComponent(
            "Library/Application Support/Setapp/LaunchAgents/Setapp.app/Contents/Frameworks"
        )
    }

    /// The launchd job definition for Setapp's agent.
    static var setappAgentJob: URL {
        homeDirectory.appendingPathComponent(
            "Library/LaunchAgents/com.setapp.DesktopClient.SetappAgent.plist"
        )
    }

    /// setapp-cli's own support directory (~/Library/Application Support/setapp-cli/).
    static var setappCLISupportDirectory: URL {
        homeDirectory.appendingPathComponent("Library/Application Support/setapp-cli")
    }
}
