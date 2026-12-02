import SwiftUI
import AppKit

/// Makes the sheet a view sits in resizable by dragging its edges (macOS sheets aren't by default), with a minimum size.
private struct ResizableSheetConfigurator: NSViewRepresentable {
    let minSize: NSSize

    func makeNSView(context: Context) -> NSView { WindowHookView(minSize: minSize) }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class WindowHookView: NSView {
        let minSize: NSSize
        init(minSize: NSSize) {
            self.minSize = minSize
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window.sheetParent != nil else { return }
            window.styleMask.insert(.resizable)
            window.minSize = minSize
        }
    }
}

extension View {
    /// Edge-draggable sheet, never smaller than the given size.
    func resizableSheet(minWidth: CGFloat = 720, minHeight: CGFloat = 480) -> some View {
        background(ResizableSheetConfigurator(minSize: NSSize(width: minWidth, height: minHeight)))
    }
}

/// Toggles the sheet between nearly the whole parent window and the size it had before.
struct SheetMaximizeButton: View {
    /// Fills the window as soon as the sheet has opened (Settings › Display › CodeCommit).
    var startsMaximized = false

    @State private var window: NSWindow?
    @State private var restoreSize: NSSize?
    @State private var didAutoMaximize = false

    var body: some View {
        Button {
            toggle()
        } label: {
            Image(systemName: restoreSize == nil ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(restoreSize == nil ? "Fill the window" : "Restore size")
        .background(WindowFinder(window: $window))
        .task(id: window != nil) {
            guard startsMaximized, !didAutoMaximize, let window else { return }
            didAutoMaximize = true
            await maximizeWhenAttached(window)
        }
    }

    /// Waits until the sheet is attached and its opening animation is over, then fills the window (again if it snapped back).
    private func maximizeWhenAttached(_ window: NSWindow) async {
        for _ in 0..<40 where window.sheetParent == nil || !window.isVisible {
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard !Task.isCancelled, window.sheetParent != nil else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, restoreSize == nil else { return }
        toggle()
        for _ in 0..<3 {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, restoreSize != nil, let target = filledSize(window), window.contentLayoutRect.size.width < target.width - 1 else { return }
            window.setContentSize(target)
        }
    }

    /// Nearly the whole parent window, never under the sheet's minimum.
    private func filledSize(_ window: NSWindow) -> NSSize? {
        guard let parent = window.sheetParent else { return nil }
        let available = parent.contentLayoutRect.size
        return NSSize(width: max(available.width - 24, window.minSize.width), height: max(available.height - 12, window.minSize.height))
    }

    private func toggle() {
        guard let window else { return }
        if let restoreSize {
            window.setContentSize(restoreSize)
            self.restoreSize = nil
        } else if let target = filledSize(window) {
            restoreSize = window.contentLayoutRect.size
            window.setContentSize(target)
        }
    }
}

/// Reports the window the view lands in, as soon as it is added to it.
private struct WindowFinder: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> HookView {
        let view = HookView()
        view.onWindow = { found in DispatchQueue.main.async { window = found } }
        return view
    }

    func updateNSView(_ nsView: HookView, context: Context) {
        if window == nil, let found = nsView.window { DispatchQueue.main.async { window = found } }
    }

    final class HookView: NSView {
        var onWindow: ((NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
        }
    }
}
