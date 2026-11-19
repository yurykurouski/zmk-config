import XCTest
@testable import KBStatusCore

final class DisplaySenderTests: XCTestCase {
    private var written: [[UInt8]] = []
    private var failuresLeft = 0

    private func makeSender() -> DisplaySender {
        DisplaySender { [unowned self] report in
            self.written.append(report)
            if self.failuresLeft > 0 {
                self.failuresLeft -= 1
                return false
            }
            return true
        }
    }

    private let base = DisplayInfo(volume: 40, language: "EN")

    func testFirstUpdateSendsOneStateReport() {
        makeSender().update(base)
        XCTAssertEqual(written.count, 1)
        XCTAssertEqual(written[0][0], 0x01)
    }

    func testIdenticalUpdateSendsNothing() {
        let sender = makeSender()
        sender.update(base)
        written = []
        sender.update(base)
        XCTAssertTrue(written.isEmpty)
    }

    func testAnyChangedFieldSendsOneStateReport() {
        let sender = makeSender()
        sender.update(base)

        var changed = base
        changed.volume = 41
        written = []
        sender.update(changed)
        XCTAssertEqual(written.count, 1)
        XCTAssertEqual(written[0][1], 41)

        changed.muted = true
        written = []
        sender.update(changed)
        XCTAssertEqual(written.count, 1)

        changed.language = "RU"
        written = []
        sender.update(changed)
        XCTAssertEqual(written.count, 1)
    }

    func testHeartbeatAlwaysSendsOneStateReport() {
        let sender = makeSender()
        sender.update(base)
        written = []
        sender.heartbeat()
        sender.heartbeat()
        XCTAssertEqual(written.count, 2)
    }

    func testResendAllSendsTheCurrentStateAgain() {
        let sender = makeSender()
        sender.update(base)
        written = []
        sender.resendAll()
        XCTAssertEqual(written.count, 1)
        XCTAssertEqual(written[0][1], 40)
    }

    func testNothingIsSentBeforeTheFirstUpdate() {
        let sender = makeSender()
        sender.heartbeat()
        sender.resendAll()
        XCTAssertTrue(written.isEmpty)
    }

    func testFailedWriteIsRetriedOnTheNextUpdate() {
        failuresLeft = 1
        let sender = makeSender()
        sender.update(base)
        written = []
        sender.update(base)
        XCTAssertEqual(written.count, 1)
    }
}
