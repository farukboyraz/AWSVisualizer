import SwiftUI

struct ProfilePopover: View {
    var onOpenSettings: () -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.apiService) private var api
    @Environment(\.dismiss) private var dismiss

    @State private var showLogoutConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AccountInfoSection()

                Divider()

                ProfilePicker()
                RegionPicker()

                Divider()

                LanguagePicker()
                AppearancePicker()

                PlatformsSection(compact: true)

                AccessibleEnvironmentsSection(environments: appState.accessibleEnvironments, allowsEditing: false)

                Divider()

                TourListSection(language: appState.language) { id in
                    dismiss()
                    Task {
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        appState.startTour(id)
                    }
                }

                Divider()

                VStack(spacing: 2) {
                    ProfileMenuRow(title: "Settings", icon: "gearshape", action: onOpenSettings)
                    ProfileMenuRow(title: "Logout", icon: "rectangle.portrait.and.arrow.right", isDestructive: true) {
                        showLogoutConfirmation = true
                    }
                }
                .confirmationDialog("Are you sure you want to logout?", isPresented: $showLogoutConfirmation) {
                    Button("Logout", role: .destructive) {
                        Task { await performLogout() }
                    }
                    Button("Cancel", role: .cancel) {}
                }
            }
            .padding()
        }
        .frame(width: 320)
        .frame(maxHeight: 520)
        .task {
            await loadAccessibleEnvironments()
        }
    }

    private func performLogout() async {
        do {
            try await api.logout()
        } catch {
        }
        appState.isAuthenticated = false
        appState.callerIdentity = nil
        appState.screen = .boot
    }

    private func loadAccessibleEnvironments() async {
        if let environments = try? await api.getAccessibleEnvironments() {
            appState.accessibleEnvironments = environments
        }
    }
}

/// A full-width row of the account menu, highlighted under the mouse like the Tours rows and the sidebar.
private struct ProfileMenuRow: View {
    let title: String
    let icon: String
    var isDestructive = false
    let action: () -> Void

    @State private var isHovering = false

    private var tint: Color { isDestructive ? .red : .accentColor }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(isDestructive ? Color.red : Color.secondary)
                    .frame(width: 18)
                Text(title)
                    .foregroundStyle(isDestructive ? Color.red : Color.primary)
                Spacer()
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .frame(height: 26)
            .background(tint.opacity(isHovering ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}
