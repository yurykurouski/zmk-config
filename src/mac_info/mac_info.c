/*
 * SPDX-License-Identifier: MIT
 *
 * Receives the Mac -> dongle display reports (zmk-raw-hid). The HID callback runs in the USB thread
 * and its buffer is only valid during the callback, so the listener copies each report into a queue
 * and a work item on the display work queue parses it. Parsing and drawing share that one thread,
 * so the state needs no locking.
 */

#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>
#include <string.h>

#include <raw_hid/events.h>

#include <zmk/display.h>
#include <zmk/event_manager.h>

#include "mac_info.h"
#include "mac_info_proto.h"

LOG_MODULE_DECLARE(zmk, CONFIG_ZMK_LOG_LEVEL);

#define REPORT_SIZE CONFIG_RAW_HID_REPORT_SIZE
#define QUEUE_DEPTH 8

BUILD_ASSERT(REPORT_SIZE >= 6, "Raw HID report too small for mac_info");

K_MSGQ_DEFINE(report_queue, REPORT_SIZE, QUEUE_DEPTH, 1);

static struct mac_info_state state;
static int64_t last_state_ms;

const struct mac_info_state *mac_info_get(void) { return &state; }

int64_t mac_info_last_state_ms(void) { return last_state_ms; }

/* Overridden by the panel (mac_info_panel.c) when it is built. */
__weak void mac_info_changed(void) {}

static void process_handler(struct k_work *work) {
    uint8_t report[REPORT_SIZE];
    bool changed = false;

    while (k_msgq_get(&report_queue, report, K_NO_WAIT) == 0) {
        enum mac_info_result result = mac_info_proto_feed(&state, report, sizeof(report));
        if (result == MAC_INFO_STATE_UPDATED) {
            last_state_ms = k_uptime_get();
        }
        if (result != MAC_INFO_IGNORED) {
            changed = true;
            LOG_DBG("mac_info: %s updated", result == MAC_INFO_STATE_UPDATED ? "state" : "text");
        }
    }

    if (changed) {
        mac_info_changed();
    }
}

static K_WORK_DEFINE(process_work, process_handler);

static int mac_info_listener(const zmk_event_t *eh) {
    const struct raw_hid_received_event *event = as_raw_hid_received_event(eh);
    if (!event || event->length < 1) {
        return ZMK_EV_EVENT_BUBBLE;
    }

    /* Type 0x00 is the status request handled by hid_status; only 0x01/0x02 belong to us. */
    if (event->data[0] != 0x01 && event->data[0] != 0x02) {
        return ZMK_EV_EVENT_BUBBLE;
    }

    uint8_t report[REPORT_SIZE] = {0};
    memcpy(report, event->data, MIN(event->length, REPORT_SIZE));

    if (k_msgq_put(&report_queue, report, K_NO_WAIT) != 0) {
        LOG_WRN("mac_info: report queue full, dropping a report");
        return ZMK_EV_EVENT_BUBBLE;
    }

    k_work_submit_to_queue(zmk_display_work_q(), &process_work);
    return ZMK_EV_EVENT_BUBBLE;
}

ZMK_LISTENER(mac_info, mac_info_listener);
ZMK_SUBSCRIPTION(mac_info, raw_hid_received_event);
