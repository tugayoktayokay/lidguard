import Foundation

/// Manages a user-level LaunchAgent so LidGuard starts automatically at login.
public final class LaunchAgentManager {
    public static let label = "com.tugayoktayokay.lidguard"

    private let fileManager: FileManager
    private let plistURL: URL

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let agentsDir = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        self.plistURL = agentsDir.appendingPathComponent("\(Self.label).plist")
    }

    public var isInstalled: Bool {
        fileManager.fileExists(atPath: plistURL.path)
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

    public func uninstall() throws {
        if fileManager.fileExists(atPath: plistURL.path) {
            try fileManager.removeItem(at: plistURL)
        }
    }
}
