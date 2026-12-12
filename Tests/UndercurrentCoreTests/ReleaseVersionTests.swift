import XCTest
@testable import UndercurrentCore

final class ReleaseVersionTests: XCTestCase {
    func testNumericVersionsAndTagNormalization() throws {
        XCTAssertEqual(ReleaseVersion("1.0"), ReleaseVersion("v1.0.0"))
        XCTAssertTrue(try XCTUnwrap(ReleaseVersion("1.0.1")) > XCTUnwrap(ReleaseVersion("1.0")))
        XCTAssertTrue(try XCTUnwrap(ReleaseVersion("1.10")) > XCTUnwrap(ReleaseVersion("1.9.9")))
        XCTAssertTrue(try XCTUnwrap(ReleaseVersion("2.0")) > XCTUnwrap(ReleaseVersion("1.99.99")))
    }
    func testInvalidOrPrereleaseVersionsAreNotStableUpdates() {
        for value in ["", "1", "1..0", "1.0.0.1", "1.1-beta.1", "-1.0", "1.０", "https://example.com", String(repeating: "9", count: 100) + ".0"] {
            XCTAssertNil(ReleaseVersion(value), value)
        }
    }
}
