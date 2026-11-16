/*
 * SPDX-License-Identifier: MIT
 *
 * Pushes keyboard status to the host over the Raw HID interface (zmk-raw-hid). A report is sent
 * whenever the active layers, a battery level or the WPM change, and in reply to any report the
 * host writes to the device (so a companion app that starts later can ask for the current state).
 *
 * Report layout (CONFIG_RAW_HID_REPORT_SIZE bytes, unused bytes are zero):
 *
 *   [0]    protocol version (HID_STATUS_VERSION)
 *   [1]    highest active layer index
 *   [2..5] bitmask of all active layers incl. the default layer, little endian (bit N = layer N)
 *   [6]    central (dongle) battery %, 0xFF = unknown
 *   [7]    peripheral 0 battery %, 0xFF = not reported yet
 *   [8]    peripheral 1 battery %, 0xFF = not reported yet
 *   [9]    WPM, saturated at 255
 */

#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>
#include <zephyr/sys/byteorder.h>

#include <raw_hid/events.h>

#include <zmk/battery.h>
#include <zmk/event_manager.h>
#include <zmk/events/battery_state_changed.h>
#include <zmk/events/layer_state_changed.h>
#include <zmk/events/wpm_state_changed.h>
#include <zmk/keymap.h>
#include <zmk/wpm.h>

LOG_MODULE_DECLARE(zmk, CONFIG_ZMK_LOG_LEVEL);

#define HID_STATUS_VERSION 1
#define BATTERY_UNKNOWN 0xFF
#define PERIPHERAL_SLOTS 2
/* Coalesces bursts (e.g. a layer toggle plus a battery update) into one report. */
#define SEND_DELAY_MS 20

BUILD_ASSERT(CONFIG_RAW_HID_REPORT_SIZE >= 10, "Raw HID report too small for hid_status");

static uint8_t peripheral_battery[PERIPHERAL_SLOTS] = {BATTERY_UNKNOWN, BATTERY_UNKNOWN};
static void send_handler(struct k_work *work);
static K_WORK_DELAYABLE_DEFINE(send_work, send_handler);

static void send_handler(struct k_work *work) {
    static uint8_t report[CONFIG_RAW_HID_REPORT_SIZE];
    memset(report, 0, sizeof(report));

    /* ZMK never sets the default layer's bit in the layer state; it is always active. */
    uint32_t layers = zmk_keymap_layer_state() | BIT(zmk_keymap_layer_default());

    report[0] = HID_STATUS_VERSION;
    report[1] = zmk_keymap_highest_layer_active();
    sys_put_le32(layers, &report[2]);
    report[6] = IS_ENABLED(CONFIG_ZMK_BATTERY_REPORTING) ? zmk_battery_state_of_charge()
                                                          : BATTERY_UNKNOWN;
    report[7] = peripheral_battery[0];
    report[8] = peripheral_battery[1];
#if IS_ENABLED(CONFIG_ZMK_WPM)
    int wpm = zmk_wpm_get_state();
    report[9] = wpm > 0xFF ? 0xFF : (wpm < 0 ? 0 : wpm);
#endif

    raise_raw_hid_sent_event((struct raw_hid_sent_event){.data = report, .length = sizeof(report)});
}

static void schedule_send(void) { k_work_reschedule(&send_work, K_MSEC(SEND_DELAY_MS)); }

static int hid_status_listener(const zmk_event_t *eh) {
    const struct zmk_peripheral_battery_state_changed *batt =
        as_zmk_peripheral_battery_state_changed(eh);
    if (batt) {
        if (batt->source < PERIPHERAL_SLOTS) {
            peripheral_battery[batt->source] = batt->state_of_charge;
        }
    }

    schedule_send();
    return ZMK_EV_EVENT_BUBBLE;
}

ZMK_LISTENER(hid_status, hid_status_listener);
ZMK_SUBSCRIPTION(hid_status, zmk_layer_state_changed);
ZMK_SUBSCRIPTION(hid_status, zmk_peripheral_battery_state_changed);
#if IS_ENABLED(CONFIG_ZMK_BATTERY_REPORTING)
ZMK_SUBSCRIPTION(hid_status, zmk_battery_state_changed);
#endif
#if IS_ENABLED(CONFIG_ZMK_WPM)
ZMK_SUBSCRIPTION(hid_status, zmk_wpm_state_changed);
#endif

/* A report whose first byte is 0x00 is a request for the current state. Other types (e.g. the Mac
 * display reports handled by src/mac_info) are not. */
static int hid_status_request_listener(const zmk_event_t *eh) {
    const struct raw_hid_received_event *event = as_raw_hid_received_event(eh);
    if (event && event->length >= 1 && event->data[0] == 0x00) {
        schedule_send();
    }
    return ZMK_EV_EVENT_BUBBLE;
}

ZMK_LISTENER(hid_status_request, hid_status_request_listener);
ZMK_SUBSCRIPTION(hid_status_request, raw_hid_received_event);
