import AppKit

extension NSScrollView {
    /// Word wrap on: lines wrap to the visible width, no horizontal scroller.
    func applyWordWrap(_ wordWrap: Bool) {
        guard let textView = documentView as? NSTextView, let container = textView.textContainer else { return }
        hasHorizontalScroller = !wordWrap
        if wordWrap {
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            container.widthTracksTextView = true
            let width = contentSize.width
            textView.frame.size.width = width
            container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        } else {
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = []
            container.widthTracksTextView = false
            container.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
            textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        }
        textView.layoutManager?.ensureLayout(for: container)
        textView.sizeToFit()
        if !wordWrap {
            textView.minSize = NSSize(width: contentSize.width, height: contentSize.height)
            if textView.frame.width < contentSize.width { textView.frame.size.width = contentSize.width }
        }
        verticalRulerView?.needsDisplay = true
    }
}
