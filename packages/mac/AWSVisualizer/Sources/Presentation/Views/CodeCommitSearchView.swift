import SwiftUI
import AppKit

/// The running / finished search.
@MainActor
@Observable
final class CodeCommitSearchModel {
    struct Group: Identifiable {
        let repository: String
        let count: Int
        let nodes: [CodeCommitSearchNode]
        var id: String { repository }
    }

    static let maxResults = 3000
    static let minimumQuery = 3

    var query = ""
    var options = CodeCommitSearchOptions()
    private(set) var groups: [Group] = []
    private(set) var resultCount = 0
    private(set) var searchedQuery = ""
    private(set) var searchedOptions = CodeCommitSearchOptions()
    private(set) var isRunning = false
    /// "Continue" was answered when leaving this run: it doesn't ask again.
    var keepsRunningInBackground = false
    private(set) var hasSearched = false
    private(set) var repositoriesDone = 0
    private(set) var repositoriesTotal = 0
    private(set) var currentRepository: String?
    private(set) var skipped = 0
    private(set) var isTruncated = false
    private(set) var error: String?
    /// Closed repositories, folders and files (by node id).
    var collapsed: Set<String> = []
    /// The clicked line of the results.
    private(set) var selectedID: String?
    /// The clicked file (or matching line), shown in the preview on the right.
    private(set) var previewNode: CodeCommitSearchNode?

    private var hits: [String: CodeCommitSearchHit] = [:]
    private var task: Task<Void, Never>?

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }
    var isQueryTooShort: Bool { !trimmedQuery.isEmpty && trimmedQuery.count < Self.minimumQuery }
    var canSearch: Bool { trimmedQuery.count >= Self.minimumQuery && options.hasTarget }


    func start(api: APIService, profile: String, region: String) {
        guard canSearch else { return }
        stop()
        clearResults()
        let text = trimmedQuery
        let options = options
        searchedQuery = text
        searchedOptions = options
        hasSearched = true
        isRunning = true
        keepsRunningInBackground = false
        task = Task { [weak self] in
            do {
                var page = try await api.searchCodeCommit(profile: profile, region: region, query: text, options: options, cursor: nil)
                while let self, !Task.isCancelled {
                    self.apply(page)
                    guard let cursor = page.cursor, !self.isTruncated else { break }
                    page = try await api.searchCodeCommit(profile: profile, region: region, query: text, options: options, cursor: cursor)
                }
            } catch where error.isCancellation {
                return
            } catch {
                if !Task.isCancelled { self?.error = error.friendlyMessage }
            }
            if !Task.isCancelled { self?.finish() }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        finish()
    }

    /// Another profile or region: nothing found so far applies any more.
    func reset() {
        stop()
        clearResults()
        hasSearched = false
        searchedQuery = ""
    }

    /// A file or a matching line opens the preview.
    func select(_ node: CodeCommitSearchNode?) {
        selectedID = node?.id
        if let node, node.kind == .file || node.kind == .line {
            previewNode = node
        } else if node == nil {
            previewNode = nil
        }
    }

    func toggle(_ id: String) {
        if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) }
    }

    private func finish() {
        isRunning = false
        currentRepository = nil
    }

    private func clearResults() {
        hits = [:]
        groups = []
        resultCount = 0
        repositoriesDone = 0
        repositoriesTotal = 0
        skipped = 0
        isTruncated = false
        error = nil
        collapsed = []
        selectedID = nil
        previewNode = nil
    }

    /// The same match on several commits comes as separate hits: their branches are merged.
    private func apply(_ page: CodeCommitSearchPage) {
        repositoriesDone = page.repositoriesDone
        repositoriesTotal = page.repositoriesTotal
        currentRepository = page.repository
        skipped = page.skipped
        for hit in page.hits {
            if var known = hits[hit.id] {
                known.branches = CodeCommitSearchTree.sortedBranches(Array(Set(known.branches + hit.branches)))
                hits[hit.id] = known
            } else if hits.count < Self.maxResults {
                var added = hit
                added.branches = CodeCommitSearchTree.sortedBranches(hit.branches)
                hits[hit.id] = added
            } else {
                isTruncated = true
            }
        }
        guard !page.hits.isEmpty else { return }
        resultCount = hits.count
        groups = Dictionary(grouping: hits.values, by: \.repository)
            .map { repository, hits in
                Group(repository: repository, count: hits.count, nodes: CodeCommitSearchTree.nodes(repository: repository, hits: hits))
            }
            .sorted { $0.repository.localizedStandardCompare($1.repository) == .orderedAscending }
    }
}

/// The right-hand panel of "Search everywhere": the search box with its parameters, progress.
struct CodeCommitSearchView: View {
    @Bindable var model: CodeCommitSearchModel
    /// Every repository's name, for the Repositories box.
    var repositories: [String] = []
    var onOpen: (CodeCommitOpenRequest) -> Void

    @Environment(AppState.self) private var appState
    @State private var previewBranch = ""
    @State private var previewHistory = false

    private var language: AppLanguage { appState.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CodeCommitSearchForm(model: model, repositories: repositories)
            Divider()
            GeometryReader { geo in
                HStack(spacing: 0) {
                    CodeCommitSearchResults(model: model, onOpen: onOpen)
                    if let node = model.previewNode {
                        Divider()
                        preview(node)
                            .frame(width: geo.size.width * 0.58)
                            .transition(.move(edge: .trailing))
                    }
                }
                .animation(.easeInOut(duration: 0.22), value: model.previewNode?.id)
            }
        }
        .onChange(of: model.previewNode?.id) { previewBranch = model.previewNode?.branches.first ?? "" }
    }

    // MARK: Preview

    /// The clicked file on its branch (a menu when it's on several), with Open in repository and Close.
    private func preview(_ node: CodeCommitSearchNode) -> some View {
        let branch = previewBranch.isEmpty ? (node.branches.first ?? "") : previewBranch
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                FileIcon(name: node.name, isFolder: false)
                VStack(alignment: .leading, spacing: 1) {
                    Text(node.name).font(.callout.weight(.semibold)).lineLimit(1)
                    Text("\(node.repository) / \(node.path)").font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 6)
                if node.branches.count > 1 {
                    Picker("", selection: $previewBranch) {
                        ForEach(node.branches, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 160)
                } else {
                    Label(branch, systemImage: "arrow.triangle.branch").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                OpenButton(compactSize: 24, help: language.ccPreviewOpen) {
                    onOpen(CodeCommitOpenRequest(repository: node.repository, branch: branch, path: node.path))
                }
                CloseButton(compactSize: 24, help: language.ccPreviewClose) { model.select(nil) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            Divider()
            CodeCommitFilePreviewPane(
                repositoryName: node.repository,
                branchName: branch,
                entry: CodeCommitFolderEntry(name: node.name, path: node.path, isFolder: false),
                showHistory: $previewHistory
            )
            .id("\(node.repository)|\(branch)|\(node.path)")
            .environment(\.codeFocus, CodeFocus(
                line: node.line ?? node.children.first(where: { $0.kind == .line })?.line,
                text: model.searchedQuery,
                matchCase: model.searchedOptions.matchCase
            ))
        }
    }
}

/// The search box with its parameters and the progress line.
private struct CodeCommitSearchForm: View {
    @Bindable var model: CodeCommitSearchModel
    let repositories: [String]

    @Environment(AppState.self) private var appState
    @Environment(\.apiService) private var api
    @FocusState private var isFieldFocused: Bool
    @State private var width: CGFloat = 0

    private var language: AppLanguage { appState.language }

    private enum Arrangement { case wide, medium, narrow }

    /// What each arrangement's longest line needs (the boxes' fixed widths, the text boxes' minimums, gaps and padding).
    private var arrangement: Arrangement {
        if width == 0 || width >= 1185 { return .wide }
        return width >= 880 ? .medium : .narrow
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch arrangement {
            case .wide:
                HStack(spacing: 8) { queryField; targetsBox; repositoriesBox; branchSwitch; contentSwitch; matchToggles; searchButton }
                HStack(spacing: 8) { fileTypesBox; excludeField }
            case .medium:
                HStack(spacing: 8) { queryField; targetsBox; repositoriesBox; searchButton }
                HStack(spacing: 8) { branchSwitch; contentSwitch; matchToggles; fileTypesBox; excludeField }
            case .narrow:
                HStack(spacing: 8) { queryField; searchButton }
                HStack(spacing: 8) { targetsBox; repositoriesBox }
                HStack(spacing: 8) { branchSwitch; contentSwitch; matchToggles }
                HStack(spacing: 8) { fileTypesBox; excludeField }
            }
            if model.isQueryTooShort {
                Text(language.ccSearchMinimum).font(.caption).foregroundStyle(.orange)
            } else if !model.options.hasTarget {
                Text(language.ccSearchNoTarget).font(.caption).foregroundStyle(.orange)
            }
            if model.hasSearched { CodeCommitSearchStatus(model: model, language: language) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .onAppear { isFieldFocused = true }
    }

    private func run() {
        model.start(api: api, profile: appState.currentProfile, region: appState.currentRegion)
    }

    private var queryField: some View {
        TextField(language.ccSearchPrompt, text: $model.query)
            .textFieldStyle(.roundedBorder)
            .focused($isFieldFocused)
            .onSubmit(run)
            .frame(minWidth: 200, maxWidth: .infinity)
    }

    @ViewBuilder private var searchButton: some View {
        if model.isRunning {
            StopButton(language.ccSearchStop) { model.stop() }.fixedSize()
        } else {
            RunButton(language.ccSearchRun, systemImage: "magnifyingglass", isDisabled: !model.canSearch, action: run).fixedSize()
        }
    }

    /// Repository / Branch / Folder / File.
    private var targetsBox: some View {
        MultiSelectComboBox(
            options: [
                MultiSelectOption("repository", title: language.ccTargetRepository, icon: "shippingbox"),
                MultiSelectOption("branch", title: language.ccTargetBranch, icon: "arrow.triangle.branch"),
                MultiSelectOption("folder", title: language.ccTargetFolder, icon: "folder"),
                MultiSelectOption("file", title: language.ccTargetFile, icon: "doc"),
            ],
            selection: $model.options.targets,
            summary: .tokens(abbreviateTo: 4),
            emptyTitle: language.ccSearchInNothing,
            width: 250,
            help: language.ccSearchIn
        )
    }

    private var repositoriesBox: some View {
        MultiSelectComboBox(
            options: repositories.map { MultiSelectOption($0, icon: "shippingbox") },
            selection: $model.options.repositories,
            summary: .count(maxTokens: 0),
            emptyTitle: language.ccAllRepositories,
            width: 150
        )
    }

    private var fileTypesBox: some View {
        MultiSelectComboBox(
            options: Self.fileTypeOptions,
            selection: $model.options.fileTypes,
            summary: .count(maxTokens: 3),
            emptyTitle: language.ccAllFileTypes,
            allowsCustomValues: true,
            normalize: CodeCommitSearchOptions.normalizedFileType,
            width: 200
        )
    }

    private static let fileTypeOptions = CodeCommitSearchOptions.fileTypes.map {
        MultiSelectOption($0, title: $0 == "dockerfile" ? "Dockerfile" : $0 == "makefile" ? "Makefile" : ".\($0)")
    }

    private var excludeField: some View {
        TextField(language.ccExcludePrompt, text: $model.options.exclude)
            .textFieldStyle(.roundedBorder)
            .onSubmit(run)
            .frame(minWidth: 200, maxWidth: .infinity)
            .help(language.ccExcludeHelp)
    }

    private var branchSwitch: some View {
        MultiSwitchBox(selection: $model.options.defaultBranchOnly, options: [(false, language.ccAllBranches), (true, language.ccDefaultBranchOnly)], segmentWidth: 82, height: 24)
            .fixedSize()
    }

    private var contentSwitch: some View {
        MultiSwitchBox(selection: $model.options.includesContents, options: [(false, language.ccWithoutContent), (true, language.ccWithContent)], segmentWidth: 88, height: 24)
            .fixedSize()
            .help(language.ccContentHelp)
    }

    private var matchToggles: some View {
        HStack(spacing: 4) {
            chip("Aa", isOn: $model.options.matchCase).help(language.ccMatchCaseHelp)
            chip("ab", underlined: true, isOn: $model.options.wholeWord).help(language.ccWholeWordHelp)
        }
        .fixedSize()
    }

    private func chip(_ title: String, underlined: Bool = false, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .underline(underlined)
                .foregroundStyle(isOn.wrappedValue ? Color.white : Color.primary)
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(isOn.wrappedValue ? Color.accentColor : Color.secondary.opacity(0.18), in: Capsule())
                .contentShape(Capsule())
                .fixedSize()
        }
        .buttonStyle(.plain)
    }
}

/// Progress and counts under the form.
private struct CodeCommitSearchStatus: View {
    let model: CodeCommitSearchModel
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.isRunning {
                ProgressView(value: Double(model.repositoriesDone), total: Double(max(model.repositoriesTotal, 1)))
                    .controlSize(.small)
            }
            HStack(spacing: 8) {
                Text(language.ccSearchResults(model.resultCount)).fontWeight(.semibold)
                if model.repositoriesTotal > 0 {
                    Text(language.ccSearchProgress(done: model.repositoriesDone, total: model.repositoriesTotal))
                }
                if model.isRunning, let repository = model.currentRepository {
                    Text(repository).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                }
                if model.skipped > 0 { Text(language.ccSearchSkipped(model.skipped)) }
                if model.isTruncated {
                    Text(language.ccSearchTruncated(CodeCommitSearchModel.maxResults)).foregroundStyle(.orange)
                }
                Spacer()
                if model.resultCount > 0 {
                    Text(language.ccDoubleClickHint).foregroundStyle(.tertiary)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if let error = model.error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
    }
}

/// The results: a section per repository with its tree.
private struct CodeCommitSearchResults: View {
    let model: CodeCommitSearchModel
    var onOpen: (CodeCommitOpenRequest) -> Void

    @Environment(AppState.self) private var appState

    private var language: AppLanguage { appState.language }

    /// The open part of a tree, top to bottom, with each line's depth.
    private func visibleRows(_ nodes: [CodeCommitSearchNode], depth: Int = 0) -> [(node: CodeCommitSearchNode, depth: Int)] {
        nodes.flatMap { node -> [(node: CodeCommitSearchNode, depth: Int)] in
            let below = model.collapsed.contains(node.id) ? [] : visibleRows(node.children, depth: depth + 1)
            return [(node, depth)] + below
        }
    }

    var body: some View {
        if model.groups.isEmpty {
            EmptyStateView(message: !model.hasSearched ? language.ccSearchEmptyPrompt : model.isRunning ? language.ccSearchProgress(done: model.repositoriesDone, total: model.repositoriesTotal) : language.ccSearchNoResults)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(model.groups) { group in
                        Section {
                            if !model.collapsed.contains(group.repository) {
                                ForEach(visibleRows(group.nodes), id: \.node.id) { row in
                                    CodeCommitSearchRow(
                                        node: row.node,
                                        depth: row.depth,
                                        isCollapsed: model.collapsed.contains(row.node.id),
                                        isSelected: model.selectedID == row.node.id,
                                        query: model.searchedQuery,
                                        matchCase: model.searchedOptions.matchCase,
                                        language: language,
                                        onToggle: { model.toggle(row.node.id) },
                                        onSelect: { model.select(row.node) },
                                        onOpen: onOpen
                                    )
                                }
                            }
                        } header: {
                            header(group)
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func header(_ group: CodeCommitSearchModel.Group) -> some View {
        let isCollapsed = model.collapsed.contains(group.repository)
        return Button { model.toggle(group.repository) } label: {
            HStack(spacing: 7) {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    .frame(width: 12)
                Image(systemName: "shippingbox").foregroundStyle(.secondary)
                Text(group.repository).font(.callout.weight(.semibold)).lineLimit(1)
                Text("\(group.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(language.ccGoToRepository) { onOpen(CodeCommitOpenRequest(repository: group.repository)) }
            Button(language.ccCopyRepository) { copy(group.repository) }
        }
    }
}

private func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

struct CodeCommitSearchRow: View {
    let node: CodeCommitSearchNode
    let depth: Int
    let isCollapsed: Bool
    var isSelected = false
    let query: String
    let matchCase: Bool
    let language: AppLanguage
    var onToggle: () -> Void
    var onSelect: () -> Void = {}
    var onOpen: (CodeCommitOpenRequest) -> Void

    @State private var isHovering = false

    private var hasPath: Bool { node.kind == .file || node.kind == .folder || node.kind == .line }
    private var isFolder: Bool { node.kind == .folder }

    private func request(branch: String?) -> CodeCommitOpenRequest {
        CodeCommitOpenRequest(repository: node.repository, branch: branch, path: hasPath ? node.path : nil, isFolder: isFolder)
    }

    /// `text` with the searched words marked.
    private func highlighted(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        var searchStart = result.startIndex
        while searchStart < result.endIndex,
              let range = result[searchStart...].range(of: query, options: matchCase ? [] : .caseInsensitive) {
            result[range].backgroundColor = Color.yellow.opacity(0.35)
            searchStart = range.upperBound
        }
        return result
    }

    /// One click: a folder (or branch / repository) opens / closes, anything else is selected (a file or line previews).
    private func singleClick() {
        if node.kind != .file && node.kind != .line && !node.children.isEmpty { onToggle() }
        onSelect()
    }

    var body: some View {
        HStack(spacing: 6) {
            disclosure
            HStack(spacing: 6) {
                icon
                title
                Spacer(minLength: 8)
                trailing
            }
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture(count: 1).onEnded(singleClick))
            .simultaneousGesture(TapGesture(count: 2).onEnded { onOpen(request(branch: node.branches.first)) })
        }
        .padding(.leading, 14 + CGFloat(depth) * 16)
        .padding(.trailing, 12)
        .frame(minHeight: 25)
        .background(isSelected ? Color.accentColor.opacity(0.2) : Color.accentColor.opacity(isHovering ? 0.1 : 0))
        .onHover { isHovering = $0 }
        .contextMenu { menu }
    }

    @ViewBuilder private var disclosure: some View {
        if node.children.isEmpty {
            Color.clear.frame(width: 12, height: 12)
        } else {
            Button(action: onToggle) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                    .frame(width: 12, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var icon: some View {
        switch node.kind {
        case .repository: Image(systemName: "shippingbox").foregroundStyle(.secondary).frame(width: 16)
        case .branch: Image(systemName: "arrow.triangle.branch").foregroundStyle(.secondary).frame(width: 16)
        case .folder: FileIcon(name: node.name, isFolder: true)
        case .file: FileIcon(name: node.name, isFolder: false)
        case .line: EmptyView()
        }
    }

    @ViewBuilder private var title: some View {
        if node.kind == .line {
            if let line = node.line {
                Text("\(line)").font(.caption2.monospacedDigit()).foregroundStyle(.tertiary).frame(minWidth: 26, alignment: .trailing)
            }
            Text(highlighted(node.text ?? "")).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
        } else {
            Text(highlighted(node.name))
                .font(.callout)
                .fontWeight(node.isMatch ? .medium : .regular)
                .foregroundStyle(node.kind == .folder && !node.isMatch ? Color.secondary : Color.primary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    @ViewBuilder private var trailing: some View {
        if node.kind == .folder {
            Text("\(node.fileCount)").font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
        } else if node.kind == .file, let first = node.branches.first {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.branch").font(.caption2)
                Text(first).lineLimit(1).truncationMode(.middle).frame(maxWidth: 160, alignment: .trailing).fixedSize(horizontal: true, vertical: false)
                if node.branches.count > 1 {
                    Text(language.ccMoreBranches(node.branches.count - 1)).fontWeight(.semibold)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .help(node.branches.joined(separator: "\n"))
        }
    }

    @ViewBuilder private var menu: some View {
        if hasPath {
            branchActions(single: language.ccOpenIn, group: language.ccOpenInBranch) { onOpen(request(branch: $0)) }
        }
        Button(language.ccGoToRepository) { onOpen(CodeCommitOpenRequest(repository: node.repository)) }
        if node.kind != .repository {
            branchActions(single: language.ccGoToBranchNamed, group: language.ccGoToBranch) {
                onOpen(CodeCommitOpenRequest(repository: node.repository, branch: $0))
            }
        }
        Divider()
        if hasPath { Button(language.ccCopyPath) { copy(node.path) } }
        Button(language.ccCopyRepository) { copy(node.repository) }
        if node.kind != .repository {
            branchActions(single: { _ in language.ccCopyBranch }, group: language.ccCopyBranch) { copy($0) }
        }
        if hasPath, let branch = node.branches.first {
            Button(language.ccCopyReference) { copy("\(node.repository)/\(branch)/\(node.path)") }
        }
        if let text = node.text { Button(language.ccCopyLine) { copy(text) } }
    }

    /// One item for a single branch, a submenu for several.
    @ViewBuilder private func branchActions(single: @escaping (String) -> String, group: String, action: @escaping (String) -> Void) -> some View {
        if node.branches.count == 1, let branch = node.branches.first {
            Button(single(branch)) { action(branch) }
        } else if node.branches.count > 1 {
            Menu(group) {
                ForEach(node.branches, id: \.self) { branch in
                    Button(branch) { action(branch) }
                }
            }
        }
    }
}
