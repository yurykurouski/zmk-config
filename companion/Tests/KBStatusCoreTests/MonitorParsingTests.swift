import XCTest
@testable import KBStatusCore

final class LanguageCodeTests: XCTestCase {
    func testTakesFirstLanguageUppercased() {
        XCTAssertEqual(LanguageCode.code(from: ["en"], previous: ""), "EN")
        XCTAssertEqual(LanguageCode.code(from: ["ru", "en"], previous: ""), "RU")
    }

    func testRegionAndScriptSuffixesAreDropped() {
        XCTAssertEqual(LanguageCode.code(from: ["zh-Hans"], previous: ""), "ZH")
        XCTAssertEqual(LanguageCode.code(from: ["eng-US"], previous: ""), "ENG")
    }

    func testSourcesWithoutLanguageKeepThePreviousCode() {
        XCTAssertEqual(LanguageCode.code(from: nil, previous: "RU"), "RU")
        XCTAssertEqual(LanguageCode.code(from: [], previous: "RU"), "RU")
    }

    func testLongCodesAreCutToThreeLetters() {
        XCTAssertEqual(LanguageCode.code(from: ["abcdef"], previous: ""), "ABC")
    }
}
