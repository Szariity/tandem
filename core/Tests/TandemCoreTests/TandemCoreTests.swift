import XCTest
@testable import TandemCore

final class TandemCoreTests: XCTestCase {
    func testVersionIsPresent() {
        XCTAssertFalse(TandemCore.version.isEmpty)
    }
}
