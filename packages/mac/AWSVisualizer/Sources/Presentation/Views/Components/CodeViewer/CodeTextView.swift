import SwiftUI
import AppKit

/// Read-only, selectable code view: highlighted text, a line-number gutter, and either word wrap.
struct CodeTextView: NSViewRepresentable {
    let attributedText: NSAttributedString
    var wordWrap: Bool
    var showLineNumbers: Bool = true
    /// Editor background + line-number colors (token colors are already in `attributedText`).
    var theme: CodeTheme = CodeThemeID.vscode.theme
    /// A line to scroll to and a text to mark (search results).
    var focus: CodeFocus? = nil

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        let textView = scrollView.documentView as! NSTextView
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 6, height: 8)
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.textStorage?.setAttributedString(attributedText)
        applyTheme(to: scrollView)
        FindRouter.register(scrollView)

        if showLineNumbers {
            let ruler = LineNumberRulerView(textView: textView)
            ruler.theme = theme
            scrollView.verticalRulerView = ruler
            scrollView.hasVerticalRuler = true
            scrollView.rulersVisible = true
        }
        apply(wordWrap: wordWrap, to: scrollView)
        context.coordinator.lastWrap = wordWrap
        context.coordinator.lastThemeID = theme.id
        applyFocus(to: textView, context: context)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.textStorage?.string != attributedText.string {
            textView.textStorage?.setAttributedString(attributedText)
            (scrollView.verticalRulerView as? LineNumberRulerView)?.textDidChange()
        }
        if context.coordinator.lastThemeID != theme.id {
            context.coordinator.lastThemeID = theme.id
            applyTheme(to: scrollView)
        }
        if context.coordinator.lastWrap != wordWrap {
            context.coordinator.lastWrap = wordWrap
            apply(wordWrap: wordWrap, to: scrollView)
        }
        applyFocus(to: textView, context: context)
    }

    /// Marks every place the focus text appears (yellow), selects the one on the focus line.
    private func applyFocus(to textView: NSTextView, context: Context) {
        let key = focus.map { "\($0.line ?? 0)|\($0.text ?? "")|\($0.matchCase)|\(attributedText.length)" }
        guard key != context.coordinator.lastFocusKey else { return }
        context.coordinator.lastFocusKey = key
        guard let focus, let layoutManager = textView.layoutManager else { return }
        let string = textView.string as NSString
        let whole = NSRange(location: 0, length: string.length)
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: whole)

        var lineRange: NSRange?
        if let line = focus.line, line > 0 {
            var start = 0
            var current = 1
            while current < line, start < string.length {
                start = NSMaxRange(string.lineRange(for: NSRange(location: start, length: 0)))
                current += 1
            }
            if current == line, start <= string.length {
                lineRange = string.lineRange(for: NSRange(location: min(start, string.length), length: 0))
            }
        }

        var matches: [NSRange] = []
        if let text = focus.text, !text.isEmpty {
            let options: NSString.CompareOptions = focus.matchCase ? [] : [.caseInsensitive]
            var from = 0
            while from < string.length, matches.count < 5000 {
                let found = string.range(of: text, options: options, range: NSRange(location: from, length: string.length - from))
                guard found.location != NSNotFound, found.length > 0 else { break }
                matches.append(found)
                from = NSMaxRange(found)
            }
            let mark = NSColor.systemYellow.withAlphaComponent(0.45)
            for match in matches { layoutManager.addTemporaryAttribute(.backgroundColor, value: mark, forCharacterRange: match) }
        }
        let onLine = lineRange.flatMap { line in matches.first { NSLocationInRange($0.location, line) } }
        let target = onLine ?? lineRange.map { NSRange(location: $0.location, length: max(0, $0.length - 1)) } ?? matches.first
        guard let range = target else { return }
        DispatchQueue.main.async { [weak textView] in
            guard let textView, let layoutManager = textView.layoutManager, let container = textView.textContainer else { return }
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: 0, length: min(NSMaxRange(range) + 1, (textView.string as NSString).length)))
            textView.setSelectedRange(range)
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
            rect.origin.y += textView.textContainerInset.height
            let visible = textView.visibleRect
            let centered = NSRect(x: rect.minX - 40, y: rect.midY - visible.height / 2, width: rect.width + 80, height: visible.height)
            textView.scrollToVisible(centered)
            textView.showFindIndicator(for: range)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastWrap: Bool?
        var lastThemeID: CodeThemeID?
        var lastFocusKey: String??
    }

    private func applyTheme(to scrollView: NSScrollView) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if let background = theme.background {
            textView.drawsBackground = true
            textView.backgroundColor = background
            scrollView.drawsBackground = true
            scrollView.backgroundColor = background
        } else {
            textView.drawsBackground = false
            scrollView.drawsBackground = false
        }
        textView.insertionPointColor = theme.foreground
        textView.selectedTextAttributes = [.backgroundColor: NSColor.selectedTextBackgroundColor.withAlphaComponent(0.6)]
        if let ruler = scrollView.verticalRulerView as? LineNumberRulerView {
            ruler.theme = theme
            ruler.needsDisplay = true
        }
    }

    private func apply(wordWrap: Bool, to scrollView: NSScrollView) {
        scrollView.applyWordWrap(wordWrap)
    }
}

/// Line-number gutter.
private final class LineNumberRulerView: NSRulerView {
    private weak var textView: NSTextView?
    private var lineStarts: [Int] = [0]
    var theme: CodeTheme = CodeThemeID.vscode.theme

    init(textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        rebuildIndex()
        NotificationCenter.default.addObserver(self, selector: #selector(boundsChanged), name: NSView.boundsDidChangeNotification, object: textView.enclosingScrollView?.contentView)
        textView.enclosingScrollView?.contentView.postsBoundsChangedNotifications = true
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func boundsChanged() { needsDisplay = true }

    func textDidChange() {
        rebuildIndex()
        needsDisplay = true
    }

    private func rebuildIndex() {
        guard let text = textView?.string as NSString? else { return }
        var starts = [0]
        var index = 0
        let length = text.length
        while index < length {
            let range = text.lineRange(for: NSRange(location: index, length: 0))
            index = NSMaxRange(range)
            if index < length || (index == length && length > 0 && text.character(at: length - 1) == 10) {
                starts.append(index)
            }
            if range.length == 0 { break }
        }
        lineStarts = starts
        let digits = max(3, String(starts.count).count)
        ruleThickness = CGFloat(digits) * 7.5 + 14
    }

    /// Index of the last line start <= `location`.
    private func lineIndex(for location: Int) -> Int {
        var low = 0, high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= location { low = mid } else { high = mid - 1 }
        }
        return low
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView, let layoutManager = textView.layoutManager, let container = textView.textContainer else { return }
        if let background = theme.background {
            background.setFill()
            bounds.fill()
        }
        NSColor.separatorColor.setFill()
        NSRect(x: bounds.maxX - 1, y: bounds.minY, width: 1, height: bounds.height).fill()

        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
            .foregroundColor: theme.lineNumber,
        ]
        let visible = textView.visibleRect
        let glyphRange = layoutManager.glyphRange(forBoundingRect: visible, in: container)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        let inset = textView.textContainerInset.height
        let offset = convert(NSPoint.zero, from: textView).y
        let length = (textView.string as NSString).length

        var line = lineIndex(for: charRange.location)
        while line < lineStarts.count {
            let start = lineStarts[line]
            if start > NSMaxRange(charRange) { break }
            let rectY: CGFloat
            if start >= length {
                rectY = layoutManager.extraLineFragmentRect.minY
            } else {
                let glyph = layoutManager.glyphIndexForCharacter(at: start)
                rectY = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
            }
            let y = rectY + inset + offset
            let label = "\(line + 1)" as NSString
            let size = label.size(withAttributes: attributes)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: y + 1), withAttributes: attributes)
            line += 1
        }
    }
}
