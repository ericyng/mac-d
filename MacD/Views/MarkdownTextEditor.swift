import AppKit
import SwiftUI
import os

private let editorPerfLog = Logger(subsystem: "com.ericng.macd", category: "perf")

struct MarkdownTextEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var monospaced: Bool
    var onTextChange: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let t0 = CFAbsoluteTimeGetCurrent()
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

        let s0 = CFAbsoluteTimeGetCurrent()
        textView.string = text
        let setMs = Int((CFAbsoluteTimeGetCurrent() - s0) * 1000)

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
        let h0 = CFAbsoluteTimeGetCurrent()
        context.coordinator.highlightNow()
        let highlightMs = Int((CFAbsoluteTimeGetCurrent() - h0) * 1000)
        let totalMs = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        editorPerfLog.info("[perf][editor.make] chars=\(text.count) setString=\(setMs)ms highlight=\(highlightMs)ms total=\(totalMs)ms")
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView else { return }
        context.coordinator.parent = self
        context.coordinator.applyAppearance(fontSize: fontSize, monospaced: monospaced)
        if textView.string != text {
            let t0 = CFAbsoluteTimeGetCurrent()
            let selected = textView.selectedRanges
            context.coordinator.isProgrammaticUpdate = true
            textView.string = text
            textView.selectedRanges = selected
            context.coordinator.isProgrammaticUpdate = false
            context.coordinator.highlightNow()
            scrollView.verticalRulerView?.needsDisplay = true
            let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
            editorPerfLog.info("[perf][editor.update.replace] chars=\(text.count) total=\(ms)ms")
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownTextEditor
        weak var textView: MarkdownNSTextView?
        var isProgrammaticUpdate = false
        private var highlightTask: Task<Void, Never>?

        init(_ parent: MarkdownTextEditor) {
            self.parent = parent
        }

        deinit { highlightTask?.cancel() }

        func applyAppearance(fontSize: CGFloat, monospaced: Bool) {
            guard let textView else { return }
            let font: NSFont = monospaced
                ? .monospacedSystemFont(ofSize: fontSize, weight: .regular)
                : .systemFont(ofSize: fontSize)
            if textView.font != font {
                textView.font = font
                textView.typingAttributes[.font] = font
                highlightNow()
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
            scheduleHighlight()
            textView.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }

        func textDidChangeProgrammatic() {
            textView?.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }

        func highlightNow() {
            highlightTask?.cancel()
            guard let textView else { return }
            let t0 = CFAbsoluteTimeGetCurrent()
            MarkdownSyntaxHighlighter.apply(to: textView)
            let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
            editorPerfLog.debug("[perf][highlight.now] chars=\(textView.string.count) \(ms)ms")
        }

        private func scheduleHighlight() {
            highlightTask?.cancel()
            highlightTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled, let self, let textView = self.textView else { return }
                let t0 = CFAbsoluteTimeGetCurrent()
                MarkdownSyntaxHighlighter.apply(to: textView)
                let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
                editorPerfLog.debug("[perf][highlight.debounced] chars=\(textView.string.count) \(ms)ms")
            }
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
        let visibleGlyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        let string = textView.string as NSString
        let totalLength = string.length

        if totalLength == 0 {
            let label = "1" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 6, y: relativePoint.y + textView.textContainerInset.height), withAttributes: attrs)
            return
        }

        // Count newlines before visible range to get starting line number (avoids scanning from 0).
        var startChar = layoutManager.characterIndexForGlyph(at: visibleGlyphRange.location)
        if startChar > totalLength { startChar = totalLength }
        var lineNumber = 1
        if startChar > 0 {
            string.enumerateSubstrings(in: NSRange(location: 0, length: startChar), options: [.byLines, .substringNotRequired]) { _, _, _, _ in
                lineNumber += 1
            }
            // enumerateSubstrings counts lines; adjust so first visible line has correct number
            let prefix = string.substring(with: NSRange(location: 0, length: startChar))
            lineNumber = prefix.reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
        }

        var charIndex = startChar
        while charIndex <= totalLength {
            let lineRange = string.lineRange(for: NSRange(location: min(charIndex, max(totalLength - 1, 0)), length: 0))
            let glyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            let lineRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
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
            let next = NSMaxRange(lineRange)
            if next <= charIndex { break }
            charIndex = next
            lineNumber += 1
        }
    }
}

enum MarkdownSyntaxHighlighter {
    private static let headingRE = try! NSRegularExpression(pattern: "^(#{1,6})\\s.+$", options: [.anchorsMatchLines])
    private static let codeRE = try! NSRegularExpression(pattern: "`[^`\\n]+`")
    private static let wikilinkRE = try! NSRegularExpression(pattern: "\\[\\[[^\\]]+\\]\\]")
    private static let linkRE = try! NSRegularExpression(pattern: "\\[[^\\]]+\\]\\([^\\)]+\\)")
    private static let boldRE = try! NSRegularExpression(pattern: "(\\*\\*|__)(?=\\S).+?(?<=\\S)\\1")
    private static let italicRE = try! NSRegularExpression(pattern: "(?<!\\*)\\*(?!\\*)(?=\\S).+?(?<=\\S)\\*(?!\\*)")

    @MainActor
    static func apply(to textView: NSTextView) {
        guard let textStorage = textView.textStorage else { return }
        let full = NSRange(location: 0, length: textStorage.length)
        let baseFont = textView.font ?? .systemFont(ofSize: NSFont.systemFontSize)
        let string = textStorage.string

        textStorage.beginEditing()
        textStorage.setAttributes([.font: baseFont, .foregroundColor: NSColor.labelColor], range: full)

        for m in headingRE.matches(in: string, range: full) {
            textStorage.addAttributes([.foregroundColor: NSColor.systemBlue, .font: NSFont.boldSystemFont(ofSize: baseFont.pointSize)], range: m.range)
        }
        for m in codeRE.matches(in: string, range: full) {
            textStorage.addAttributes([.foregroundColor: NSColor.systemPurple, .font: NSFont.monospacedSystemFont(ofSize: baseFont.pointSize, weight: .regular)], range: m.range)
        }
        for m in wikilinkRE.matches(in: string, range: full) {
            textStorage.addAttribute(.foregroundColor, value: NSColor.systemIndigo, range: m.range)
        }
        for m in linkRE.matches(in: string, range: full) {
            textStorage.addAttribute(.foregroundColor, value: NSColor.systemTeal, range: m.range)
        }
        for m in boldRE.matches(in: string, range: full) {
            textStorage.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: baseFont.pointSize), range: m.range)
        }
        for m in italicRE.matches(in: string, range: full) {
            textStorage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: m.range)
        }

        textStorage.endEditing()
        textView.typingAttributes[.font] = baseFont
        textView.typingAttributes[.foregroundColor] = NSColor.labelColor
    }
}
