import Foundation

/// Manages a user-level LaunchAgent so LidGuard starts automatically at login.
public final class LaunchAgentManager {
    public static let label = "com.tugayoktayokay.lidguard"

    private let fileManager: FileManager
    public let plistURL: URL

    public init(fileManager: FileManager = .default, launchAgentsDirectory: URL? = nil) {
        self.fileManager = fileManager
        let agentsDir = launchAgentsDirectory ?? fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        self.plistURL = agentsDir.appendingPathComponent("\(Self.label).plist")
    }

    public var isInstalled: Bool {
        fileManager.fileExists(atPath: plistURL.path)
    }

    public var installedExecutablePath: String? {
        guard let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let args = dict["ProgramArguments"] as? [String] else {
            return nil
        }
        return args.first
    }

    public func install(appExecutablePath: String) throws {
        let dir = plistURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "Label": Self.label,
            "ProgramArguments": [appExecutablePath],
            "RunAtLoad": true,
            "KeepAlive": false
        ]

        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: plistURL, options: .atomic)
    }

    /// If Launch at Login is already enabled and the user moved LidGuard.app
    /// (e.g. from Downloads to /Applications), keep the LaunchAgent path up to date.
    public func syncPathIfInstalled(appExecutablePath: String) {
        guard isInstalled, installedExecutablePath != appExecutablePath else { return }
        try? install(appExecutablePath: appExecutablePath)
    }

    public func uninstall() throws {
        if fileManager.fileExists(atPath: plistURL.path) {
            try fileManager.removeItem(at: plistURL)
        }
    }
}
