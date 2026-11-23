import SwiftUI

/// Follows whatever branch the repo header's picker currently has selected.
struct CodeCommitCommitsView: View {
    let repositoryName: String
    let defaultBranch: String
    var refreshToken = 0

    @Environment(AppState.self) private var appState
    @Environment(\.apiService) private var api

    @State private var commitsState: LoadState<[CodeCommitCommit]> = .loading

    var body: some View {
        LoadableContent(commitsState, retry: { Task { await loadCommits() } }) { commits in
            CodeCommitCommitTable(repositoryName: repositoryName, commits: commits, showsGraph: true)
        }
        .task(id: "\(defaultBranch)|\(refreshToken)") {
            await loadCommits()
        }
    }

    private func loadCommits() async {
        guard !defaultBranch.isEmpty else { return }
        commitsState = .loading
        do {
            let commits = try await api.getCodeCommitCommits(profile: appState.currentProfile, region: appState.currentRegion, name: repositoryName, commit: defaultBranch, limit: 50)
            commitsState = commits.isEmpty ? .empty : .loaded(commits)
        } catch {
            commitsState = .failed(error.friendlyMessage)
        }
    }
}
