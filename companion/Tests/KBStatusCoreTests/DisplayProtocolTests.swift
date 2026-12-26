import XCTest
@testable import KBStatusCore

final class DisplayProtocolTests: XCTestCase {
    func testStateReportLayout() {
        let info = DisplayInfo(volume: 60, muted: true, volumeAvailable: true, language: "EN")
        let report = DisplayProtocol.stateReport(info)

        XCTAssertEqual(report.count, 32)
        XCTAssertEqual(report[0], 0x01)
        XCTAssertEqual(report[1], 60)
        XCTAssertEqual(report[2], 0b0011)
        XCTAssertEqual(Array(report[3...5]), Array("EN ".utf8))
        XCTAssertTrue(report[6...].allSatisfy { $0 == 0 })
    }

    func testFlagsReflectMuteAndVolumeAvailability() {
        XCTAssertEqual(DisplayProtocol.stateReport(DisplayInfo(muted: false, volumeAvailable: true))[2], 0b0010)
        XCTAssertEqual(DisplayProtocol.stateReport(DisplayInfo(muted: false, volumeAvailable: false))[2], 0b0000)
        XCTAssertEqual(DisplayProtocol.stateReport(DisplayInfo(muted: true, volumeAvailable: false))[2], 0b0001)
    }

    func testVolumeIsClampedAndLanguagePadded() {
        XCTAssertEqual(DisplayProtocol.stateReport(DisplayInfo(volume: 150))[1], 100)
        XCTAssertEqual(DisplayProtocol.stateReport(DisplayInfo(volume: -5))[1], 0)
        XCTAssertEqual(Array(DisplayProtocol.stateReport(DisplayInfo(language: "RUS9"))[3...5]), Array("RUS".utf8))
        XCTAssertEqual(Array(DisplayProtocol.stateReport(DisplayInfo(language: ""))[3...5]), Array("   ".utf8))
    }
}
