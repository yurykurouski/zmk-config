/*
 * SPDX-License-Identifier: MIT
 *
 * Layout of the Mac info panel on the 128x64 OLED (8x8 px font cells). The module's own widgets use
 * the top-right corner (battery rows, down to about y=18) and the bottom rows (HID indicators,
 * modifiers, layer name), so the panel sits between them. If four rows overlap something on the real
 * screen, set MAC_INFO_ROWS to 3 and/or move MAC_INFO_TOP_Y.
 */
#pragma once

/* 4: artist, title, volume, language. 3: the language shares the volume row. Default is 3: four rows
 * (y=20..56) cover the module's modifiers and layer name, and even three rows (y=20..47) cover its
 * HID indicator label (CLCK/NLCK/SLCK, about y=37..45) while the Mac app is running. */
#define MAC_INFO_ROWS 3

#define MAC_INFO_TOP_Y 20
#define MAC_INFO_ROW_H 9
#define MAC_INFO_PANEL_W 128

/* The panel hides itself when no state report arrived for this long. */
#define MAC_INFO_STALE_MS 15000

#if MAC_INFO_ROWS == 4
#define MAC_INFO_BAR_X 30
#define MAC_INFO_BAR_W 56
#define MAC_INFO_PERCENT_X 90
#define MAC_INFO_LANG_ROW 3
#else
#define MAC_INFO_BAR_X 30
#define MAC_INFO_BAR_W 30
#define MAC_INFO_PERCENT_X 64
#define MAC_INFO_LANG_X 101
#endif
