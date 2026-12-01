/*
 * Copyright (C) 2021 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#include <aidl/android/hardware/power/BnPower.h>
#include <cstdint>
#include <fcntl.h>
#include <unistd.h>

#include <android/looper.h>
#include <android/sensor.h>
#include <dlfcn.h>
#include <pthread.h>

namespace aidl {
namespace android {
namespace hardware {
namespace power {
namespace impl {

using ::aidl::android::hardware::power::Mode;

namespace {

// Sensor values freeze while nothing is subscribed. PowerManagerService only
// subscribes for a ~100ms window on each wake, so it reads the stale value from
// before the freeze. Keep a permanent subscriber so the proximity sensor stays
// refreshed; the events themselves are discarded.
void* proximityLoop(void*) {
    void* h = dlopen("libsensorndkbridge.so", RTLD_NOW);
    if (h == nullptr) return nullptr;

    auto ASensorManager_getInstanceForPackage =
            (ASensorManager* (*)(const char*))dlsym(h, "ASensorManager_getInstanceForPackage");
    auto ASensorManager_getDefaultSensor =
            (const ASensor* (*)(ASensorManager*, int))dlsym(h, "ASensorManager_getDefaultSensor");
    auto ALooper_prepare =
            (ALooper* (*)(int))dlsym(h, "ALooper_prepare");
    auto ASensorManager_createEventQueue =
            (ASensorEventQueue* (*)(ASensorManager*, ALooper*, int, ALooper_callbackFunc, void*))dlsym(h, "ASensorManager_createEventQueue");
    auto ASensorEventQueue_registerSensor =
            (int (*)(ASensorEventQueue*, const ASensor*, int32_t, int32_t))dlsym(h, "ASensorEventQueue_registerSensor");
    auto ALooper_pollOnce =
            (int (*)(int, int*, int*, void**))dlsym(h, "ALooper_pollOnce");
    auto ASensorEventQueue_getEvents =
            (ssize_t (*)(ASensorEventQueue*, ASensorEvent*, size_t))dlsym(h, "ASensorEventQueue_getEvents");

    if (ASensorManager_getInstanceForPackage == nullptr ||
        ASensorManager_getDefaultSensor == nullptr ||
        ALooper_prepare == nullptr ||
        ASensorManager_createEventQueue == nullptr ||
        ASensorEventQueue_registerSensor == nullptr ||
        ALooper_pollOnce == nullptr ||
        ASensorEventQueue_getEvents == nullptr) {
        return nullptr;
    }

    ASensorManager* mgr =
            ASensorManager_getInstanceForPackage("android.hardware.power.manet");
    if (mgr == nullptr) return nullptr;

    const ASensor* prox = ASensorManager_getDefaultSensor(mgr, ASENSOR_TYPE_PROXIMITY);
    if (prox == nullptr) return nullptr;

    ALooper* looper = ALooper_prepare(ALOOPER_PREPARE_ALLOW_NON_CALLBACKS);
    ASensorEventQueue* q = ASensorManager_createEventQueue(mgr, looper, 0, nullptr, nullptr);
    if (q == nullptr) return nullptr;

    ASensorEventQueue_registerSensor(q, prox, 0, 0);

    while (true) {
        ALooper_pollOnce(1000, nullptr, nullptr, nullptr);

        ASensorEvent ev;
        while (ASensorEventQueue_getEvents(q, &ev, 1) > 0) {
        }
    }

    return nullptr;
}

void startProximityWatcher() {
    static pthread_t tid;
    static bool started = false;
    if (started) return;
    started = true;
    if (pthread_create(&tid, nullptr, &proximityLoop, nullptr) == 0) {
        pthread_detach(tid);
    }
}

__attribute__((constructor)) static void powerModeInit() {
    startProximityWatcher();
}

}  // namespace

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
