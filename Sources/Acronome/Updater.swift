import CryptoKit
import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A newer GitHub release with the one file this platform uses.
struct UpdateInfo: Equatable {
    let version: String
    let notes: String
    let pageURL: URL
    let assetName: String
    let assetURL: URL
    let size: Int64
    /// Lower-case hex SHA-256 that GitHub computed for the asset.
    let sha256: String
}

enum Updates {
    static let repo = "hadiazraq/acronome"
    static let apiURL = URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!
    static let releasesPage = URL(string: "https://github.com/\(repo)/releases/latest")!

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    #if os(macOS)
    static let assetName = "Acronome-mac.zip"
    #else
    static let assetName = "Acronome-iPhone.ipa"
    #endif

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    /// Compares dotted numeric versions ("1.0" equals "1.0.0"; a leading "v" is ignored). Returns <0, 0 or >0.
    static func compare(_ a: String, _ b: String) -> Int {
        func parts(_ v: String) -> [Int] {
            var s = v.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
            return s.split(whereSeparator: { ".-+".contains($0) }).map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        }
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l < r ? -1 : 1 }
        }
        return 0
    }

    private struct Asset: Decodable {
        var name: String = ""
        var size: Int64 = 0
        var browser_download_url: String = ""
        var digest: String?
    }
    private struct Release: Decodable {
        var tag_name: String = ""
        var body: String?
        var html_url: String = ""
        var draft: Bool = false
        var prerelease: Bool = false
        var assets: [Asset] = []
    }

    /// Reads GitHub's "latest release" answer. Returns nil if it is not newer than `current` or has no file for
    /// `assetName`. Throws if the answer is unreadable or the file cannot be trusted (no checksum, or not hosted
    /// on this repository's GitHub releases).
    static func parseLatest(_ data: Data, current: String, assetName: String) throws -> UpdateInfo? {
        guard let r = try? JSONDecoder().decode(Release.self, from: data) else {
            throw Failure(message: "GitHub’s answer could not be read.")
        }
        if r.draft || r.prerelease || r.tag_name.isEmpty { return nil }
        if compare(r.tag_name, current) <= 0 { return nil }
        guard let a = r.assets.first(where: { $0.name == assetName }) else { return nil }
        let sha = (a.digest ?? "").replacingOccurrences(of: "sha256:", with: "").lowercased()
        guard sha.count == 64, sha.allSatisfy({ $0.isHexDigit }) else {
            throw Failure(message: "This release has no checksum for \(assetName), so it was not installed. Download it from the release page instead.")
        }
        guard a.browser_download_url.hasPrefix("https://github.com/\(repo)/releases/download/"), let assetURL = URL(string: a.browser_download_url) else {
            throw Failure(message: "The download address is not on this project’s GitHub releases.")
        }
        var version = r.tag_name
        if version.hasPrefix("v") || version.hasPrefix("V") { version.removeFirst() }
        return UpdateInfo(version: version, notes: (r.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                          pageURL: URL(string: r.html_url) ?? releasesPage, assetName: a.name, assetURL: assetURL, size: a.size, sha256: sha)
    }

    static func check(current: String = currentVersion, assetName: String = assetName) async throws -> UpdateInfo? {
        var req = URLRequest(url: apiURL, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw Failure(message: "GitHub answered HTTP \(http.statusCode).")
            }
            return try parseLatest(data, current: current, assetName: assetName)
        } catch let f as Failure {
            throw f
        } catch {
            throw Failure(message: "Could not reach GitHub (\(error.localizedDescription)). Check your connection and try again.")
        }
    }

    /// Downloads the release file and checks its SHA-256 before anything is installed.
    static func download(_ info: UpdateInfo, progress: @escaping @Sendable (Double?) -> Void) async throws -> Data {
        var data = Data()
        do {
            let (bytes, response) = try await URLSession.shared.bytes(from: info.assetURL)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw Failure(message: "The server answered HTTP \(http.statusCode).")
            }
            let total = response.expectedContentLength
            if total > 0 { data.reserveCapacity(Int(total)) }
            var since = 0
            for try await b in bytes {
                data.append(b)
                since += 1
                if since >= 65_536 { since = 0; progress(total > 0 ? min(1, Double(data.count) / Double(total)) : nil) }
            }
        } catch let f as Failure {
            throw f
        } catch {
            throw Failure(message: "Could not download the update (\(error.localizedDescription)). Check your connection and try again.")
        }
        return try verify(data, against: info)
    }

    static func verify(_ data: Data, against info: UpdateInfo) throws -> Data {
        let hex = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard hex == info.sha256 else {
            throw Failure(message: "The downloaded file does not match its checksum, so it was discarded.")
        }
        return data
    }
}

#if os(macOS)
/// Replaces the running app with the one inside a verified zip. The swap happens in a tiny shell script that waits
/// for this process to quit, so the app is never replaced while it is running, and it puts the old copy back if
/// the swap fails.
enum UpdateSwap {
    struct Prepared { let script: String; let args: [String]; let staging: URL }

    static func prepare(zip: Data, target: URL, bundleID: String, currentVersion: String, pid: Int32) throws -> Prepared {
        guard target.pathExtension == "app" else {
            throw Updates.Failure(message: "This copy of Acronome is not an installed app, so it cannot replace itself. Download the update from the release page.")
        }
        let parent = target.deletingLastPathComponent().path
        guard FileManager.default.isWritableFile(atPath: parent) else {
            throw Updates.Failure(message: "Acronome cannot write to \(parent). Download the update from the release page and replace the app yourself.")
        }
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("acronome-update-\(UUID().uuidString)")
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        let zipURL = staging.appendingPathComponent("update.zip")
        try zip.write(to: zipURL)
        let out = staging.appendingPathComponent("x")
        try run("/usr/bin/ditto", ["-x", "-k", zipURL.path, out.path])
        let newApp = out.appendingPathComponent("Acronome.app")
        guard fm.fileExists(atPath: newApp.path),
              let plist = NSDictionary(contentsOf: newApp.appendingPathComponent("Contents/Info.plist")),
              plist["CFBundleIdentifier"] as? String == bundleID,
              let v = plist["CFBundleShortVersionString"] as? String, Updates.compare(v, currentVersion) > 0
        else { throw Updates.Failure(message: "The update file does not contain a newer Acronome, so it was not installed.") }
        do { try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", newApp.path]) }
        catch { throw Updates.Failure(message: "The new app’s signature is not valid, so it was not installed.") }
        let backup = staging.appendingPathComponent("old.app")
        let script = """
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        mv "$2" "$4" && mv "$3" "$2" && open "$2" && rm -rf "$5" && exit 0
        [ -e "$4" ] && [ ! -e "$2" ] && mv "$4" "$2" && open "$2"
        """
        return Prepared(script: script, args: ["sh", String(pid), target.path, newApp.path, backup.path, staging.path], staging: staging)
    }

    static func launch(_ p: Prepared) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", p.script] + p.args
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
    }

    @discardableResult
    private static func run(_ tool: String, _ args: [String]) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Updates.Failure(message: "\(URL(fileURLWithPath: tool).lastPathComponent) failed (\(p.terminationStatus)).") }
        return p.terminationStatus
    }
}
#endif

/// Drives the update check and install for the UI (Mac and iPhone).
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum Status: Equatable {
        case idle, checking, upToDate
        case available(UpdateInfo)
        case downloading(UpdateInfo, Double?)
        case handoff(String)
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    /// Set when the automatic check on launch finds a newer version, so the UI can offer it once.
    @Published var announce: UpdateInfo?
    @Published var auto: Bool { didSet { UserDefaults.standard.set(auto, forKey: "autoUpdateCheck") } }

    private init() {
        UserDefaults.standard.register(defaults: ["autoUpdateCheck": true])
        auto = UserDefaults.standard.bool(forKey: "autoUpdateCheck")
    }

    var currentVersion: String { Updates.currentVersion }

    func check(manual: Bool) {
        if !manual && !auto { return }
        switch status { case .checking, .downloading: return; default: break }
        status = .checking
        Task {
            do {
                if let info = try await Updates.check() {
                    status = .available(info)
                    if !manual { announce = info }
                } else {
                    status = manual ? .upToDate : .idle
                }
            } catch {
                status = manual ? .failed(error.localizedDescription) : .idle
            }
        }
    }

    func dismiss() {
        switch status { case .failed, .upToDate, .handoff: status = .idle; default: break }
    }

    func install() {
        guard case .available(let info) = status else { return }
        #if os(macOS)
        status = .downloading(info, 0)
        Task {
            do {
                let data = try await Updates.download(info) { [weak self] f in Task { @MainActor in self?.status = .downloading(info, f) } }
                let prepared = try UpdateSwap.prepare(zip: data, target: Bundle.main.bundleURL, bundleID: Bundle.main.bundleIdentifier ?? "",
                                                      currentVersion: currentVersion, pid: ProcessInfo.processInfo.processIdentifier)
                try UpdateSwap.launch(prepared)
                status = .handoff("Installing \(info.version)… Acronome will restart.")
                try? await Task.sleep(nanoseconds: 600_000_000)
                NSApp.terminate(nil)
            } catch {
                status = .failed(error.localizedDescription)
            }
        }
        #else
        // An iPhone app cannot replace itself. Open the .ipa so it can be passed to AltStore or AltServer.
        UIApplication.shared.open(info.assetURL)
        status = .handoff("The file is downloading in Safari. Open it in AltStore, or install it with AltServer.")
        #endif
    }
}
