/*
 * SPDX-License-Identifier: MIT
 *
 * Draws the Mac info panel (volume bar, volume, language) on lv_layer_top(), above the display
 * module's own screen. Everything here runs on the display work queue, the same thread that runs LVGL.
 */

#include <stdio.h>

#include <lvgl.h>
#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>

#include <zmk/display.h>

#include "mac_info.h"
#include "mac_info_layout.h"
#include "mac_info_panel.h"

LOG_MODULE_DECLARE(zmk, CONFIG_ZMK_LOG_LEVEL);

#define BAR_H 7

static lv_obj_t *panel;
static lv_obj_t *bar_fill;
static lv_obj_t *percent_label;
static lv_obj_t *language_label;

static void stale_handler(struct k_work *work);
static K_WORK_DELAYABLE_DEFINE(stale_work, stale_handler);

static void create_panel(void) {
    lv_obj_t *top = lv_layer_top();
    if (!top) {
        return;
    }

    panel = lv_obj_create(top);
    lv_obj_set_pos(panel, 0, MAC_INFO_TOP_Y);
    lv_obj_set_size(panel, MAC_INFO_PANEL_W, MAC_INFO_ROW_H);
    lv_obj_clear_flag(panel, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_color(panel, lv_color_white(), 0);
    lv_obj_set_style_bg_opa(panel, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(panel, 0, 0);
    lv_obj_set_style_radius(panel, 0, 0);
    lv_obj_set_style_pad_all(panel, 0, 0);
    lv_obj_set_style_text_color(panel, lv_color_black(), 0);
    lv_obj_set_style_text_font(panel, &lv_font_unscii_8, 0);
    lv_obj_set_style_text_letter_space(panel, 1, 0);

    lv_obj_t *caption = lv_label_create(panel);
    lv_obj_set_pos(caption, 0, 0);
    lv_label_set_text(caption, "VOL");

    lv_obj_t *frame = lv_obj_create(panel);
    lv_obj_set_pos(frame, MAC_INFO_BAR_X, 1);
    lv_obj_set_size(frame, MAC_INFO_BAR_W, BAR_H);
    lv_obj_clear_flag(frame, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_opa(frame, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(frame, 1, 0);
    lv_obj_set_style_border_color(frame, lv_color_black(), 0);
    lv_obj_set_style_radius(frame, 0, 0);
    lv_obj_set_style_pad_all(frame, 0, 0);

    bar_fill = lv_obj_create(frame);
    lv_obj_set_pos(bar_fill, 0, 0);
    lv_obj_set_size(bar_fill, 0, BAR_H - 2);
    lv_obj_clear_flag(bar_fill, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_bg_color(bar_fill, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(bar_fill, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(bar_fill, 0, 0);
    lv_obj_set_style_radius(bar_fill, 0, 0);
    lv_obj_set_style_pad_all(bar_fill, 0, 0);

    percent_label = lv_label_create(panel);
    lv_obj_set_pos(percent_label, MAC_INFO_PERCENT_X, 0);

    language_label = lv_label_create(panel);
    lv_obj_set_pos(language_label, MAC_INFO_LANG_X, 0);
}

static void stale_handler(struct k_work *work) {
    if (panel) {
        lv_obj_add_flag(panel, LV_OBJ_FLAG_HIDDEN);
    }
}

void mac_info_panel_update(void) {
    const struct mac_info_state *st = mac_info_get();
    int64_t last = mac_info_last_state_ms();

    if (last == 0) {
        return; /* nothing from the Mac yet: leave the module's screen as it is */
    }

    if (!panel) {
        create_panel();
        if (!panel) {
            return;
        }
    }

    char text[8];
    int inner_w = MAC_INFO_BAR_W - 2;

    if (!st->volume_available) {
        lv_obj_set_width(bar_fill, 0);
        lv_label_set_text(percent_label, "n/a");
    } else if (st->muted) {
        lv_obj_set_width(bar_fill, 0);
        lv_label_set_text(percent_label, "MUTE");
    } else {
        lv_obj_set_width(bar_fill, inner_w * st->volume / 100);
        snprintf(text, sizeof(text), "%u%%", st->volume);
        lv_label_set_text(percent_label, text);
    }
    lv_label_set_text(language_label, st->language);

    lv_obj_clear_flag(panel, LV_OBJ_FLAG_HIDDEN);

    int64_t remaining = last + MAC_INFO_STALE_MS - k_uptime_get();
    k_work_reschedule_for_queue(zmk_display_work_q(), &stale_work, K_MSEC(remaining > 0 ? remaining : 0));
}
