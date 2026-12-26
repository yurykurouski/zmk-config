# Out-of-tree ZMK code for this keyboard.
zephyr_library()
# Behaviors only exist on the central; split peripherals have no keymap to link against.
if(NOT CONFIG_ZMK_SPLIT OR CONFIG_ZMK_SPLIT_ROLE_CENTRAL)
  zephyr_library_sources(src/behaviors/behavior_auto_repeat.c)
endif()
# Status reports to the host; needs the zmk-raw-hid module (which is central-only).
if(CONFIG_RAW_HID)
  zephyr_library_sources(src/hid_status/hid_status.c)
endif()
# Mac info panel receive path: needs raw HID (central only) and the display work queue.
if(CONFIG_RAW_HID AND CONFIG_ZMK_DISPLAY)
  zephyr_library_sources(src/mac_info/mac_info.c src/mac_info/mac_info_proto.c
                         src/mac_info/mac_info_panel.c)
  zephyr_library_include_directories(${ZEPHYR_LVGL_MODULE_DIR})
  zephyr_library_include_directories(${ZEPHYR_BASE}/lib/gui/lvgl/)
endif()
zephyr_library_include_directories(${CMAKE_SOURCE_DIR}/include)
