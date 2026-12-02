import AppKit

/// Cmd+F in file and diff viewers: opens the find bar of the text the user is looking at, like a browser.
@MainActor
enum FindRouter {
    private final class Entry {
        weak var scrollView: NSScrollView?
        init(_ scrollView: NSScrollView) { self.scrollView = scrollView }
    }

    private static var entries: [Entry] = []
    private static var monitor: Any?

    /// Makes a read-only text view (with `usesFindBar` on) reachable by Cmd+F.
    static func register(_ scrollView: NSScrollView) {
        entries.removeAll { $0.scrollView == nil || $0.scrollView === scrollView }
        entries.append(Entry(scrollView))
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { showFindBar(for: event) ? nil : event }
        }
    }

    /// Handles Cmd+F when the window shows a registered viewer; other keys pass through.
    private static func showFindBar(for event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
              event.charactersIgnoringModifiers?.lowercased() == "f",
              let window = event.window ?? NSApp.keyWindow,
              let textView = target(in: window) else { return false }
        window.makeFirstResponder(textView)
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.showFindInterface.rawValue
        textView.performTextFinderAction(item)
        return true
    }

    /// The focused viewer, else the one under the mouse, else the last one opened on screen.
    private static func target(in window: NSWindow) -> NSTextView? {
        if let focused = window.firstResponder as? NSTextView, focused.usesFindBar, !focused.isFieldEditor,
           let scrollView = focused.enclosingScrollView, entries.contains(where: { $0.scrollView === scrollView }) {
            return focused
        }
        let shown = entries.compactMap(\.scrollView).filter { isShown($0, in: window) }
        let mouse = window.mouseLocationOutsideOfEventStream
        let hovered = shown.first { $0.convert($0.bounds, to: nil).contains(mouse) }
        return (hovered ?? shown.last)?.documentView as? NSTextView
    }

    /// On screen in `window` and not covered (hidden tabs don't take clicks).
    private static func isShown(_ scrollView: NSScrollView, in window: NSWindow) -> Bool {
        guard scrollView.window === window, !scrollView.isHiddenOrHasHiddenAncestor,
              scrollView.visibleRect.width > 20, scrollView.visibleRect.height > 20,
              let content = window.contentView else { return false }
        let center = scrollView.convert(NSPoint(x: scrollView.bounds.midX, y: scrollView.bounds.midY), to: nil)
        guard let hit = content.hitTest(content.superview.map { $0.convert(center, from: nil) } ?? center) else { return false }
        return hit === scrollView || hit.isDescendant(of: scrollView)
    }
}
