/*
 * SPDX-License-Identifier: MIT
 */

#include "mac_info_proto.h"

#include <string.h>

#define TYPE_STATE 0x01

#define FLAG_MUTED 0x01
#define FLAG_VOLUME_AVAILABLE 0x02

enum mac_info_result mac_info_proto_feed(struct mac_info_state *st, const uint8_t *r, size_t len) {
    if (len < 6 || r[0] != TYPE_STATE) {
        return MAC_INFO_IGNORED;
    }

    st->volume = r[1] > 100 ? 100 : r[1];
    st->muted = r[2] & FLAG_MUTED;
    st->volume_available = r[2] & FLAG_VOLUME_AVAILABLE;

    size_t n = 3;
    memcpy(st->language, &r[3], n);
    while (n > 0 && st->language[n - 1] == ' ') {
        n--;
    }
    st->language[n] = '\0';
    return MAC_INFO_STATE_UPDATED;
}
