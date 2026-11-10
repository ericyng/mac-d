import AppKit
import SwiftUI

struct MarkdownTextEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var monospaced: Bool
    var onTextChange: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = MarkdownNSTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainerInset = NSSize(width: 6, height: 8)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: .greatestFiniteMagnitude)
        textView.autoresizingMask = [.width]
        textView.string = text
        textView.onTextDidChange = { [weak coordinator = context.coordinator] in
            coordinator?.textDidChangeProgrammatic()
        }

        scrollView.documentView = textView

        let ruler = LineNumberRulerView(textView: textView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true

        context.coordinator.textView = textView
        context.coordinator.applyAppearance(fontSize: fontSize, monospaced: monospaced)
        context.coordinator.highlightIfNeeded()
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView else { return }
        context.coordinator.parent = self
        context.coordinator.applyAppearance(fontSize: fontSize, monospaced: monospaced)
        if textView.string != text {
            let selected = textView.selectedRanges
            context.coordinator.isProgrammaticUpdate = true
            textView.string = text
            textView.selectedRanges = selected
            context.coordinator.isProgrammaticUpdate = false
            context.coordinator.highlightIfNeeded()
            scrollView.verticalRulerView?.needsDisplay = true
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownTextEditor
        weak var textView: MarkdownNSTextView?
        var isProgrammaticUpdate = false

        init(_ parent: MarkdownTextEditor) {
            self.parent = parent
        }

        func applyAppearance(fontSize: CGFloat, monospaced: Bool) {
            guard let textView else { return }
            let font: NSFont = monospaced
                ? .monospacedSystemFont(ofSize: fontSize, weight: .regular)
                : .systemFont(ofSize: fontSize)
            if textView.font != font {
                textView.font = font
                textView.typingAttributes[.font] = font
                highlightIfNeeded()
            }
            textView.textColor = .labelColor
            textView.backgroundColor = .textBackgroundColor
            textView.insertionPointColor = .labelColor
        }

        func textDidChange(_ notification: Notification) {
            guard !isProgrammaticUpdate, let textView else { return }
            if parent.text != textView.string {
                parent.text = textView.string
                parent.onTextChange()
            }
            highlightIfNeeded()
            textView.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }

        func textDidChangeProgrammatic() {
            textView?.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }

        func highlightIfNeeded() {
            guard let textView else { return }
            MarkdownSyntaxHighlighter.apply(to: textView)
        }
    }
}

final class MarkdownNSTextView: NSTextView {
    var onTextDidChange: (() -> Void)?
    override func didChangeText() {
        super.didChangeText()
        onTextDidChange?()
    }
}

final class LineNumberRulerView: NSRulerView {
    private weak var textView: NSTextView?

    init(textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        self.clientView = textView
        self.ruleThickness = 36
        NotificationCenter.default.addObserver(self, selector: #selector(redraw), name: NSText.didChangeNotification, object: textView)
        NotificationCenter.default.addObserver(self, selector: #selector(redraw), name: NSView.boundsDidChangeNotification, object: textView.enclosingScrollView?.contentView)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func redraw() { needsDisplay = true }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else { return }

        let relativePoint = convert(NSZeroPoint, from: textView)
        let visibleRect = scrollView?.contentView.bounds ?? rect
        let visibleRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        let string = textView.string as NSString

        var lineNumber = 1
        var charIndex = 0
        while charIndex < string.length {
            let lineRange = string.lineRange(for: NSRange(location: charIndex, length: 0))
            let glyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            if NSIntersectionRange(glyphRange, visibleRange).length > 0 || glyphRange.location >= NSMaxRange(visibleRange) {
                var lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil)
                lineRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
                let y = lineRect.minY + relativePoint.y + textView.textContainerInset.height
                if y > NSMaxY(visibleRect) { break }
                if y + lineRect.height >= visibleRect.minY {
                    let label = "\(lineNumber)" as NSString
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
                        .foregroundColor: NSColor.secondaryLabelColor
                    ]
                    let size = label.size(withAttributes: attrs)
                    let point = NSPoint(x: ruleThickness - size.width - 6, y: y + (lineRect.height - size.height) / 2)
                    label.draw(at: point, withAttributes: attrs)
                }
            }
            if NSMaxRange(glyphRange) > NSMaxRange(visibleRange) && charIndex > NSMaxRange(visibleRange) { break }
            charIndex = NSMaxRange(lineRange)
            lineNumber += 1
            if charIndex == lineRange.location { break }
        }
        if string.length == 0 {
            let label = "1" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 6, y: relativePoint.y + textView.textContainerInset.height), withAttributes: attrs)
        }
    }
}

enum MarkdownSyntaxHighlighter {
    static func apply(to textView: NSTextView) {
        guard let textStorage = textView.textStorage else { return }
        let full = NSRange(location: 0, length: textStorage.length)
        let baseFont = textView.font ?? .systemFont(ofSize: NSFont.systemFontSize)
        textStorage.beginEditing()
        textStorage.setAttributes([.font: baseFont, .foregroundColor: NSColor.labelColor], range: full)
        let string = textStorage.string
        if let heading = try? NSRegularExpression(pattern: "^(#{1,6})\\s.+$", options: [.anchorsMatchLines]) {
            for m in heading.matches(in: string, range: full) {
                textStorage.addAttributes([.foregroundColor: NSColor.systemBlue, .font: NSFont.boldSystemFont(ofSize: baseFont.pointSize)], range: m.range)
            }
        }
        for (regex, colorKey) in [(try? NSRegularExpression(pattern: "`[^`\\n]+`"), NSColor.systemPurple),
                                  (try? NSRegularExpression(pattern: "\\[\\[[^\\]]+\\]\\]"), NSColor.systemIndigo),
                                  (try? NSRegularExpression(pattern: "\\[[^\\]]+\\]\\([^\\)]+\\)"), NSColor.systemTeal)] {
            guard let regex else { continue }
            for m in regex.matches(in: string, range: full) {
                textStorage.addAttribute(.foregroundColor, value: colorKey, range: m.range)
                if colorKey == NSColor.systemPurple {
                    textStorage.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: baseFont.pointSize, weight: .regular), range: m.range)
                }
            }
        }
        if let bold = try? NSRegularExpression(pattern: "(\\*\\*|__)(?=\\S).+?(?<=\\S)\\1") {
            for m in bold.matches(in: string, range: full) {
                textStorage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: baseFont.pointSize), range: m.range)
            }
        }
        if let italic = try? NSRegularExpression(pattern: "(?<!\\*)\\*(?!\\*)(?=\\S).+?(?<=\\S)\\*(?!\\*)") {
            for m in italic.matches(in: string, range: full) {
                textStorage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: m.range)
            }
        }
        textStorage.endEditing()
        textView.typingAttributes[.font] = baseFont
        textView.typingAttributes[.foregroundColor] = NSColor.labelColor
    }
}
