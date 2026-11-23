import SwiftUI

/// The window's three background tiers, darkest on the left: | Tier | Dark mode | Light mode |.
enum Theme {
    static func sidebarBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.035) : Color(white: 0.80)
    }

    /// A step lighter than `sidebarBackground`.
    static func sidebarPanelBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.065) : Color(white: 0.835)
    }

    static func tabBarBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.09) : Color(white: 0.865)
    }

    /// The list column of a list + detail screen.
    static func listBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.115) : Color(white: 0.895)
    }

    /// Detail panes and full pages (Dashboard, single-page details).
    static func detailBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.175) : Color(white: 0.955)
    }

    /// Area behind every screen; same tier as the detail.
    static func contentBackground(_ scheme: ColorScheme) -> Color {
        detailBackground(scheme)
    }
}

extension View {
    /// Paints the list tier; Lists inside drop their own system background.
    func listTierBackground(_ scheme: ColorScheme) -> some View {
        scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.listBackground(scheme))
    }

    func detailTierBackground(_ scheme: ColorScheme) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.detailBackground(scheme))
    }
}
