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

    private let base = DisplayInfo(volume: 40, trackValid: true, language: "EN", artist: "Daft Punk", title: "Get Lucky")

    private func isState(_ report: [UInt8]) -> Bool { report[0] == 0x01 }
    private func isText(_ report: [UInt8], field: UInt8) -> Bool { report[0] == 0x02 && report[1] == field }

    func testFirstUpdateSendsStateThenBothTexts() {
        makeSender().update(base)
        XCTAssertEqual(written.count, 3)
        XCTAssertTrue(isState(written[0]))
        XCTAssertTrue(isText(written[1], field: 0))
        XCTAssertTrue(isText(written[2], field: 1))
    }

    func testIdenticalUpdateSendsNothing() {
        let sender = makeSender()
        sender.update(base)
        written = []
        sender.update(base)
        XCTAssertTrue(written.isEmpty)
    }

    func testChangingOnlyVolumeSendsOneStateReport() {
        let sender = makeSender()
        sender.update(base)
        written = []
        var changed = base
        changed.volume = 41
        sender.update(changed)
        XCTAssertEqual(written.count, 1)
        XCTAssertTrue(isState(written[0]))
        XCTAssertEqual(written[0][1], 41)
    }

    func testChangingOnlyTitleSendsOnlyTitleChunks() {
        let sender = makeSender()
        sender.update(base)
        written = []
        var changed = base
        changed.title = "Instant Crush"
        sender.update(changed)
        XCTAssertFalse(written.isEmpty)
        XCTAssertTrue(written.allSatisfy { isText($0, field: 1) })
    }

    func testHeartbeatSendsOneStateReportAndNoText() {
        let sender = makeSender()
        sender.update(base)
        written = []
        sender.heartbeat()
        XCTAssertEqual(written.count, 1)
        XCTAssertTrue(isState(written[0]))
    }

    func testResendAllSendsStateAndBothFields() {
        let sender = makeSender()
        sender.update(base)
        written = []
        sender.resendAll()
        XCTAssertEqual(written.count, 3)
        XCTAssertTrue(isState(written[0]))
        XCTAssertTrue(isText(written[1], field: 0))
        XCTAssertTrue(isText(written[2], field: 1))
    }

    func testNothingIsSentBeforeTheFirstUpdate() {
        let sender = makeSender()
        sender.heartbeat()
        sender.resendAll()
        XCTAssertTrue(written.isEmpty)
    }

    func testFailedWriteIsRetriedOnTheNextUpdate() {
        failuresLeft = 1 // the state report fails, the text reports succeed
        let sender = makeSender()
        sender.update(base)
        written = []
        sender.update(base)
        XCTAssertEqual(written.count, 1)
        XCTAssertTrue(isState(written[0]))
    }

    func testPartiallyFailedTextIsResentWhole() {
        // A 64-char title needs 3 chunks. The second chunk fails once; the retry must start over
        // from offset 0 and send all three, because the dongle drops partial text.
        var info = base
        info.title = String(repeating: "x", count: 64)
        var failedOnce = false
        let sender = DisplaySender { [unowned self] report in
            self.written.append(report)
            if report[0] == 0x02, report[1] == 1, report[3] == 27, !failedOnce {
                failedOnce = true
                return false
            }
            return true
        }
        sender.update(info)
        written = []
        sender.update(info)
        let retried = written.filter { isText($0, field: 1) }
        XCTAssertEqual(retried.map { Int($0[3]) }, [0, 27, 54])
        XCTAssertFalse(written.contains { isState($0) }, "state was already delivered")
    }

    func testHeartbeatRetriesTextThatFailedEarlier() {
        var failedOnce = false
        let sender = DisplaySender { [unowned self] report in
            self.written.append(report)
            if report[0] == 0x02, report[1] == 0, !failedOnce {
                failedOnce = true
                return false
            }
            return true
        }
        sender.update(base)
        written = []
        sender.heartbeat()
        XCTAssertEqual(written.filter { isState($0) }.count, 1)
        XCTAssertEqual(written.filter { isText($0, field: 0) }.count, 1, "the failed artist text is retried")
        XCTAssertEqual(written.filter { isText($0, field: 1) }.count, 0, "the delivered title is not resent")
    }

    func testHeartbeatRefreshesBothTextFieldsPeriodically() {
        let sender = makeSender()
        sender.update(base)
        for _ in 1..<DisplaySender.textRefreshInterval {
            written = []
            sender.heartbeat()
            XCTAssertEqual(written.count, 1, "only a state report between refreshes")
        }
        written = []
        sender.heartbeat()
        XCTAssertEqual(written.filter { isState($0) }.count, 1)
        XCTAssertEqual(written.filter { isText($0, field: 0) }.count, 1)
        XCTAssertEqual(written.filter { isText($0, field: 1) }.count, 1)

        written = []
        sender.heartbeat()
        XCTAssertEqual(written.count, 1, "the cycle starts over")
    }
}
