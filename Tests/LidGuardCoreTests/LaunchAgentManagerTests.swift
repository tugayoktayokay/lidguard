import XCTest
@testable import LidGuardCore

final class LaunchAgentManagerTests: XCTestCase {
    func testInstallSyncAndUninstall() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("lidguard-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let manager = LaunchAgentManager(launchAgentsDirectory: tmpDir)
        XCTAssertFalse(manager.isInstalled)

        try manager.install(appExecutablePath: "/Users/test/Downloads/LidGuard.app/Contents/MacOS/LidGuard")
        XCTAssertTrue(manager.isInstalled)
        XCTAssertEqual(manager.installedExecutablePath, "/Users/test/Downloads/LidGuard.app/Contents/MacOS/LidGuard")

        manager.syncPathIfInstalled(appExecutablePath: "/Applications/LidGuard.app/Contents/MacOS/LidGuard")
        XCTAssertEqual(manager.installedExecutablePath, "/Applications/LidGuard.app/Contents/MacOS/LidGuard")

        try manager.uninstall()
        XCTAssertFalse(manager.isInstalled)
    }
}
