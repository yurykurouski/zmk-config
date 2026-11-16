/*
 * SPDX-License-Identifier: MIT
 */
#pragma once

#include <stdint.h>

#include "mac_info_proto.h"

/* State assembled from the Mac's reports. Only touch it from the display work queue. */
const struct mac_info_state *mac_info_get(void);

/* k_uptime_get() of the last state report (0 = never). */
int64_t mac_info_last_state_ms(void);

/* Called on the display work queue after the state or text changed. Weak no-op by default. */
void mac_info_changed(void);
