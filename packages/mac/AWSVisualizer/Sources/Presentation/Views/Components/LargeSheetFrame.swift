import SwiftUI
import AppKit

extension View {
    /// Sizes a large sheet (diffs, pull requests, history) to `width` × `height`, kept inside the app window.
    func largeSheetFrame(width: CGFloat, height: CGFloat) -> some View {
        let window = NSApp.mainWindow?.contentLayoutRect.size ?? CGSize(width: width + 60, height: height + 60)
        let minWidth = max(min(width, window.width - 60), 600)
        let minHeight = max(min(height, window.height - 50), 420)
        return frame(minWidth: minWidth, idealWidth: minWidth, maxWidth: .infinity, minHeight: minHeight, idealHeight: minHeight, maxHeight: .infinity)
    }
}
