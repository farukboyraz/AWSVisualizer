import SwiftUI
import SwiftTerm
import AppKit

/// AppKit bridge for SwiftTerm's `LocalProcessTerminalView`.
struct PTYTerminalView: NSViewRepresentable {
    let executablePath: String
    let arguments: [String]
    /// Nil = SwiftTerm's defaults.
    var environment: [String]? = nil
    let currentDirectory: String
    var onProcessTerminated: (Int32?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onProcessTerminated: onProcessTerminated)
    }

    func makeNSView(context: Context) -> LocalProcessTerminalView {
        let view = LocalProcessTerminalView(frame: .zero)
        view.processDelegate = context.coordinator
        view.startProcess(executable: executablePath, args: arguments, environment: environment, currentDirectory: currentDirectory)
        return view
    }

    func updateNSView(_ nsView: LocalProcessTerminalView, context: Context) {
    }

    final class Coordinator: NSObject, LocalProcessTerminalViewDelegate {
        let onProcessTerminated: (Int32?) -> Void

        init(onProcessTerminated: @escaping (Int32?) -> Void) {
            self.onProcessTerminated = onProcessTerminated
        }

        func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
        func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func processTerminated(source: TerminalView, exitCode: Int32?) {
            onProcessTerminated(exitCode)
        }
    }
}

/// Lays out its children left-to-right, wrapping to a new row whenever the next child would overflow the available width.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4
    var rowSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if index > 0, x + spacing + size.width > maxWidth {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
            } else if index > 0 {
                x += spacing
            }
            x += size.width
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = bounds.minX
        var y: CGFloat = bounds.minY
        var rowHeight: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if index > 0, x + spacing + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + rowSpacing
                rowHeight = 0
            } else if index > 0 {
                x += spacing
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width
            rowHeight = max(rowHeight, size.height)
        }
    }
}

private struct DevToolsTabItem: Identifiable {
    let id: UUID
    let tool: DevTool
    var title: String
    var ptySessionID = UUID()
    var ended = false
    var exitCode: Int32?
    /// How the session was started.
    var launch: DevToolsLaunch?
}

private struct DevToolsLaunch {
    let arguments: [String]
    let environment: [String]
}

/// The collapsible right-edge panel.
struct DevToolsPanelView: View {
    @Binding var isCollapsed: Bool
    let collapsedWidth: CGFloat
    let expandedWidth: CGFloat
    let tools: [DevTool]

    private let maxTabs = 8

    @Environment(\.colorScheme) private var colorScheme
    @State private var tabs: [DevToolsTabItem]
    @State private var activeTabID: UUID?
    @State private var counters: [String: Int] = [:]
    /// Program -> full path of the installed ones (nil until the first check).
    @State private var installed: [String: String]?
    @State private var renamingTabID: UUID?
    @State private var renameText = ""
    @State private var showCloseAllConfirmation = false

    init(isCollapsed: Binding<Bool>, collapsedWidth: CGFloat, expandedWidth: CGFloat, tools: [DevTool]) {
        self._isCollapsed = isCollapsed
        self.collapsedWidth = collapsedWidth
        self.expandedWidth = expandedWidth
        self.tools = tools
        if let first = tools.first {
            let tab = DevToolsTabItem(id: UUID(), tool: first, title: first.name)
            self._tabs = State(initialValue: [tab])
            self._activeTabID = State(initialValue: tab.id)
            self._counters = State(initialValue: [first.id: 1])
        } else {
            self._tabs = State(initialValue: [])
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider()
                ZStack {
                    ForEach(tabs) { tab in
                        content(for: tab)
                            .opacity(activeTabID == tab.id ? 1 : 0)
                            .allowsHitTesting(activeTabID == tab.id)
                    }
                    if tabs.isEmpty {
                        emptyState
                    }
                }
            }
            .frame(width: expandedWidth)

            if isCollapsed {
                collapsedStrip
                    .frame(width: collapsedWidth)
                    .background(Theme.sidebarBackground(colorScheme))
            }
        }
        .frame(width: isCollapsed ? collapsedWidth : expandedWidth, alignment: .leading)
        .clipped()
        .background(Theme.sidebarPanelBackground(colorScheme))
        .task(id: tools.map(\.id)) {
            syncTabs()
            await checkInstalled()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await checkInstalled() }
        }
        .alert("Rename Session", isPresented: Binding(
            get: { renamingTabID != nil },
            set: { if !$0 { renamingTabID = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Save") {
                if let id = renamingTabID, !renameText.isEmpty {
                    updateTab(id) { $0.title = renameText }
                }
                renamingTabID = nil
            }
            Button("Cancel", role: .cancel) { renamingTabID = nil }
        }
        .confirmationDialog("Close all sessions?", isPresented: $showCloseAllConfirmation, titleVisibility: .visible) {
            Button("Close All Sessions", role: .destructive) { closeAllTabs() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Programs still running in them stop.")
        }
    }

    private func isInstalled(_ tool: DevTool) -> Bool? {
        guard tool.command != nil else { return true }
        return installed.map { DevToolLocator.resolve(tool, in: $0) != nil }
    }

    /// Keeps the old result on screen while checking (no flicker).
    private func checkInstalled(fresh: Bool = false) async {
        let found = await DevToolLocator.locate(tools.flatMap(\.binaries), fresh: fresh)
        guard !Task.isCancelled else { return }
        installed = found
        fillLaunches()
    }

    private func makeLaunch(_ tool: DevTool) -> DevToolsLaunch? {
        guard isInstalled(tool) == true else { return nil }
        let found = installed ?? [:]
        let base = Terminal.getEnvironmentVariables(termName: "xterm-256color")
        return DevToolsLaunch(
            arguments: DevToolLocator.launchArguments(for: tool, in: found),
            environment: DevToolLocator.launchEnvironment(for: tool, in: found, base: base)
        )
    }

    /// Tabs that were waiting for the check (or for an install) start now.
    private func fillLaunches() {
        for index in tabs.indices where tabs[index].launch == nil {
            tabs[index].launch = makeLaunch(tabs[index].tool)
        }
    }

    /// Settings changed the tool list: close tabs of tools that were turned off, keep every other session running.
    private func syncTabs() {
        let ids = Set(tools.map(\.id))
        tabs.removeAll { !ids.contains($0.tool.id) }
        if let activeTabID, !tabs.contains(where: { $0.id == activeTabID }) {
            self.activeTabID = tabs.last?.id
        }
        if tabs.isEmpty, let first = tools.first { open(first) }
        fillLaunches()
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            FlowLayout(spacing: 4, rowSpacing: 4) {
                ForEach(tabs) { tab in
                    tabChip(tab)
                }
                if tabs.count < maxTabs {
                    addTabMenu
                }
            }
            Spacer(minLength: 4)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isCollapsed = true }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .background(Color.secondary.opacity(0.12), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Collapse")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var addTabMenu: some View {
        Menu {
            ForEach(DevTool.Category.allCases, id: \.self) { category in
                let group = tools.filter { $0.category == category }
                if !group.isEmpty {
                    Section(category.rawValue) {
                        ForEach(group) { tool in
                            Button {
                                open(tool)
                            } label: {
                                Label(isInstalled(tool) == false ? "\(tool.name) (not installed)" : tool.name, systemImage: tool.icon)
                            }
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .medium))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .help("New session")
    }

    /// A session tab, like the main tab bar's: ✕ or a middle click closes it.
    private func tabChip(_ tab: DevToolsTabItem) -> some View {
        let isActive = tab.id == activeTabID
        return HStack(spacing: 6) {
            Image(systemName: tab.tool.icon)
                .font(.caption)
            Text(tab.title)
                .font(.caption)
                .lineLimit(1)
            TabCloseButton(help: "Close session (or middle-click the tab)") {
                closeTab(tab)
            }
        }
        .frame(minHeight: 18)
        .foregroundStyle(isActive ? Color.primary : Color.secondary)
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .padding(.vertical, 4)
        .background(isActive ? Color.accentColor.opacity(0.15) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture {
            activeTabID = tab.id
        }
        .background {
            MiddleClickMonitor { closeTab(tab) }
        }
        .contextMenu {
            Button("Rename") {
                renameText = tab.title
                renamingTabID = tab.id
            }
            Divider()
            Button("Close Session") { closeTab(tab) }
            Button("Close Other Sessions") { closeOtherTabs(keeping: tab) }
                .disabled(tabs.count <= 1)
            Button("Close All Sessions") { showCloseAllConfirmation = true }
        }
        .animation(.easeInOut(duration: 0.15), value: isActive)
    }

    private var collapsedStrip: some View {
        VStack(spacing: 10) {
            ForEach(tools) { tool in
                collapsedIconButton(icon: tool.icon, help: tool.name) {
                    if let existing = tabs.first(where: { $0.tool.id == tool.id }) {
                        activeTabID = existing.id
                    } else {
                        open(tool)
                    }
                }
            }
            Spacer()
        }
        .padding(.top, 10)
        .frame(maxHeight: .infinity)
    }

    private func collapsedIconButton(icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            withAnimation(.easeInOut(duration: 0.2)) { isCollapsed = false }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 17))
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text("No open sessions").font(.callout).foregroundStyle(.secondary)
            FlowLayout(spacing: 8, rowSpacing: 8) {
                ForEach(tools) { tool in
                    SecondaryButton(tool.name, systemImage: tool.icon) { open(tool) }
                }
            }
            .frame(maxWidth: expandedWidth - 60)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.contentBackground(colorScheme))
    }

    private func open(_ tool: DevTool) {
        guard tabs.count < maxTabs else { return }
        let number = (counters[tool.id] ?? 0) + 1
        counters[tool.id] = number
        var tab = DevToolsTabItem(id: UUID(), tool: tool, title: number == 1 ? tool.name : "\(tool.name) \(number)")
        tab.launch = makeLaunch(tool)
        tabs.append(tab)
        activeTabID = tab.id
    }

    private func closeOtherTabs(keeping tab: DevToolsTabItem) {
        tabs.removeAll { $0.id != tab.id }
        activeTabID = tab.id
    }

    private func closeAllTabs() {
        tabs.removeAll()
        activeTabID = nil
    }

    private func closeTab(_ tab: DevToolsTabItem) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tabs.remove(at: index)
        if activeTabID == tab.id {
            activeTabID = tabs.isEmpty ? nil : tabs[max(0, index - 1)].id
        }
    }

    private func updateTab(_ id: UUID, _ mutate: (inout DevToolsTabItem) -> Void) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        mutate(&tabs[index])
    }

    @ViewBuilder
    private func content(for tab: DevToolsTabItem) -> some View {
        if let launch = tab.launch {
            ZStack {
                PTYTerminalView(
                    executablePath: DevToolLocator.shell,
                    arguments: launch.arguments,
                    environment: launch.environment,
                    currentDirectory: NSHomeDirectory(),
                    onProcessTerminated: { code in
                        updateTab(tab.id) {
                            $0.exitCode = code
                            $0.ended = true
                        }
                    }
                )
                .id(tab.ptySessionID)

                if tab.ended {
                    endedOverlay(exitCode: tab.exitCode) {
                        let launch = makeLaunch(tab.tool)
                        updateTab(tab.id) {
                            $0.ended = false
                            $0.exitCode = nil
                            $0.launch = launch
                            $0.ptySessionID = UUID()
                        }
                    }
                }
            }
        } else if isInstalled(tab.tool) == false {
            missingPlaceholder(tab.tool)
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func missingPlaceholder(_ tool: DevTool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("\(tool.name) isn't installed")
                .font(.callout.bold())
            if !tool.binaries.isEmpty {
                Text("\(tool.binaries.map { "`\($0)`" }.joined(separator: " or ")) wasn't found in your shell's PATH or the usual install folders (~/.local/bin, Homebrew, nvm, npm-global, ~/.claude/local).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
            }
            if let url = tool.installURL {
                DownloadButton("Install \(tool.name)") {
                    NSWorkspace.shared.open(url)
                }
            }
            SecondaryButton("Check again") {
                Task { await checkInstalled(fresh: true) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.contentBackground(colorScheme))
    }

    private func endedOverlay(exitCode: Int32?, onRestart: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Text("Session ended" + (exitCode.map { " (exit code \($0))" } ?? ""))
                .font(.callout)
                .foregroundStyle(.secondary)
            NewButton("New Session", action: onRestart)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.contentBackground(colorScheme))
    }
}
