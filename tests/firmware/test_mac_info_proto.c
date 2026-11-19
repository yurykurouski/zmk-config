/* Host-side tests for src/mac_info/mac_info_proto.c.
 * Build and run: cc -Wall -Isrc/mac_info tests/firmware/test_mac_info_proto.c \
 *                   src/mac_info/mac_info_proto.c -o /tmp/test_mac_info_proto && /tmp/test_mac_info_proto
 */
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "mac_info_proto.h"

#define REPORT_SIZE 32

static void test_state_decode(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE] = {0x01, 60, 0b0011, 'E', 'N', ' '};

    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_STATE_UPDATED);
    assert(st.volume == 60);
    assert(st.muted && st.volume_available);
    assert(strcmp(st.language, "EN") == 0);
}

static void test_flags_are_independent(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE] = {0x01, 10, 0b0000, 'R', 'U', ' '};

    mac_info_proto_feed(&st, r, REPORT_SIZE);
    assert(!st.muted && !st.volume_available);

    r[2] = 0b0001;
    mac_info_proto_feed(&st, r, REPORT_SIZE);
    assert(st.muted && !st.volume_available);

    r[2] = 0b0010;
    mac_info_proto_feed(&st, r, REPORT_SIZE);
    assert(!st.muted && st.volume_available);
}

static void test_volume_is_clamped_to_100(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE] = {0x01, 250, 0b0010, 'E', 'N', ' '};

    mac_info_proto_feed(&st, r, REPORT_SIZE);
    assert(st.volume == 100);
}

static void test_language_padding_is_trimmed(void) {
    struct mac_info_state st = {0};
    uint8_t one[REPORT_SIZE] = {0x01, 1, 0b0010, 'E', ' ', ' '};
    uint8_t none[REPORT_SIZE] = {0x01, 1, 0b0010, ' ', ' ', ' '};
    uint8_t three[REPORT_SIZE] = {0x01, 1, 0b0010, 'E', 'N', 'G'};

    mac_info_proto_feed(&st, one, REPORT_SIZE);
    assert(strcmp(st.language, "E") == 0);
    mac_info_proto_feed(&st, none, REPORT_SIZE);
    assert(strcmp(st.language, "") == 0);
    mac_info_proto_feed(&st, three, REPORT_SIZE);
    assert(strcmp(st.language, "ENG") == 0);
}

static void test_text_chunks_are_no_longer_part_of_the_protocol(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE] = {0x02, 1, 5, 0, 5, 'H', 'e', 'l', 'l', 'o'};

    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_IGNORED);
}

static void test_request_and_unknown_types_are_ignored(void) {
    struct mac_info_state st = {0};
    uint8_t zero[REPORT_SIZE] = {0};
    uint8_t unknown[REPORT_SIZE] = {0x7F, 1, 2, 3};

    assert(mac_info_proto_feed(&st, zero, REPORT_SIZE) == MAC_INFO_IGNORED);
    assert(mac_info_proto_feed(&st, unknown, REPORT_SIZE) == MAC_INFO_IGNORED);
    assert(mac_info_proto_feed(&st, zero, 0) == MAC_INFO_IGNORED);
}

static void test_short_state_report_is_ignored(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE] = {0x01, 60, 0b0011, 'E', 'N'};

    assert(mac_info_proto_feed(&st, r, 5) == MAC_INFO_IGNORED);
    assert(st.volume == 0);
}

int main(void) {
    test_state_decode();
    test_flags_are_independent();
    test_volume_is_clamped_to_100();
    test_language_padding_is_trimmed();
    test_text_chunks_are_no_longer_part_of_the_protocol();
    test_request_and_unknown_types_are_ignored();
    test_short_state_report_is_ignored();
    puts("all mac_info_proto tests passed");
    return 0;
}
