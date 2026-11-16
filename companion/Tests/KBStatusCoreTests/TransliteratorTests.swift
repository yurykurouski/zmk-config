import XCTest
@testable import KBStatusCore

final class TransliteratorTests: XCTestCase {
    func testCyrillicIsTransliterated() {
        XCTAssertEqual(Transliterator.ascii("Привет"), "Privet")
        XCTAssertEqual(Transliterator.ascii("Щука"), "Shchuka")
        XCTAssertEqual(Transliterator.ascii("Ёж"), "Yozh")
    }

    func testBelarusianAndUkrainianLettersAreTransliterated() {
        XCTAssertEqual(Transliterator.ascii("Ляпіс Трубяцкой"), "Lyapis Trubyatskoy")
        XCTAssertEqual(Transliterator.ascii("Обійми"), "Obiymi")
        XCTAssertEqual(Transliterator.ascii("ўсё"), "usyo")
        XCTAssertEqual(Transliterator.ascii("Їжак Ґава Єва"), "Yizhak Gava Yeva")
    }

    func testDiacriticsAreStripped() {
        XCTAssertEqual(Transliterator.ascii("Café Münster"), "Cafe Munster")
    }

    func testTypographicPunctuationIsFolded() {
        XCTAssertEqual(Transliterator.ascii("It’s “fine” – ok"), "It's \"fine\" - ok")
        XCTAssertEqual(Transliterator.ascii("Wait…"), "Wait...")
    }

    func testUnsupportedCharactersBecomeOneQuestionMarkEach() {
        XCTAssertEqual(Transliterator.ascii("日本"), "??")
        XCTAssertEqual(Transliterator.ascii("🎵"), "?")
    }

    func testControlCharactersBecomeSpaces() {
        XCTAssertEqual(Transliterator.ascii("a\tb\nc"), "a b c")
    }

    func testEmptyAndPlainASCIIAreUnchanged() {
        XCTAssertEqual(Transliterator.ascii(""), "")
        XCTAssertEqual(Transliterator.ascii("Daft Punk - Get Lucky (feat. X)"), "Daft Punk - Get Lucky (feat. X)")
    }

    func testOutputIsAlwaysPrintableASCII() {
        let output = Transliterator.ascii("Привет, мир! 日本 🎵 Ünïcödé “quoted” – tab\t")
        XCTAssertTrue(output.utf8.allSatisfy { (0x20...0x7E).contains($0) }, output)
    }
}
