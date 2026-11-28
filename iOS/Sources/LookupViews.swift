import SwiftUI

enum LookupScope: String, CaseIterable, Identifiable {
    case abbreviation = "Abbreviation", term = "Term"
    var id: String { rawValue }
}

struct LookupView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var store: UserStore
    @State private var query = ""
    @State private var scope: LookupScope = .abbreviation
    @State private var fields = Set<String>()

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Group {
                if !library.isLoaded {
                    ProgressView("Loading library…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if trimmed.isEmpty {
                    home
                } else if scope == .abbreviation {
                    abbreviationResults
                } else {
                    termResults
                }
            }
            .navigationTitle("Acronome")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: scope == .abbreviation ? "Abbreviation, e.g. VTA" : "Term, e.g. dopamine")
            .searchScopes($scope) {
                ForEach(LookupScope.allCases) { Text($0.rawValue).tag($0) }
            }
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit(of: .search) { if !trimmed.isEmpty { store.pushRecent(trimmed) } }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { filterMenu }
            }
        }
    }

    private var filterMenu: some View {
        Menu {
            ForEach(fieldNames, id: \.key) { f in
                Toggle(f.name, isOn: Binding(
                    get: { fields.contains(f.key) },
                    set: { on in if on { fields.insert(f.key) } else { fields.remove(f.key) } }))
            }
            if !fields.isEmpty { Button("Clear filter", role: .destructive) { fields.removeAll() } }
        } label: {
            Image(systemName: fields.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filter by field")
    }

    // MARK: States

    private var home: some View {
        List {
            if !store.recent.isEmpty {
                Section("Recent") {
                    ForEach(store.recent.prefix(8), id: \.self) { r in
                        Button { query = r } label: { Label(r, systemImage: "clock") }
                    }
                }
            }
            Section {
                Text("Search an abbreviation to see every meaning, ranked by how often each is used. Switch to “Term” to find the abbreviation for a name.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    ForEach([Source.core, .hgnc, .adam], id: \.self) { s in
                        VStack {
                            Text((library.counts[s] ?? 0).formatted()).font(.headline)
                            Text(s.label).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var abbreviationResults: some View {
        let hits = library.search(trimmed, fields: fields)
        return List {
            if hits.isEmpty {
                Section {
                    Text("Nothing for “\(trimmed)”\(fields.isEmpty ? "" : " in the selected fields").")
                        .foregroundStyle(.secondary)
                }
                suggestions
                Section("Not in the database?") { AskClaudeView(abbr: trimmed) }
            } else {
                Section("\(hits.count) meaning\(hits.count == 1 ? "" : "s")") {
                    ForEach(hits) { e in
                        NavigationLink { EntryDetailView(entry: e) } label: { EntryRow(entry: e, share: library.share(e)) }
                    }
                }
                Section("Missing a meaning?") { AskClaudeView(abbr: trimmed) }
            }
        }
    }

    @ViewBuilder private var suggestions: some View {
        let near = library.prefixMatches(trimmed, limit: 8)
        let fuzzy = library.fuzzy(trimmed, limit: 6).filter { !near.contains($0) }
        if !near.isEmpty || !fuzzy.isEmpty {
            Section(near.isEmpty ? "Did you mean" : "Starting with “\(trimmed)”") {
                ForEach(near + fuzzy, id: \.self) { s in
                    Button(s) { query = s }
                }
            }
        }
    }

    private var termResults: some View {
        let r = library.reverse(trimmed)
        let hits = fields.isEmpty ? r.hits : r.hits.filter { !Set($0.fields).isDisjoint(with: fields) }
        return List {
            if hits.isEmpty {
                Text("No term matches “\(trimmed)”.").foregroundStyle(.secondary)
            } else {
                Section(r.total > hits.count ? "Top \(hits.count) of \(r.total)" : "\(hits.count) match\(hits.count == 1 ? "" : "es")") {
                    ForEach(hits) { e in
                        NavigationLink { EntryDetailView(entry: e) } label: { EntryRow(entry: e, share: library.share(e), showAbbrFirst: true) }
                    }
                }
            }
        }
    }
}

struct EntryRow: View {
    let entry: Entry
    var share: Double = 0
    var showAbbrFirst = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.abbr).font(.headline)
                Spacer()
                Text(entry.source.label)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
            }
            Text(entry.long).font(.body)
            HStack(spacing: 6) {
                let f = entry.fields.filter { $0 != "gen_bio" }.prefix(2).map(fieldName)
                if !f.isEmpty { Text(f.joined(separator: " · ")) }
                if entry.source == .adam, share > 0 { Text("· \(Int((share * 100).rounded()))% of uses") }
                if entry.aiGenerated { Text("· AI, not verified") }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct EntryDetailView: View {
    let entry: Entry
    @EnvironmentObject private var store: UserStore
    @EnvironmentObject private var library: Library

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.abbr).font(.largeTitle.weight(.bold))
                    Text(entry.long).font(.title3)
                    Text(entry.source.longLabel).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            if !entry.definition.isEmpty { Section("Definition") { Text(entry.definition) } }
            if let g = entry.geneSummary { Section("Gene") { Text(g) } }
            if !entry.german.isEmpty { Section("German") { Text(entry.german) } }
            let f = entry.fields.filter { $0 != "gen_bio" }.map(fieldName)
            if !f.isEmpty { Section("Fields") { Text(f.joined(separator: ", ")) } }
            if !entry.alts.isEmpty { Section("Also written") { Text(entry.alts.joined(separator: ", ")) } }
            if !entry.note.isEmpty { Section("Note") { Text(entry.note) } }
            Section {
                Button { store.toggleCard(entry) } label: {
                    Label(store.hasCard(entry.id) ? "Remove from flashcards" : "Add to flashcards",
                          systemImage: store.hasCard(entry.id) ? "rectangle.stack.badge.minus" : "rectangle.stack.badge.plus")
                }
                Button { copyText("\(entry.abbr) — \(entry.long)") } label: { Label("Copy", systemImage: "doc.on.doc") }
                if let u = Links.pubmed(entry) { Link(destination: u) { Label("Search PubMed", systemImage: "safari") } }
                if let u = Links.mesh(entry) { Link(destination: u) { Label("MeSH", systemImage: "safari") } }
                if let u = Links.hgnc(entry) { Link(destination: u) { Label("HGNC", systemImage: "safari") } }
                if let u = Links.ncbiGene(entry) { Link(destination: u) { Label("NCBI Gene", systemImage: "safari") } }
            }
            Section("AI explanation") { ExplanationView(entry: entry) }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Claude

struct ExplanationView: View {
    let entry: Entry
    @EnvironmentObject private var claude: ClaudeService
    @EnvironmentObject private var store: UserStore

    var body: some View {
        if let note = store.aiNotes[entry.id] {
            VStack(alignment: .leading, spacing: 10) {
                Text(markdownText(note.text)).lineSpacing(3).textSelection(.enabled)
                Label("\(modelDisplay(note.model)) · \(note.date.formatted(date: .abbreviated, time: .omitted)) · not verified",
                      systemImage: "sparkles")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    if claude.loading.contains(entry.id) {
                        ProgressView()
                    } else {
                        Button("Regenerate") { claude.explain(entry) }.buttonStyle(.bordered)
                        Button("Copy") { copyText(note.text) }.buttonStyle(.bordered)
                    }
                }
                .controlSize(.small)
                if let err = claude.errors[entry.id] { Text(err).font(.caption).foregroundStyle(.red) }
            }
        } else if claude.loading.contains(entry.id) {
            HStack(spacing: 8) { ProgressView(); Text("Asking \(ClaudeService.assistantName)…").foregroundStyle(.secondary) }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Button { claude.explain(entry) } label: { Label("Explain with \(ClaudeService.assistantName)", systemImage: "sparkles") }
                if let err = claude.errors[entry.id] { Text(err).font(.caption).foregroundStyle(.red) }
            }
        }
    }
}

struct AskClaudeView: View {
    let abbr: String
    @EnvironmentObject private var claude: ClaudeService
    @EnvironmentObject private var store: UserStore

    private var key: String { norm(abbr) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let list = claude.proposals[key] {
                if list.isEmpty {
                    Text("\(ClaudeService.assistantName) doesn’t know a meaning for “\(abbr)” either.").foregroundStyle(.secondary)
                } else {
                    Label("\(ClaudeService.assistantName) suggests — not verified", systemImage: "sparkles")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(list) { m in row(m) }
                }
            } else if claude.loading.contains("q:" + key) {
                HStack(spacing: 8) { ProgressView(); Text("Asking \(ClaudeService.assistantName)…").foregroundStyle(.secondary) }
            } else {
                Button { claude.lookup(abbr) } label: { Label("Ask \(ClaudeService.assistantName)", systemImage: "sparkles") }
            }
            if let err = claude.errors["q:" + key] { Text(err).font(.caption).foregroundStyle(.red) }
        }
    }

    private func saved(_ m: AIMeaning) -> Bool {
        store.mine.contains { norm($0.a) == key && $0.l.lowercased() == m.long.lowercased() }
    }

    private func row(_ m: AIMeaning) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(m.long).fontWeight(.semibold)
            if let d = m.definition, !d.isEmpty { Text(d).font(.callout) }
            HStack(spacing: 6) {
                if let f = m.field { Text(fieldName(f)) }
                if let c = m.confidence { Text("· \(c) confidence") }
                if let g = m.german, !g.isEmpty { Text("· German: \(g)") }
            }
            .font(.caption).foregroundStyle(.secondary)
            if saved(m) {
                Label("Saved to My Entries", systemImage: "checkmark").font(.caption).foregroundStyle(.secondary)
            } else {
                Button("Save to My Entries") { save(m) }.buttonStyle(.bordered).controlSize(.small)
            }
        }
        .padding(.vertical, 4)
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
