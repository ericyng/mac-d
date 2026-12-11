import AppKit
import XCTest
@testable import MacD

final class MacDTests: XCTestCase {

    private func syntheticMarkdown(lines: Int) -> String {
        var s = "---\ntitle: Perf Test\ntags: [a, b, c]\n---\n\n"
        for i in 0..<lines {
            switch i % 6 {
            case 0: s += "# Heading \(i) with **bold** and *italic*\n\n"
            case 1: s += "Paragraph \(i) with [[Wikilink \(i)]] and [link](https://example.com/\(i)) and `inline code`.\n\n"
            case 2: s += "- list item \(i) #tag\(i % 20)\n- another item with **strong** text\n\n"
            case 3: s += "```swift\nlet x = \(i)\nprint(x)\n```\n\n"
            case 4: s += "> [!note] Callout \(i)\n> body text line\n\n"
            default: s += "Plain text line \(i) lorem ipsum dolor sit amet consectetur adipiscing elit.\n\n"
            }
        }
        return s
    }
    func testFrontmatterParsing() {
        let text = """
        ---
        tags: a, b
        title: Hello
        ---
        
        Body here
        """
        let parsed = Note.parse(text)
        XCTAssertEqual(parsed.frontmatter.count, 2)
        XCTAssertEqual(parsed.frontmatter[0].key, "tags")
        XCTAssertEqual(parsed.frontmatter[0].value, "a, b")
        XCTAssertEqual(parsed.frontmatter[1].key, "title")
        XCTAssertEqual(parsed.frontmatter[1].value, "Hello")
        XCTAssertEqual(parsed.body, "Body here")
    }

    func testFrontmatterParsingWithoutClosingDelimiterReturnsOriginal() {
        let text = "---\ntitle: Hello\nBody"
        let parsed = Note.parse(text)
        XCTAssertTrue(parsed.frontmatter.isEmpty)
        XCTAssertEqual(parsed.body, text)
    }

    func testComputeTags() {
        let fm = [FrontmatterEntry(key: "tags", value: "one, two")]
        let tags = Note.computeTags(frontmatter: fm, body: "Some #three text #four/five")
        XCTAssertEqual(tags, ["four/five", "one", "three", "two"])
    }

    func testWikilinkTargets() {
        let targets = Note.wikilinkTargets(in: "Link to [[Page]] and [[Folder/Other|Alias]] and [[#skip]]? no, [[Heading#h]]")
        XCTAssertTrue(targets.contains("page"))
        XCTAssertTrue(targets.contains("folder/other"))
        XCTAssertTrue(targets.contains("heading"))
        XCTAssertFalse(targets.contains(""))
    }

    func testWikilinkMarkdownPreprocess() {
        let input = "See [[Note]] and `[[Code]]` and [[Note|Alias]]."
        let output = WikilinkMarkdown.preprocess(input)
        XCTAssertTrue(output.contains("[Note](macd-note://note?target=Note)"))
        XCTAssertTrue(output.contains("`[[Code]]`"))
        XCTAssertTrue(output.contains("[Alias](macd-note://note?target=Note)"))
    }

    func testWikilinkMarkdownSkipsFencedCode() {
        let input = """
        ```
        [[InsideFence]]
        ```
        [[Outside]]
        """
        let output = WikilinkMarkdown.preprocess(input)
        XCTAssertTrue(output.contains("[[InsideFence]]"))
        XCTAssertTrue(output.contains("[Outside](macd-note://note?target=Outside)"))
    }

    // MARK: - Reminder recurrence

    private var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }

    private func utcDate(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        utc.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testDailyReminderIsDueAfterItsTime() {
        let now = utcDate(2026, 12, 7, 10, 0)
        let reminder = Reminder(title: "Water", schedule: .daily, time: "09:00")
        XCTAssertTrue(reminder.isDue(at: now, calendar: utc))
        XCTAssertEqual(reminder.latestOccurrence(now: now, calendar: utc), utcDate(2026, 12, 7, 9, 0))
    }

    func testCompletedReminderIsNotDueAgainUntilTomorrow() {
        var reminder = Reminder(title: "Water", schedule: .daily, time: "09:00")
        reminder.lastCompleted = utcDate(2026, 12, 7, 10, 0)
        XCTAssertFalse(reminder.isDue(at: utcDate(2026, 12, 7, 11, 0), calendar: utc))
        XCTAssertTrue(reminder.isDue(at: utcDate(2026, 12, 8, 9, 30), calendar: utc))
    }

    func testCatchUpCompletesTheMissedOccurrenceNotTheNextOne() {
        var reminder = Reminder(title: "Water", schedule: .daily, time: "09:00")
        let now = utcDate(2026, 12, 7, 10, 0)
        reminder.advanceCatchingUp(now: now, calendar: utc)
        XCTAssertEqual(reminder.lastCompleted, utcDate(2026, 12, 7, 9, 0))
        XCTAssertEqual(reminder.nextDue(now: now, calendar: utc), utcDate(2026, 12, 8, 9, 0))
    }

    // MARK: - Instrumented performance measurements

    func testInstrumentParsePerformance() throws {
        let text = syntheticMarkdown(lines: 4000)
        let bytes = text.utf8.count
        let t0 = CFAbsoluteTimeGetCurrent()
        let parsed = Note.parse(text)
        let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        print("[perf-test][parse] lines~4000 bytes=\(bytes) bodyChars=\(parsed.body.count) frontmatter=\(parsed.frontmatter.count) time=\(ms)ms")
        XCTAssertFalse(parsed.body.isEmpty)
    }

    func testInstrumentPreprocessPerformance() throws {
        let text = syntheticMarkdown(lines: 4000)
        let bytes = text.utf8.count
        let t0 = CFAbsoluteTimeGetCurrent()
        let out = WikilinkMarkdown.preprocess(text)
        let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        print("[perf-test][preprocess] lines~4000 bytes=\(bytes) outChars=\(out.count) time=\(ms)ms")
        XCTAssertFalse(out.isEmpty)
    }

    @MainActor
    func testInstrumentHighlightPerformance() throws {
        let text = syntheticMarkdown(lines: 4000)
        let bytes = text.utf8.count
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        textView.isRichText = false
        textView.string = text
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        let t0 = CFAbsoluteTimeGetCurrent()
        MarkdownSyntaxHighlighter.apply(to: textView)
        let ms = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        print("[perf-test][highlight] lines~4000 bytes=\(bytes) chars=\(text.count) time=\(ms)ms")
        XCTAssertEqual(textView.string.count, text.count)
    }

    func testInstrumentFileReadParsePerformance() throws {
        let text = syntheticMarkdown(lines: 4000)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("macd-perf-\(UUID().uuidString).md")
        try text.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let t0 = CFAbsoluteTimeGetCurrent()
        let read = try String(contentsOf: url, encoding: .utf8)
        let readMs = Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        let p0 = CFAbsoluteTimeGetCurrent()
        let parsed = Note.parse(read)
        let parseMs = Int((CFAbsoluteTimeGetCurrent() - p0) * 1000)
        print("[perf-test][read+parse] lines~4000 bytes=\(read.utf8.count) read=\(readMs)ms parse=\(parseMs)ms bodyChars=\(parsed.body.count)")
        XCTAssertFalse(parsed.body.isEmpty)
    }
}
