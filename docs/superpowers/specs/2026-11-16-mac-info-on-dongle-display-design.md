# Mac info on the dongle display — design

Date: 2026-11-16. Status: approved; implemented; track feature removed 2026-11-19; pending final hardware verification.

> **Update 2026-11-19 (owner request): Spotify removed.** The probe confirmed Spotify's notification carries
> the track, but the artist/title rows took too much of the 128x64 screen, so the track feature was dropped.
> What remains is **volume (bar, percent, MUTE / n/a) and keyboard-layout language** in a **single row**
> (y=20), which no longer covers the HID indicator label. Removed: the `0x02` text-chunk message, artist and
> title fields, `SpotifyMonitor`/`SpotifyTrack`, the Transliterator, the Automation permission and
> `NSAppleEventsUsageDescription`, the title formatting helper, and the 4-/3-row layouts. The `0x01` state
> report keeps its layout; flag bits 2-3 (formerly playing / track valid) are reserved and sent as 0.
> Sections below that mention tracks, text chunks, Spotify or multiple rows describe the original design and
> are superseded by this note; the removed code is in git history (commit 74e7c6d).

## Intent

The Sofle keyboard runs through a nice!nano dongle with a 128×64 monochrome SSD1306 OLED. The dongle already shows keyboard state (output, WPM, half batteries, modifiers, layer). The owner wants to glance at the dongle and see three things from their Mac without looking at the screen:

1. **Spotify track** (artist and title)
2. **System output volume** (and mute)
3. **Active keyboard layout language** (EN, RU, ...) — useful because the keyboard itself cannot know which OS layout is active.

Why: these are the things they check by glancing at the keyboard area while typing. Today they must open the menu bar or look away.

## Goals

- Always-visible info panel on the dongle: artist, title (scrolling if long), a volume bar with mute state, and the language code.
- Updates within about a second of a change on the Mac.
- Panel blanks itself when the Mac side goes away (app quit, Mac asleep, dongle replugged).
- The bongo cat is removed to make room (owner's decision, "option A, no cat").

## Non-goals

- Players other than Spotify. Browser audio, Apple Music, etc.
- Album art, bitmaps, playback controls, any Dongle→Mac commands beyond what already exists.
- Windows/Linux hosts.
- A settings UI. Behaviour is fixed; tunables are constants.

## Anti-goals (a failure even if it "works")

- Key latency or dropped keys: no display or HID work may run in the key-processing path or block the ZMK event thread.
- Regressing what exists: the current status report to the Mac (`hid_status`), the menu bar app, the existing dongle widgets.
- New macOS permission prompts beyond Input Monitoring (already needed) and an Automation prompt for Spotify, which is optional unless the notification route fails the early spike (see "Order of work"). No network access.
- Garbage on screen: unsupported characters must degrade to something readable, not tofu or crashes.

## Constraints discovered in the code

- **Transport exists.** `zmk-raw-hid` is already in the dongle build. A host write arrives as `raw_hid_received_event {data, length}` with `length == CONFIG_RAW_HID_REPORT_SIZE` (32). The descriptor has no report ID, so writes use report ID 0 and the 32 bytes are the payload. Today's Mac reader (`RawHIDReader`) already writes one all-zero report on attach.
- **Receive context.** `usb_hid.c`'s `set_report_cb` raises `raw_hid_received_event` synchronously from the USB stack callback (a USB thread, not an ISR), and `data` points at the stack's buffer, valid only for the duration of the callback. A listener must copy the 32 bytes out immediately and must not block. Host writes are USB control-transfer SET_REPORT requests, handled one at a time, so back-to-back writes are serialized by the USB stack; burst behaviour (e.g. 3–4 reports in a row) has not been tested and is part of the first spike.
- **Existing Mac reader** (`companion/Sources/KBStatusHID/RawHIDReader.swift`): matches the device by vendor usage page `0xFF60` / usage `0x61` only (not VID/PID), opens it non-exclusively (`kIOHIDOptionsTypeNone`), and runs all callbacks on the main run loop, so `write(_:)` is safe when called from the main thread. Input Monitoring is enough (the current state-request write already works). The only report it writes today is the all-zero state request. The firmware→host status report starts with `0x01` (protocol version); that is a different direction and does not collide with the Mac→dongle type bytes below.
- **`hid_status.c` currently treats *any* received report as "send me the state"** (`hid_status_request_listener` in `src/hid_status/hid_status.c`). That must change: only a report whose first byte is `0x00` is a state request. Everything in this design uses other first bytes.
- **Display module** is `englmaxi/zmk-dongle-display` (shield `dongle_display`), LVGL 9, font `lv_font_unscii_8` (8×8 px cells, ASCII plus a few symbols; no Cyrillic). `CONFIG_ZMK_DISPLAY_WORK_QUEUE_DEDICATED=y` in this repo; all LVGL calls must run on `zmk_display_work_q()`.
- **Module widget positions** (from `custom_status_screen.c` and `battery_status.c`): output status top-left, WPM to its right, peripheral battery rows stacked top-right (second row spans roughly y=10–18), modifiers bottom-left, HID indicators just above them, layer name bottom-right once the cat is off. Free area after the cat is off: roughly y=20 to y=45 across the full width. This is tighter than the 4 rows (y=16–47) drawn in the mockup; **fit must be confirmed on the real screen**.
- Config knob exists: `CONFIG_ZMK_DONGLE_DISPLAY_BONGO_CAT=n` removes the cat without touching the module.
- ZMK v0.3 API: `zmk_display_work_q()`, `zmk_layer_state_changed` etc. The repo root is a Zephyr module (`CMakeLists.txt`, `zephyr/module.yml`); sources are added conditionally in the root `CMakeLists.txt`.
- Local `./local_build.sh` is broken for this repo layout (module.yml collides with the Zephyr checkout); CI builds correctly. Verification builds were done in Docker with the module files copied to a separate directory and passed as `-DZMK_EXTRA_MODULES`.

## Approaches considered

For the dongle side:

1. **Add-on (chosen):** keep the display module, set the cat off, create our own labels/bar on `lv_layer_top()` from code in this repo. Smallest change, no fork, module updates still apply. Trade-off: cannot move the module's widgets; layout fit is only provable on hardware.
2. **Take over the screen:** copy the module's screen and widgets into this repo and drop the module. Full pixel control; ~8 files to own, no upstream fixes.
3. **Fork the module:** the downsides of 2 plus a second repo. Rejected.

For the Mac side the owner has no preference; calls are listed below.

## Design

### Protocol, Mac → dongle (output reports, 32 bytes, unused bytes zero)

Byte 0 is the message type.

| Type | Meaning |
|---|---|
| `0x00` | State request (exists today; all zeros). Dongle replies with the existing status report. Unchanged. |
| `0x01` | **Info state** |
| `0x02` | **Text chunk** |

**`0x01` info state**

| Byte | Meaning |
|---|---|
| 1 | volume 0–100 |
| 2 | flags: bit0 muted, bit1 volume available (0 for devices with no volume control; panel shows "n/a"), bit2 Spotify playing, bit3 track valid (Spotify running with a track) |
| 3–5 | language code, 3 ASCII bytes, space padded (`"EN "`, `"RU "`) |

**`0x02` text chunk** (artist and title can exceed 32 bytes, so they are sent in pieces)

| Byte | Meaning |
|---|---|
| 1 | field: 0 = artist, 1 = title |
| 2 | total length of the field, 0–64 (0 clears the field) |
| 3 | offset of this chunk |
| 4 | n = number of bytes in this chunk (≤ 27) |
| 5.. | n ASCII bytes (0x20–0x7E) |

Receiver assembles a field in a scratch buffer; a chunk with offset 0 resets it; when offset + n == total the field is committed to the display. A chunk that does not continue the current assembly (wrong offset) is dropped. Text is truncated to 64 characters by the sender.

### Dongle behaviour (`src/mac_info/`, new)

- A listener on `raw_hid_received_event` copies the report into a small `k_msgq` (32-byte items, depth about 8, drop on full) and submits a work item that parses types `0x01`/`0x02` and updates state. No LVGL calls and no blocking in the listener. (Builder may refine, but the copy-then-queue shape is required because of the receive context above.)
- A work item on `zmk_display_work_q()` creates the widgets once on `lv_layer_top()` and updates them: artist and title labels (fixed width, `LV_LABEL_LONG_SCROLL_CIRCULAR` like the module's layer name), a volume bar plus percentage (a muted state shown distinctly, "n/a" if unavailable), and the language code.
- Freshness: if no `0x01` report arrives for 15 s, hide the whole panel. A new `0x01` shows it again. Text fields keep their last committed value while hidden.
- Compiled only when `CONFIG_RAW_HID` and `CONFIG_ZMK_DISPLAY` are set; `CONFIG_ZMK_DONGLE_DISPLAY_BONGO_CAT=n` added to the dongle config.
- `hid_status.c` is changed so only first-byte `0x00` triggers a state reply.
- If the free area cannot hold four rows, fall back to three: artist, title, and volume bar with language on the same row. Decide on hardware.

### Mac behaviour (`companion/`)

New pieces, each small and separately testable:

- **Display payload encoder** (pure, in `KBStatusCore`): builds the `0x01` and `0x02` reports from a model (`volume`, `muted`, `volumeAvailable`, `playing`, `trackValid`, `language`, `artist`, `title`); truncation and chunking live here. Unit tested, including chunk boundaries.
- **Transliterator** (pure, in `KBStatusCore`): Cyrillic → Latin (Привет → Privet); other non-ASCII characters are folded with a diacritic strip where possible, and anything left becomes `?`. Unit tested.
- **Monitors** (in the app/HID target):
  - *Language:* `TISCopyCurrentKeyboardInputSource` with the first entry of `kTISPropertyInputSourceLanguages`, taken up to the first `-`, uppercased, at most 3 letters (`zh-Hans` → `ZH`); if the source has no language (emoji picker, handwriting) keep the last known code; refreshed on the distributed notification `kTISNotifySelectedKeyboardInputSourceChanged`.
  - *Volume:* CoreAudio default output device; `kAudioDevicePropertyVolumeScalar` (master, falling back to channel 1) and `kAudioDevicePropertyMute`; property listeners on the device, plus a listener on the default-device property so switching outputs re-attaches.
  - *Spotify:* distributed notification `com.spotify.client.PlaybackStateChanged` (user info includes `Name`, `Artist`, `Player State`). This is undocumented and **not yet verified on the owner's macOS/Spotify versions**; the first spike checks it. If the payload is missing, fall back to polling AppleScript about once a second while Spotify is running, which makes the Automation prompt mandatory. Paused keeps the artist and title on screen (no "playing" glyph); only quitting Spotify or stopping with no track clears them. Spotify only posts on changes, so at app start and on dongle attach the current track is read once with AppleScript if Spotify is running; this triggers an *Automation* permission prompt, and if denied the app simply waits for the next notification.
- **Sender:** `RawHIDReader` gains a public `write(_:)` using the same `IOHIDDeviceSetReport` call already used for the state request. A sender sends `0x01` every 5 s as a heartbeat and immediately on any change, sends text chunks only when artist/title change, and resends everything when the dongle attaches.
- **CLI test command:** `kbstatus show --artist A --title T --volume N [--mute] --lang XX` writes one set of reports and exits, so the dongle side can be exercised without Spotify or the app.
- The menu bar app wires the monitors and the sender together and shows nothing new in its menu (optional: a line "Dongle display: on").

### Failure modes covered

- Mac app not running / Mac asleep → dongle hides the panel after 15 s.
- Dongle unplugged and replugged → reader sees attach, resends all state.
- Spotify not running → `trackValid` = 0, track rows empty.
- Volume device without a volume control (e.g. some HDMI) → "n/a", not a wrong number.
- Dropped or reordered chunk → ignored; the next change or reattach resends.

## Order of work

1. **Spike (first, throwaway-friendly):** (a) the Mac CLI `show` command plus a firmware listener that just logs/echoes received reports, sending bursts of 4 back-to-back reports to confirm none are lost or truncated; add short pacing (a few ms) on the sender if they are. (b) A ten-line Swift script that prints `com.spotify.client.PlaybackStateChanged` notifications while the owner plays music, to confirm the payload arrives. (c) Draw one static test panel with the bongo cat off and have the owner confirm on the real screen whether four rows fit.
2. Decide four-row vs three-row from (c) and keep the row layout in compile-time constants so either works.
3. Build the pure pieces with tests (encoder, transliterator), then the firmware panel, then the monitors and sender, then wire into the menu bar app.

The panel is drawn on `lv_layer_top()`, which belongs to the LVGL display rather than to the module's single screen, so it survives screen redraws; display blanking from ZMK idle sleep hides everything, including it, which is fine because the 15 s freshness timer only hides the panel further. If the spike shows layer-top objects do not persist, fall back to approach 2 for the panel only.

## Decided by the owner

- Option A layout: info panel replacing the cat (no cat).
- Add-on approach on top of the existing display module.
- Spotify as the only player.
- Language, volume and track as the three items.

## My calls (not yet confirmed by the owner)

- Chunked text protocol with 64-char fields; 15 s freshness; 5 s heartbeat.
- Transliterate Cyrillic on the Mac; the font cannot render it.
- Optional Automation prompt for Spotify's initial state.
- Three-row fallback if four rows do not fit.
- Language code rule (first tag, up to `-`, uppercase, ≤3); keep last known code for sources without a language. The owner's actual layouts were not asked (assumed EN and RU).
- Paused Spotify keeps its text on screen.
- Build facts: `CONFIG_ZMK_DONGLE_DISPLAY_BONGO_CAT=n` goes in `config/sofle_dongle.conf`; `build.yaml` is unchanged. The authoritative firmware build is the GitHub Actions workflow (`.github/workflows/build.yml`); the host-side parser test runs locally and is not added to CI unless trivial. `companion/` is a SwiftPM package (tools 5.9, macOS 13+) with an existing `KBStatusCoreTests` target where the new encoder and transliterator tests go.

## Left to the builder

- Exact pixel positions, label widths, the volume bar widget (LVGL bar vs. drawn rectangles), and which glyph (if any) marks "playing".
- How to share state between the HID listener and the display work item (mutex vs. work payload).
- Whether to compile the protocol parser as a standalone C file with a host-side test harness (recommended, since it is pure logic).
- Code structure inside `companion/` for the monitors.

## Verification

- Mac: unit tests for the encoder and transliterator; the CLI `show` command for end-to-end checks.
- Firmware: the dongle build passes in CI; a hardware checklist: panel appears, long title scrolls, mute and volume bar change, language switch updates within ~1 s, panel hides ~15 s after quitting the app and returns when it restarts, no key lag or dropped keys while the title scrolls, existing widgets (batteries, modifiers, layer) still visible and not overlapped.
