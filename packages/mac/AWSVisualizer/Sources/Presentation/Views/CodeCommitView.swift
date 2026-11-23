import SwiftUI

struct CodeCommitView: View {
    /// Filters the list; a dashboard card's search lands here (ScreenFilterField).
    @State private var filter = ""
    @Environment(AppState.self) private var appState
    @Environment(\.apiService) private var api
    @Environment(\.workspaceTabID) private var tabID

    @State private var reposState: LoadState<[CodeCommitRepository]> = .loading
    @State private var selectedRepo: CodeCommitRepository?
    @State private var showNewRepository = false
    /// Preloaded as soon as the tab opens, so the "has a local workspace" indicator next to each repo name is ready before.
    @State private var workspaceRepoNames: Set<String> = []
    /// Tab a dashboard card asked for ("commits", "pullRequests"…).
    @State private var deepLinkTab: String?
    /// "Search everywhere" fills the right-hand panel.
    @State private var searchModel = CodeCommitSearchModel()
    @State private var isSearching = false
    /// A search result to show in its repository.
    @State private var openRequest: CodeCommitOpenRequest?

    var body: some View {
        AuthGuardedView {
            MasterDetailView(initialWidth: 240, minWidth: 180, maxWidth: 400, isDetailActive: selectedRepo != nil || isSearching, onBack: {
                leaveSearch {
                    selectedRepo = nil
                    isSearching = false
                }
            }, backTitle: "Repositories", detailTitle: isSearching ? appState.language.ccSearchTitle : selectedRepo?.repositoryName) {
                repoListPanel
                    .tourAnchor("cc.list")
            } detail: {
                detailPanel
                    .tourAnchor("cc.detail")
            }
            .task(id: "\(appState.currentProfile)-\(appState.currentRegion)") {
                searchModel.reset()
                await loadRepos()
                await loadWorkspaceNames()
            }
        }
        .onChange(of: guardsLeaving, initial: true) { _, on in updateLeaveGuard(on) }
        .onDisappear { updateLeaveGuard(false) }
        .task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            if !Task.isCancelled, tabID == appState.activeTabID { appState.offerScreenTour(for: "codecommit") }
        }
        .sheet(isPresented: $showNewRepository) {
            NewRepositorySheet {
                showNewRepository = false
                Task { await loadRepos() }
            }
        }
    }

    /// The right side: the search, the selected repository, or a prompt.
    @ViewBuilder private var detailPanel: some View {
                if isSearching {
                    CodeCommitSearchView(model: searchModel, repositories: repositoryNames, onOpen: open)
                } else if let selectedRepo {
                    CodeCommitRepositoryDetailView(repository: selectedRepo, initialTab: deepLinkTab, openRequest: openRequest, onRenamed: {
                        self.selectedRepo = nil
                        Task { await loadRepos() }
                    }, onDeleted: {
                        self.selectedRepo = nil
                        Task { await loadRepos() }
                    }, onWorkspaceChanged: {
                        Task { await loadWorkspaceNames() }
                    })
                    .id(selectedRepo.id)
                } else {
                    EmptyStateView(message: "Select a repository")
                }
    }

    private var repoListPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle("CodeCommit")
            HStack(spacing: 0) {
                ScreenFilterField(text: $filter)
                searchEverywhereButton
            }
            .zIndex(10)
            LoadableContent(reposState, retry: { Task { await loadRepos() } }) { unfilteredRepos in
                let repos = unfilteredRepos.matching(filter)
                List(repos, selection: Binding(
                    get: { isSearching ? nil : selectedRepo?.id },
                    set: { id in
                        guard let id else { return }
                        leaveSearch {
                            openRequest = nil
                            isSearching = false
                            selectedRepo = repos.first { $0.id == id }
                        }
                    }
                )) { repo in
                    RepositoryRow(
                        name: repo.repositoryName,
                        hasWorkspace: workspaceRepoNames.contains(repo.repositoryName),
                        isSelected: !isSearching && selectedRepo?.id == repo.id
                    )
                    .tag(repo.id)
                }
                .listStyle(.sidebar)
            }
            PanelActionBar {
                NewButton(compactSize: 22, help: "New Repository") {
                    showNewRepository = true
                }
            }
        }
    }

    /// Beside the filter; again = back to the repository that was open.
    private var searchEverywhereButton: some View {
        RunButton(
            systemImage: "text.magnifyingglass",
            compactSize: 24,
            isLoading: searchModel.isRunning,
            clickableWhileLoading: true
        ) {
            if isSearching {
                leaveSearch { isSearching = false }
            } else {
                isSearching = true
            }
        }
        .overlay {
            if isSearching { Circle().strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 2).padding(-3) }
        }
        .padding(.leading, -5)
        .padding(.trailing, 12)
        .padding(.top, 4)
        .tourAnchor("cc.search")
    }

    private var repositoryNames: [String] {
        if case .loaded(let repos) = reposState { return repos.map(\.repositoryName).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
        return []
    }

    // MARK: Leaving a running search

    private var guardsLeaving: Bool {
        isSearching && searchModel.isRunning && !searchModel.keepsRunningInBackground
    }

    private func updateLeaveGuard(_ on: Bool) {
        guard let tabID else { return }
        if on {
            let model = searchModel
            appState.searchLeaveGuard = SearchLeaveGuard(tabID: tabID, stop: { model.stop() }, keepRunning: { model.keepsRunningInBackground = true })
        } else if appState.searchLeaveGuard?.tabID == tabID {
            appState.searchLeaveGuard = nil
        }
    }

    /// Runs `action` - after the Continue / Stop question when it leaves a running search.
    private func leaveSearch(_ action: @escaping () -> Void) {
        if appState.askBeforeLeavingSearch(action) { return }
        action()
    }

    /// A dashboard card's search: its parameters, run right away.
    private func runSearch(_ link: CardLinkTarget.CodeSearchLink) {
        var options = CodeCommitSearchOptions()
        options.includesContents = link.contents ?? false
        options.defaultBranchOnly = link.defaultBranchOnly ?? false
        options.matchCase = link.matchCase ?? false
        options.wholeWord = link.wholeWord ?? false
        options.repositories = Set(link.repositories ?? [])
        options.fileTypes = Set((link.fileTypes ?? []).map(CodeCommitSearchOptions.normalizedFileType).filter { !$0.isEmpty })
        options.exclude = link.exclude ?? ""
        searchModel.query = link.query
        searchModel.options = options
        openRequest = nil
        selectedRepo = nil
        isSearching = true
        searchModel.start(api: api, profile: appState.currentProfile, region: appState.currentRegion)
    }

    /// A search result: its repository, on its branch, at its file.
    private func open(_ request: CodeCommitOpenRequest) {
        leaveSearch { openResult(request) }
    }

    private func openResult(_ request: CodeCommitOpenRequest) {
        guard case .loaded(let repos) = reposState, let repo = repos.first(where: { $0.repositoryName == request.repository }) else { return }
        deepLinkTab = nil
        openRequest = request
        selectedRepo = repo
        isSearching = false
    }

    private func loadRepos() async {
        reposState = .loading
        selectedRepo = nil
        do {
            let repos = try await api.getCodeCommitRepositories(profile: appState.currentProfile, region: appState.currentRegion)
            reposState = repos.isEmpty ? .empty : .loaded(repos)
            if let link = appState.takeDeepLink(for: "codecommit") {
                if let search = link.codeSearch {
                    runSearch(search)
                } else if let repo = repos.first(where: { $0.repositoryName == link.resource }) {
                    deepLinkTab = link.tab
                    isSearching = false
                    selectedRepo = repo
                }
            }
        } catch {
            reposState = .failed(error.friendlyMessage)
        }
    }

    private func loadWorkspaceNames() async {
        if let entries = try? await api.listWorkspaces() {
            workspaceRepoNames = Set(entries.map(\.repositoryName))
        }
    }
}

/// A repository in the left list: name, and at the far right.
private struct RepositoryRow: View {
    let name: String
    let hasWorkspace: Bool
    let isSelected: Bool

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Text(name)
                .font(.body.bold())
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
                .opacity(hasWorkspace ? 1 : 0)
                .help(hasWorkspace ? "Has a local workspace" : "")
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.accentColor.opacity(isHovered && !isSelected ? 0.12 : 0))
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
    }
}

private struct CodeCommitRepositoryDetailView: View {
    let repository: CodeCommitRepository
    /// "files" | "commits" | "branches" | "pullRequests" (dashboard cards).
    var initialTab: String? = nil
    /// A search result to show here.
    var openRequest: CodeCommitOpenRequest? = nil
    var onRenamed: () -> Void
    var onDeleted: () -> Void
    var onWorkspaceChanged: () -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.apiService) private var api

    private enum DetailTab: String, CaseIterable {
        case files = "Files"
        case commits = "Commits"
        case branches = "Branches"
        case pullRequests = "Pull Requests"
        case workspace = "Workspace"
        case settings = "Settings"
    }

    @State private var tab: DetailTab = .files
    @State private var detailState: LoadState<CodeCommitRepositoryDetail> = .loading
    @State private var branchesState: LoadState<[CodeCommitBranch]> = .loading
    /// The single "currently viewing" branch, shared by every tab below that cares about one.
    @State private var selectedBranch = ""
    @State private var isHoveringName = false
    @State private var isRefreshing = false
    /// Bumped by the header's Refresh: the open tab reloads, keeping its place.
    @State private var refreshToken = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .zIndex(10)

            LoadableContent(detailState, retry: { Task { await loadDetail() } }) { detail in
                VStack(alignment: .leading, spacing: 0) {
                    TabBar(selection: $tab)
                    .padding(.bottom, 8)

                    Group {
                        switch tab {
                        case .files:
                            CodeCommitFilesView(repositoryName: repository.repositoryName, defaultBranch: effectiveBranch(detail), openRequest: openRequest, refreshToken: refreshToken)
                        case .commits:
                            CodeCommitCommitsView(repositoryName: repository.repositoryName, defaultBranch: effectiveBranch(detail), refreshToken: refreshToken)
                        case .branches:
                            CodeCommitBranchesView(repositoryName: repository.repositoryName, defaultBranch: detail.defaultBranch ?? "main", refreshToken: refreshToken, onOpenCommits: { branchName in
                                selectedBranch = branchName
                                tab = .commits
                            })
                        case .pullRequests:
                            CodeCommitPullRequestsView(repositoryName: repository.repositoryName, defaultBranch: detail.defaultBranch ?? "main", refreshToken: refreshToken)
                        case .workspace:
                            WorkspaceView(repositoryName: repository.repositoryName, cloneUrlHttp: detail.cloneUrlHttp, branches: loadedBranches, defaultBranch: detail.defaultBranch ?? "main", compareBranch: effectiveBranch(detail), onWorkspaceChanged: onWorkspaceChanged)
                                .id(refreshToken)
                        case .settings:
                            CodeCommitRepositorySettingsView(
                                repositoryName: repository.repositoryName,
                                detail: detail,
                                onUpdated: { updated in detailState = .loaded(updated) },
                                onRenamed: onRenamed,
                                onDeleted: onDeleted
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onAppear {
            switch initialTab {
            case "commits": tab = .commits
            case "branches": tab = .branches
            case "pullRequests": tab = .pullRequests
            case "files": tab = .files
            default: break
            }
            apply(openRequest)
        }
        .onChange(of: openRequest) { _, request in apply(request) }
        .task {
            await loadDetail()
            await loadBranches()
        }
    }

    /// Name on the left (hover: the repository's details below it), then the branch everything below follows.
    private var header: some View {
        HStack(spacing: 10) {
            Text(repository.repositoryName)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.12)) { isHoveringName = hovering }
                }
                .overlay(alignment: .bottomLeading) {
                    if isHoveringName, case .loaded(let detail) = detailState {
                        CodeCommitRepositoryInfoCard(detail: detail, branchCount: loadedBranches.count, language: appState.language)
                            .fixedSize(horizontal: false, vertical: true)
                            .alignmentGuide(.bottom) { $0[.top] - 6 }
                            .transition(.opacity.combined(with: .offset(y: -4)))
                            .allowsHitTesting(false)
                    }
                }
            Spacer(minLength: 12)
            if case .loaded(let branches) = branchesState, !branches.isEmpty {
                BranchPickerField(branches: branches, defaultBranch: defaultBranchName, selection: $selectedBranch)
                    .frame(width: 220)
            }
            RefreshButton(compactSize: 26, isLoading: isRefreshing, help: appState.language.ccRefresh) {
                Task { await refresh() }
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func apply(_ request: CodeCommitOpenRequest?) {
        guard let request, request.repository == repository.repositoryName else { return }
        selectedBranch = request.branch ?? defaultBranchName
        tab = .files
    }

    /// The screen empties to a loader and everything loads again.
    private func refresh() async {
        isRefreshing = true
        await loadDetail()
        await loadBranches()
        refreshToken += 1
        isRefreshing = false
    }

    private var defaultBranchName: String {
        if case .loaded(let detail) = detailState { return detail.defaultBranch ?? "" }
        return ""
    }

    private var loadedBranches: [CodeCommitBranch] {
        if case .loaded(let branches) = branchesState { return branches }
        return []
    }

    /// Falls back to the repo's actual default branch until the branch list.
    private func effectiveBranch(_ detail: CodeCommitRepositoryDetail) -> String {
        selectedBranch.isEmpty ? (detail.defaultBranch ?? "main") : selectedBranch
    }

    private func loadDetail(showsLoading: Bool = true) async {
        if showsLoading { detailState = .loading }
        do {
            let detail = try await api.getCodeCommitRepositoryDetail(profile: appState.currentProfile, region: appState.currentRegion, name: repository.repositoryName)
            detailState = .loaded(detail)
        } catch {
            detailState = .failed(error.friendlyMessage)
        }
    }

    private func loadBranches(showsLoading: Bool = true) async {
        if showsLoading { branchesState = .loading }
        do {
            let branches = try await api.getCodeCommitBranches(profile: appState.currentProfile, region: appState.currentRegion, name: repository.repositoryName)
            branchesState = branches.isEmpty ? .empty : .loaded(branches)
            if selectedBranch.isEmpty || !branches.contains(where: { $0.name == selectedBranch }) {
                selectedBranch = branches.first { $0.name == defaultBranchName }?.name ?? branches.first?.name ?? ""
            }
        } catch {
            branchesState = .failed(error.friendlyMessage)
        }
    }
}

/// What hovering the repository's name shows, under the name (like the service tiles' bubble).
private struct CodeCommitRepositoryInfoCard: View {
    let detail: CodeCommitRepositoryDetail
    let branchCount: Int
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(detail.repositoryName).font(.callout.weight(.semibold))
            if let description = detail.description, !description.isEmpty {
                Text(description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            field(language.ccDefaultBranch, detail.defaultBranch)
            if branchCount > 0 { field(language.ccBranches, "\(branchCount)") }
            field(language.ccCreated, detail.creationDate.map(Formatters.formatGitDate))
            field(language.ccLastModified, detail.lastModifiedDate.map(Formatters.formatGitDate))
            field(language.ccCloneUrl, detail.cloneUrlHttp, monospaced: true)
            field(language.ccRepositoryId, detail.repositoryId, monospaced: true)
            field("ARN", detail.arn, monospaced: true)
            if !detail.tags.isEmpty {
                field(language.ccTags, detail.tags.map { "\($0.key)=\($0.value)" }.joined(separator: ", "))
            }
        }
        .padding(12)
        .frame(width: 420, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.accentColor.opacity(0.45)))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }

    @ViewBuilder private func field(_ title: String, _ value: String?, monospaced: Bool = false) -> some View {
        if let value, !value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.caption).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                Text(value)
                    .font(monospaced ? .caption.monospaced() : .caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct NewRepositorySheet: View {
    var onCreated: () -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.apiService) private var api
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var isCreating = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("New Repository")
                    .font(.title2.bold())
                Spacer()
                SecondaryButton("Cancel") { dismiss() }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Repository Name").font(.caption).foregroundStyle(.secondary)
                TextField("my-repo", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Description (optional)").font(.caption).foregroundStyle(.secondary)
                TextField("What this repository is for", text: $description)
                    .textFieldStyle(.roundedBorder)
            }

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }

            HStack {
                Spacer()
                NewButton("Create Repository", isLoading: isCreating, isDisabled: name.trimmingCharacters(in: .whitespaces).isEmpty) {
                    Task { await create() }
                }
            }
        }
        .padding(24)
        .frame(width: 420, height: 240)
    }

    private func create() async {
        isCreating = true
        errorMessage = nil
        do {
            try await api.createCodeCommitRepository(
                profile: appState.currentProfile,
                region: appState.currentRegion,
                repositoryName: name.trimmingCharacters(in: .whitespaces),
                description: description.trimmingCharacters(in: .whitespaces).isEmpty ? nil : description
            )
            onCreated()
        } catch {
            errorMessage = error.friendlyMessage
        }
        isCreating = false
    }
}
