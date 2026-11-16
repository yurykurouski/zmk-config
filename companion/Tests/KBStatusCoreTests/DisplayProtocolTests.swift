import XCTest
@testable import KBStatusCore

final class DisplayProtocolTests: XCTestCase {
    func testStateReportLayout() {
        let info = DisplayInfo(volume: 60, muted: true, volumeAvailable: true, playing: false, trackValid: true, language: "EN")
        let report = DisplayProtocol.stateReport(info)

        XCTAssertEqual(report.count, 32)
        XCTAssertEqual(report[0], 0x01)
        XCTAssertEqual(report[1], 60)
        XCTAssertEqual(report[2], 0b1011)
        XCTAssertEqual(Array(report[3...5]), Array("EN ".utf8))
        XCTAssertTrue(report[6...].allSatisfy { $0 == 0 })
    }

    func testVolumeIsClampedAndLanguagePadded() {
        XCTAssertEqual(DisplayProtocol.stateReport(DisplayInfo(volume: 150))[1], 100)
        XCTAssertEqual(DisplayProtocol.stateReport(DisplayInfo(volume: -5))[1], 0)
        XCTAssertEqual(Array(DisplayProtocol.stateReport(DisplayInfo(language: "RUS9"))[3...5]), Array("RUS".utf8))
        XCTAssertEqual(Array(DisplayProtocol.stateReport(DisplayInfo(language: ""))[3...5]), Array("   ".utf8))
    }

    func testShortTextIsOneChunk() {
        let reports = DisplayProtocol.textReports(field: .title, text: "Hello")
        XCTAssertEqual(reports.count, 1)
        XCTAssertEqual(reports[0].count, 32)
        XCTAssertEqual(Array(reports[0][0..<10]), [0x02, 1, 5, 0, 5] + Array("Hello".utf8))
    }

    func testChunkBoundaries() {
        for (length, expectedChunks) in [(27, 1), (28, 2), (54, 2), (64, 3)] {
            let text = String((0..<length).map { Character(UnicodeScalar(UInt8(0x41 + $0 % 26))) })
            let reports = DisplayProtocol.textReports(field: .artist, text: text)

            XCTAssertEqual(reports.count, expectedChunks, "length \(length)")
            var assembled: [UInt8] = []
            for report in reports {
                XCTAssertEqual(report.count, 32)
                XCTAssertEqual(report[0], 0x02)
                XCTAssertEqual(report[1], 0)
                XCTAssertEqual(Int(report[2]), length, "total byte")
                XCTAssertEqual(Int(report[3]), assembled.count, "offset")
                XCTAssertLessThanOrEqual(Int(report[4]), 27)
                assembled += report[5..<(5 + Int(report[4]))]
            }
            XCTAssertEqual(String(decoding: assembled, as: UTF8.self), text)
        }
    }

    func testTextOver64IsTruncated() {
        let reports = DisplayProtocol.textReports(field: .title, text: String(repeating: "x", count: 100))
        XCTAssertTrue(reports.allSatisfy { $0[2] == 64 })
        XCTAssertEqual(reports.map { Int($0[4]) }.reduce(0, +), 64)
    }

    func testEmptyTextClearsField() {
        let reports = DisplayProtocol.textReports(field: .artist, text: "")
        XCTAssertEqual(reports.count, 1)
        XCTAssertEqual(Array(reports[0][0..<5]), [0x02, 0, 0, 0, 0])
    }

    func testNonASCIIIsTransliteratedBeforeEncoding() {
        let reports = DisplayProtocol.textReports(field: .title, text: "Привет")
        XCTAssertEqual(reports.count, 1)
        XCTAssertEqual(reports[0][2], 6)
        XCTAssertEqual(String(decoding: reports[0][5..<11], as: UTF8.self), "Privet")
    }

    func testTruncationHappensAfterTransliteration() {
        // 20 Cyrillic letters "Щ" become 80 ASCII characters, which must then be cut to 64.
        let reports = DisplayProtocol.textReports(field: .title, text: String(repeating: "Щ", count: 20))
        XCTAssertTrue(reports.allSatisfy { $0[2] == 64 })
    }
}
