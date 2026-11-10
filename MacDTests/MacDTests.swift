import XCTest
@testable import MacD

final class MacDTests: XCTestCase {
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
}
