import SwiftUI

/// The app's "Run / Search" button.
struct RunButton: View {
    var title: String?
    var systemImage: String?
    var showIcon: Bool = true
    var compactSize: CGFloat = 26
    var isLoading: Bool = false
    var isDisabled: Bool = false
    /// Still clicks while loading (e.g. to go back to a search running in the background).
    var clickableWhileLoading = false
    var help: String?
    var action: () -> Void

    init(
        _ title: String? = nil,
        systemImage: String? = nil,
        showIcon: Bool = true,
        compactSize: CGFloat = 26,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        clickableWhileLoading: Bool = false,
        help: String? = nil,
        action: @escaping () -> Void
    ) {
        self.clickableWhileLoading = clickableWhileLoading
        self.title = title
        self.systemImage = systemImage
        self.showIcon = showIcon
        self.compactSize = compactSize
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.help = help
        self.action = action
    }

    var body: some View {
        AppButton(
            title,
            kind: .run,
            systemImage: systemImage,
            showIcon: showIcon,
            compactSize: compactSize,
            isLoading: isLoading,
            isDisabled: isDisabled,
            clickableWhileLoading: clickableWhileLoading,
            help: help,
            action: action
        )
    }
}
