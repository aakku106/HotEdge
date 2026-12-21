import XCTest
@testable import HotEdgeCore

final class AppleScriptRunnerTests: XCTestCase {
    func testRunReadsLargeStdoutWithoutBlocking() throws {
        let output = AppleScriptRunner.run(#"do shell script "yes x | head -c 200000""#)
        let text = try XCTUnwrap(output)
        XCTAssertGreaterThan(text.utf8.count, 100_000)
        XCTAssertTrue(text.hasPrefix("x"))
    }

    func testRunDiscardsLargeStderrAndReportsFailure() {
        // Force more than a pipe buffer onto stderr and exit non-zero; an
        // unread stderr pipe would block the child while we wait for exit.
        let source = #"do shell script "yes x | head -c 200000 >&2; exit 1""#
        XCTAssertNil(AppleScriptRunner.run(source))
    }

    func testRunReturnsNilForInvalidScript() {
        XCTAssertNil(AppleScriptRunner.run("this is not valid applescript ((("))
    }
}
