import SwiftUI

struct TabBarView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.colorScheme) private var colorScheme

    @State private var showCloseAllConfirmation = false

    var body: some View {
        HStack(spacing: 4) {
            if appState.tabs.count > 1 {
                closeAllButton
            }
            ForEach(appState.tabs) { tab in
                tabChip(tab)
            }
            Spacer(minLength: 8)
            Text("(\(appState.maxTabs) max tabs)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Theme.tabBarBackground(colorScheme))
        .confirmationDialog(appState.language.closeAllTabsConfirmationTitle, isPresented: $showCloseAllConfirmation, titleVisibility: .visible) {
            Button(appState.language.closeAllTabsLabel, role: .destructive) {
                appState.resetToDashboard()
            }
            Button(appState.language.cancelButtonTitle, role: .cancel) {}
        } message: {
            Text(appState.language.closeAllTabsConfirmationMessage)
        }
    }

    /// Sits at the far left like an extra "tab".
    private var closeAllButton: some View {
        TabCloseButton(size: 24, cornerRadius: 6, iconSize: 10, help: appState.language.closeAllTabsLabel) {
            showCloseAllConfirmation = true
        }
        .padding(.trailing, 2)
    }

    private func tabChip(_ tab: WorkspaceTab) -> some View {
        let isActive = tab.id == appState.activeTabID
        let name = tab.serviceID == dashboardServiceID
            ? "Dashboard"
            : (appState.serviceCatalog.first { $0.id == tab.serviceID }?.name ?? tab.serviceID)
        let entry = appState.serviceCatalog.first { $0.id == tab.serviceID }
        let icon = tab.serviceID == dashboardServiceID ? "square.grid.2x2" : (entry?.icon ?? "square")
        return HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(entry?.tint ?? .secondary)
            Text(name)
                .font(.caption)
                .lineLimit(1)
            TabCloseButton(help: appState.language.closeTabLabel) {
                appState.closeTab(tab.id)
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
            appState.activateTab(tab.id)
        }
        .background {
            MiddleClickMonitor { appState.closeTab(tab.id) }
        }
        .contextMenu {
            Button(appState.language.closeTabLabel) {
                appState.closeTab(tab.id)
            }

            Button(appState.language.closeOtherTabsLabel) {
                appState.closeOtherTabs(keeping: tab.id)
            }
            .disabled(appState.tabs.count <= 1)

            Button(appState.language.closeAllTabsLabel) {
                showCloseAllConfirmation = true
            }
        }
        .animation(.easeInOut(duration: 0.15), value: isActive)
    }
}

/// The tab bar's close button: grey, and on hover red with a white ✕.
private struct TabCloseButton: View {
    var size: CGFloat = 14
    var cornerRadius: CGFloat = 7
    var iconSize: CGFloat = 7
    let help: String
    let action: () -> Void

    @State private var isHovering = false

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(isHovering ? Color.white : Color.secondary)
                .frame(width: size, height: size)
                .background(shape.fill(isHovering ? Color.red : Color.secondary.opacity(0.2)))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}
