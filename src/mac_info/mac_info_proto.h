/*
 * SPDX-License-Identifier: MIT
 *
 * Parser for the Mac -> dongle display reports (see
 * docs/superpowers/specs/2026-11-16-mac-info-on-dongle-display-design.md). Pure C with no Zephyr
 * dependency so it can be unit tested on the host.
 *
 *   0x01 info state: [1] volume, [2] flags (b0 muted, b1 volume available, b2 playing,
 *                    b3 track valid), [3..5] language (space padded)
 *   0x02 text chunk: [1] field (0 artist, 1 title), [2] total length, [3] offset, [4] n,
 *                    [5..] n bytes
 */
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define MAC_INFO_MAX_TEXT 64
#define MAC_INFO_MAX_CHUNK 27

enum mac_info_result {
    MAC_INFO_IGNORED,
    MAC_INFO_STATE_UPDATED,
    MAC_INFO_TEXT_UPDATED,
};

struct mac_info_state {
    uint8_t volume;
    bool muted;
    bool volume_available;
    bool playing;
    bool track_valid;
    char language[4];
    char artist[MAC_INFO_MAX_TEXT + 1];
    char title[MAC_INFO_MAX_TEXT + 1];

    /* Private: text being assembled, per field (0 artist, 1 title). */
    char scratch[2][MAC_INFO_MAX_TEXT + 1];
    uint8_t received[2];
    uint8_t total[2];
    bool assembling[2];
};

/* Feeds one 32-byte report. Text is only committed to artist/title once all its chunks arrived. */
enum mac_info_result mac_info_proto_feed(struct mac_info_state *st, const uint8_t *report, size_t len);

/* Writes the title row text into `out` ("> " prefix while playing), truncating to fit `out_size`
 * (including the NUL). Returns the number of characters written. A buffer of
 * MAC_INFO_MAX_TEXT + 3 bytes always holds the full title. */
size_t mac_info_format_title(char *out, size_t out_size, bool playing, const char *title);
