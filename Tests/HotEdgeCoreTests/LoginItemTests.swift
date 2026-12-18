import XCTest

@testable import HotEdgeCore

final class LoginItemTests: XCTestCase {
    func testDeveloperBundleIdentifierIsRecognized() {
        XCTAssertTrue(LoginItem.isDeveloperBundle(identifier: "io.github.aakku106.xhotedge"))
        XCTAssertFalse(LoginItem.isDeveloperBundle(identifier: "io.github.aakku106.hotedge"))
        XCTAssertFalse(LoginItem.isDeveloperBundle(identifier: nil))
    }
}
