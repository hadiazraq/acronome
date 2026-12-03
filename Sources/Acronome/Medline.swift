import CryptoKit
import Foundation

/// The MEDLINE layer: abbreviations mined from MEDLINE by ADAM (Zhou, Torvik & Smalheiser 2006,
/// https://doi.org/10.1093/bioinformatics/btl480), distributed under the GNU GPL.
///
/// It is not part of the app. On request the app downloads the original file, checks it against a pinned
/// SHA-256 and converts it on the device. This is a port of `scripts/fetch_data.py` and must produce the same rows.
enum Medline {
    static let url = URL(string: "https://raw.githubusercontent.com/lisavirginia/clinical-abbreviations/"
        + "c2530a6519ec02246a4f577bf073e4dfe9428518/sources/2-adam/adam_database")!
    static let sha256 = "c75b7c5f7d8b886bb4acd21ee11e9e040c82016d96644751f36bce9130dc5610"
    static let sizeLabel = "3.6 MB"

    private static let minCount = 10   // keep pairs defined at least this often in MEDLINE
    private static let minScore = 0.3  // ADAM phrase score

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Where the downloaded layer is stored (the app's own support folder).
    static var installedURL: URL {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Acronome", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("medline.json")
    }

    // Keyword field classifier: a heuristic, shown in the app as a guess.
    private static let fields: [(String, NSRegularExpression)] = [
        ("gen", #"\b(gene|genes|genom|genotyp|allele|chromosom|locus|loci|mutation|mutant|polymorphism|snp|haplotyp|heritab|linkage|exon|intron|transgen|knockout|knock-out|heterozyg|homozyg|epigen|methylation|crispr|sequencing|transcriptom|copy number|quantitative trait|mendelian|syndrome x-linked|imprinting)"#),
        ("mol", #"(protein|kinase|phosphatase|receptor|ligand|enzyme|(?<!dise)ases?\b|synthase|transferase|reductase|oxidase|dehydrogenase|factor|peptide|amino acid|nucleotide|rna\b|dna\b|mrna|microrna|ribonucle|deoxyribo|transcription|translation|promoter|binding|domain|acid\b|ubiquitin|histone|chaperone|phospho|glyco|lipoprotein|cyclic|camp|adenosine|guanosine|coenzyme|nad|atp|gtp|oxygen species|radical|oxide|hormone|binding protein)"#),
        ("cell", #"(cell|cells|cellular|mitochond|apoptos|autophag|cytoskelet|membrane|vesicle|organelle|endoplasmic|golgi|lysosom|stem|progenitor|fibroblast|epitheli|endotheli|differentiation|proliferation|cycle|mitosis|meiosis|matrix|adhesion|junction|cilia|nucleus|nuclear)"#),
        ("neuro", #"(neur|brain|cortex|cortical|hippocamp|synap|axon|dendrit|glia|astrocyt|microglia|oligodendro|spinal|cerebr|cerebell|thalam|striat|amygdal|dopamin|serotonin|glutamat|gaba|acetylcholin|cholinergic|potentiation|depression\b(?!.*major)|nerve|ganglion|ganglia|nucleus accumbens|parkinson|alzheimer|huntington|multiple sclerosis|epilep|schizophren|autism|adhd|attention-deficit|dementia|seizure|nociceptor|retina|photoreceptor|rod outer|cone|olfactory|auditory|vestibul|cognit|memory|evoked potential)"#),
        ("imm", #"(immun|antibod|antigen|t cell|b cell|t-cell|b-cell|lymph|leukocyt|macrophage|neutrophil|monocyt|dendritic|natural killer|interleukin|interferon|cytokine|chemokine|complement|tumor necrosis|tumour necrosis|histocompat|hla\b|mhc|toll-like|inflamm|allerg|\big[egma]\b|autoimmun|vaccin|thymus|spleen)"#),
        ("micro", #"(virus|viral|vir\b|bacteri|bacillus|coccus|fung|yeast|parasit|plasmodium|microb|phage|pathogen|infect|hiv|hepatitis|influenza|herpes|cytomegalo|epstein|coli\b|salmonella|staphylococ|streptococ|mycobact|tuberculosis|antibiotic|resistan)"#),
        ("pharm", #"(drug|pharmac|inhibitor|agonist|antagonist|blocker|dose|dosage|toxic|metaboli[ts]e|clearance|bioavailab|pharmacokinet|pharmacodynam|therapeutic|anticonvuls|antidepress|antipsychot|analges|anesthe|anaesthe|statin|nsaid|chemotherap)"#),
        ("phys", #"(blood|plasma|serum|pressure|heart|cardiac|vascular|arter|ven(ous|a)\b|renal|kidney|liver|hepat|lung|pulmonar|respirat|muscle|muscul|bone|skelet|endocrin|insulin|glucose|thyroid|adrenal|pituitar|gastr|intestin|pancrea|metabolic rate|oxygen consumption|heart rate|body mass|potential difference|ventric|atri(al|um))"#),
        ("meth", #"(assay|electrophoresis|chromatograph|spectrometr|spectroscop|blot|polymerase chain|pcr|elisa|immunohisto|immunofluor|flow cytometr|microscop|staining|stain\b|hybridization|cloning|culture|centrifug|transfection|in situ|immunoprecip|sequenc|microarray|labeling|labelling|fluorescen|resonance energy)"#),
        ("img", #"(imaging|tomograph|magnetic resonance|mri|fmri|ultrasound|ultrason|doppler|radiograph|x-ray|positron|emission|electroencephal|electromyograph|electrocardiograph|magnetoenceph|diffusion tensor|bold|event-related potential|evoked|spectroscopic imaging|scan\b)"#),
        ("stat", #"(analysis|regression|variance|statistic|correlation|coefficient|confidence interval|odds ratio|ratio\b|probability|likelihood|bayes|model\b|algorithm|principal component|independent component|standard deviation|standard error|mean\b|quantification|recurrence|fractal|entropy|bioinformat|database|ontology)"#),
        ("clin", #"(itis\b|osis\b|emia\b|aemia\b|oma\b|pathy\b|disease|syndrome|disorder|patient|clinical|surgery|surgical|carcinoma|cancer|tumor|tumour|leukemia|leukaemia|lymphoma|sarcoma|diabetes|hypertension|failure|infarction|stroke|therapy|treatment|trial|diagnos|score\b|scale\b|index\b|questionnaire|transplant|dialysis|ectomy\b|otomy\b|plasty\b|ostomy\b|care unit|emergency)"#),
        ("dent", #"(dental|tooth|teeth|periodont|gingiv|caries|enamel|dentin|pulp\b|orthodont|endodont|maxill|mandib|oral\b|occlus|probing|alveolar bone|implant|denture|molar|incisor|saliva)"#),
        ("eco", #"(species|evolution|phylogen|ecolog|population|habitat|plant|leaf|root|seed|photosynth|chlorophyll|insect|fish|bird|marine|soil|forest|biodivers|arabidopsis|drosophila|zebrafish|elegans)"#),
        ("chem", #"(methyl|ethyl|phenyl|benz|amine|amide|ester|chlor|fluor|bromo|nitro|hydroxy|carbox|sulf|phosph(?!at)|oxo|acetyl|propyl|butyl|-yl\b|ol\b|one\b|ate\b|ide\b)"#),
    ].map { ($0.0, try! NSRegularExpression(pattern: $0.1, options: [.caseInsensitive])) }

    static func classify(_ lf: String) -> [String] {
        let range = NSRange(lf.startIndex..., in: lf)
        var tags = fields.filter { $0.1.firstMatch(in: lf, options: [], range: range) != nil }.map { $0.0 }
        // chem is a weak signal; drop it if anything else matched
        if tags.count > 1 { tags.removeAll { $0 == "chem" } }
        return tags.isEmpty ? ["gen_bio"] : Array(tags.prefix(2))
    }

    private static let plural = try! NSRegularExpression(pattern: #"s\b"#)

    private static func lfKey(_ sf: String, _ lf: String) -> String {
        let k = lf.lowercased().replacingOccurrences(of: "ae", with: "e").replacingOccurrences(of: "oe", with: "e")
            .replacingOccurrences(of: "our", with: "or").replacingOccurrences(of: "-", with: " ")
        return sf + "|" + plural.stringByReplacingMatches(in: k, options: [], range: NSRange(k.startIndex..., in: k), withTemplate: "")
    }

    /// Python's `str.rsplit(sep, maxsplit)`.
    private static func rsplit(_ s: String, _ sep: Character, _ maxSplit: Int) -> [String] {
        var parts: [String] = []
        var rest = Substring(s)
        for _ in 0..<maxSplit {
            guard let i = rest.lastIndex(of: sep) else { break }
            parts.insert(String(rest[rest.index(after: i)...]), at: 0)
            rest = rest[..<i]
        }
        parts.insert(String(rest), at: 0)
        return parts
    }

    private final class Row {
        let sf: String, lf: String, fields: [String]
        var count: Int
        var alts: [String]
        init(_ sf: String, _ lf: String, _ fields: [String], _ count: Int, _ alts: [String]) {
            self.sf = sf; self.lf = lf; self.fields = fields; self.count = count; self.alts = alts
        }
    }

    /// Converts the original ADAM file into the app's rows `[abbr, long, fields, count, alts]`.
    static func convert(_ raw: Data) -> [[Any]] {
        var rows: [Row] = []
        for line in String(decoding: raw, as: UTF8.self).components(separatedBy: .newlines) {
            if line.hasPrefix("#") { continue }
            let p = line.components(separatedBy: "\t")
            if p.count < 5 { continue }
            let sf = p[0]
            guard let score = Double(p[3]), let count = Int(p[4]) else { continue }
            if count < minCount || score < minScore { continue }
            let forms = p[2].components(separatedBy: "|").map { rsplit($0, ":", 2) }
            var best: [String]? = nil
            var bestN = Int.min
            for x in forms {
                let n = (x.count > 1 && !x[1].isEmpty && x[1].allSatisfy { $0 >= "0" && $0 <= "9" }) ? (Int(x[1]) ?? 0) : 0
                if n > bestN { best = x; bestN = n }   // first maximum wins, like Python's max()
            }
            guard let b = best else { continue }
            let lf = b[0].trimmingCharacters(in: .whitespacesAndNewlines)
            if lf.count < 3 || lf.lowercased() == sf.lowercased() { continue }
            var altSet = Set(p[1].components(separatedBy: "|").map { rsplit($0, ":", 1)[0] })
            altSet.remove(sf)
            rows.append(Row(sf, lf, classify(lf), count, Array(altSet.sorted().prefix(4))))
        }
        var order: [String] = []
        var merged: [String: Row] = [:]
        for r in rows {
            let k = lfKey(r.sf, r.lf)
            guard let m = merged[k] else { merged[k] = r; order.append(k); continue }
            let (keep, other) = r.count > m.count ? (r, m) : (m, r)
            keep.count += other.count
            keep.alts = Array(Set(keep.alts).union(other.alts).sorted().prefix(4))
            merged[k] = keep
        }
        return order.map { k in let r = merged[k]!; return [r.sf, r.lf, r.fields, r.count, r.alts] as [Any] }
    }

    /// Checks the downloaded file against the pinned hash, then converts it.
    static func verifyAndConvert(_ raw: Data) throws -> [[Any]] {
        let digest = SHA256.hash(data: raw).map { String(format: "%02x", $0) }.joined()
        guard digest == sha256 else {
            throw Failure(message: "The downloaded file does not match the expected checksum, so it was discarded.")
        }
        return convert(raw)
    }

    /// Downloads the original file. `progress` gets the fraction done (nil if the size is unknown).
    static func download(progress: @escaping @Sendable (Double?) -> Void) async throws -> Data {
        do {
            let (bytes, response) = try await URLSession.shared.bytes(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw Failure(message: "The server answered HTTP \(http.statusCode).")
            }
            let total = response.expectedContentLength
            var data = Data()
            if total > 0 { data.reserveCapacity(Int(total)) }
            var sinceReport = 0
            for try await b in bytes {
                data.append(b)
                sinceReport += 1
                if sinceReport >= 65_536 { sinceReport = 0; progress(total > 0 ? min(1, Double(data.count) / Double(total)) : nil) }
            }
            return data
        } catch let f as Failure {
            throw f
        } catch {
            throw Failure(message: "Could not download the file (\(error.localizedDescription)). Check your connection and try again.")
        }
    }
}

// MARK: - Library integration

enum MedlineStatus: Equatable {
    case idle
    case downloading(Double?)
    case converting
    case failed(String)
}

@MainActor
extension Library {
    /// Downloads, verifies and installs the MEDLINE layer, then rebuilds the library.
    func installMedline() {
        if medlineBundled { return }
        switch medlineStatus { case .downloading, .converting: return; default: break }
        medlineStatus = .downloading(0)
        Task { [weak self] in
            do {
                let raw = try await Medline.download { f in Task { @MainActor in
                    if case .downloading = self?.medlineStatus { self?.medlineStatus = .downloading(f) } } }
                self?.medlineStatus = .converting
                let rows = try await Task.detached(priority: .userInitiated) { try Medline.verifyAndConvert(raw) }.value
                let json = try JSONSerialization.data(withJSONObject: rows, options: [])
                try json.write(to: Medline.installedURL, options: .atomic)
                self?.medlineStatus = .idle
                self?.load()
            } catch {
                self?.medlineStatus = .failed(error.localizedDescription)
            }
        }
    }

    /// Deletes the downloaded layer and rebuilds the library without it.
    func removeMedline() {
        try? FileManager.default.removeItem(at: Medline.installedURL)
        medlineStatus = .idle
        load()
    }
}
