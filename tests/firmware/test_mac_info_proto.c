/* Host-side tests for src/mac_info/mac_info_proto.c.
 * Build and run: cc -Wall -Isrc/mac_info tests/firmware/test_mac_info_proto.c \
 *                   src/mac_info/mac_info_proto.c -o /tmp/test_mac_info_proto && /tmp/test_mac_info_proto
 */
#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "mac_info_proto.h"

#define REPORT_SIZE 32

static void make_text(uint8_t *report, uint8_t field, uint8_t total, uint8_t offset, const char *chunk,
                      uint8_t n) {
    memset(report, 0, REPORT_SIZE);
    report[0] = 0x02;
    report[1] = field;
    report[2] = total;
    report[3] = offset;
    report[4] = n;
    memcpy(&report[5], chunk, n);
}

static void test_state_decode(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE] = {0x01, 60, 0b1011, 'E', 'N', ' '};

    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_STATE_UPDATED);
    assert(st.volume == 60);
    assert(st.muted && st.volume_available && !st.playing && st.track_valid);
    assert(strcmp(st.language, "EN") == 0);
}

static void test_single_chunk_title(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE];

    make_text(r, 1, 5, 0, "Hello", 5);
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_TEXT_UPDATED);
    assert(strcmp(st.title, "Hello") == 0);
    assert(st.artist[0] == '\0');
}

static void test_multi_chunk_commits_only_at_the_end(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE];
    char text[65];
    for (int i = 0; i < 64; i++) {
        text[i] = 'A' + (i % 26);
    }
    text[64] = '\0';

    make_text(r, 0, 64, 0, text, 27);
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_IGNORED);
    assert(st.artist[0] == '\0');
    make_text(r, 0, 64, 27, text + 27, 27);
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_IGNORED);
    assert(st.artist[0] == '\0');
    make_text(r, 0, 64, 54, text + 54, 10);
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_TEXT_UPDATED);
    assert(strcmp(st.artist, text) == 0);
}

static void test_wrong_offset_is_dropped_and_old_text_survives(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE];

    make_text(r, 1, 5, 0, "Hello", 5);
    mac_info_proto_feed(&st, r, REPORT_SIZE);

    make_text(r, 1, 40, 0, "012345678901234567890123456", 27);
    mac_info_proto_feed(&st, r, REPORT_SIZE);
    make_text(r, 1, 40, 30, "XYZ", 3); /* gap: offset 30 instead of 27 */
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_IGNORED);
    assert(strcmp(st.title, "Hello") == 0);
}

static void test_offset_zero_restarts_assembly(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE];

    make_text(r, 1, 40, 0, "012345678901234567890123456", 27);
    mac_info_proto_feed(&st, r, REPORT_SIZE);
    make_text(r, 1, 4, 0, "Next", 4);
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_TEXT_UPDATED);
    assert(strcmp(st.title, "Next") == 0);
}

static void test_total_zero_clears_the_field(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE];

    make_text(r, 0, 3, 0, "abc", 3);
    mac_info_proto_feed(&st, r, REPORT_SIZE);
    make_text(r, 0, 0, 0, "", 0);
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_TEXT_UPDATED);
    assert(st.artist[0] == '\0');
}

static void test_oversize_total_is_ignored(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE];

    make_text(r, 0, 65, 0, "abc", 3);
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_IGNORED);
    assert(st.artist[0] == '\0');
}

static void test_non_printable_bytes_become_question_marks(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE];

    make_text(r, 1, 3, 0, "a\xD0z", 3);
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_TEXT_UPDATED);
    assert(strcmp(st.title, "a?z") == 0);
}

static void test_request_and_unknown_types_are_ignored(void) {
    struct mac_info_state st = {0};
    uint8_t zero[REPORT_SIZE] = {0};
    uint8_t unknown[REPORT_SIZE] = {0x7F, 1, 2, 3};

    assert(mac_info_proto_feed(&st, zero, REPORT_SIZE) == MAC_INFO_IGNORED);
    assert(mac_info_proto_feed(&st, unknown, REPORT_SIZE) == MAC_INFO_IGNORED);
    assert(mac_info_proto_feed(&st, zero, 0) == MAC_INFO_IGNORED);
}

static void test_bad_field_and_overlong_chunk_are_ignored(void) {
    struct mac_info_state st = {0};
    uint8_t r[REPORT_SIZE];

    make_text(r, 2, 3, 0, "abc", 3); /* field 2 does not exist */
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_IGNORED);

    make_text(r, 0, 40, 0, "abc", 3);
    r[4] = 28; /* n above the 27-byte maximum */
    assert(mac_info_proto_feed(&st, r, REPORT_SIZE) == MAC_INFO_IGNORED);
}

static void test_title_row_keeps_all_64_characters(void) {
    char title[MAC_INFO_MAX_TEXT + 1];
    char out[MAC_INFO_MAX_TEXT + 3];
    for (int i = 0; i < MAC_INFO_MAX_TEXT; i++) {
        title[i] = 'a' + (i % 26);
    }
    title[MAC_INFO_MAX_TEXT] = '\0';

    assert(mac_info_format_title(out, sizeof(out), false, title) == 64);
    assert(strcmp(out, title) == 0);

    assert(mac_info_format_title(out, sizeof(out), true, title) == 66);
    assert(strncmp(out, "> ", 2) == 0 && strcmp(out + 2, title) == 0);
}

static void test_title_row_truncates_safely_into_a_small_buffer(void) {
    char out[6];

    assert(mac_info_format_title(out, sizeof(out), true, "abcdefgh") == 5);
    assert(strcmp(out, "> abc") == 0);
    assert(mac_info_format_title(out, 0, true, "abc") == 0);
}

int main(void) {
    test_state_decode();
    test_single_chunk_title();
    test_multi_chunk_commits_only_at_the_end();
    test_wrong_offset_is_dropped_and_old_text_survives();
    test_offset_zero_restarts_assembly();
    test_total_zero_clears_the_field();
    test_oversize_total_is_ignored();
    test_non_printable_bytes_become_question_marks();
    test_request_and_unknown_types_are_ignored();
    test_bad_field_and_overlong_chunk_are_ignored();
    test_title_row_keeps_all_64_characters();
    test_title_row_truncates_safely_into_a_small_buffer();
    puts("all mac_info_proto tests passed");
    return 0;
}
