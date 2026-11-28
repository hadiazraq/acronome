#if canImport(AppKit)
import AppKit
#endif
import Foundation
import Security
import SwiftUI

// MARK: - Settings

enum ClaudeProvider: String, CaseIterable, Identifiable {
    case api, cli, gemini
    var id: String { rawValue }
    var label: String {
        switch self {
        case .api: return "Claude — Anthropic API key"
        case .cli: return "Claude — Claude Code (your plan)"
        case .gemini: return "Google AI Studio — Gemini API key"
        }
    }
    /// Name shown on buttons, e.g. “Ask Claude”.
    var assistant: String { self == .gemini ? "Gemini" : "Claude" }
}

enum ClaudeModel: String, CaseIterable, Identifiable {
    case haiku, sonnet, opus
    var id: String { rawValue }
    var label: String {
        switch self {
        case .haiku: return "Haiku 5.5 — fastest"
        case .sonnet: return "Sonnet 5.5 — balanced"
        case .opus: return "Opus 5.5 — most thorough"
        }
    }
    var apiID: String { "claude-\(rawValue)-5-5" }
    var shortName: String { rawValue.capitalized + " 5.5" }
}

enum GeminiModel: String, CaseIterable, Identifiable {
    case fast, balanced, thorough
    var id: String { rawValue }
    var label: String {
        switch self {
        case .fast: return "Gemini 3.5 Flash-Lite — fastest"
        case .balanced: return "Gemini 3.8 Flash — balanced"
        case .thorough: return "Gemini 4 Argon — most thorough"
        }
    }
    var apiID: String {
        switch self {
        case .fast: return "gemini-3.5-flash-lite"
        case .balanced: return "gemini-3.8-flash"
        case .thorough: return "gemini-4-argon"
        }
    }
    var shortName: String {
        switch self {
        case .fast: return "Gemini 3.5 Flash-Lite"
        case .balanced: return "Gemini 3.8 Flash"
        case .thorough: return "Gemini 4 Argon"
        }
    }
}

/// Old notes stored “Sonnet 5.5”; new ones store the full label.
func modelDisplay(_ m: String) -> String {
    m.hasPrefix("Claude") || m.lowercased().hasPrefix("gemini") ? m : "Claude " + m
}

enum Keychain {
    private static let service = (Bundle.main.bundleIdentifier ?? "io.github.acronome.app") + ".anthropic"

    private static func account(_ p: ClaudeProvider) -> String { p == .gemini ? "gemini-api-key" : "api-key" }

    static func read(_ p: ClaudeProvider = .api) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account(p), kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    @discardableResult
    static func save(_ key: String, for p: ClaudeProvider = .api) -> Bool {
        delete(p)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account(p), kSecValueData as String: Data(key.utf8)]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ p: ClaudeProvider = .api) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account(p)]
        SecItemDelete(q as CFDictionary)
    }
}

struct ClaudeError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// A meaning Claude proposes for an abbreviation that isn't in the database.
struct AIMeaning: Codable, Hashable, Identifiable {
    var long: String
    var field: String?
    var definition: String?
    var german: String?
    var confidence: String?
    var id: String { long }
}

private struct AIMeaningList: Codable { var meanings: [AIMeaning] }

// MARK: - Service

@MainActor
final class ClaudeService: ObservableObject {
    @Published private(set) var loading = Set<String>()
    @Published private(set) var errors: [String: String] = [:]
    @Published private(set) var proposals: [String: [AIMeaning]] = [:]   // keyed by norm(abbreviation)

    private let store: UserStore

    init(store: UserStore) { self.store = store }

    static var provider: ClaudeProvider {
        if let raw = UserDefaults.standard.string(forKey: "claudeProvider"), let p = ClaudeProvider(rawValue: raw) { return p }
        if Keychain.read(.api) != nil { return .api }
        if Keychain.read(.gemini) != nil { return .gemini }
        #if os(macOS)
        return .cli
        #else
        return .api
        #endif
    }

    static var geminiModel: GeminiModel {
        GeminiModel(rawValue: UserDefaults.standard.string(forKey: "geminiModel") ?? "") ?? .balanced
    }

    /// A model ID typed in Settings overrides the preset (Google renames models often).
    static var geminiModelID: String {
        var custom = (UserDefaults.standard.string(forKey: "geminiCustomModel") ?? "").trimmingCharacters(in: .whitespaces)
        if custom.hasPrefix("models/") { custom.removeFirst(7) }
        return custom.isEmpty ? geminiModel.apiID : custom
    }

    /// Label stored with answers and shown under them, e.g. “Claude Sonnet 5.5”.
    static var modelLabel: String {
        if provider == .gemini {
            let custom = (UserDefaults.standard.string(forKey: "geminiCustomModel") ?? "").trimmingCharacters(in: .whitespaces)
            return custom.isEmpty ? geminiModel.shortName : geminiModelID
        }
        return "Claude " + model.shortName
    }

    static var assistantName: String { provider.assistant }

    static var model: ClaudeModel {
        ClaudeModel(rawValue: UserDefaults.standard.string(forKey: "claudeModel") ?? "") ?? .sonnet
    }

#if os(macOS)
    static func detectCLI() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [UserDefaults.standard.string(forKey: "claudeCLIPath") ?? "",
                          "\(home)/.local/bin/claude", "\(home)/.claude/local/claude",
                          "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "\(home)/.npm-global/bin/claude"]
        return candidates.first { !$0.isEmpty && FileManager.default.isExecutableFile(atPath: $0) }
    }
#endif

    // MARK: Prompts

    private static let explainSystem = """
    You write glossary notes on abbreviations in biology, neuroscience and biomedical research for graduate \
    students and researchers in the life sciences. Be formal, precise and research-level. Use Markdown, with these bold headings \
    on their own lines, each followed by short text or "- " bullets: **Definition**, **Mechanism and context**, \
    **In the literature** (how papers use the term, typical measures or methods), **Related terms**, **German**, \
    **Key references**. Keep it under 260 words. Explain only the meaning you are given. For references, list 1–3 \
    real, well-known papers or reviews in APA 7 with DOI; if you are not certain a reference or DOI exists, leave it \
    out rather than guess. Write nothing before the first heading.
    """

    private static var lookupSystem: String {
        let codes = fieldNames.map(\.key).joined(separator: ", ")
        return """
        You expand abbreviations used in biology, neuroscience and biomedical research. Reply with JSON only — no \
        prose, no code fence — in exactly this shape: {"meanings":[{"long":"full form","field":"one of: \(codes)",\
        "definition":"one sentence, at most 25 words","german":"German term or empty string",\
        "confidence":"high|medium|low"}]}. List up to 5 meanings in these fields, most common first. If the context \
        names a field, put meanings from that field first. Never invent a meaning; if you know none, return \
        {"meanings":[]}.
        """
    }

    // MARK: Actions

    func explain(_ e: Entry) {
        guard !loading.contains(e.id) else { return }
        loading.insert(e.id)
        errors[e.id] = nil
        var prompt = "Abbreviation: \(e.abbr)\nMeaning: \(e.long)"
        let fields = e.fields.filter { $0 != "gen_bio" }.map(fieldName)
        if !fields.isEmpty { prompt += "\nField: \(fields.joined(separator: ", "))" }
        if !e.definition.isEmpty { prompt += "\nShort definition already on file: \(e.definition)" }
        if let g = e.geneSummary { prompt += "\nThis is a human gene symbol (HGNC): \(g)" }
        let label = Self.modelLabel
        Task {
            do {
                let text = try await complete(system: Self.explainSystem, prompt: prompt, maxTokens: 900)
                store.setNote(AINote(text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                     model: label, date: Date()), for: e.id)
            } catch {
                errors[e.id] = error.localizedDescription
            }
            loading.remove(e.id)
        }
    }

    func lookup(_ abbr: String) {
        let key = "q:" + norm(abbr)
        guard !loading.contains(key) else { return }
        loading.insert(key)
        errors[key] = nil
        Task {
            do {
                let raw = try await complete(system: Self.lookupSystem, prompt: "Abbreviation: \(abbr)", maxTokens: 700)
                guard let start = raw.firstIndex(of: "{"), let end = raw.lastIndex(of: "}"),
                      let data = String(raw[start...end]).data(using: .utf8) else {
                    throw ClaudeError(message: "Claude’s answer couldn’t be read. Try again.")
                }
                let list = try JSONDecoder().decode(AIMeaningList.self, from: data)
                proposals[norm(abbr)] = list.meanings.filter { !$0.long.trimmingCharacters(in: .whitespaces).isEmpty }
            } catch let e as ClaudeError {
                errors[key] = e.message
            } catch {
                errors[key] = error.localizedDescription
            }
            loading.remove(key)
        }
    }

    func test() async -> String {
        do {
            let r = try await complete(system: "Answer in at most five words.", prompt: "Expand the abbreviation LTP in neuroscience.", maxTokens: 30)
            return "Connected — \(Self.modelLabel) replied: “\(r.trimmingCharacters(in: .whitespacesAndNewlines))”"
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: Transport

    func complete(system: String, prompt: String, maxTokens: Int) async throws -> String {
        switch Self.provider {
        case .api: return try await callAPI(system: system, prompt: prompt, maxTokens: maxTokens)
        case .gemini: return try await callGemini(system: system, prompt: prompt, maxTokens: maxTokens)
        case .cli:
            #if os(macOS)
            return try await callCLI(system: system, prompt: prompt)
            #else
            throw ClaudeError(message: "Claude Code isn’t available on iPhone. Use an API key in Settings.")
            #endif
        }
    }

    private func callAPI(system: String, prompt: String, maxTokens: Int) async throws -> String {
        guard let key = Keychain.read(), !key.isEmpty else {
            throw ClaudeError(message: "No API key saved. Add one in Settings.")
        }
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        let body: [String: Any] = ["model": Self.model.apiID, "max_tokens": maxTokens, "system": system,
                                   "messages": [["role": "user", "content": prompt]]]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let msg = (obj?["error"] as? [String: Any])?["message"] as? String ?? "HTTP \(status)"
            throw ClaudeError(message: "Anthropic API: \(msg)")
        }
        let blocks = obj?["content"] as? [[String: Any]] ?? []
        let text = blocks.compactMap { ($0["type"] as? String) == "text" ? $0["text"] as? String : nil }.joined()
        guard !text.isEmpty else { throw ClaudeError(message: "Claude returned an empty answer.") }
        return text
    }

    private func callGemini(system: String, prompt: String, maxTokens: Int) async throws -> String {
        guard let key = Keychain.read(.gemini), !key.isEmpty else {
            throw ClaudeError(message: "No Google AI Studio key saved. Add one in Settings.")
        }
        let id = Self.geminiModelID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? Self.geminiModelID
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(id):generateContent") else {
            throw ClaudeError(message: "The Gemini model ID isn’t valid.")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        // Gemini 3.x models “think” first and that counts against the output limit, so leave generous headroom.
        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": [["role": "user", "parts": [["text": prompt]]]],
            "generationConfig": ["maxOutputTokens": max(2048, maxTokens * 4)]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let msg = (obj?["error"] as? [String: Any])?["message"] as? String ?? "HTTP \(status)"
            throw ClaudeError(message: "Google AI Studio: \(msg)")
        }
        let cand = (obj?["candidates"] as? [[String: Any]])?.first
        let parts = (cand?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
        let text = parts.compactMap { ($0["thought"] as? Bool) == true ? nil : $0["text"] as? String }.joined()
        if text.isEmpty {
            if let block = (obj?["promptFeedback"] as? [String: Any])?["blockReason"] as? String {
                throw ClaudeError(message: "Google blocked this request (\(block)).")
            }
            if (cand?["finishReason"] as? String) == "MAX_TOKENS" {
                throw ClaudeError(message: "Gemini ran out of tokens while thinking. Try again or pick a faster model.")
            }
            throw ClaudeError(message: "Gemini returned an empty answer.")
        }
        return text
    }

#if os(macOS)
    private func callCLI(system: String, prompt: String) async throws -> String {
        guard let path = Self.detectCLI() else {
            throw ClaudeError(message: "Claude Code wasn’t found. Install it, set its path in Settings → Claude, or use an API key.")
        }
        let model = Self.model.rawValue
        let out: Data = try await Task.detached(priority: .userInitiated) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = ["-p", prompt, "--model", model, "--output-format", "json", "--tools", "",
                           "--no-session-persistence", "--strict-mcp-config", "--setting-sources", "",
                           "--system-prompt", system]
            p.currentDirectoryURL = FileManager.default.temporaryDirectory
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = (URL(fileURLWithPath: path).deletingLastPathComponent().path) + ":/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin"
            p.environment = env
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = Pipe()
            try p.run()
            let watchdog = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 150, execute: watchdog)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            watchdog.cancel()
            return data
        }.value
        guard let obj = (try? JSONSerialization.jsonObject(with: out)) as? [String: Any] else {
            throw ClaudeError(message: "Claude Code gave no readable answer.")
        }
        let result = obj["result"] as? String ?? ""
        if (obj["is_error"] as? Bool) == true {
            var msg = "Claude Code: \(result.isEmpty ? "request failed" : result)"
            if result.localizedCaseInsensitiveContains("auth") {
                msg += " — open Terminal, run `claude`, and log in again."
            }
            throw ClaudeError(message: msg)
        }
        guard !result.isEmpty else { throw ClaudeError(message: "Claude returned an empty answer.") }
        return result
    }
#endif
}
