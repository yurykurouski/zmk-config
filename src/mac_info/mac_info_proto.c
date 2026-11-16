/*
 * SPDX-License-Identifier: MIT
 */

#include "mac_info_proto.h"

#include <string.h>

#define TYPE_STATE 0x01
#define TYPE_TEXT 0x02

#define FLAG_MUTED 0x01
#define FLAG_VOLUME_AVAILABLE 0x02
#define FLAG_PLAYING 0x04
#define FLAG_TRACK_VALID 0x08

static enum mac_info_result feed_state(struct mac_info_state *st, const uint8_t *r, size_t len) {
    if (len < 6) {
        return MAC_INFO_IGNORED;
    }

    st->volume = r[1] > 100 ? 100 : r[1];
    st->muted = r[2] & FLAG_MUTED;
    st->volume_available = r[2] & FLAG_VOLUME_AVAILABLE;
    st->playing = r[2] & FLAG_PLAYING;
    st->track_valid = r[2] & FLAG_TRACK_VALID;

    size_t n = 3;
    memcpy(st->language, &r[3], n);
    while (n > 0 && st->language[n - 1] == ' ') {
        n--;
    }
    st->language[n] = '\0';
    return MAC_INFO_STATE_UPDATED;
}

static char *committed(struct mac_info_state *st, uint8_t field) {
    return field == 0 ? st->artist : st->title;
}

static enum mac_info_result feed_text(struct mac_info_state *st, const uint8_t *r, size_t len) {
    if (len < 5) {
        return MAC_INFO_IGNORED;
    }

    uint8_t field = r[1], total = r[2], offset = r[3], n = r[4];
    if (field > 1 || total > MAC_INFO_MAX_TEXT || n > MAC_INFO_MAX_CHUNK || 5u + n > len ||
        (unsigned)offset + n > total) {
        return MAC_INFO_IGNORED;
    }

    if (total == 0) {
        if (offset != 0) {
            return MAC_INFO_IGNORED;
        }
        committed(st, field)[0] = '\0';
        st->assembling[field] = false;
        return MAC_INFO_TEXT_UPDATED;
    }

    if (offset == 0) {
        st->assembling[field] = true;
        st->received[field] = 0;
        st->total[field] = total;
    } else if (!st->assembling[field] || offset != st->received[field] ||
               total != st->total[field]) {
        return MAC_INFO_IGNORED;
    }

    for (uint8_t i = 0; i < n; i++) {
        uint8_t c = r[5 + i];
        st->scratch[field][offset + i] = (c >= 0x20 && c <= 0x7E) ? (char)c : '?';
    }
    st->received[field] = offset + n;

    if (st->received[field] < total) {
        return MAC_INFO_IGNORED;
    }

    memcpy(committed(st, field), st->scratch[field], total);
    committed(st, field)[total] = '\0';
    st->assembling[field] = false;
    return MAC_INFO_TEXT_UPDATED;
}

enum mac_info_result mac_info_proto_feed(struct mac_info_state *st, const uint8_t *report, size_t len) {
    if (len < 1) {
        return MAC_INFO_IGNORED;
    }

    switch (report[0]) {
    case TYPE_STATE:
        return feed_state(st, report, len);
    case TYPE_TEXT:
        return feed_text(st, report, len);
    default:
        return MAC_INFO_IGNORED;
    }
}

size_t mac_info_format_title(char *out, size_t out_size, bool playing, const char *title) {
    if (out_size == 0) {
        return 0;
    }

    size_t n = 0;
    const char *prefix = playing ? "> " : "";
    for (; *prefix && n + 1 < out_size; prefix++) {
        out[n++] = *prefix;
    }
    for (; *title && n + 1 < out_size; title++) {
        out[n++] = *title;
    }
    out[n] = '\0';
    return n;
}
