import XCTest
@testable import KBStatusCore

final class ConnectionStatusTests: XCTestCase {
    func testMissingDongleNeedsAttention() {
        let status = ConnectionStatus(errorMessage: nil, attached: false, hasReport: false)
        XCTAssertEqual(status, .disconnected)
        XCTAssertTrue(status.needsAttention)
    }

    func testErrorWinsOverEverythingElse() {
        let status = ConnectionStatus(errorMessage: "no access", attached: true, hasReport: true)
        XCTAssertEqual(status, .blocked("no access"))
        XCTAssertTrue(status.needsAttention)
    }

    func testAttachedDongleIsWaitingUntilTheFirstReport() {
        let waiting = ConnectionStatus(errorMessage: nil, attached: true, hasReport: false)
        XCTAssertEqual(waiting, .waiting)
        XCTAssertFalse(waiting.needsAttention)

        let connected = ConnectionStatus(errorMessage: nil, attached: true, hasReport: true)
        XCTAssertEqual(connected, .connected)
        XCTAssertFalse(connected.needsAttention)
    }
}
