/*
 * SPDX-License-Identifier: MIT
 *
 * Parser for the Mac -> dongle display report (see
 * docs/superpowers/specs/2026-11-16-mac-info-on-dongle-display-design.md). Pure C with no Zephyr
 * dependency so it can be unit tested on the host.
 *
 *   0x01 info state: [1] volume 0-100, [2] flags (b0 muted, b1 volume available; b2-b3 reserved),
 *                    [3..5] language (space padded)
 */
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum mac_info_result {
    MAC_INFO_IGNORED,
    MAC_INFO_STATE_UPDATED,
};

struct mac_info_state {
    uint8_t volume;
    bool muted;
    bool volume_available;
    char language[4];
};

/* Feeds one 32-byte report. Anything that is not a complete info state report is ignored. */
enum mac_info_result mac_info_proto_feed(struct mac_info_state *st, const uint8_t *report, size_t len);
