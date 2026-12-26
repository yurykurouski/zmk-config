/*
 * SPDX-License-Identifier: MIT
 *
 * Layout of the Mac info panel on the 128x64 OLED (8x8 px font cells): one row with the volume bar,
 * volume (or MUTE / n/a) and the keyboard language, below the display module's top row and its
 * battery stack (down to about y=18) and above its HID indicators, modifiers and layer name.
 */
#pragma once

#define MAC_INFO_TOP_Y 20
#define MAC_INFO_ROW_H 9
#define MAC_INFO_PANEL_W 128

/* The panel hides itself when no state report arrived for this long. */
#define MAC_INFO_STALE_MS 15000

#define MAC_INFO_BAR_X 30
#define MAC_INFO_BAR_W 30
#define MAC_INFO_PERCENT_X 64
#define MAC_INFO_LANG_X 101
