import SwiftUI
import AppKit

/// One entry in `IDERegistry`.
struct IDEDescriptor: Identifiable, Hashable, Codable {
    var id: String { bundleIdentifier }
    let name: String
    let bundleIdentifier: String
    let systemImage: String
}

/// Every code editor/IDE this app can hand a folder to.
enum IDERegistry {
    /// Curated, not exhaustive - the common general-purpose and JetBrains editors people actually browse a Lambda deployment.
    static let all: [IDEDescriptor] = [
        IDEDescriptor(name: "Visual Studio Code", bundleIdentifier: "com.microsoft.VSCode", systemImage: "chevron.left.forwardslash.chevron.right"),
        IDEDescriptor(name: "Cursor", bundleIdentifier: "com.todesktop.230313mzl4w4u92", systemImage: "cursorarrow.rays"),
        IDEDescriptor(name: "Zed", bundleIdentifier: "dev.zed.Zed", systemImage: "bolt"),
        IDEDescriptor(name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode", systemImage: "hammer"),
        IDEDescriptor(name: "Sublime Text", bundleIdentifier: "com.sublimetext.4", systemImage: "doc.text"),
        IDEDescriptor(name: "WebStorm", bundleIdentifier: "com.jetbrains.WebStorm", systemImage: "curlybraces"),
        IDEDescriptor(name: "PyCharm", bundleIdentifier: "com.jetbrains.pycharm", systemImage: "curlybraces"),
        IDEDescriptor(name: "IntelliJ IDEA", bundleIdentifier: "com.jetbrains.intellij", systemImage: "curlybraces"),
        IDEDescriptor(name: "Android Studio", bundleIdentifier: "com.google.android.studio", systemImage: "curlybraces"),
        IDEDescriptor(name: "BBEdit", bundleIdentifier: "com.barebones.bbedit", systemImage: "doc.text"),
        IDEDescriptor(name: "TextMate", bundleIdentifier: "com.macromates.TextMate", systemImage: "doc.text"),
    ]

    static func resolvedURL(for ide: IDEDescriptor) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: ide.bundleIdentifier)
    }

    /// `all`, filtered down to whatever's actually installed on this Mac.
    static func installed() -> [IDEDescriptor] {
        all.filter { resolvedURL(for: $0) != nil }
    }
}

/// Reusable "pick an IDE, then open a folder in it" control.
struct OpenInIDEControl: View {
    var action: (IDEDescriptor) async -> Void
    var help: String = "Open in the selected IDE"

    @Environment(AppState.self) private var appState
    @State private var manualSelection: IDEDescriptor?
    @State private var isOpening = false

    private var installed: [IDEDescriptor] { IDERegistry.installed() }

    private var preferredIDE: IDEDescriptor? {
        installed.first { $0.bundleIdentifier == appState.defaultIDEBundleIdentifier } ?? installed.first
    }

    private var selection: Binding<IDEDescriptor?> {
        Binding(
            get: { manualSelection ?? preferredIDE },
            set: { manualSelection = $0 }
        )
    }

    var body: some View {
        if installed.isEmpty {
            HStack(spacing: 6) {
                Text("No supported IDE found")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Button("Get VS Code") {
                    NSWorkspace.shared.open(URL(string: "https://code.visualstudio.com/download")!)
                }
                .buttonStyle(.plain)
                .font(.caption2)
                .foregroundStyle(Color.accentColor)
            }
        } else {
            HStack(spacing: 6) {
                Picker("", selection: selection) {
                    ForEach(installed) { ide in
                        Text(ide.name).tag(Optional(ide))
                    }
                }
                .labelsHidden()
                .frame(width: 150)

                OpenButton(isLoading: isOpening, help: help) {
                    guard let ide = selection.wrappedValue else { return }
                    isOpening = true
                    Task {
                        await action(ide)
                        isOpening = false
                    }
                }
            }
        }
    }
}
