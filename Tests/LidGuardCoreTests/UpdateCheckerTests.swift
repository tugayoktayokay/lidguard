import XCTest
@testable import LidGuardCore

final class UpdateCheckerTests: XCTestCase {
    func testSemanticVersionParsingAndComparison() {
        let v130 = SemanticVersion(parsing: "v1.3.0")
        let v140 = SemanticVersion(parsing: "1.4.0")
        let v1100 = SemanticVersion(parsing: "v1.10.0")
        let v200 = SemanticVersion(parsing: "2.0")

        XCTAssertNotNil(v130)
        XCTAssertNotNil(v140)
        XCTAssertNotNil(v1100)
        XCTAssertNotNil(v200)

        XCTAssertTrue(v130! < v140!)
        XCTAssertTrue(v140! < v1100!)
        XCTAssertTrue(v1100! < v200!)
        XCTAssertEqual(SemanticVersion(parsing: "v1.4.0-beta"), SemanticVersion(major: 1, minor: 4, patch: 0))
        XCTAssertNil(SemanticVersion(parsing: "invalid"))
    }

    func testParseGitHubReleaseJSONSelectsArm64ZipAsset() throws {
        let json = """
        {
          "tag_name": "v1.4.0",
          "name": "LidGuard v1.4.0 — Auto Update",
          "body": "- Automatic update checker\\n- One-click install",
          "html_url": "https://github.com/tugayoktayokay/lidguard/releases/tag/v1.4.0",
          "assets": [
            {
              "name": "checksums.txt",
              "browser_download_url": "https://github.com/tugayoktayokay/lidguard/releases/download/v1.4.0/checksums.txt"
            },
            {
              "name": "LidGuard-macOS-arm64.zip",
              "browser_download_url": "https://github.com/tugayoktayokay/lidguard/releases/download/v1.4.0/LidGuard-macOS-arm64.zip"
            }
          ]
        }
        """.data(using: .utf8)!

        let info = try UpdateChecker.parseRelease(from: json)
        XCTAssertEqual(info.version, "1.4.0")
        XCTAssertEqual(info.tagName, "v1.4.0")
        XCTAssertEqual(info.htmlURL.absoluteString, "https://github.com/tugayoktayokay/lidguard/releases/tag/v1.4.0")
        XCTAssertEqual(
            info.zipDownloadURL?.absoluteString,
            "https://github.com/tugayoktayokay/lidguard/releases/download/v1.4.0/LidGuard-macOS-arm64.zip"
        )
    }

    func testEvaluateDetectsNewerVersionAndUpToDate() {
        let release = ReleaseInfo(
            version: "1.4.0",
            tagName: "v1.4.0",
            releaseName: "LidGuard v1.4.0",
            releaseNotes: "Notes",
            htmlURL: URL(string: "https://github.com/tugayoktayokay/lidguard/releases/tag/v1.4.0")!,
            zipDownloadURL: nil
        )

        XCTAssertEqual(UpdateChecker.evaluate(currentVersion: "1.3.0", latest: release), .updateAvailable(release))
        XCTAssertEqual(UpdateChecker.evaluate(currentVersion: "1.4.0", latest: release), .upToDate(currentVersion: "1.4.0"))
        XCTAssertEqual(UpdateChecker.evaluate(currentVersion: "1.5.0", latest: release), .upToDate(currentVersion: "1.5.0"))
    }
}
