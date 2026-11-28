import AppKit
import SwiftUI
import UniformTypeIdentifiers

func copyToPasteboard(_ s: String) {
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.setString(s, forType: .string)
}

@MainActor
struct MainView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        // The title bar is transparent and the content runs under it, so the pills sit in the title-bar strip.
        VStack(spacing: 0) {
            SectionBar()
            detail
        }
        .ignoresSafeArea(.container, edges: .top)
        .tint(Theme.accent)
    }

    @ViewBuilder private var detail: some View {
        switch model.section {
        case .lookup: LookupView()
        case .reverse: ReverseView()
        case .expand: ExpandView()
        case .cards: CardsView()
        case .mine: MineView()
        case .nomenclature: NomenclatureView()
        case .sources: SourcesView()
        }
    }
}

/// Section switcher: three floating glass pills of icons. The icon under the pointer widens to show its name.
@MainActor
struct SectionBar: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var store: UserStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered: AppSection?

    private let groups: [[AppSection]] = [[.lookup, .reverse, .expand], [.cards], [.mine, .nomenclature, .sources]]

    var body: some View {
        bar
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: hovered)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .padding(.bottom, 8)
            .barBeforeGlass()
    }

    @ViewBuilder private var bar: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 10) { pills }
        } else {
            pills
        }
    }

    private var pills: some View {
        HStack(spacing: 10) {
            ForEach(groups.indices, id: \.self) { g in
                HStack(spacing: 2) {
                    ForEach(groups[g]) { s in item(s) }
                }
                .padding(3)
                .pillBackground()
            }
        }
    }

    private func item(_ s: AppSection) -> some View {
        let selected = model.section == s
        let expanded = hovered == s
        let showsLabel = expanded || selected   // the current section is always named; the others on hover
        let index = (AppSection.allCases.firstIndex(of: s) ?? 0) + 1
        return Button { model.section = s } label: {
            HStack(spacing: 7) {
                Image(systemName: s.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 22, height: 22)
                if showsLabel {
                    Text(s.title)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 24)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background {
                Capsule().fill(selected ? AnyShapeStyle(Theme.accent)
                               : expanded ? AnyShapeStyle(Color.primary.opacity(0.08)) : AnyShapeStyle(Color.clear))
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = s } else if hovered == s { hovered = nil }
        }
        .overlay(alignment: .topTrailing) {
            if s == .cards, store.dueIDs.count > 0 {
                Text("\(store.dueIDs.count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(Color.red, in: Capsule())
                    .offset(x: 4, y: -4)
                    .allowsHitTesting(false)
            }
        }
        .keyboardShortcut(KeyEquivalent(Character("\(index)")), modifiers: .command)
        .help("\(s.title)  ⌘\(index)")
        .accessibilityLabel(s.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension View {
    @ViewBuilder func pillBackground() -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self.background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
        }
    }
}

// MARK: - Shared pieces

@MainActor
struct SearchField: View {
    @Binding var text: String
    let prompt: String
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.title3)
                .foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($focused)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                    .help("Clear")
                    .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 42)
        .floatingCapsule()
        .onAppear { focused = true }
    }
}

/// The reading column used by every screen: search bar and results share one width.
struct Column<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
    }
}

/// Description of one meaning. `compact` is the quick panel / sheet version with its own header, links and actions.
@MainActor
struct EntryDetail: View {
    let entry: Entry
    var compact = false
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var store: UserStore

    private var fields: [String] { entry.fields.filter { $0 != "gen_bio" }.map(fieldName) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                Text(entry.abbr)
                    .font(Theme.display(34))
                    .foregroundStyle(Theme.accent)
                    .textSelection(.enabled)
            }
            Text(entry.long)
                .font(compact ? .title2.weight(.semibold) : .title3.weight(.semibold))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if compact || !fields.isEmpty {
                FlowLayout(spacing: 6) {
                    if compact { SourceBadge(entry: entry) }
                    ForEach(fields, id: \.self) { FieldChip(text: $0) }
                }
            }
            if let g = entry.geneSummary {
                Text(g).foregroundStyle(.secondary)
                Text("Gene \(Text(entry.abbr).italic()) · protein \(entry.abbr) · mouse \(Text(mouseCase(entry.abbr)).italic())")
                    .font(.callout).foregroundStyle(.secondary)
                if !entry.alts.isEmpty {
                    Text("Aliases: \(entry.alts.joined(separator: ", "))")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            if !entry.definition.isEmpty {
                Text(entry.definition).fixedSize(horizontal: false, vertical: true)
            }
            if !entry.german.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("DE")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Text(entry.german)
                }
            }
            if !entry.note.isEmpty {
                Text("Source: \(entry.note)").font(.callout).foregroundStyle(.secondary)
            }
            let variants = entry.alts.filter { $0.lowercased() != entry.abbr.lowercased() }
            if entry.source == .adam, !variants.isEmpty {
                Text("Also written \(variants.joined(separator: ", "))").font(.callout).foregroundStyle(.secondary)
            }
            if entry.count > 0 {
                ShareBar(share: library.share(entry), count: entry.count, abbr: entry.abbr)
            }
            if compact {
                LinkRow(entry: entry).padding(.top, 2)
                HStack {
                    Button("Copy Full Form") { copyToPasteboard(entry.long) }
                    Button(store.hasCard(entry.id) ? "Remove from Flashcards" : "Add to Flashcards") {
                        store.toggleCard(entry)
                    }
                }
                .controlSize(.small)
            }
        }
    }
}

func mouseCase(_ s: String) -> String {
    guard let f = s.first, s.allSatisfy({ $0.isUppercase || $0.isNumber || $0 == "-" }) else { return s }
    return String(f) + s.dropFirst().lowercased()
}

struct LinkRow: View {
    let entry: Entry
    var body: some View {
        HStack(spacing: 14) {
            if let u = Links.hgnc(entry) { Link("HGNC", destination: u) }
            if let u = Links.ncbiGene(entry) { Link("NCBI Gene", destination: u) }
            if entry.gene == nil, let u = Links.mesh(entry) { Link("MeSH", destination: u) }
            if let u = Links.pubmed(entry) { Link("PubMed", destination: u) }
        }
        .font(.callout)
        .foregroundStyle(Theme.accent)
        .fixedSize()
    }
}

@MainActor
struct EntryRow: View {
    let entry: Entry
    var showAbbr = true
    @EnvironmentObject private var store: UserStore
    @EnvironmentObject private var claude: ClaudeService
    @State private var explaining = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showAbbr {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.abbr)
                        .font(Theme.display(22))
                        .foregroundStyle(Theme.accent)
                        .textSelection(.enabled)
                    Spacer(minLength: 8)
                    SourceBadge(entry: entry)
                }
            }
            HStack(alignment: .top, spacing: 12) {
                EntryDetail(entry: entry)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !showAbbr { SourceBadge(entry: entry) }
            }
            HStack(spacing: 4) {
                LinkRow(entry: entry)
                Spacer(minLength: 8)
                iconButton(store.aiNotes[entry.id] == nil ? "sparkles" : "sparkles.rectangle.stack",
                           help: store.aiNotes[entry.id] == nil ? "Explain with \(ClaudeService.assistantName)" : "Show the explanation") {
                    explaining = true
                }
                iconButton("doc.on.doc", help: "Copy Full Form") { copyToPasteboard(entry.long) }
                iconButton(store.hasCard(entry.id) ? "star.fill" : "star",
                           help: store.hasCard(entry.id) ? "Remove from Flashcards" : "Add to Flashcards",
                           tinted: store.hasCard(entry.id)) { store.toggleCard(entry) }
            }
        }
        .cardSurface()
        .sheet(isPresented: $explaining) {
            ExplainSheet(entry: entry)
                .environmentObject(store)
                .environmentObject(claude)
                .onAppear { if store.aiNotes[entry.id] == nil { claude.explain(entry) } }
        }
        .contextMenu {
            Button("Explain with \(ClaudeService.assistantName)…") { explaining = true }
            Divider()
            Button("Copy Full Form") { copyToPasteboard(entry.long) }
            Button("Copy “\(entry.long) (\(entry.abbr))”") { copyToPasteboard("\(entry.long) (\(entry.abbr))") }
            Divider()
            Button(store.hasCard(entry.id) ? "Remove from Flashcards" : "Add to Flashcards") { store.toggleCard(entry) }
            if let u = Links.pubmed(entry) { Link("Search PubMed", destination: u) }
        }
    }

    private func iconButton(_ symbol: String, help: String, tinted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body)
                .frame(width: 30, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(tinted ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary))
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Wrapping row of suggestion chips.
@MainActor
struct SuggestionGrid: View {
    let items: [String]
    let action: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { s in
                Button { action(s) } label: {
                    Text(s)
                        .font(.system(.callout, design: .monospaced))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(.quaternary.opacity(0.7), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Look Up

@MainActor
struct LookupView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var store: UserStore
    @State private var sources = Set(Source.allCases)
    @State private var fields = Set<String>()

    private var query: String { model.lookupQuery.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        ScrollView {
            Column { content }
                .padding(.bottom, 32)
        }
        .softTopEdge()
        .safeAreaInset(edge: .top, spacing: 0) {
            Column {
                HStack(spacing: 10) {
                    SearchField(text: $model.lookupQuery, prompt: "Abbreviation — e.g. LTP, TNF-α, CA1, RQA") {
                        if !library.search(query).isEmpty { store.pushRecent(query) }
                    }
                    filterMenu
                }
                .padding(.vertical, 10)
            }
            .barBeforeGlass()
        }
    }

    private var filterMenu: some View {
        Menu {
            Section("Sources") {
                ForEach(Source.allCases) { s in
                    Toggle(s.longLabel, isOn: Binding(
                        get: { sources.contains(s) },
                        set: { if $0 { sources.insert(s) } else { sources.remove(s) } }))
                }
            }
            Section("Fields") {
                Button("All Fields") { fields = [] }
                ForEach(fieldNames, id: \.key) { f in
                    Toggle(f.name, isOn: Binding(
                        get: { fields.contains(f.key) },
                        set: { if $0 { fields.insert(f.key) } else { fields.remove(f.key) } }))
                }
            }
        } label: {
            Image(systemName: fields.isEmpty && sources.count == Source.allCases.count
                  ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                .font(.title2)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Filter by source and field")
    }

    @ViewBuilder private var content: some View {
        if !library.isLoaded {
            ProgressView("Loading abbreviations…").frame(maxWidth: .infinity, minHeight: 300)
        } else if query.isEmpty {
            welcome
        } else {
            let hits = library.search(query, sources: sources, fields: fields)
            if hits.isEmpty { noMatch } else { results(hits) }
        }
    }

    private var welcome: some View {
        VStack(spacing: 30) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("Acronome").font(Theme.display(38))
                Text("Every meaning of an abbreviation, ranked by how often it is used.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            chipSection("Try", ["LTP", "TNF-α", "CA1", "RQA", "PD", "VTA", "BDNF", "fMRI"])
            if !store.recent.isEmpty { chipSection("Recent", Array(store.recent.prefix(8))) }
            HStack(spacing: 44) {
                stat(library.counts[.core] ?? 0, "hand-checked")
                stat(library.counts[.hgnc] ?? 0, "human genes")
                stat(library.counts[.adam] ?? 0, "from MEDLINE")
            }
            .padding(.top, 6)
            Text("Case, hyphens and Greek letters are ignored: tnfa, TNF-α and TNF alpha find the same entry.")
                .font(.callout)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 44)
    }

    private func chipSection(_ title: String, _ items: [String]) -> some View {
        VStack(spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            SuggestionGrid(items: items) { model.lookupQuery = $0 }
                .frame(maxWidth: 520)
        }
    }

    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(n.formatted()).font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var noMatch: some View {
        VStack(spacing: 18) {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.tertiary)
            Text("No Match for “\(query)”").font(Theme.display(26))
            Text(library.fuzzy(query).isEmpty ? "Try the full term instead, or add it to your entries."
                                               : "Did you mean one of these?")
                .foregroundStyle(.secondary)
            SuggestionGrid(items: library.fuzzy(query)) { model.lookupQuery = $0 }
                .frame(maxWidth: 520)
            AskClaudeView(abbr: query)
            HStack {
                Button("Search as a Full Term") {
                    model.reverseQuery = query
                    model.section = .reverse
                }
                Button("Add to My Entries…") {
                    model.newEntryAbbr = query
                    model.section = .mine
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    private func results(_ hits: [Entry]) -> some View {
        let meanings = Set(hits.map(\.lowerLong)).count
        let prefix = library.prefixMatches(query, limit: 30)
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hits[0].abbr)
                    .font(Theme.display(42))
                    .textSelection(.enabled)
                Text(meanings == 1 ? "1 meaning" : "\(meanings) meanings — the context decides which one")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 8)
            .padding(.bottom, 4)
            ForEach(hits.prefix(300)) { EntryRow(entry: $0, showAbbr: false) }
            if !prefix.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Starts with “\(query)”").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    SuggestionGrid(items: prefix) { model.lookupQuery = $0 }
                }
                .padding(.top, 14)
            }
        }
    }
}

// MARK: - Reverse

@MainActor
struct ReverseView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var library: Library
    @State private var total = 0
    @State private var hits: [Entry] = []

    var body: some View {
        ScrollView {
            Column { content }
                .padding(.bottom, 32)
        }
        .softTopEdge()
        .safeAreaInset(edge: .top, spacing: 0) {
            Column {
                SearchField(text: $model.reverseQuery, prompt: "Full term, English or German — e.g. long-term potentiation, Blut-Hirn-Schranke")
                    .padding(.vertical, 10)
            }
            .barBeforeGlass()
        }
        .task(id: "\(model.reverseQuery)|\(library.revision)") {
            try? await Task.sleep(for: .milliseconds(150))
            if Task.isCancelled { return }
            let r = library.reverse(model.reverseQuery)
            total = r.total
            hits = r.hits
        }
    }

    @ViewBuilder private var content: some View {
        if model.reverseQuery.trimmingCharacters(in: .whitespaces).count < 3 {
            VStack(spacing: 14) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.tertiary)
                Text("Find the Abbreviation for a Term").font(Theme.display(28))
                Text("Every word you type must appear in the term. Exact matches come first, then the hand-checked list, then the most frequent MEDLINE abbreviations.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 70)
        } else if hits.isEmpty {
            ContentUnavailableView.search(text: model.reverseQuery).padding(.top, 40)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                Text(total > hits.count ? "\(total.formatted()) matches · top \(hits.count) shown" : "\(total) matches")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                ForEach(hits) { EntryRow(entry: $0) }
            }
        }
    }
}

// MARK: - Expand text

@MainActor
struct ExpandView: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var store: UserStore
    @State private var input = ""
    @State private var result = ExpansionResult()
    @State private var note: String?

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Paste an abstract, methods section or lecture notes").font(.headline)
                TextEditor(text: $input)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.separator))
                    .frame(minHeight: 140, maxHeight: 220)
                HStack {
                    Button("Expand Abbreviations") { result = Expander.run(input, library: library) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !library.isLoaded)
                    Button("Load Example") {
                        input = Expander.example
                        result = Expander.run(input, library: library)
                    }
                    Spacer()
                }
                Divider()
                if result.tokens.isEmpty {
                    Text(result.text.isEmpty ? "Highlighted text appears here." : "No abbreviations found.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    legend
                    ScrollView {
                        Text(highlighted)
                            .lineSpacing(5)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            }
            .padding(16)
            .frame(minWidth: 380)

            glossary.frame(minWidth: 300, idealWidth: 360)
        }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            LegendDot(color: .green, label: "Defined in your text")
            LegendDot(color: Theme.accent, label: "Checked list, your entries, genes")
            LegendDot(color: .orange, label: "MEDLINE guess — check it")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func color(for t: ExpandToken) -> Color {
        if t.local { return .green }
        return result.chosen(t.key).entry?.source == .adam ? .orange : Theme.accent
    }

    private var highlighted: AttributedString {
        let ns = result.text as NSString
        var out = AttributedString()
        var pos = 0
        for t in result.tokens {
            if t.range.location > pos {
                out += AttributedString(ns.substring(with: NSRange(location: pos, length: t.range.location - pos)))
            }
            var seg = AttributedString(ns.substring(with: t.range))
            let bg: Color = color(for: t).opacity(0.2)
            seg.backgroundColor = bg
            out += seg
            pos = t.range.location + t.range.length
        }
        if pos < ns.length { out += AttributedString(ns.substring(from: pos)) }
        return out
    }

    private var glossary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Glossary").font(.headline)
                if !result.keys.isEmpty { Text("\(result.keys.count)").foregroundStyle(.secondary) }
                Spacer()
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(16)
            List {
                ForEach(result.keys, id: \.self) { k in glossaryRow(k) }
            }
            .overlay {
                if result.keys.isEmpty {
                    Text("Abbreviations from your text are listed here, with a meaning you can change.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .padding()
                }
            }
            Divider()
            HStack {
                Button("Copy Glossary") { copyToPasteboard(result.glossaryText()); flash("Copied") }
                Button("Copy with First-Use Expansions") { copyToPasteboard(result.expandedText()); flash("Copied") }
                    .help("Spells each abbreviation out at its first use, APA style")
            }
            .controlSize(.small)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            Button("Add All to Flashcards") { addAll() }
                .controlSize(.small)
                .padding([.horizontal, .bottom], 16)
                .padding(.top, 6)
        }
        .disabled(result.keys.isEmpty)
    }

    @ViewBuilder private func glossaryRow(_ k: String) -> some View {
        let c = result.chosen(k)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(k).font(.system(.body, design: .monospaced).weight(.semibold)).foregroundStyle(.tint)
                Spacer()
                Text(c.entry?.source.label ?? "In your text").font(.caption).foregroundStyle(.secondary)
            }
            if let senses = result.senses[k], senses.count > 1, result.defs[k] == nil {
                Picker("Meaning", selection: Binding(
                    get: { result.choice[k] ?? 0 },
                    set: { result.choice[k] = $0 })) {
                    ForEach(Array(senses.prefix(40).indices), id: \.self) { i in
                        Text(senses[i].long).tag(i)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
            } else {
                Text(c.long)
            }
        }
        .padding(.vertical, 3)
    }

    private func addAll() {
        var n = 0
        for k in result.keys {
            let c = result.chosen(k)
            if let e = c.entry {
                n += store.addCards([e])
            } else if store.addLocalCard(abbr: k, long: c.long) {
                n += 1
            }
        }
        flash(n == 1 ? "1 card added" : "\(n) cards added")
    }

    private func flash(_ s: String) {
        note = s
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            note = nil
        }
    }
}

private struct LegendDot: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(color.opacity(0.35)).frame(width: 10, height: 10)
            Text(label)
        }
    }
}
