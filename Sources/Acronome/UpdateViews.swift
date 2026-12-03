import SwiftUI

/// "Updates" block for Settings (Mac and iPhone): version, check now, install, automatic-check switch.
@MainActor
struct UpdateControls: View {
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Version \(updater.currentVersion)")
                    Text(message).font(.callout).foregroundStyle(isError ? Color.red : Color.secondary)
                }
                Spacer()
                switch updater.status {
                case .checking, .downloading: ProgressView().controlSize(.small)
                case .available:
                    Button(installLabel) { updater.install() }.buttonStyle(.borderedProminent)
                default:
                    Button("Check Now") { updater.check(manual: true) }
                }
            }
            if case .downloading(_, let f) = updater.status {
                if let f { ProgressView(value: f) } else { ProgressView() }
            }
            if case .available(let info) = updater.status {
                if !info.notes.isEmpty { Text(String(info.notes.prefix(600))).font(.callout).foregroundStyle(.secondary) }
                #if os(iOS)
                Text("An iPhone app can’t replace itself. This downloads the new .ipa; open it in AltStore, or install it with AltServer.")
                    .font(.footnote).foregroundStyle(.secondary)
                #else
                Text("Acronome downloads the new version, checks it against GitHub’s checksum, replaces itself and restarts.")
                    .font(.footnote).foregroundStyle(.secondary)
                #endif
                Link("Release notes on GitHub", destination: info.pageURL)
            }
            switch updater.status {
            case .failed, .handoff: Button("Dismiss") { updater.dismiss() }.buttonStyle(.borderless)
            default: EmptyView()
            }
            Toggle("Check automatically when the app opens", isOn: $updater.auto)
        }
    }

    private var installLabel: String {
        #if os(iOS)
        "Download"
        #else
        "Install"
        #endif
    }

    private var isError: Bool { if case .failed = updater.status { return true } else { return false } }

    private var message: String {
        switch updater.status {
        case .idle: return "Updates come from GitHub releases."
        case .checking: return "Checking GitHub…"
        case .upToDate: return "You have the latest version."
        case .available(let i): return "Version \(i.version) is available."
        case .downloading(let i, _): return "Downloading version \(i.version)…"
        case .handoff(let m), .failed(let m): return m
        }
    }
}

#if os(macOS)
import AppKit
import Combine

/// On the Mac, the automatic check on launch offers a newer version once, in a normal alert.
@MainActor
enum UpdatePrompt {
    private static var bag = Set<AnyCancellable>()

    static func watch() {
        Updater.shared.$announce.compactMap { $0 }.sink { info in
            Updater.shared.announce = nil
            let alert = NSAlert()
            alert.messageText = "Acronome \(info.version) is available"
            alert.informativeText = "You have \(Updates.currentVersion). Install now? Acronome will download it, check it, replace itself and restart."
            alert.addButton(withTitle: "Install")
            alert.addButton(withTitle: "Later")
            NSApp.activate()
            if alert.runModal() == .alertFirstButtonReturn { Updater.shared.install() }
        }.store(in: &bag)
    }
}
#endif
