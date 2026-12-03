import SwiftUI
import UniformTypeIdentifiers

// MARK: - Expand

struct ExpandView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var store: UserStore
    @State private var text = ""
    @State private var result: ExpansionResult?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section("Text") {
                    TextEditor(text: $text)
                        .frame(minHeight: 150)
                        .focused($focused)
                        .autocorrectionDisabled()
                    HStack {
                        Button("Paste") { text = UIPasteboard.general.string ?? text }
                        Button("Example") { text = Expander.example }
                        Spacer()
                        Button("Expand") { focused = false; result = Expander.run(text, library: library) }
                            .buttonStyle(.borderedProminent)
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !library.isLoaded)
                    }
                    .buttonStyle(.bordered)
                }
                if let r = result {
                    if r.keys.isEmpty {
                        Section { Text("No abbreviations found.").foregroundStyle(.secondary) }
                    } else {
                        Section("\(r.keys.count) abbreviations") {
                            ForEach(r.keys, id: \.self) { k in row(k, r) }
                        }
                        Section {
                            Button { copyText(r.glossaryText()) } label: { Label("Copy glossary", systemImage: "list.bullet") }
                            Button { copyText(r.expandedText()) } label: { Label("Copy text with first-use expansions (APA)", systemImage: "doc.on.doc") }
                        }
                    }
                }
            }
            .navigationTitle("Expand")
            .scrollDismissesKeyboard(.interactively)
        }
    }

    @ViewBuilder private func row(_ k: String, _ r: ExpansionResult) -> some View {
        let c = r.chosen(k)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(k).font(.headline)
                if r.defs[k] != nil { Text("defined in text").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                if let e = c.entry {
                    Button { store.toggleCard(e) } label: {
                        Image(systemName: store.hasCard(e.id) ? "rectangle.stack.fill" : "rectangle.stack.badge.plus")
                    }
                    .buttonStyle(.borderless)
                } else if r.defs[k] != nil {
                    Button { _ = store.addLocalCard(abbr: k, long: c.long) } label: {
                        Image(systemName: "rectangle.stack.badge.plus")
                    }
                    .buttonStyle(.borderless)
                }
            }
            if r.defs[k] == nil, let s = r.senses[k], s.count > 1 {
                Picker("Meaning", selection: Binding(
                    get: { min(result?.choice[k] ?? 0, s.count - 1) },
                    set: { result?.choice[k] = $0 })) {
                    ForEach(Array(s.enumerated()), id: \.offset) { i, e in Text(e.long).tag(i) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(c.long)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Cards

struct CardsView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var store: UserStore
    @State private var revealed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let id = store.dueIDs.first, let card = store.cards[id] {
                    Text("\(store.dueIDs.count) due · \(store.cards.count) total")
                        .font(.footnote).foregroundStyle(.secondary)
                    cardFace(card)
                    if revealed {
                        HStack(spacing: 10) {
                            gradeButton("Again", 1, .red, id)
                            gradeButton("Hard", 2, .orange, id)
                            gradeButton("Good", 3, .green, id)
                            gradeButton("Easy", 4, .blue, id)
                        }
                    } else {
                        Button("Show answer") { withAnimation(.snappy) { revealed = true } }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                    }
                } else {
                    empty
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Cards")
        }
    }

    private func cardFace(_ c: Card) -> some View {
        VStack(spacing: 14) {
            Text(c.a).font(.system(size: 44, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
            if revealed {
                Divider()
                Text(c.l).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                if let d = c.d, !d.isEmpty { Text(d).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                if let de = c.de, !de.isEmpty { Text("German: \(de)").font(.callout).foregroundStyle(.secondary) }
                if let f = c.f?.filter({ $0 != "gen_bio" }).prefix(2).map(fieldName), !f.isEmpty {
                    Text(f.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 240)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { revealed = true } }
    }

    private func gradeButton(_ title: String, _ g: Int, _ color: Color, _ id: String) -> some View {
        Button {
            store.grade(id, g)
            revealed = false
        } label: { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent).tint(color).controlSize(.large)
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: store.cards.isEmpty ? "rectangle.stack" : "checkmark.circle")
                .font(.system(size: 48)).foregroundStyle(.secondary)
            Text(store.cards.isEmpty ? "No flashcards yet" : "All done for now").font(.title3.weight(.semibold))
            Text(store.cards.isEmpty ? "Add cards from an abbreviation’s detail page, or start with a set of hand-checked ones."
                                     : "Come back later, or review everything again.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("Add 10 hand-checked abbreviations") {
                let pick = library.randomCore(field: nil, excluding: Set(store.cards.keys), count: 10)
                store.addCards(pick)
            }
            .buttonStyle(.borderedProminent).disabled(!library.isLoaded)
            if !store.cards.isEmpty {
                Button("Review all again") { store.makeAllDue() }.buttonStyle(.bordered)
            }
        }
    }
}

// MARK: - Mine

struct MineView: View {
    @EnvironmentObject private var store: UserStore
    @State private var editing: MineEntry?
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                if store.mine.isEmpty {
                    Text("Your own abbreviations and the ones you save from Claude appear here, and are found by Lookup.")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.mine.sorted { $0.a.localizedCaseInsensitiveCompare($1.a) == .orderedAscending }) { m in
                    Button { editing = m } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack { Text(m.a).font(.headline); if m.ai == true { Image(systemName: "sparkles").font(.caption) } }
                            Text(m.l).foregroundStyle(.primary)
                            if m.ai == true { Text("AI, not verified").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .swipeActions { Button("Delete", role: .destructive) { store.deleteMine([m.id]) } }
                }
            }
            .navigationTitle("My Entries")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = MineEntry.blank() } label: { Image(systemName: "plus") }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ShareLink(item: backupURL()) { Label("Export backup", systemImage: "square.and.arrow.up") }
                        Button { importing = true } label: { Label("Import backup", systemImage: "square.and.arrow.down") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .sheet(item: $editing) { m in MineEditor(entry: m) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { res in
                guard case .success(let url) = res else { return }
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                do {
                    let n = try store.importData(Data(contentsOf: url))
                    message = "Imported \(n) entr\(n == 1 ? "y" : "ies")."
                } catch { message = "Couldn’t read that file." }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func backupURL() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("acronome-backup.json")
        try? store.exportData().write(to: url, options: .atomic)
        return url
    }
}

struct MineEditor: View {
    @State var entry: MineEntry
    @State private var addCard = true
    @EnvironmentObject private var store: UserStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Abbreviation", text: $entry.a).autocorrectionDisabled().textInputAutocapitalization(.never)
                TextField("Full form", text: $entry.l)
                Picker("Field", selection: Binding(get: { entry.f ?? "gen_bio" }, set: { entry.f = $0 })) {
                    ForEach(fieldNames, id: \.key) { Text($0.name).tag($0.key) }
                }
                TextField("Definition (optional)", text: Binding(get: { entry.d ?? "" }, set: { entry.d = $0.isEmpty ? nil : $0 }), axis: .vertical)
                TextField("German (optional)", text: Binding(get: { entry.de ?? "" }, set: { entry.de = $0.isEmpty ? nil : $0 }))
                Toggle("Add flashcard", isOn: $addCard)
            }
            .navigationTitle(entry.l.isEmpty ? "New Entry" : "Edit Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.a = entry.a.trimmingCharacters(in: .whitespaces)
                        entry.l = entry.l.trimmingCharacters(in: .whitespaces)
                        store.upsertMine(entry, addCard: addCard)
                        dismiss()
                    }
                    .disabled(entry.a.trimmingCharacters(in: .whitespaces).isEmpty || entry.l.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var claude: ClaudeService
    @AppStorage("claudeProvider") private var provider = ClaudeProvider.api.rawValue
    @AppStorage("claudeModel") private var model = ClaudeModel.sonnet.rawValue
    @AppStorage("geminiModel") private var geminiModel = GeminiModel.balanced.rawValue
    @AppStorage("geminiCustomModel") private var geminiCustom = ""
    @State private var keyDraft = ""
    @State private var hasKey = [ClaudeProvider.api: Keychain.read(.api) != nil, .gemini: Keychain.read(.gemini) != nil]
    @State private var testResult: String?
    @State private var testing = false

    private var current: ClaudeProvider { provider == ClaudeProvider.gemini.rawValue ? .gemini : .api }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Assistant", selection: $provider) {
                        ForEach(ClaudeProvider.allCases.filter { $0 != .cli }) { Text($0.label).tag($0.rawValue) }
                    }
                    .onChange(of: provider) { _, _ in keyDraft = ""; testResult = nil }
                    if hasKey[current] == true {
                        HStack {
                            Text("API key"); Spacer()
                            Text("Saved in Keychain").foregroundStyle(.secondary)
                        }
                        Button("Remove key", role: .destructive) { Keychain.delete(current); hasKey[current] = false }
                    } else {
                        SecureField(current == .gemini ? "AIza…" : "sk-ant-…", text: $keyDraft)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Save key") {
                            hasKey[current] = Keychain.save(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines), for: current)
                            keyDraft = ""
                        }
                        .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if current == .gemini {
                        Picker("Model", selection: $geminiModel) {
                            ForEach(GeminiModel.allCases) { Text($0.label).tag($0.rawValue) }
                        }
                        TextField("Model ID (optional)", text: $geminiCustom)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    } else {
                        Picker("Model", selection: $model) {
                            ForEach(ClaudeModel.allCases) { Text($0.label).tag($0.rawValue) }
                        }
                    }
                    Button {
                        testing = true; testResult = nil
                        Task { testResult = await claude.test(); testing = false }
                    } label: { HStack { Text("Test connection"); if testing { Spacer(); ProgressView() } } }
                    .disabled(testing || hasKey[current] != true)
                    if let testResult { Text(testResult).font(.callout).foregroundStyle(.secondary) }
                } header: { Text("AI assistant") } footer: {
                    Text("Used only when you tap Explain or Ask. The key stays in this iPhone’s Keychain and is sent only to \(current == .gemini ? "Google" : "Anthropic"). The abbreviation, its meaning and field are sent with each request; on Google’s free tier, check Google’s terms on data use. Answers are marked as not verified.")
                }
                Section("Library") {
                    ForEach(Source.allCases.filter { $0 != .mine }) { s in
                        HStack { Text(s.longLabel); Spacer(); Text((library.counts[s] ?? 0).formatted()).foregroundStyle(.secondary) }
                    }
                }
                if !library.medlineBundled {
                    Section {
                        MedlineControls()
                    } header: { Text("MEDLINE layer") } footer: {
                        Text("Adds abbreviations mined from MEDLINE, with how often each meaning is used. It is GPL-licensed, so it is not part of the app: it is downloaded to this iPhone only when you ask (\(Medline.sizeLabel)).")
                    }
                }
                Section("Updates") { UpdateControls() }
                Section("About") {
                    Text("Acronome — created by Hadi Azraq. Open source under the MIT licence. MEDLINE abbreviations come from ADAM (GPL) and gene symbols from HGNC (CC0); both are built locally and not redistributed.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Link("github.com/hadiazraq/acronome", destination: URL(string: "https://github.com/hadiazraq/acronome")!)
                }
            }
            .navigationTitle("Settings")
        }
    }
}

// MARK: - MEDLINE download

@MainActor
struct MedlineControls: View {
    @EnvironmentObject private var library: Library
    @State private var confirm = false

    private var isBusy: Bool {
        switch library.medlineStatus { case .downloading, .converting: return true; default: return false }
    }

    var body: some View {
        switch library.medlineStatus {
        case .downloading(let f):
            VStack(alignment: .leading, spacing: 6) {
                if let f { ProgressView(value: f) } else { ProgressView() }
                Text("Downloading…").font(.footnote).foregroundStyle(.secondary)
            }
        case .converting:
            HStack { Text("Checking and building the layer…"); Spacer(); ProgressView() }
        case .failed(let message):
            Text(message).font(.footnote).foregroundStyle(.red)
        case .idle: EmptyView()
        }
        if library.medlineInstalled {
            Button("Remove MEDLINE layer", role: .destructive) { library.removeMedline() }.disabled(isBusy)
        } else {
            Button(library.medlineStatus == .idle ? "Download MEDLINE layer" : "Try again") { confirm = true }
                .disabled(isBusy)
                .confirmationDialog("Download the MEDLINE layer?", isPresented: $confirm, titleVisibility: .visible) {
                    Button("Download (\(Medline.sizeLabel))") { library.installMedline() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Acronome will download the ADAM abbreviation database from GitHub, check it against a fixed checksum and build the layer on this iPhone. ADAM is published under the GNU GPL by Zhou, Torvik & Smalheiser (2006); it stays separate from the app and is not redistributed by it. Nothing about you is sent.")
                }
        }
        Link("About ADAM", destination: URL(string: "https://doi.org/10.1093/bioinformatics/btl480")!)
    }
}
