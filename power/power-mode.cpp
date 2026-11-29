/*
 * Copyright (C) 2021 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#include <aidl/android/hardware/power/BnPower.h>
#include <cstdint>
#include <fcntl.h>
#include <unistd.h>

namespace aidl {
namespace android {
namespace hardware {
namespace power {
namespace impl {

using ::aidl::android::hardware::power::Mode;

static constexpr const char* kDoubleTapWakePath =
        "/sys/devices/platform/goodix_ts.0/double_tap_enable";

bool isDeviceSpecificModeSupported(Mode type, bool* _aidl_return) {
    switch (type) {
        case Mode::DOUBLE_TAP_TO_WAKE:
            *_aidl_return = true;
            return true;
        default:
            return false;
    }
}

bool setDeviceSpecificMode(Mode type, bool enabled) {
    switch (type) {
        case Mode::DOUBLE_TAP_TO_WAKE: {
            int fd = open(kDoubleTapWakePath, O_WRONLY | O_CLOEXEC);
            if (fd < 0) return false;

            const char value = enabled ? '1' : '0';
            const ssize_t written = write(fd, &value, 1);
            close(fd);
            return written == 1;
        }
        default:
            return false;
    }
}

}  // namespace impl
}  // namespace power
}  // namespace hardware
}  // namespace android
}  // namespace aidl
