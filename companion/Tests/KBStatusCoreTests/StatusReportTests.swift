import XCTest
@testable import KBStatusCore

final class StatusReportTests: XCTestCase {
    private func report(_ prefix: [UInt8]) -> [UInt8] {
        prefix + [UInt8](repeating: 0, count: RawHID.reportSize - prefix.count)
    }

    func testDecodesFields() throws {
        // layers 0 and 3 active (mask 0b1001), highest 3, dongle 100%, p0 87%, p1 unknown, 42 wpm
        let decoded = try XCTUnwrap(StatusReport(bytes: report([1, 3, 0b1001, 0, 0, 0, 100, 87, 0xFF, 42])))
        XCTAssertEqual(decoded.highestLayer, 3)
        XCTAssertEqual(decoded.activeLayers, [0, 3])
        XCTAssertEqual(decoded.dongleBattery, 100)
        XCTAssertEqual(decoded.peripheralBatteries, [87, nil])
        XCTAssertEqual(decoded.wpm, 42)
    }

    func testMaskIsLittleEndianAcrossFourBytes() throws {
        // bit 0 of byte 2 -> layer 0; bit 1 of byte 3 -> layer 9; bit 7 of byte 5 -> layer 31
        let decoded = try XCTUnwrap(StatusReport(bytes: report([1, 31, 0b01, 0b10, 0, 0b1000_0000, 0xFF, 0xFF, 0xFF, 0])))
        XCTAssertEqual(decoded.activeLayers, [0, 9, 31])
        XCTAssertNil(decoded.dongleBattery)
    }

    func testSlotsMapToLeftAndRight() throws {
        let decoded = try XCTUnwrap(StatusReport(bytes: report([1, 0, 1, 0, 0, 0, 100, 53, 76, 0])))
        XCTAssertEqual(decoded.leftBattery, 53)
        XCTAssertEqual(decoded.rightBattery, 76)
        XCTAssertEqual(decoded.description, "layer 0 [active: 0]  dongle=100% L=53% R=76%  wpm=0")
    }

    func testRejectsUnknownVersion() {
        XCTAssertNil(StatusReport(bytes: report([2, 0, 1, 0, 0, 0, 0, 0, 0, 0])))
    }

    func testRejectsShortReport() {
        XCTAssertNil(StatusReport(bytes: [1, 0, 1]))
    }
}

final class LayerNamesTests: XCTestCase {
    func testDefaultsFollowKeymapOrder() {
        let names = LayerNames()
        XCTAssertEqual(names.name(for: 0), "Default")
        XCTAssertEqual(names.name(for: 2), "Lower")
    }

    func testOutOfRangeFallsBack() {
        XCTAssertEqual(LayerNames().name(for: 20), "Layer 20")
    }

    func testCustomJSONOverridesDefaults() {
        let names = LayerNames(json: Data(#"["Base","Nav"]"#.utf8))
        XCTAssertEqual(names.name(for: 1), "Nav")
        XCTAssertEqual(names.name(for: 2), "Layer 2")
    }

    func testBadOrMissingJSONUsesDefaults() {
        XCTAssertEqual(LayerNames(json: Data("nope".utf8)), LayerNames())
        XCTAssertEqual(LayerNames(json: nil), LayerNames())
    }
}

final class LowBatteryTrackerTests: XCTestCase {
    func testAlertsOnceWhenCrossingThreshold() {
        var tracker = LowBatteryTracker(threshold: 20, rearmAbove: 30)
        XCTAssertTrue(tracker.update(left: 50, right: 80).isEmpty)
        XCTAssertEqual(tracker.update(left: 20, right: 80).map(\.half), [.left])
        XCTAssertTrue(tracker.update(left: 18, right: 80).isEmpty)
    }

    func testRearmsOnlyAfterRecovery() {
        var tracker = LowBatteryTracker(threshold: 20, rearmAbove: 30)
        _ = tracker.update(left: 15, right: nil)
        XCTAssertTrue(tracker.update(left: 25, right: nil).isEmpty)   // between: stays disarmed
        XCTAssertTrue(tracker.update(left: 19, right: nil).isEmpty)   // still disarmed
        _ = tracker.update(left: 35, right: nil)                      // recovered
        XCTAssertEqual(tracker.update(left: 19, right: nil).map(\.half), [.left])
    }

    func testHalvesAreIndependentAndUnknownIgnored() {
        var tracker = LowBatteryTracker()
        XCTAssertEqual(tracker.update(left: nil, right: 10).map(\.half), [.right])
        XCTAssertEqual(tracker.update(left: 5, right: 10).map(\.half), [.left])
        XCTAssertFalse(tracker.isLow(nil))
    }
}
