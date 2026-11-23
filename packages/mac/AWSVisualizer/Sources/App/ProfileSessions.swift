import Foundation

extension Notification.Name {
    /// Posted (on the main queue) whenever any API call comes back 401/403.
    static let awsRequestNotAuthorized = Notification.Name("awsRequestNotAuthorized")
}

/// Keeps `AppState.profiles` in step with the real SSO state.
extension AppState {
    /// Re-runs `check-profiles`.
    @MainActor
    func refreshProfiles(using api: APIService, force: Bool = false, minimumInterval: TimeInterval = 0) async {
        if let last = lastProfileRefresh, Date().timeIntervalSince(last) < (force ? minimumInterval : 30) {
            return
        }
        lastProfileRefresh = Date()
        guard let result = try? await api.checkProfiles() else { return }
        applyProfileCheck(result.profiles)
    }

    /// Logs in the sso-session the given profile uses (opens the browser, same as `aws sso login --sso-session <name>`).
    @MainActor
    func logIn(profile: AWSProfile, using api: APIService) async throws {
        _ = try await api.login(profile: profile.name)
        await refreshProfiles(using: api, force: true)
    }

    /// Removes the profile from ~/.aws/config (asked for confirmation before).
    @MainActor
    func deleteProfile(_ profile: AWSProfile, using api: APIService) async throws {
        try await api.deleteProfile(name: profile.name)
        await refreshProfiles(using: api, force: true)
        if currentProfile == profile.name, let next = profiles.first(where: \.isValid) ?? profiles.first {
            currentProfile = next.name
        }
    }
}
