import Foundation

public struct SemanticVersion: Comparable, Equatable {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init?(parsing raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V")
            ? String(trimmed.dropFirst())
            : trimmed
        let core = stripped.split(separator: "-", maxSplits: 1).first.map(String.init) ?? stripped
        let parts = core.split(separator: ".").compactMap { Int($0) }
        guard !parts.isEmpty, parts.count <= 3 else { return nil }

        self.major = parts[0]
        self.minor = parts.count > 1 ? parts[1] : 0
        self.patch = parts.count > 2 ? parts[2] : 0
    }

    public init(major: Int, minor: Int, patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public struct ReleaseInfo: Equatable {
    public let version: String
    public let tagName: String
    public let releaseName: String
    public let releaseNotes: String
    public let htmlURL: URL
    public let zipDownloadURL: URL?

    public init(
        version: String,
        tagName: String,
        releaseName: String,
        releaseNotes: String,
        htmlURL: URL,
        zipDownloadURL: URL?
    ) {
        self.version = version
        self.tagName = tagName
        self.releaseName = releaseName
        self.releaseNotes = releaseNotes
        self.htmlURL = htmlURL
        self.zipDownloadURL = zipDownloadURL
    }
}

public enum UpdateCheckResult: Equatable {
    case updateAvailable(ReleaseInfo)
    case upToDate(currentVersion: String)
    case failed(String)
}

public enum UpdateError: LocalizedError {
    case invalidResponse
    case httpStatus(Int)
    case missingDownloadAsset
    case notRunningFromAppBundle
    case destinationNotWritable
    case extractionFailed
    case invalidAppBundle

    public var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Invalid response from GitHub"
        case .httpStatus(let code): return "HTTP \(code)"
        case .missingDownloadAsset: return "Release archive not found"
        case .notRunningFromAppBundle: return "App must be running from LidGuard.app to self-update"
        case .destinationNotWritable: return "Application folder is not writable"
        case .extractionFailed: return "Failed to extract update archive"
        case .invalidAppBundle: return "Downloaded archive does not contain a valid LidGuard.app"
        }
    }
}

public final class UpdateChecker {
    public static let defaultLatestReleaseAPI = URL(
        string: "https://api.github.com/repos/tugayoktayokay/lidguard/releases/latest"
    )!

    private let apiURL: URL
    private let session: URLSession

    public init(
        apiURL: URL = UpdateChecker.defaultLatestReleaseAPI,
        session: URLSession? = nil
    ) {
        self.apiURL = apiURL
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 10
            config.timeoutIntervalForResource = 60
            self.session = URLSession(configuration: config)
        }
    }

    private struct GitHubAsset: Decodable {
        let name: String
        let browser_download_url: String
    }

    private struct GitHubRelease: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let assets: [GitHubAsset]?
    }

    public static func parseRelease(from data: Data) throws -> ReleaseInfo {
        let decoded = try JSONDecoder().decode(GitHubRelease.self, from: data)
        guard let htmlURL = URL(string: decoded.html_url) else {
            throw UpdateError.invalidResponse
        }

        let normalizedVersion = decoded.tag_name.hasPrefix("v") || decoded.tag_name.hasPrefix("V")
            ? String(decoded.tag_name.dropFirst())
            : decoded.tag_name

        let assets = decoded.assets ?? []
        let preferredAsset = assets.first(where: { $0.name.lowercased().contains("arm64") && $0.name.lowercased().hasSuffix(".zip") })
            ?? assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })
        let zipURL = preferredAsset.flatMap { URL(string: $0.browser_download_url) }

        return ReleaseInfo(
            version: normalizedVersion,
            tagName: decoded.tag_name,
            releaseName: decoded.name ?? decoded.tag_name,
            releaseNotes: decoded.body ?? "",
            htmlURL: htmlURL,
            zipDownloadURL: zipURL
        )
    }

    public static func evaluate(currentVersion: String, latest: ReleaseInfo) -> UpdateCheckResult {
        guard let currentSemVer = SemanticVersion(parsing: currentVersion),
              let latestSemVer = SemanticVersion(parsing: latest.version) else {
            return latest.version != currentVersion
                ? .updateAvailable(latest)
                : .upToDate(currentVersion: currentVersion)
        }

        if latestSemVer > currentSemVer {
            return .updateAvailable(latest)
        }
        return .upToDate(currentVersion: currentVersion)
    }

    public func checkForUpdates(
        currentVersion: String,
        completion: @escaping (UpdateCheckResult) -> Void
    ) {
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("LidGuard/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let task = session.dataTask(with: request) { data, response, error in
            if let error {
                completion(.failed(error.localizedDescription))
                return
            }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                completion(.failed(UpdateError.httpStatus(http.statusCode).localizedDescription))
                return
            }
            guard let data else {
                completion(.failed(UpdateError.invalidResponse.localizedDescription))
                return
            }

            do {
                let release = try Self.parseRelease(from: data)
                completion(Self.evaluate(currentVersion: currentVersion, latest: release))
            } catch {
                completion(.failed(error.localizedDescription))
            }
        }
        task.resume()
    }

    /// Downloads the release ZIP, extracts LidGuard.app, and spawns a detached helper
    /// that swaps the running bundle after exit and relaunches the updated app.
    public func downloadAndInstall(
        release: ReleaseInfo,
        currentAppURL: URL,
        currentPID: Int32 = ProcessInfo.processInfo.processIdentifier,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        guard currentAppURL.pathExtension == "app" else {
            completion(.failure(UpdateError.notRunningFromAppBundle))
            return
        }

        let parentDir = currentAppURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parentDir.path) else {
            completion(.failure(UpdateError.destinationNotWritable))
            return
        }

        guard let zipURL = release.zipDownloadURL else {
            completion(.failure(UpdateError.missingDownloadAsset))
            return
        }

        let task = session.downloadTask(with: zipURL) { tempZipURL, response, error in
            if let error {
                completion(.failure(error))
                return
            }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                completion(.failure(UpdateError.httpStatus(http.statusCode)))
                return
            }
            guard let tempZipURL else {
                completion(.failure(UpdateError.invalidResponse))
                return
            }

            do {
                let fm = FileManager.default
                let workDir = fm.temporaryDirectory.appendingPathComponent("lidguard-update-\(UUID().uuidString)", isDirectory: true)
                try fm.createDirectory(at: workDir, withIntermediateDirectories: true)

                let localZip = workDir.appendingPathComponent("update.zip")
                try fm.moveItem(at: tempZipURL, to: localZip)

                let extractDir = workDir.appendingPathComponent("extracted", isDirectory: true)
                try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-xk", localZip.path, extractDir.path]
                try unzip.run()
                unzip.waitUntilExit()

                guard unzip.terminationStatus == 0 else {
                    try? fm.removeItem(at: workDir)
                    completion(.failure(UpdateError.extractionFailed))
                    return
                }

                let newAppURL = extractDir.appendingPathComponent("LidGuard.app", isDirectory: true)
                let newExecURL = newAppURL.appendingPathComponent("Contents/MacOS/LidGuard")
                guard fm.isExecutableFile(atPath: newExecURL.path) else {
                    try? fm.removeItem(at: workDir)
                    completion(.failure(UpdateError.invalidAppBundle))
                    return
                }

                let helperScript = """
                #!/bin/sh
                PID="$1"
                SRC="$2"
                DST="$3"
                WORKDIR="$4"
                i=0
                while kill -0 "$PID" 2>/dev/null && [ $i -lt 50 ]; do
                    sleep 0.1
                    i=$((i + 1))
                done
                BACKUP="${DST}.old"
                rm -rf "$BACKUP"
                if mv "$DST" "$BACKUP"; then
                    if /usr/bin/ditto "$SRC" "$DST"; then
                        /usr/bin/xattr -dr com.apple.quarantine "$DST" 2>/dev/null || true
                        rm -rf "$BACKUP"
                    else
                        mv "$BACKUP" "$DST" 2>/dev/null || true
                    fi
                fi
                rm -rf "$WORKDIR"
                /usr/bin/open -a "$DST"
                """

                let scriptURL = workDir.appendingPathComponent("install.sh")
                try helperScript.write(to: scriptURL, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                let launcher = Process()
                launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
                launcher.arguments = [scriptURL.path, "\(currentPID)", newAppURL.path, currentAppURL.path, workDir.path]
                launcher.standardInput = nil
                launcher.standardOutput = nil
                launcher.standardError = nil
                try launcher.run()

                completion(.success(()))
            } catch {
                completion(.failure(error))
            }
        }
        task.resume()
    }
}
