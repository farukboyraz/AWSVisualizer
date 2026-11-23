import Foundation

/// How the collapsed left menu opens (Settings › Display, `display.general.sidebarMode`).
enum SidebarMode: String, CaseIterable {
    /// The menu opens beside the screen and narrows it (the button / a click opens it).
    case push
    /// The collapsed menu opens over the screen while the mouse is on it and folds back when the mouse leaves.
    case hover
}

/// Text of the sidebar mode setting.
extension AppLanguage {
    private func sbm(_ en: String, _ tr: String) -> String { self == .tr ? tr : en }

    var sidebarModeTitle: String { sbm("Left menu", "Sol menü") }

    func sidebarModeLabel(_ mode: SidebarMode) -> String {
        switch mode {
        case .push: sbm("Opens beside", "Yana açılır")
        case .hover: sbm("Opens on hover", "Üzerine gelince")
        }
    }

    var sidebarModeHint: String {
        sbm("Opens beside: the menu opens with its button and narrows the screen (as before). Opens on hover: the collapsed menu opens over the screen as soon as the mouse is on it - the screen doesn't narrow - and folds back when the mouse moves away.",
           "Yana açılır: menü butonuyla açılır ve ekranı daraltır (şimdiki hali). Üzerine gelince: daraltılmış menü fare üzerine gelince ekranın üstüne açılır - ekran daralmaz - fare uzaklaşınca yeniden kapanır.")
    }
}
