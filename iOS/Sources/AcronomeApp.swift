import Combine
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    let library = Library()
    let store = UserStore()
    let claude: ClaudeService
    private var bag = Set<AnyCancellable>()

    init() {
        // The Claude Code CLI route does not exist on iOS.
        if UserDefaults.standard.string(forKey: "claudeProvider") == ClaudeProvider.cli.rawValue {
            UserDefaults.standard.set(ClaudeProvider.api.rawValue, forKey: "claudeProvider")
        }
        claude = ClaudeService(store: store)
        store.$mine.sink { [weak self] m in self?.library.setMine(m) }.store(in: &bag)
        library.load()
    }
}

@main
struct AcronomeApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model.library)
                .environmentObject(model.store)
                .environmentObject(model.claude)
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            LookupView().tabItem { Label("Lookup", systemImage: "magnifyingglass") }
            ExpandView().tabItem { Label("Expand", systemImage: "text.append") }
            CardsView().tabItem { Label("Cards", systemImage: "rectangle.stack") }
            MineView().tabItem { Label("Mine", systemImage: "bookmark") }
            SettingsView().tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}

func copyText(_ s: String) { UIPasteboard.general.string = s }

func markdownText(_ raw: String) -> AttributedString {
    let s = raw.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
        let t = line.drop(while: { $0 == " " })
        if t.hasPrefix("- ") || t.hasPrefix("* ") { return "•  " + t.dropFirst(2) }
        if t.hasPrefix("#") { return "**" + t.drop(while: { $0 == "#" || $0 == " " }) + "**" }
        return String(line)
    }.joined(separator: "\n")
    return (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(s)
}
