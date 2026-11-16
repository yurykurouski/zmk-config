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

final class SpotifyTrackTests: XCTestCase {
    func testPlayingTrack() throws {
        let track = try XCTUnwrap(SpotifyTrack(userInfo: ["Name": "Get Lucky", "Artist": "Daft Punk", "Player State": "Playing"]))
        XCTAssertEqual(track, SpotifyTrack(artist: "Daft Punk", title: "Get Lucky", playing: true))
    }

    func testPausedKeepsTextButIsNotPlaying() throws {
        let track = try XCTUnwrap(SpotifyTrack(userInfo: ["Name": "Get Lucky", "Artist": "Daft Punk", "Player State": "Paused"]))
        XCTAssertEqual(track.title, "Get Lucky")
        XCTAssertFalse(track.playing)
    }

    func testMissingArtistOrNameIsRejected() {
        XCTAssertNil(SpotifyTrack(userInfo: ["Name": "Get Lucky", "Player State": "Playing"]))
        XCTAssertNil(SpotifyTrack(userInfo: ["Artist": "Daft Punk", "Player State": "Playing"]))
        XCTAssertNil(SpotifyTrack(userInfo: [:]))
    }

    func testStoppedYieldsAnEmptyNotPlayingTrack() throws {
        let track = try XCTUnwrap(SpotifyTrack(userInfo: ["Player State": "Stopped"]))
        XCTAssertEqual(track, SpotifyTrack(artist: "", title: "", playing: false))
    }
}
