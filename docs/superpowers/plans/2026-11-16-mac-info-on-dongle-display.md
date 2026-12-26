# Mac Info on Dongle Display Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show the Mac's Spotify track (artist, title), output volume/mute and keyboard-layout language on the dongle's OLED, in an info panel that replaces the bongo cat.

**Architecture:** The Mac menu-bar app (`companion/`) sends two kinds of 32-byte Raw HID output reports to the dongle: a state report (volume, flags, language) and chunked ASCII text (artist, title). A new firmware module `src/mac_info/` copies each received report into a queue, parses it on the display work queue, and draws a panel on `lv_layer_top()` on top of the existing `zmk-dongle-display` screen (cat disabled by config). A freshness timer hides the panel when the Mac stops sending.

**Tech Stack:** Swift 5.9 / SwiftPM (IOKit HID, CoreAudio, Carbon TIS, XCTest) for `companion/`; C / Zephyr / ZMK (`main`, Zephyr 4.1) / LVGL 9 for the dongle firmware; `zmk-raw-hid` module as transport.

**Spec:** `docs/superpowers/specs/2026-11-16-mac-info-on-dongle-display-design.md` (read it first; the protocol tables there are authoritative).

## Global Constraints

- Mac→dongle report is exactly 32 bytes (`CONFIG_RAW_HID_REPORT_SIZE`), report ID 0, unused bytes zero. Byte 0 type: `0x00` state request (existing, unchanged), `0x01` info state, `0x02` text chunk.
- `0x01` layout: [1] volume 0–100; [2] flags bit0 muted, bit1 volume available, bit2 playing, bit3 track valid; [3–5] language, 3 ASCII bytes space padded.
- `0x02` layout: [1] field (0 artist, 1 title); [2] total length 0–64 (0 clears); [3] offset; [4] n ≤ 27; [5…] n bytes in 0x20–0x7E. Sender truncates to 64 chars; offset-0 chunk resets assembly; a chunk that does not continue the assembly is dropped; commit when offset + n == total.
- Timing: sender heartbeat (`0x01`) every 5 s; dongle hides the panel after 15 s without a `0x01`.
- `hid_status.c` must reply to a received report only when byte 0 is `0x00`.
- The receive listener runs in the USB thread with a buffer valid only during the callback: copy out immediately, never block, no LVGL calls. Parsing and drawing happen on `zmk_display_work_q()`.
- The display font is ASCII-only: Mac side transliterates (Cyrillic → Latin) before encoding.
- Bongo cat off via `CONFIG_ZMK_DONGLE_DISPLAY_BONGO_CAT=n` in `config/sofle_dongle.conf`; `build.yaml` unchanged.
- No new macOS permissions beyond Input Monitoring, plus Automation for Spotify only if the notification spike (Task 5) fails.
- Swift package: tools 5.9, macOS 13+, tests in `companion/Tests/KBStatusCoreTests`. Pure logic goes in `KBStatusCore` (no IOKit/AppKit).
- Never stage unrelated files: every commit step lists explicit paths (the working tree has other uncommitted work).
- Firmware verification build: Docker image `zmkfirmware/zmk-build-arm:stable`; repo module files must be copied to a separate directory and passed as `-DZMK_EXTRA_MODULES` (local `./local_build.sh` is broken for this layout); `west update` moves tracked gitlinks under `modules/` and `zmk`, which must be restored afterwards (Task 4 scripts this).

## Review Focus

1. A title/artist in Cyrillic, with emoji, curly quotes or CJK → readable ASCII or `?`, never empty or garbage (Task 2).
2. Text of exactly 27, 28, 54, 64 and 65+ characters → correct chunk boundaries, committed whole, never partially (Tasks 1, 4).
3. A dropped or out-of-order chunk → no partial text committed; the next full send recovers (Task 4).
4. Mac app starts before the dongle or Spotify, or the dongle is replugged → everything is resent and the panel fills in (Tasks 7, 8).
5. Output device with no volume control, muted output, Spotify paused or quit → "n/a", distinct mute display, paused keeps text, quit clears it (Tasks 6, 7).
6. Language source without a language (emoji picker) or `zh-Hans` → keeps last code / `ZH` (Task 7).

---

## File structure

| File | Responsibility |
|---|---|
| `companion/Sources/KBStatusCore/Transliterator.swift` | text → printable ASCII |
| `companion/Sources/KBStatusCore/DisplayProtocol.swift` | `DisplayInfo`, `TextField`, report encoding |
| `companion/Sources/KBStatusCore/DisplaySender.swift` | change/heartbeat/resend logic over an injected `write` |
| `companion/Sources/KBStatusCore/LanguageCode.swift`, `SpotifyTrack.swift` | pure parsing helpers for the monitors |
| `companion/Sources/KBStatusHID/RawHIDReader.swift` (modify) | public `write(_:)` |
| `companion/Sources/KBStatusHID/Monitors/*.swift` | Language, Volume, Spotify system monitors |
| `companion/Sources/kbstatus/main.swift` (modify) | `show` subcommand |
| `companion/Scripts/spotify-probe.swift` | one-off notification probe |
| `src/mac_info/mac_info_proto.{h,c}` | pure C protocol parser/assembler |
| `tests/firmware/test_mac_info_proto.c` | host-side tests for the parser |
| `src/mac_info/mac_info.c` | HID listener, queue, state ownership, freshness timer |
| `src/mac_info/mac_info_panel.{h,c}`, `mac_info_layout.h` | LVGL panel and layout constants |
| `src/hid_status/hid_status.c` (modify) | request only on type `0x00` |
| `scripts/build-dongle.sh` | repeatable Docker firmware build + gitlink restore |

---

### Task 1: Report encoding (Swift, pure)

**Files:**
- Create: `companion/Sources/KBStatusCore/DisplayProtocol.swift`
- Test: `companion/Tests/KBStatusCoreTests/DisplayProtocolTests.swift`

**Interfaces:**
- Consumes: `Transliterator.ascii(_:)` from Task 2 (until Task 2 lands, use an identity stub in the same file that Task 2 replaces; do not duplicate the type).
- Produces:
  - `public struct DisplayInfo: Equatable { var volume: Int; var muted: Bool; var volumeAvailable: Bool; var playing: Bool; var trackValid: Bool; var language: String; var artist: String; var title: String; public init(volume:muted:volumeAvailable:playing:trackValid:language:artist:title:) }` with defaults `volume: 0, muted: false, volumeAvailable: true, playing: false, trackValid: false, language: "", artist: "", title: ""`.
  - `public enum TextField: UInt8 { case artist = 0, title = 1 }`
  - `public enum DisplayProtocol { static let reportSize = 32; static let maxTextLength = 64; static let maxChunk = 27; static func stateReport(_ info: DisplayInfo) -> [UInt8]; static func textReports(field: TextField, text: String) -> [[UInt8]] }`

- [ ] **Step 1: Write failing tests** (names and assertions):
  - `testStateReportLayout`: `DisplayInfo(volume: 60, muted: true, volumeAvailable: true, playing: false, trackValid: true, language: "EN")` → 32 bytes, `[0]==0x01`, `[1]==60`, `[2]==0b1011`, `[3...5]==Array("EN ".utf8)`, rest zero.
  - `testVolumeIsClampedAndLanguagePadded`: volume 150 → `100`; volume -5 → `0`; language `"RUS9"` → first 3 ASCII letters kept (`"RUS"`), empty language → three spaces.
  - `testShortTextIsOneChunk`: `textReports(.title, "Hello")` → one report: `[0x02, 1, 5, 0, 5] + "Hello"`.
  - `testChunkBoundaries`: lengths 27, 28, 54, 64 produce 1, 2, 2, 3 chunks; each chunk's `n ≤ 27`, offsets are cumulative, total byte `[2]` equals the (truncated) length on every chunk, concatenated payload equals the text.
  - `testTextOver64IsTruncated`: 100-char text → total 64.
  - `testEmptyTextClearsField`: `textReports(.artist, "")` → exactly one report `[0x02, 0, 0, 0, 0, …]`.
  - `testNonASCIIIsTransliteratedBeforeEncoding`: `"Привет"` payload is `"Privet"` (needs Task 2; mark `XCTSkip` until then if executed out of order).
- [ ] **Step 2: Run** `cd companion && swift test --filter DisplayProtocolTests` → fails (types undefined).
- [ ] **Step 3: Implement** the interface above in `DisplayProtocol.swift`. Every report is built as a zero-filled 32-byte array. Truncate after transliteration.
- [ ] **Step 4: Run** the same command → all pass.
- [ ] **Step 5: Commit** `git add companion/Sources/KBStatusCore/DisplayProtocol.swift companion/Tests/KBStatusCoreTests/DisplayProtocolTests.swift && git commit -m "feat: encode Mac-to-dongle display reports"`

### Task 2: Transliterator (Swift, pure)

**Files:**
- Create: `companion/Sources/KBStatusCore/Transliterator.swift`
- Test: `companion/Tests/KBStatusCoreTests/TransliteratorTests.swift`

**Interfaces:**
- Produces: `public enum Transliterator { public static func ascii(_ text: String) -> String }`. Output contains only 0x20–0x7E.

- [ ] **Step 1: Write failing tests**: `"Привет"`→`"Privet"`; `"Щука"`→`"Shchuka"`; `"Ёж"`→`"Yozh"`; `"Café Münster"`→`"Cafe Munster"`; curly punctuation `"It’s “fine” – ok"`→`"It's \"fine\" - ok"`; CJK `"日本"` and an emoji `"🎵"` each become one `?` per character; control characters (tab, newline) become a space; empty stays empty; plain ASCII is unchanged.
- [ ] **Step 2: Run** `swift test --filter TransliteratorTests` → fails.
- [ ] **Step 3: Implement** `ascii(_:)`: Cyrillic via a fixed lower/upper-case table (Ж Zh, Х Kh, Ц Ts, Ч Ch, Ш Sh, Щ Shch, Ю Yu, Я Ya, Ё Yo, Ъ/Ь dropped, Й/Ы Y, Э E); then punctuation folding (’‘→`'`, “”→`"`, –—→`-`, …→`...`); then diacritic stripping with `decomposedStringWithCanonicalMapping` and removal of combining marks; anything still outside 0x20–0x7E becomes `?` (one per `Character`).
- [ ] **Step 4: Run** → pass; also rerun `DisplayProtocolTests` (replaces the identity stub from Task 1; remove the stub).
- [ ] **Step 5: Commit** the two new files plus `DisplayProtocol.swift` if the stub was removed: message `feat: transliterate track text to ASCII`.

### Task 3: Host write + `kbstatus show` (spike tool)

**Files:**
- Modify: `companion/Sources/KBStatusHID/RawHIDReader.swift`, `companion/Sources/kbstatus/main.swift`

**Interfaces:**
- Consumes: `DisplayProtocol`, `DisplayInfo`, `TextField` (Task 1).
- Produces: `RawHIDReader.write(_ report: [UInt8]) -> Bool` — writes one output report (ID 0) to every attached device, returns false if none attached or any write fails; must be called on the main thread.

- [ ] **Step 1:** Add `write(_:)` to `RawHIDReader`, reusing the `IOHIDDeviceSetReport` call currently inside `attached` (extract it; the attach-time state request must keep working). Track attached `IOHIDDevice` references to write to.
- [ ] **Step 2:** In `main.swift`, add `kbstatus show --artist A --title T --volume N [--mute] [--lang XX] [--playing] [--burst N]`: waits up to 3 s for the device to attach, writes the state report then the artist and title text reports back to back, `--burst N` repeats the whole sequence N times with no delay, then exits 0 (exit 1 with a message if no device). Without `show`, behaviour is unchanged (existing reader mode).
- [ ] **Step 3: Verify** `cd companion && swift build 2>&1 | tail -3` ends with `Build complete`; with the dongle unplugged, `swift run kbstatus show --volume 50` prints "no device" and exits 1; with the dongle plugged in, `swift run kbstatus` (reader mode) still prints status reports, confirming the refactored attach-time request works.
- [ ] **Step 4: Commit** `git add companion/Sources/KBStatusHID/RawHIDReader.swift companion/Sources/kbstatus/main.swift` — `feat: write reports to the dongle and add kbstatus show`.

### Task 4: Firmware receive path (pure parser, queue, request fix, build script)

**Files:**
- Create: `src/mac_info/mac_info_proto.h`, `src/mac_info/mac_info_proto.c`, `src/mac_info/mac_info.c`, `tests/firmware/test_mac_info_proto.c`, `scripts/build-dongle.sh`
- Modify: `src/hid_status/hid_status.c`, `CMakeLists.txt`

**Interfaces:**
- Produces (parser, no Zephyr includes so it compiles on the host):
  - `struct mac_info_state { uint8_t volume; bool muted, volume_available, playing, track_valid; char language[4]; char artist[65]; char title[65]; /* plus private assembly scratch */ };`
  - `enum mac_info_result { MAC_INFO_IGNORED, MAC_INFO_STATE_UPDATED, MAC_INFO_TEXT_UPDATED };`
  - `enum mac_info_result mac_info_proto_feed(struct mac_info_state *st, const uint8_t *report, size_t len);` — only a report with `len >= 5` (text) / `len >= 6` (state) is considered; bytes outside 0x20–0x7E in text become `?`; a text total > 64 is ignored.
- Produces (firmware): `mac_info.c` exposes `const struct mac_info_state *mac_info_get(void); int64_t mac_info_last_state_ms(void);` and a hook `void mac_info_changed(void)` (weak no-op, overridden by Task 6's panel) called on the display work queue after each STATE/TEXT update.

- [ ] **Step 1: Write failing host tests** in `tests/firmware/test_mac_info_proto.c` (plain `assert`, `main` returns 0): state decode (volume 60, flags `0b1011`, `"EN "` → `language=="EN"`); single-chunk title; 64-char text over three chunks commits only after the last (artist unchanged until then); a chunk with a wrong offset is dropped and leaves the previous committed text intact; an offset-0 chunk restarts assembly; total 0 clears the field; total 65 ignored; byte `0xD0` becomes `?`; type `0x00` and unknown types return `MAC_INFO_IGNORED`.
- [ ] **Step 2: Run** `cc -Wall -Isrc/mac_info tests/firmware/test_mac_info_proto.c src/mac_info/mac_info_proto.c -o /tmp/test_mac_info_proto && /tmp/test_mac_info_proto` → fails to compile (no implementation).
- [ ] **Step 3: Implement** the parser in `mac_info_proto.c` per the Global Constraints; run the command again → exit 0.
- [ ] **Step 4: Fix the request listener:** in `hid_status.c` make `hid_status_request_listener` call `schedule_send()` only when `as_raw_hid_received_event(eh)` has `length >= 1 && data[0] == 0x00`.
- [ ] **Step 5: Implement `mac_info.c`:** listener on `raw_hid_received_event` copies 32 bytes into a `K_MSGQ` (depth 8, drop when full, never blocks) and submits a `k_work` to `zmk_display_work_q()`; the work drains the queue through `mac_info_proto_feed`, records `k_uptime_get()` on STATE updates, logs at INF, and calls `mac_info_changed()`. Add to `CMakeLists.txt` under `if(CONFIG_RAW_HID AND CONFIG_ZMK_DISPLAY)`: `mac_info.c` and `mac_info_proto.c`.
- [ ] **Step 6: Write `scripts/build-dongle.sh`:** runs the Docker build for shield `sofle_dongle dongle_display raw_hid_adapter` on `nice_nano//zmk` with the repo's module files copied to `/tmp/mod` and `-DZMK_EXTRA_MODULES=/tmp/mod`, runs `west update` first, copies `zmk.uf2` to `artifacts/sofle_dongle_rawhid.uf2`, prints FLASH/RAM lines, then restores every `M`-modified gitlink under `modules/` and `zmk` to the commit recorded in `HEAD` (`git ls-tree`), ignoring ones whose objects are unavailable. Make it executable.
- [ ] **Step 7: Verify** `./scripts/build-dongle.sh` ends with `Wrote … bytes to zmk.uf2` and no `error`; `nm`-check not required.
- [ ] **Step 8: Commit** the files listed above: `feat: receive Mac display reports on the dongle`.

### Task 5: Spike checkpoint (owner-assisted; decides later tasks)

**Files:**
- Create: `companion/Scripts/spotify-probe.swift`

- [ ] **Step 1:** Write `spotify-probe.swift`: observes `DistributedNotificationCenter` name `com.spotify.client.PlaybackStateChanged` and prints the full `userInfo` dictionary with a timestamp; runs the run loop forever.
- [ ] **Step 2:** Ask the owner to run `swift companion/Scripts/spotify-probe.swift`, play and skip a track in Spotify, and paste the output. **Decision:** if `Name`, `Artist` and `Player State` are present → Task 7 uses notifications with a single AppleScript read at start/attach; if not → Task 7 polls AppleScript about once a second while Spotify runs, and the Automation prompt becomes mandatory (tell the owner).
- [ ] **Step 3 (burst test, run after Task 6 so the screen shows results):** with the Task 6 firmware flashed, run `swift run kbstatus show --artist "A very long artist name that needs chunks" --title "Another quite long title for chunking" --volume 40 --burst 20` and check the screen ends with the full artist and title, not truncated or garbled. **Decision:** if text arrives incomplete or corrupted, add a `PacedWriter` (serial queue, 5 ms between writes) in `KBStatusHID` and use it in `show` and the app; otherwise skip pacing.
- [ ] **Step 4: Commit** `git add companion/Scripts/spotify-probe.swift` — `chore: add Spotify notification probe`.

### Task 6: Dongle panel (LVGL) and layout check

**Files:**
- Create: `src/mac_info/mac_info_layout.h`, `src/mac_info/mac_info_panel.h`, `src/mac_info/mac_info_panel.c`
- Modify: `config/sofle_dongle.conf`, `CMakeLists.txt`

**Interfaces:**
- Consumes: `mac_info_get()`, `mac_info_last_state_ms()`, `mac_info_changed()` (Task 4).
- Produces: `void mac_info_panel_update(void)` (called from the overriding `mac_info_changed`, on the display work queue); constants in `mac_info_layout.h`: `MAC_INFO_ROWS` (4 or 3), `MAC_INFO_TOP_Y` (start 20), `MAC_INFO_ROW_H` (start 9), `MAC_INFO_LABEL_W` (128), `MAC_INFO_STALE_MS` (15000).

- [ ] **Step 1:** Add `CONFIG_ZMK_DONGLE_DISPLAY_BONGO_CAT=n` to `config/sofle_dongle.conf`.
- [ ] **Step 2:** Implement the panel on `lv_layer_top()` with the display font (`lv_font_unscii_8`), created lazily on the first update: artist label and title label (fixed width, `LV_LABEL_LONG_SCROLL_CIRCULAR`), a volume row (bar plus `NN%`, text `MUTE` when muted, `n/a` when volume unavailable), a language row `LANG XX` (when `MAC_INFO_ROWS == 3` the language shares the volume row). Hide the panel when `k_uptime_get() - last_state_ms > MAC_INFO_STALE_MS` using a delayable work on `zmk_display_work_q()` re-armed on every STATE update; a new STATE update shows it again. An empty title/artist or `track_valid == false` shows blank rows. Add `mac_info_panel.c` to the guarded sources in `CMakeLists.txt` and include the same LVGL include directories the display module uses (`${ZEPHYR_BASE}/lib/gui/lvgl/`, `${ZEPHYR_LVGL_MODULE_DIR}`).
- [ ] **Step 3: Build** `./scripts/build-dongle.sh` → success, no `error`.
- [ ] **Step 4: Hardware layout check (owner):** flash; run `swift run kbstatus show --artist "Daft Punk" --title "Get Lucky (Radio Edit) - Remastered" --volume 60 --lang EN --playing`. Owner reports: panel visible, title scrolls, battery rows (top right), modifiers and layer name not overlapped. **Decision:** if overlap, change `MAC_INFO_ROWS` to 3 and/or adjust `MAC_INFO_TOP_Y`/`ROW_H`, rebuild, repeat until clean. Also check `--mute`, `--volume 0`, and waiting 20 s hides the panel.
- [ ] **Step 5: Commit** `git add src/mac_info CMakeLists.txt config/sofle_dongle.conf` — `feat: draw Mac info panel on the dongle display`.

### Task 7: Mac monitors (pure helpers tested, system wrappers manual)

**Files:**
- Create: `companion/Sources/KBStatusCore/LanguageCode.swift`, `companion/Sources/KBStatusCore/SpotifyTrack.swift`, `companion/Sources/KBStatusHID/Monitors/LanguageMonitor.swift`, `.../VolumeMonitor.swift`, `.../SpotifyMonitor.swift`
- Test: `companion/Tests/KBStatusCoreTests/MonitorParsingTests.swift`

**Interfaces:**
- Produces (pure): `public enum LanguageCode { public static func code(from languages: [String]?, previous: String) -> String }`; `public struct SpotifyTrack: Equatable { public var artist: String; public var title: String; public var playing: Bool; public init?(userInfo: [AnyHashable: Any]) }` (nil when `Name`/`Artist` missing; `playing` is `Player State == "Playing"`; a `Stopped` state yields a track with `playing == false` and empty strings).
- Produces (system): each monitor is a class with `public var onChange: ((…) -> Void)?` and `start()`: `LanguageMonitor` → `(String)`; `VolumeMonitor` → `(volume: Int, muted: Bool, available: Bool)`; `SpotifyMonitor` → `(SpotifyTrack?)` (`nil` = Spotify quit/no track). All deliver on the main thread.

- [ ] **Step 1: Write failing tests**: `LanguageCode.code(from: ["en"], previous: "")=="EN"`; `["zh-Hans"]`→`"ZH"`; `["ru","en"]`→`"RU"`; `nil`/`[]` with previous `"RU"` → `"RU"`; `["eng-US"]`→`"ENG"`. `SpotifyTrack(userInfo: ["Name":"Get Lucky","Artist":"Daft Punk","Player State":"Playing"])` → fields and `playing == true`; `"Paused"` → `playing == false` and text kept; missing `Artist` → `nil`; `"Player State":"Stopped"` → empty strings, `playing == false`.
- [ ] **Step 2: Run** `swift test --filter MonitorParsingTests` → fails.
- [ ] **Step 3: Implement** the two pure helpers; run → pass.
- [ ] **Step 4: Implement system monitors:** Language: `TISCopyCurrentKeyboardInputSource` + `kTISPropertyInputSourceLanguages`, refreshed on distributed notification `kTISNotifySelectedKeyboardInputSourceChanged`, emits an initial value on `start()`. Volume: CoreAudio default output device, `kAudioDevicePropertyVolumeScalar` (master, else channel 1; `available=false` if neither exists) and `kAudioDevicePropertyMute`, property listeners on the device and on `kAudioHardwarePropertyDefaultOutputDevice` (re-attach on change), initial emit on `start()`. Spotify: per the Task 5 decision — notification `com.spotify.client.PlaybackStateChanged` through `SpotifyTrack(userInfo:)`, plus a one-shot (or ~1 s poll) AppleScript read (`NSAppleScript`, only when `NSRunningApplication` shows Spotify running) for the initial state; observe `NSWorkspace.didTerminateApplicationNotification` for Spotify quitting → `onChange(nil)`; if Automation is denied, log once and rely on notifications.
- [ ] **Step 5: Verify** `swift build` completes; tests pass (`swift test`); a throwaway `print` run is not committed.
- [ ] **Step 6: Commit** the new files: `feat: monitor language, volume and Spotify on the Mac`.

### Task 8: DisplaySender (change / heartbeat / resend logic)

**Files:**
- Create: `companion/Sources/KBStatusCore/DisplaySender.swift`
- Test: `companion/Tests/KBStatusCoreTests/DisplaySenderTests.swift`

**Interfaces:**
- Consumes: `DisplayInfo`, `DisplayProtocol`, `TextField` (Task 1).
- Produces: `public final class DisplaySender { public init(write: @escaping ([UInt8]) -> Bool); public func update(_ info: DisplayInfo); public func heartbeat(); public func resendAll() }`. `update` sends a state report only if state fields changed and text reports only for a field whose text changed (first call sends everything); `heartbeat` always sends one state report using the last info; `resendAll` sends state + both text fields; with no info yet, `heartbeat`/`resendAll` send nothing. If `write` returns false, the failed content is marked unsent so the next call retries it.

- [ ] **Step 1: Write failing tests** with a recording fake `write`: first `update` sends state + artist + title reports; second identical `update` sends nothing; changing only `volume` sends exactly one state report; changing only `title` sends only title chunks; `heartbeat()` sends exactly one state report and no text; `resendAll()` after updates sends state + both fields; `heartbeat()` before any `update` sends nothing; a `write` that returns false once makes the next `update` with the same info resend the failed reports.
- [ ] **Step 2: Run** `swift test --filter DisplaySenderTests` → fails.
- [ ] **Step 3: Implement** `DisplaySender` per the interface (state in a stored last-sent `DisplayInfo?` and per-field sent text).
- [ ] **Step 4: Run** → pass.
- [ ] **Step 5: Commit** `feat: add DisplaySender` with the two files.

### Task 9: Wire into the menu bar app and finish

**Files:**
- Modify: `companion/Sources/KBStatusBar/KeyboardMonitor.swift`, `companion/Sources/KBStatusBar/KBStatusBarApp.swift` (optional menu line), `companion/build-app.sh` only if the Automation usage string is required in `Info.plist`

**Interfaces:**
- Consumes: monitors (Task 7), `DisplaySender` (Task 8), `RawHIDReader.write` (Task 3).

- [ ] **Step 1:** In `KeyboardMonitor`, own a `DisplaySender(write: reader.write)`, the three monitors, and a current `DisplayInfo` that each monitor callback mutates before calling `sender.update(info)`; a repeating `Timer` every 5 s calls `sender.heartbeat()`; the reader's `onConnectionChange` with `connected == true` calls `sender.resendAll()`. A Spotify `nil` sets `trackValid=false`, `playing=false`, empty text; a track sets `trackValid=true`. Add `NSAppleEventsUsageDescription` to the generated `Info.plist` in `build-app.sh` if AppleScript is used.
- [ ] **Step 2: Build** `cd companion && ./build-app.sh` → `Built …/KBStatus.app`; `swift test` all pass.
- [ ] **Step 3: End-to-end checklist (owner, with the flashed dongle):** quit any running copy, open the new app; panel shows within ~1 s; play/skip a Spotify track (artist/title appear, Cyrillic is transliterated); change volume and mute; switch the keyboard layout (EN↔RU updates in ~1 s); quit the app → panel hides after ~15 s, restart → returns; unplug/replug the dongle → panel refills without restarting the app; type quickly while a long title scrolls → no lag or dropped keys; battery rows, modifiers and layer name still visible.
- [ ] **Step 4: Update docs:** add a short "Dongle display" section to the design doc's status line ("implemented") — no new file.
- [ ] **Step 5: Commit** `git add companion/Sources/KBStatusBar companion/build-app.sh docs/superpowers/specs/2026-11-16-mac-info-on-dongle-display-design.md` — `feat: send Mac info to the dongle display from the menu bar app`.

---

## Self-review notes

- Spec coverage: protocol (Tasks 1, 4), transliteration (2), CLI test command (3), hid_status fix and receive path/queue (4), spikes (5), panel/cat off/freshness/three-row fallback (6), language/volume/Spotify monitors and paused/quit behaviour (7), heartbeat/resend (8), integration and verification checklist (9).
- Type names are consistent across tasks: `DisplayInfo`, `TextField`, `DisplayProtocol`, `DisplaySender`, `mac_info_state`, `mac_info_proto_feed`, `mac_info_changed`.
- The size of the plan is driven by two codebases and a hardware checkpoint; code bodies are left to the implementer.
