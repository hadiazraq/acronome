import AppKit
import Foundation
import SwiftUI

// MARK: - Views

/// Claude's explanation of one meaning: a button until asked, then the cached note.
@MainActor
struct ExplanationView: View {
    let entry: Entry
    @EnvironmentObject private var claude: ClaudeService
    @EnvironmentObject private var store: UserStore

    var body: some View {
        if let note = store.aiNotes[entry.id] {
            VStack(alignment: .leading, spacing: 10) {
                Divider()
                Text(markdown(note.text))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Label("\(modelDisplay(note.model)) · \(note.date.formatted(date: .abbreviated, time: .omitted)) · not verified",
                          systemImage: "sparkles")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if claude.loading.contains(entry.id) {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Regenerate") { claude.explain(entry) }
                        Button("Copy") { copyToPasteboard(note.text) }
                    }
                }
                .controlSize(.small)
                if let err = claude.errors[entry.id] { Text(err).font(.caption).foregroundStyle(.red) }
            }
        } else if claude.loading.contains(entry.id) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Asking \(ClaudeService.assistantName)…").foregroundStyle(.secondary)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Button { claude.explain(entry) } label: { Label("Explain with \(ClaudeService.assistantName)", systemImage: "sparkles") }
                if let err = claude.errors[entry.id] {
                    Text(err).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func markdown(_ raw: String) -> AttributedString {
        let s = raw.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let t = line.drop(while: { $0 == " " })
            if t.hasPrefix("- ") || t.hasPrefix("* ") { return "•  " + t.dropFirst(2) }
            if t.hasPrefix("#") { return "**" + t.drop(while: { $0 == "#" || $0 == " " }) + "**" }
            return String(line)
        }.joined(separator: "\n")
        return (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
    }
}

/// For an abbreviation that isn't in the database: ask Claude, then save chosen meanings to My Entries.
@MainActor
struct AskClaudeView: View {
    let abbr: String
    @EnvironmentObject private var claude: ClaudeService
    @EnvironmentObject private var store: UserStore

    private var key: String { norm(abbr) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let list = claude.proposals[key] {
                if list.isEmpty {
                    Text("\(ClaudeService.assistantName) doesn’t know a meaning for “\(abbr)” in these fields either.")
                        .foregroundStyle(.secondary)
                } else {
                    Label("\(ClaudeService.assistantName) suggests — not verified", systemImage: "sparkles")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(list) { m in row(m) }
                }
            } else if claude.loading.contains("q:" + key) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Asking \(ClaudeService.assistantName)…").foregroundStyle(.secondary)
                }
            } else {
                Button { claude.lookup(abbr) } label: { Label("Ask \(ClaudeService.assistantName)", systemImage: "sparkles") }
                    .help("Ask \(ClaudeService.assistantName) what “\(abbr)” can stand for")
            }
            if let err = claude.errors["q:" + key] {
                Text(err).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: 520)
    }

    private func saved(_ m: AIMeaning) -> Bool {
        store.mine.contains { norm($0.a) == key && $0.l.lowercased() == m.long.lowercased() }
    }

    private func row(_ m: AIMeaning) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(m.long).fontWeight(.semibold)
                if let d = m.definition, !d.isEmpty { Text(d).font(.callout) }
                HStack(spacing: 6) {
                    if let f = m.field { Text(fieldName(f)) }
                    if let c = m.confidence { Text("· \(c) confidence") }
                    if let g = m.german, !g.isEmpty { Text("· German: \(g)") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if saved(m) {
                Label("Saved", systemImage: "checkmark").font(.callout).foregroundStyle(.secondary)
            } else {
                Button("Save to My Entries") { save(m) }.controlSize(.small)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func save(_ m: AIMeaning) {
        var e = MineEntry.blank(abbr: abbr)
        e.l = m.long
        e.f = fieldNames.contains { $0.key == m.field } ? m.field : "gen_bio"
        e.d = m.definition
        e.de = (m.german?.isEmpty ?? true) ? nil : m.german
        e.src = "\(ClaudeService.modelLabel), \(Date().formatted(date: .abbreviated, time: .omitted)) — not verified"
        e.ai = true
        store.upsertMine(e, addCard: false)
    }
}

/// Main-window sheet with an entry and its explanation.
@MainActor
struct ExplainSheet: View {
    let entry: Entry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    EntryDetail(entry: entry, compact: true)
                    ExplanationView(entry: entry)
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 600, height: 560)
    }
}

/// Settings → AI assistant (Claude or Google AI Studio).
@MainActor
struct ClaudeSettingsSection: View {
    @EnvironmentObject private var claude: ClaudeService
    @AppStorage("claudeProvider") private var provider = ClaudeService.provider.rawValue
    @AppStorage("claudeModel") private var model = ClaudeModel.sonnet.rawValue
    @AppStorage("geminiModel") private var geminiModel = GeminiModel.balanced.rawValue
    @AppStorage("geminiCustomModel") private var geminiCustom = ""
    @AppStorage("claudeCLIPath") private var cliPath = ""
    @State private var keyDraft = ""
    @State private var hasKey = [ClaudeProvider.api: Keychain.read(.api) != nil, .gemini: Keychain.read(.gemini) != nil]
    @State private var testResult: String?
    @State private var testing = false

    private var current: ClaudeProvider { ClaudeProvider(rawValue: provider) ?? .api }

    var body: some View {
        Section {
            Picker("Assistant", selection: $provider) {
                ForEach(ClaudeProvider.allCases) { Text($0.label).tag($0.rawValue) }
            }
            .onChange(of: provider) { _, _ in keyDraft = ""; testResult = nil }
            if current == .cli {
                LabeledContent("Claude Code") {
                    TextField("", text: $cliPath, prompt: Text(ClaudeService.detectCLI() ?? "Path to claude"))
                        .frame(minWidth: 200)
                }
            } else {
                keyRow(current)
            }
            if current == .gemini {
                Picker("Model", selection: $geminiModel) {
                    ForEach(GeminiModel.allCases) { Text($0.label).tag($0.rawValue) }
                }
                LabeledContent("Model ID") {
                    TextField("", text: $geminiCustom, prompt: Text("Optional, e.g. \(GeminiModel.balanced.apiID)"))
                        .frame(minWidth: 200)
                }
            } else {
                Picker("Model", selection: $model) {
                    ForEach(ClaudeModel.allCases) { Text($0.label).tag($0.rawValue) }
                }
            }
            HStack {
                Button("Test Connection") {
                    testing = true
                    testResult = nil
                    Task {
                        testResult = await claude.test()
                        testing = false
                    }
                }
                .disabled(testing)
                if testing { ProgressView().controlSize(.small) }
            }
            if let testResult {
                Text(testResult).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("AI assistant")
        } footer: {
            Text("Used only when you ask: Explain (⌘E in the quick panel) and Ask for abbreviations that aren’t in the database. The abbreviation, its meaning and field are sent to the provider you choose; on Google’s free tier, check Google’s terms on data use. Answers are marked as not verified; explanations are saved on this Mac.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func keyRow(_ p: ClaudeProvider) -> some View {
        if hasKey[p] == true {
            LabeledContent("API key") {
                HStack {
                    Text("Saved in Keychain").foregroundStyle(.secondary)
                    Button("Remove") { Keychain.delete(p); hasKey[p] = false }
                }
            }
        } else {
            LabeledContent("API key") {
                HStack {
                    SecureField(p == .gemini ? "AIza…" : "sk-ant-…", text: $keyDraft).frame(minWidth: 160)
                    Button("Save") {
                        hasKey[p] = Keychain.save(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines), for: p)
                        keyDraft = ""
                    }
                    .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
