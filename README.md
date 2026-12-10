<p align="center">
  <img src="docs/icon.png" width="128" alt="Acronome icon">
</p>

<h1 align="center">Acronome</h1>

<p align="center"><b>The abbreviations of the life sciences, one shortcut away.</b><br>
A native macOS and iPhone app, with Android and Windows versions, for students and researchers who keep running into <i>LTP</i>, <i>NMDAR</i>, <i>RT-qPCR</i> and <i>PD</i> (all 28 meanings of it) while reading papers.</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14+">
  <img src="https://img.shields.io/badge/iOS-17%2B-black" alt="iOS 17+">
  <img src="https://img.shields.io/badge/Android-8%2B-3DDC84" alt="Android 8+">
  <img src="https://img.shields.io/badge/Windows-10%2B-0078D4" alt="Windows 10+">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-orange" alt="Swift 5.9+">
  <img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License">
</p>

## Why

Biomedical papers are dense with abbreviations, and many are ambiguous: *PD* is Parkinson's disease to a neurologist, probing depth to a dentist and postnatal day to a developmental biologist. General dictionaries don't know them, and searching each one breaks your reading. Acronome answers in the place you're already working, ranks the meanings by how often each is used in the literature, and tells you which ones are checked and which are guesses.

## Showcase

### On the Mac

<p align="center"><img src="docs/quick-panel.png" width="720" alt="Acronome quick panel looking up VTA"></p>

**Quick panel, from anywhere.** Press **⌃⌥Space**, type or paste an abbreviation and press **↩** to copy its full form. If you have just copied the abbreviation, it is looked up straight away. The panel can be resized and remembers its size and position.

<br>

<p align="center"><img src="docs/lookup.png" width="720" alt="Look Up window showing the 28 meanings of PD"></p>

**Every meaning, ranked.** About 62,000 entries from three layers (see [Data](#data)), each labelled by source. *PD* alone has 28 meanings, listed with how often each is used in the literature, German terms and links to MeSH and PubMed. Search by term too, in English or German ("Blut-Hirn-Schranke" → BBB).

<br>

<p align="center"><img src="docs/expand-text.png" width="720" alt="Expand Text highlighting abbreviations in an abstract, with a glossary"></p>

**Expand Text.** Paste an abstract or a methods section and every abbreviation is highlighted. Meanings the text defines itself, such as "long-term potentiation (LTP)", are found automatically, and the others are chosen from context. Export a glossary, or the text with each abbreviation spelled out at first use (APA style).

### On the iPhone

The same database and your own entries in a native SwiftUI app.

<table>
<tr>
<td width="33%" align="center"><img src="docs/iphone-lookup.png" alt="iPhone Lookup showing the meanings of PD"></td>
<td width="33%" align="center"><img src="docs/iphone-expand.png" alt="iPhone Expand Text"></td>
<td width="33%" align="center"><img src="docs/iphone-cards.png" alt="iPhone flashcards"></td>
</tr>
<tr>
<td valign="top"><b>Lookup.</b> Search an abbreviation or a term, filter by field, and open any meaning for its definition, sources and German term.</td>
<td valign="top"><b>Expand.</b> Paste a paragraph and get a glossary of its abbreviations, with a menu to change a meaning and one tap to add it to your flashcards.</td>
<td valign="top"><b>Cards.</b> Flashcards with spaced repetition (Leitner boxes): reveal the answer, then grade it Again, Hard, Good or Easy.</td>
</tr>
</table>

### On Android

The same database, entries and AI assistants in a Kotlin Multiplatform app that follows the look of the Mac and iPhone apps. Source: [hadiazraq/acronome-kmp](https://github.com/hadiazraq/acronome-kmp).

<table>
<tr>
<td width="33%" align="center"><img src="docs/android-lookup.png" alt="Android Lookup showing the meanings of PD"></td>
<td width="33%" align="center"><img src="docs/android-detail.png" alt="Android result card for Parkinson's disease"></td>
<td width="33%" align="center"><img src="docs/android-dark.png" alt="Android Lookup in dark mode"></td>
</tr>
<tr>
<td valign="top"><b>Lookup.</b> Every meaning of an abbreviation, ranked by use, with its source. Search by abbreviation or term and filter by field.</td>
<td valign="top"><b>Result card.</b> Fields, definition, German term, how often the meaning is used in MEDLINE, links to MeSH and PubMed, and one tap for an AI explanation, copy or a flashcard.</td>
<td valign="top"><b>Dark mode.</b> The same teal accent and quiet cards in light and dark.</td>
</tr>
</table>

### On Windows

The same app as a desktop version with a quick panel behind a global shortcut (default **Ctrl+Alt+Space**), a tray icon, and a two-pane Expand view. These screenshots were taken on a Mac.

<p align="center"><img src="docs/desktop-lookup.png" width="720" alt="Desktop Lookup showing the 28 meanings of PD"></p>

<p align="center"><img src="docs/desktop-expand.png" width="720" alt="Desktop Expand with highlighted abbreviations and a glossary"></p>

<p align="center"><img src="docs/desktop-quick-panel.png" width="640" alt="Desktop quick panel looking up VTA"></p>

### Also in both apps

- **Optional AI assistance (Claude or Gemini):** a short, referenced note on any meaning, and suggested meanings for abbreviations that aren't in the database, which you can save. See [AI assistants](#ai-assistants-optional).
- **Your own entries**, with backup import and export, and a **gene nomenclature** helper (human *BDNF* vs. mouse *Bdnf*, HGVS notation).
- Native SwiftUI following Apple's Human Interface Guidelines: one teal accent, solid cards for content, light and dark mode, and Liquid Glass on macOS 26 and iOS 26 and later. On the Mac, floating glass icons in the title bar switch sections: the selected one shows its name, the others on hover.

## Install

### Mac

**Ready-made:** download [`Acronome-mac.zip`](https://github.com/hadiazraq/acronome/releases/latest/download/Acronome-mac.zip) from the Releases page, unzip it and move `Acronome.app` to Applications. The app is signed ad hoc, not notarised, so the first time, right-click it and choose **Open** (or run `xattr -dr com.apple.quarantine /Applications/Acronome.app`). It starts with about 28,000 entries; the MEDLINE layer is an optional download inside the app. After that, the app updates itself (see [Updates](#updates)).

**From source:** Acronome can also be built from source. It builds in about a minute and has no third-party dependencies.

**Requirements:** macOS 14 or later; Xcode or the Command Line Tools (`xcode-select --install`); Python 3 (included with the Command Line Tools).

```bash
git clone https://github.com/hadiazraq/acronome.git
cd acronome
./build.sh --install
```

`build.sh` does four things:
1. Downloads and builds the MEDLINE abbreviation layer (one time, see [Data](#data)).
2. Compiles a release build.
3. Signs it locally (ad hoc).
4. Copies `Acronome.app` to `~/Applications`, then opens it.

Builds made on your own Mac open without Gatekeeper warnings.

| Option | Effect |
|---|---|
| `./build.sh` | Build only, to `build/Acronome.app` |
| `./build.sh --no-medline` | Skip the MEDLINE layer: about 28,000 entries instead of 62,000 |
| `BUNDLE_ID=com.you.acronome ./build.sh` | Use your own bundle identifier |
| `swift run` | Run from source during development |

### iPhone

**Ready-made:** [`Acronome-iPhone.ipa`](https://github.com/hadiazraq/acronome/releases/latest/download/Acronome-iPhone.ipa) is an unsigned build for sideloading with [AltStore](https://altstore.io) or AltServer, which sign it with your own Apple ID (free accounts expire after 7 days and need refreshing). Install it from inside AltStore (My Apps → **+**, or *Open in AltStore* from the download) so AltStore can refresh it; an app put on the phone with AltServer's *Sideload .ipa…* is not listed in AltStore and has to be re-sideloaded by hand. An iPhone app can't replace itself, so for updates it shows a notice and downloads the new `.ipa` for you to open in AltStore.

**From source:** the iPhone app can also be built from source, with your own free Apple ID (a *Personal Team* in Xcode). Requires iOS 17 or later, Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
cd iOS
xcodegen generate        # creates Acronome.xcodeproj
open Acronome.xcodeproj  # choose your Team under Signing & Capabilities, select your iPhone, press Run
```

Free-account builds expire after 7 days and must be reinstalled. On first launch, trust the developer under **Settings → General → VPN & Device Management**. The MEDLINE layer must be built first (`./build.sh` on the Mac, or `python3 scripts/fetch_data.py`); without it the iPhone app has about 28,000 entries. Claude Code isn't available on iOS, so AI assistance there uses an API key.

### Updates

The Mac and iPhone apps check this repository's latest GitHub release when they open (switch it off in Settings) and have a **Check for Updates…** button. On the Mac, *Install* downloads `Acronome-mac.zip`, checks its SHA-256 against the value GitHub computed for the release, checks that it is the same app (bundle identifier, newer version, valid signature), then replaces itself and restarts; it never replaces the app while it is running and puts the old copy back if the swap fails. If the app isn't in a folder you can write to, it tells you instead. Android and Windows do the same through the other repository (below).

### Android and Windows

The Android and Windows apps live in their own repository, [**hadiazraq/acronome-kmp**](https://github.com/hadiazraq/acronome-kmp): Kotlin Multiplatform, with the same data, search logic and look. Ready-made builds (without the GPL MEDLINE layer, which you can download inside the app) are on its [Releases page](https://github.com/hadiazraq/acronome-kmp/releases/latest): [Android APK](https://github.com/hadiazraq/acronome-kmp/releases/latest/download/Acronome-android.apk) and [Windows installer](https://github.com/hadiazraq/acronome-kmp/releases/latest/download/Acronome-windows.msi). To build them yourself, follow that repository's README. Android needs the Android SDK; the Windows installer is built on a Windows machine or on GitHub Actions.

## Use

| Where | Keys |
|---|---|
| Anywhere | **⌃⌥Space** opens the quick panel (choose another shortcut in Settings) |
| Quick panel | ↑↓ choose · ↩ copy the full form · ⌘E ask Claude · ⌘↩ show in the main window · ⌘O open Acronome · Esc close |
| Main window | ⌘0 opens it · ⇧⌘L opens the quick panel · ⌘↩ expands the text in Expand Text |
| Flashcards | Space shows the answer · 1–4 grade it |

The menu-bar icon and **Settings** (⌘,) cover the shortcut, automatic clipboard lookup, open at login and the AI assistant connection.

## AI assistants (optional)

Acronome works fully offline without them. To turn on **Explain** and **Ask**, open **Settings → AI assistant** and choose a provider:

- **Claude Code** (Mac only), using your Claude plan. Install [Claude Code](https://docs.claude.com/en/docs/claude-code) and log in once by running `claude` in Terminal. Acronome calls it in print mode with tools, MCP servers and settings disabled.
- **Anthropic API key.** Paste a key from the [Claude Console](https://console.anthropic.com). It is stored in your Keychain and sent only to `api.anthropic.com`.
- **Google Gemini API key.** Paste a key from [Google AI Studio](https://aistudio.google.com). It is stored in your Keychain and sent only to `generativelanguage.googleapis.com`. Pick one of the listed models or enter any model ID.

Press **Test Connection** to check it works. The assistant is called only when you click (or press ⌘E on the Mac).

> **⚠️ AI answers are generated, not checked.** Acronome labels them "not verified". Check facts against primary sources, and open every reference and DOI before you cite it. Explanations are stored on your device (on the Mac in `~/Library/Application Support/Acronome/ai-notes.json`).

## Data

| Layer | Entries | Source and licence | In this repo? |
|---|---|---|---|
| Hand-checked | 558 (333 with German terms) | Written for Acronome: molecular and cell biology, genetics, neuroscience, immunology, methods, imaging and electrophysiology, statistics, pharmacology, physiology, dentistry. MIT | ✅ `Resources/data/core.json` |
| Human genes | 27,065 | [HGNC](https://www.genenames.org) approved symbols with aliases. CC0 | ✅ `Resources/data/hgnc.json` |
| MEDLINE | ~34,600 | [ADAM](https://doi.org/10.1093/bioinformatics/btl480): abbreviation–meaning pairs mined from MEDLINE abstracts (2006 baseline), defined at least 10 times. **GPL** | ❌ downloaded on your device (in the app: Sources / Settings → Download MEDLINE layer, or `scripts/fetch_data.py`) |

The MEDLINE layer is GPL-licensed, so it is **not redistributed here**. The apps (and `scripts/fetch_data.py`) download it from the [Medical Abbreviation and Acronym Meta-Inventory](https://github.com/lisavirginia/clinical-abbreviations), pinned to one commit and checked against a SHA-256 hash, and convert it on your device; in the Mac and iPhone apps this is the **Download MEDLINE layer** button (Sources on the Mac, Settings on the iPhone), also available after you installed a build without it. Its field tags (Neuroscience, Immunology …) are keyword guesses, and they are labelled as such in the app.

Refresh the gene layer with `python3 scripts/fetch_data.py --hgnc`.

**Known gaps.** ADAM ends in 2006, so many newer method names are missing (single-cell, spatial transcriptomics and much of the CRISPR toolbox). Add them as your own entries, use Ask Claude, or contribute them to the hand-checked list.

## How it works

| File | Role |
|---|---|
| `App.swift` | App entry, shared state, menu bar, Settings |
| `HotKey.swift` | Global shortcut via Carbon `RegisterEventHotKey`; no Accessibility permission needed |
| `QuickPanel.swift` | Non-activating floating `NSPanel`, so typing works without leaving your current app |
| `Library.swift` | Loading, indexing, normalisation and search. `TNF-α`, `TNFa` and `tnf alpha` all match; spelling variants of one meaning are merged |
| `Expander.swift` | Expand Text: the Schwartz & Hearst (2003) algorithm for in-text definitions, then context-based disambiguation |
| `ClaudeCore.swift` | Shared AI layer for Mac and iPhone: providers (Claude Code CLI, Anthropic API, Gemini API), prompts, Keychain storage |
| `Claude.swift` | Mac views for the AI features and provider settings |
| `Theme.swift` | Shared look: accent colour, card surfaces, glass chrome |
| `iOS/` | The iPhone app (XcodeGen project; shares `Library`, `UserStore`, `Expander` and `ClaudeCore` with the Mac app) |
| `UserStore.swift` | Your entries, flashcards and history, stored in `~/Library/Application Support/Acronome/` |

**Ranking:** hand-checked and your own entries come first, then human genes, then MEDLINE meanings by frequency. The frequency shows how common a meaning is, not which one your paper means; the context decides that.

## Contributing

Issues and pull requests are welcome, especially **additions to the hand-checked list**. In `Resources/data/core.json`, each row is `[abbreviation, full form, [field codes], one-line definition, German term]`. Field codes: `mol gen cell neuro imm micro pharm phys meth img stat clin dent eco chem`. Please cite a source in the pull request for anything non-obvious.

## Credits and references

Created by **Hadi Azraq**. Released under the [MIT License](LICENSE). Third-party data keeps its own licence (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).

- Grossman Liu, L., Grossman, R. H., Mitchell, E. G., Weng, C., Natarajan, K., Hripcsak, G., & Vawdrey, D. K. (2021). A deep database of medical abbreviations and acronyms for natural language processing. *Scientific Data, 8*, Article 149. https://doi.org/10.1038/s41597-021-00929-4
- Schwartz, A. S., & Hearst, M. A. (2003). A simple algorithm for identifying abbreviation definitions in biomedical text. *Pacific Symposium on Biocomputing, 8*, 451–462. https://doi.org/10.1142/9789812776303_0042
- Seal, R. L., Braschi, B., Gray, K., Jones, T. E. M., Tweedie, S., Haim-Vilmovsky, L., & Bruford, E. A. (2023). Genenames.org: The HGNC resources in 2023. *Nucleic Acids Research, 51*(D1), D1003–D1009. https://doi.org/10.1093/nar/gkac888
- Zhou, W., Torvik, V. I., & Smalheiser, N. R. (2006). ADAM: Another database of abbreviations in MEDLINE. *Bioinformatics, 22*(22), 2813–2818. https://doi.org/10.1093/bioinformatics/btl480

Acronome is an independent project and is not affiliated with HGNC or the NLM.
