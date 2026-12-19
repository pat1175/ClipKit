import AppKit
import Observation
import Security

struct AppRelease: Sendable, Equatable {
    let version: String
    let pageURL: URL
    let downloadURL: URL?
}

/// Checks GitHub Releases for a newer version and installs it in place: download the zip, verify the
/// bundle and its code signature, swap it with the running app, relaunch.
@MainActor
@Observable
final class Updater {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(AppRelease)
        case installing(AppRelease)
        case failed(String, AppRelease?)
    }

    nonisolated static let latestReleaseAPI = URL(string: "https://api.github.com/repos/pat1175/ClipKit/releases/latest")!
    static var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    private(set) var status: Status = .idle

    var automaticChecks: Bool {
        didSet {
            defaults.set(automaticChecks, forKey: Self.automaticChecksKey)
            scheduleAutomaticChecks()
        }
    }

    var availableRelease: AppRelease? {
        if case .available(let release) = status { release } else { nil }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var timer: Timer?
    private static let automaticChecksKey = "automaticUpdateChecks"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Self.automaticChecksKey: true])
        automaticChecks = defaults.bool(forKey: Self.automaticChecksKey)
    }

    func start() {
        scheduleAutomaticChecks()
    }

    /// Daily check plus one shortly after launch. Background failures stay silent.
    private func scheduleAutomaticChecks() {
        timer?.invalidate()
        timer = nil
        guard automaticChecks else { return }
        let timer = Timer(timeInterval: 24 * 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkInBackground() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        Task {
            try? await Task.sleep(for: .seconds(10))
            checkInBackground()
        }
    }

    private func checkInBackground() {
        Task { await check(userInitiated: false) }
    }

    func check(userInitiated: Bool) async {
        switch status {
        case .checking, .installing: return
        default: break
        }
        let previous = status
        status = .checking
        do {
            let release = try await Self.fetchLatestRelease()
            status = Self.isVersion(release.version, newerThan: Self.currentVersion) ? .available(release) : .upToDate
        } catch {
            status = userInitiated ? .failed("Couldn't check for updates: \(error.localizedDescription)", nil) : previous
        }
    }

    func install() async {
        guard let release = availableRelease else { return }
        guard let downloadURL = release.downloadURL, Self.canReplaceRunningApp else {
            NSWorkspace.shared.open(release.pageURL)
            return
        }
        status = .installing(release)
        do {
            let newApp = try await Self.downloadAndVerify(downloadURL, expectedVersion: release.version)
            _ = try FileManager.default.replaceItemAt(Bundle.main.bundleURL, withItemAt: newApp)
            try Self.relaunch()
        } catch {
            status = .failed("Update failed: \(error.localizedDescription)", release)
        }
    }

    // MARK: Checking

    private struct GitHubRelease: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadUrl: URL
        }
        let tagName: String
        let htmlUrl: URL
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]
    }

    enum UpdateError: LocalizedError {
        case badResponse(Int)
        case unexpectedContent(String)

        var errorDescription: String? {
            switch self {
            case .badResponse(let code): "GitHub answered with HTTP \(code)."
            case .unexpectedContent(let detail): detail
            }
        }
    }

    nonisolated private static func fetchLatestRelease() async throws -> AppRelease {
        var request = URLRequest(url: latestReleaseAPI)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ClipKit", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw UpdateError.badResponse(code) }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let release = try decoder.decode(GitHubRelease.self, from: data)
        let version = release.tagName.hasPrefix("v") ? String(release.tagName.dropFirst()) : release.tagName
        return AppRelease(
            version: version,
            pageURL: release.htmlUrl,
            downloadURL: release.assets.first { $0.name.hasSuffix(".zip") }?.browserDownloadUrl)
    }

    /// Numeric dotted comparison: 1.10.0 > 1.9.2, 1.1 == 1.1.0.
    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let lhs = index < a.count ? a[index] : 0
            let rhs = index < b.count ? b[index] : 0
            if lhs != rhs { return lhs > rhs }
        }
        return false
    }

    // MARK: Installing

    /// In-place replacement needs a writable location; a translocated (quarantined, never moved) copy is read-only.
    private static var canReplaceRunningApp: Bool {
        let bundle = Bundle.main.bundleURL
        return !bundle.path.contains("/AppTranslocation/")
            && FileManager.default.isWritableFile(atPath: bundle.deletingLastPathComponent().path)
            && FileManager.default.isWritableFile(atPath: bundle.path)
    }

    nonisolated private static func downloadAndVerify(_ url: URL, expectedVersion: String) async throws -> URL {
        let (downloaded, response) = try await URLSession.shared.download(from: url)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw UpdateError.badResponse(code) }

        let work = FileManager.default.temporaryDirectory.appendingPathComponent("ClipKitUpdate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let zip = work.appendingPathComponent("ClipKit.zip")
        try FileManager.default.moveItem(at: downloaded, to: zip)
        try run("/usr/bin/ditto", ["-x", "-k", zip.path, work.path])

        let app = work.appendingPathComponent("ClipKit.app")
        guard let bundle = Bundle(url: app),
              bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
              bundle.infoDictionary?["CFBundleShortVersionString"] as? String == expectedVersion
        else { throw UpdateError.unexpectedContent("The downloaded file is not ClipKit \(expectedVersion).") }
        try verifySignature(of: app)
        return app
    }

    /// The new bundle must have a valid signature and, when this copy is Developer ID signed, the same team.
    nonisolated private static func verifySignature(of app: URL) throws {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else {
            throw UpdateError.unexpectedContent("The downloaded app is not signed.")
        }
        var requirement: SecRequirement?
        if let team = currentTeamID() {
            let text = "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
            guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess else {
                throw UpdateError.unexpectedContent("Cannot build the signature requirement.")
            }
        }
        guard SecStaticCodeCheckValidity(code, [], requirement) == errSecSuccess else {
            throw UpdateError.unexpectedContent("The downloaded app's signature is invalid or from another developer.")
        }
    }

    nonisolated private static func currentTeamID() -> String? {
        var running: SecCode?
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &running) == errSecSuccess, let running,
              SecCodeCopyStaticCode(running, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    /// Waits for this process to exit, then opens the (replaced) bundle again.
    private static func relaunch() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"",
            Bundle.main.bundleURL.path,
        ]
        try process.run()
        NSApp.terminate(nil)
    }

    nonisolated private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError.unexpectedContent("\(tool) failed with status \(process.terminationStatus).")
        }
    }
}
