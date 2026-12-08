import AppKit
import SwiftUI
import os

private let editorPerfLog = Logger(subsystem: "com.ericng.macd", category: "perf")

enum EditorRenderStyle {
    case livePreview
    case source
}

struct MarkdownTextEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var monospaced: Bool
    var renderStyle: EditorRenderStyle = .source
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
        textView.textContainerInset = NSSize(width: 10, height: 10)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: .greatestFiniteMagnitude)
        textView.autoresizingMask = [.width]

        let s0 = CFAbsoluteTimeGetCurrent()
        textView.string = text
        let setMs = Int((CFAbsoluteTimeGetCurrent() - s0) * 1000)

        textView.onTextDidChange = { [weak coordinator = context.coordinator] in
            coordinator?.textDidChangeProgrammatic()
        }
        textView.onToggleTask = { [weak coordinator = context.coordinator] range in
            coordinator?.toggleTask(at: range)
        }

        scrollView.documentView = textView

        let ruler = LineNumberRulerView(textView: textView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = (renderStyle == .source)

        context.coordinator.textView = textView
        context.coordinator.applyAppearance(fontSize: fontSize, monospaced: monospaced, renderStyle: renderStyle)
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
        context.coordinator.applyAppearance(fontSize: fontSize, monospaced: monospaced, renderStyle: renderStyle)
        scrollView.rulersVisible = (renderStyle == .source)
        if textView.string != text {
            let t0 = CFAbsoluteTimeGetCurrent()
            let selected = textView.selectedRanges
            context.coordinator.isProgrammaticUpdate = true
            textView.string = text
            textView.selectedRanges = selected
            context.coordinator.isProgrammaticUpdate = false
            // A whole new document: style all of it once, not just the visible part.
            context.coordinator.highlightNow(full: true)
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
        private var lastFontSize: CGFloat = 0
        private var lastMonospaced: Bool = false
        private var lastStyle: EditorRenderStyle?

        init(_ parent: MarkdownTextEditor) {
            self.parent = parent
        }

        deinit { highlightTask?.cancel() }

        func applyAppearance(fontSize: CGFloat, monospaced: Bool, renderStyle: EditorRenderStyle) {
            guard let textView else { return }
            let effectiveMono = (renderStyle == .source) ? monospaced : false
            let font: NSFont = effectiveMono
                ? .monospacedSystemFont(ofSize: fontSize, weight: .regular)
                : .systemFont(ofSize: fontSize)
            let changed = (fontSize != lastFontSize || effectiveMono != lastMonospaced || renderStyle != lastStyle)
            lastFontSize = fontSize
            lastMonospaced = effectiveMono
            lastStyle = renderStyle
            if changed {
                textView.font = font
                textView.typingAttributes[.font] = font
                // A font change applies to every line, not just the visible ones.
                highlightNow(full: true)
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

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isProgrammaticUpdate, parent.renderStyle == .livePreview else { return }
            scheduleHighlight(delay: 40)
        }

        func textDidChangeProgrammatic() {
            textView?.enclosingScrollView?.verticalRulerView?.needsDisplay = true
        }

        func toggleTask(at checkboxInnerRange: NSRange) {
            guard let textView else { return }
            let ns = textView.string as NSString
            guard NSMaxRange(checkboxInnerRange) <= ns.length else { return }
            let current = ns.substring(with: checkboxInnerRange)
            let replacement: String
            if current == " " { replacement = "x" }
            else if current.lowercased() == "x" { replacement = " " }
            else { return }
            if textView.shouldChangeText(in: checkboxInnerRange, replacementString: replacement) {
                textView.textStorage?.replaceCharacters(in: checkboxInnerRange, with: replacement)
                textView.didChangeText()
            }
        }

        func highlightNow(full: Bool = false) {
            highlightTask?.cancel()
            guard let textView else { return }
            let t0 = CFAbsoluteTimeGetCurrent()
            MarkdownSyntaxHighlighter.apply(
                to: textView,
                style: parent.renderStyle,
                basePointSize: lastFontSize,
                range: full ? nil : highlightRange(for: textView)
            )
            let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
            editorPerfLog.debug("[perf][highlight.now] chars=\(textView.string.count) \(ms)ms")
        }

        /// The part of the document worth restyling: the visible area plus a
        /// margin, on line boundaries. nil means the whole text (source mode,
        /// small notes, or a text view not in a window yet).
        private func highlightRange(for textView: NSTextView) -> NSRange? {
            guard parent.renderStyle == .livePreview,
                  textView.window != nil,
                  let layoutManager = textView.layoutManager,
                  let container = textView.textContainer else { return nil }
            let string = textView.string as NSString
            guard string.length > 40_000 else { return nil }
            let glyphRange = layoutManager.glyphRange(forBoundingRect: textView.visibleRect, in: container)
            let visible = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
            let margin = 4_000
            let location = max(0, visible.location - margin)
            let end = min(string.length, NSMaxRange(visible) + margin)
            return string.lineRange(for: NSRange(location: location, length: end - location))
        }

        private func scheduleHighlight(delay: UInt64 = 180) {
            highlightTask?.cancel()
            highlightTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(Int(delay)))
                guard !Task.isCancelled, let self, let textView = self.textView else { return }
                let t0 = CFAbsoluteTimeGetCurrent()
                MarkdownSyntaxHighlighter.apply(
                    to: textView,
                    style: self.parent.renderStyle,
                    basePointSize: self.lastFontSize,
                    range: self.highlightRange(for: textView)
                )
                let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
                editorPerfLog.debug("[perf][highlight.debounced] chars=\(textView.string.count) \(ms)ms")
            }
        }
    }
}

final class MarkdownNSTextView: NSTextView {
    var onTextDidChange: (() -> Void)?
    /// Called with the range of the single checkbox character inside `[ ]`/`[x]` when toggled.
    var onToggleTask: ((NSRange) -> Void)?

    override func didChangeText() {
        super.didChangeText()
        onTextDidChange?()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let charIndex = characterIndexForInsertion(at: point)
        if let inner = Self.taskCheckboxInnerRange(in: string as NSString, near: charIndex) {
            // Toggle on click if the click is within or very near the checkbox token `[x]`
            let tokenStart = inner.location - 1
            let tokenEnd = inner.location + 2 // covers closing ]
            if charIndex >= tokenStart && charIndex <= tokenEnd {
                onToggleTask?(inner)
                return
            }
        }
        super.mouseDown(with: event)
    }

    /// Returns the range of the inner character of a task checkbox `[ ]`/`[x]` on the same line near `index`.
    static func taskCheckboxInnerRange(in text: NSString, near index: Int) -> NSRange? {
        guard text.length > 0 else { return nil }
        let safe = min(max(index, 0), text.length - 1)
        let lineRange = text.lineRange(for: NSRange(location: safe, length: 0))
        guard lineRange.length > 0 else { return nil }
        let line = text.substring(with: lineRange)
        // match leading list marker + space + [ ]/[x]
        let pattern = "^(\\s*[-*+])\\s+\\[([ xX])\\]"
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)),
              m.numberOfRanges >= 3 else { return nil }
        let innerInLine = m.range(at: 2)
        return NSRange(location: lineRange.location + innerInLine.location, length: 1)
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

        var startChar = layoutManager.characterIndexForGlyph(at: visibleGlyphRange.location)
        if startChar > totalLength { startChar = totalLength }
        let prefix = startChar > 0 ? string.substring(with: NSRange(location: 0, length: startChar)) : ""
        var lineNumber = prefix.reduce(1) { $1 == "\n" ? $0 + 1 : $0 }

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
    private static let headingRE = try! NSRegularExpression(pattern: "^(#{1,6})\\s+(.*)$", options: [.anchorsMatchLines])
    private static let codeRE = try! NSRegularExpression(pattern: "`[^`\\n]+`")
    private static let fenceRE = try! NSRegularExpression(pattern: "^```.*$", options: [.anchorsMatchLines])
    private static let wikilinkRE = try! NSRegularExpression(pattern: "\\[\\[[^\\]]+\\]\\]")
    private static let linkRE = try! NSRegularExpression(pattern: "\\[[^\\]]+\\]\\([^\\)]+\\)")
    private static let boldRE = try! NSRegularExpression(pattern: "(\\*\\*|__)(?=\\S)(.+?)(?<=\\S)\\1")
    private static let italicRE = try! NSRegularExpression(pattern: "(?<!\\*|_)\\*(?!\\*)(?=\\S)(.+?)(?<=\\S)\\*(?!\\*)|(?<!\\*|_)_(?!_)(?=\\S)(.+?)(?<=\\S)_(?!\\*|_)")
    private static let strikeRE = try! NSRegularExpression(pattern: "~~(?=\\S)(.+?)(?<=\\S)~~")
    private static let blockquoteRE = try! NSRegularExpression(pattern: "^\\s*>+\\s?.*$", options: [.anchorsMatchLines])
    private static let hrRE = try! NSRegularExpression(pattern: "^(?:-{3,}|\\*{3,}|_{3,})\\s*$", options: [.anchorsMatchLines])
    private static let listRE = try! NSRegularExpression(pattern: "^(\\s*(?:[-*+]|\\d+\\.))\\s+", options: [.anchorsMatchLines])
    private static let taskRE = try! NSRegularExpression(pattern: "^(\\s*[-*+])\\s+(\\[[ xX]\\])", options: [.anchorsMatchLines])
    private static let tagRE = try! NSRegularExpression(pattern: "(?<!\\w)#[\\w/-]+")
    private static let boldMarkerRE = try! NSRegularExpression(pattern: "\\*\\*|__")
    private static let italicMarkerRE = try! NSRegularExpression(pattern: "(?<!\\*)\\*(?!\\*)|(?<!_)_(?!_)")
    private static let strikeMarkerRE = try! NSRegularExpression(pattern: "~~")
    private static let codeMarkerRE = try! NSRegularExpression(pattern: "`")

    @MainActor
    static func apply(
        to textView: NSTextView,
        style: EditorRenderStyle = .source,
        basePointSize: CGFloat? = nil,
        range: NSRange? = nil
    ) {
        guard let textStorage = textView.textStorage else { return }
        let full = NSRange(location: 0, length: textStorage.length)
        // Style only `target`: the visible part on big documents, everything
        // otherwise. Regex matches still return absolute ranges in the string.
        let target = range.map { NSIntersectionRange($0, full) } ?? full
        let baseSize = basePointSize ?? (textView.font?.pointSize ?? NSFont.systemFontSize)
        let string = textStorage.string

        let baseFont: NSFont
        switch style {
        case .source:
            baseFont = textView.font ?? .monospacedSystemFont(ofSize: baseSize, weight: .regular)
        case .livePreview:
            baseFont = .systemFont(ofSize: baseSize)
        }

        let dimColor = NSColor.tertiaryLabelColor
        let codeColor = NSColor.systemPurple
        let linkColor = NSColor.systemTeal
        let wikiColor = NSColor.systemIndigo
        let headingColor = NSColor.labelColor
        let quoteColor = NSColor.secondaryLabelColor
        let tagColor = NSColor.systemOrange

        textStorage.beginEditing()
        textStorage.setAttributes([.font: baseFont, .foregroundColor: NSColor.labelColor], range: target)

        let selection = textView.selectedRange()
        let nsString = string as NSString
        let cursorLoc = min(max(selection.location, 0), nsString.length)
        let activeLineRange = nsString.lineRange(for: NSRange(location: cursorLoc == nsString.length && cursorLoc > 0 ? cursorLoc - 1 : cursorLoc, length: 0))

        func isLineActive(_ range: NSRange) -> Bool {
            guard style == .livePreview else { return true }
            if selection.length == 0 {
                return NSIntersectionRange(activeLineRange, range).length > 0
            }
            return NSIntersectionRange(range, selection).length > 0 || NSIntersectionRange(activeLineRange, range).length > 0
        }

        func hideMarker(_ range: NSRange) {
            guard style == .livePreview, range.length > 0 else { return }
            // Collapse marker width for a rendered/reading-like appearance on inactive lines.
            textStorage.addAttributes([
                .foregroundColor: NSColor.clear,
                .font: NSFont.systemFont(ofSize: 0.01)
            ], range: range)
        }

        func revealMarker(_ range: NSRange) {
            guard style == .livePreview, range.length > 0 else { return }
            textStorage.addAttributes([
                .foregroundColor: NSColor.secondaryLabelColor,
                .font: baseFont
            ], range: range)
        }

        // Default paragraph style (clears list/quote styles from previous passes on unchanged text storage reuse patterns)
        let defaultPara = NSParagraphStyle.default
        textStorage.addAttribute(.paragraphStyle, value: defaultPara, range: target)

        // Block-level styling
        for m in headingRE.matches(in: string, range: target) {
            let hashesRange = m.range(at: 1)
            let level = max(1, min(6, hashesRange.length))
            if style == .livePreview {
                let active = isLineActive(m.range)
                let scale: CGFloat = [1.8, 1.5, 1.3, 1.15, 1.05, 1.0][level - 1]
                let hFont = NSFont.boldSystemFont(ofSize: baseSize * scale)
                textStorage.addAttributes([.font: hFont, .foregroundColor: headingColor], range: m.range)
                if active {
                    // show hashes and space as source on active line
                    revealMarker(hashesRange)
                    let spaceLoc = NSMaxRange(hashesRange)
                    if spaceLoc < NSMaxRange(m.range) {
                        let ch = nsString.substring(with: NSRange(location: spaceLoc, length: 1))
                        if ch == " " { revealMarker(NSRange(location: spaceLoc, length: 1)) }
                    }
                } else {
                    // hide hashes and following space for reading-like render
                    hideMarker(hashesRange)
                    let spaceLoc = NSMaxRange(hashesRange)
                    if spaceLoc < NSMaxRange(m.range) {
                        let ch = nsString.substring(with: NSRange(location: spaceLoc, length: 1))
                        if ch == " " { hideMarker(NSRange(location: spaceLoc, length: 1)) }
                    }
                }
            } else {
                textStorage.addAttributes([.foregroundColor: NSColor.systemBlue, .font: NSFont.boldSystemFont(ofSize: baseSize)], range: m.range)
            }
        }

        for m in blockquoteRE.matches(in: string, range: target) {
            textStorage.addAttribute(.foregroundColor, value: quoteColor, range: m.range)
            let para = NSMutableParagraphStyle()
            para.headIndent = 16
            para.firstLineHeadIndent = 16
            textStorage.addAttribute(.paragraphStyle, value: para, range: m.range)
            if style == .livePreview {
                // hide leading '>' markers when not on active line for reading-like look
                let lineStr = nsString.substring(with: m.range)
                var offset = 0
                for ch in lineStr {
                    if ch == " " || ch == "\t" { offset += 1; continue }
                    if ch == ">" {
                        let r = NSRange(location: m.range.location + offset, length: 1)
                        if isLineActive(m.range) { revealMarker(r) } else { hideMarker(r) }
                        offset += 1
                        // hide optional space after >
                        if offset < (lineStr as NSString).length {
                            let next = (lineStr as NSString).substring(with: NSRange(location: offset, length: 1))
                            if next == " " {
                                let sr = NSRange(location: m.range.location + offset, length: 1)
                                if isLineActive(m.range) { revealMarker(sr) } else { hideMarker(sr) }
                            }
                        }
                        break
                    } else { break }
                }
            }
        }

        for m in hrRE.matches(in: string, range: target) {
            textStorage.addAttributes([.foregroundColor: dimColor, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: m.range)
        }

        // Collect task line ranges to avoid treating them as plain list bullets
        var taskLineRanges: [NSRange] = []
        for m in taskRE.matches(in: string, range: target) {
            taskLineRanges.append(m.range)
            if m.numberOfRanges > 2 {
                let box = m.range(at: 2)
                let boxStr = (string as NSString).substring(with: box).lowercased()
                let checked = boxStr.contains("x")
                textStorage.addAttributes([
                    .foregroundColor: checked ? NSColor.systemGreen : NSColor.secondaryLabelColor,
                    .font: NSFont.monospacedSystemFont(ofSize: baseSize, weight: .semibold)
                ], range: box)
                if checked && !isLineActive(m.range) {
                    textStorage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: m.range)
                    textStorage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: m.range)
                }
            }
        }
        func isTaskLine(_ range: NSRange) -> Bool {
            taskLineRanges.contains { NSIntersectionRange($0, range).length > 0 }
        }

        // Precompute list matches for grouping (so ordered items share numbering)
        struct ListItem { let match: NSTextCheckingResult; let marker: NSRange; let line: NSRange; let isOrdered: Bool; let indent: Int }
        var listItems: [ListItem] = []
        for m in listRE.matches(in: string, range: target) {
            guard m.numberOfRanges > 1 else { continue }
            let marker = m.range(at: 1)
            let lineRange = nsString.lineRange(for: m.range)
            if isTaskLine(lineRange) { continue }
            let markerText = nsString.substring(with: marker).trimmingCharacters(in: .whitespaces)
            let isOrdered = markerText.first?.isNumber == true
            let indentStr = nsString.substring(with: NSRange(location: lineRange.location, length: marker.location - lineRange.location))
            let indent = (indentStr as NSString).length
            listItems.append(ListItem(match: m, marker: marker, line: lineRange, isOrdered: isOrdered, indent: indent))
        }
        // Build groups of consecutive list items with same orderedness and indent (simple continuation)
        var groups: [[ListItem]] = []
        var current: [ListItem] = []
        for (i, item) in listItems.enumerated() {
            if current.isEmpty {
                current = [item]
            } else {
                let prev = current.last!
                let contiguous = NSMaxRange(prev.line) == item.line.location
                let sameKind = prev.isOrdered == item.isOrdered && prev.indent == item.indent
                if contiguous && sameKind {
                    current.append(item)
                } else {
                    groups.append(current)
                    current = [item]
                }
            }
            if i == listItems.count - 1 { groups.append(current) }
        }

        for group in groups {
            guard let first = group.first else { continue }
            let sharedList = NSTextList(markerFormat: first.isOrdered ? .decimal : .disc, options: 0)
            // Determine starting value from first item's source number if ordered
            if first.isOrdered {
                let markerText = nsString.substring(with: first.marker).trimmingCharacters(in: .whitespaces)
                let numStr = markerText.dropLast() // drop '.'
                if let start = Int(numStr), start > 1 {
                    sharedList.startingItemNumber = start
                }
            }
            for item in group {
                let marker = item.marker
                let lineRange = item.line
                let m = item.match
                let active = isLineActive(lineRange)

                if style == .livePreview && !active {
                    let hideLen = max(m.range.length - (marker.location - lineRange.location), marker.length + 1)
                    let hideRange = NSRange(location: marker.location, length: min(hideLen, NSMaxRange(lineRange) - marker.location))
                    hideMarker(hideRange)

                    let para = NSMutableParagraphStyle()
                    let indentLevel = item.indent
                    let baseIndent = CGFloat(indentLevel) * 8 + 22
                    para.headIndent = baseIndent
                    para.firstLineHeadIndent = baseIndent - 16
                    para.textLists = [sharedList]
                    textStorage.addAttribute(.paragraphStyle, value: para, range: lineRange)
                } else {
                    if style == .livePreview { revealMarker(marker) }
                    textStorage.addAttribute(.foregroundColor, value: NSColor.systemBlue, range: marker)
                }
            }
        }

        // Ensure task markers stay blue (they were skipped from listItems)
        for m in taskRE.matches(in: string, range: target) {
            if m.numberOfRanges > 1 {
                textStorage.addAttribute(.foregroundColor, value: NSColor.systemBlue, range: m.range(at: 1))
            }
        }

        // Inline styling (line-aware: active line shows source, others render reading-like)
        for m in codeRE.matches(in: string, range: target) {
            let mono = NSFont.monospacedSystemFont(ofSize: baseSize, weight: .regular)
            var attrs: [NSAttributedString.Key: Any] = [.foregroundColor: codeColor, .font: mono]
            if style == .livePreview {
                attrs[.backgroundColor] = NSColor.quaternaryLabelColor
            }
            textStorage.addAttributes(attrs, range: m.range)
            if style == .livePreview && m.range.length >= 2 {
                let left = NSRange(location: m.range.location, length: 1)
                let right = NSRange(location: NSMaxRange(m.range) - 1, length: 1)
                if isLineActive(m.range) { revealMarker(left); revealMarker(right) }
                else { hideMarker(left); hideMarker(right) }
            }
        }

        for m in fenceRE.matches(in: string, range: target) {
            if isLineActive(m.range) {
                textStorage.addAttributes([
                    .foregroundColor: dimColor,
                    .font: NSFont.monospacedSystemFont(ofSize: baseSize, weight: .regular)
                ], range: m.range)
            } else {
                // keep visible but subtle in reading-like mode
                textStorage.addAttributes([
                    .foregroundColor: dimColor,
                    .font: NSFont.monospacedSystemFont(ofSize: max(baseSize - 1, 10), weight: .regular)
                ], range: m.range)
            }
        }

        for m in wikilinkRE.matches(in: string, range: target) {
            textStorage.addAttribute(.foregroundColor, value: wikiColor, range: m.range)
            if style == .livePreview {
                textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: m.range)
                if m.range.length >= 4 {
                    let left = NSRange(location: m.range.location, length: 2)
                    let right = NSRange(location: NSMaxRange(m.range) - 2, length: 2)
                    // also hide alias pipe prefix marker context? keep simple: hide brackets when not active
                    if isLineActive(m.range) { revealMarker(left); revealMarker(right) }
                    else { hideMarker(left); hideMarker(right) }
                }
            }
        }

        for m in linkRE.matches(in: string, range: target) {
            textStorage.addAttribute(.foregroundColor, value: linkColor, range: m.range)
            if style == .livePreview {
                textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: m.range)
                // For reading-like feel, hide URL part () when not active and show text; keep simple by revealing all on active line
                if !isLineActive(m.range) {
                    // hide ](url) portion: find ]( in match
                    let s = nsString.substring(with: m.range) as NSString
                    let closeBracket = s.range(of: "](")
                    if closeBracket.location != NSNotFound {
                        let urlPart = NSRange(location: m.range.location + closeBracket.location, length: m.range.length - closeBracket.location)
                        hideMarker(urlPart)
                    }
                    // hide leading [ as marker
                    hideMarker(NSRange(location: m.range.location, length: 1))
                } else {
                    // ensure markers visible on active line
                    textStorage.addAttribute(.foregroundColor, value: linkColor, range: m.range)
                }
            }
        }

        for m in boldRE.matches(in: string, range: target) {
            let boldFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .boldFontMask)
            textStorage.addAttribute(.font, value: boldFont, range: m.range)
            if style == .livePreview && m.range.length >= 4 {
                let markerLen = 2
                let left = NSRange(location: m.range.location, length: markerLen)
                let right = NSRange(location: NSMaxRange(m.range) - markerLen, length: markerLen)
                if isLineActive(m.range) { revealMarker(left); revealMarker(right) }
                else { hideMarker(left); hideMarker(right) }
            }
        }

        for m in italicRE.matches(in: string, range: target) {
            let italicFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
            textStorage.addAttributes([.font: italicFont, .foregroundColor: NSColor.secondaryLabelColor], range: m.range)
            if style == .livePreview && m.range.length >= 2 {
                let left = NSRange(location: m.range.location, length: 1)
                let right = NSRange(location: NSMaxRange(m.range) - 1, length: 1)
                if isLineActive(m.range) { revealMarker(left); revealMarker(right) }
                else { hideMarker(left); hideMarker(right) }
            }
        }

        for m in strikeRE.matches(in: string, range: target) {
            textStorage.addAttributes([
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .foregroundColor: NSColor.secondaryLabelColor
            ], range: m.range)
            if style == .livePreview && m.range.length >= 4 {
                let left = NSRange(location: m.range.location, length: 2)
                let right = NSRange(location: NSMaxRange(m.range) - 2, length: 2)
                if isLineActive(m.range) { revealMarker(left); revealMarker(right) }
                else { hideMarker(left); hideMarker(right) }
            }
        }

        for m in tagRE.matches(in: string, range: target) {
            textStorage.addAttribute(.foregroundColor, value: tagColor, range: m.range)
        }

        // heading/hash/blockquote marker visibility handled above per active line in live preview


        textStorage.endEditing()
        textView.typingAttributes[.font] = baseFont
        textView.typingAttributes[.foregroundColor] = NSColor.labelColor
    }
}
