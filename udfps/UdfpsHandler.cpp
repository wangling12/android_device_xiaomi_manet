/*
 * Copyright (C) 2026 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#define LOG_TAG "UdfpsHandler.xiaomi_manet"

#include <aidl/android/hardware/biometrics/fingerprint/BnFingerprint.h>
#include <android-base/logging.h>
#include <android-base/unique_fd.h>

#include <chrono>
#include <cstdlib>
#include <fcntl.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <thread>
#include <unistd.h>

#include <display/drm/mi_disp.h>

#include "UdfpsHandler.h"

namespace {

constexpr int kCommandNit = 10;
constexpr int kParamNitOff = 0;
constexpr int kParamNitFod = 1;
constexpr int kParamNitLowBrightness = 6;

constexpr int kCommandFodPressStatus = 1;
constexpr int kParamFodPressed = 1;
constexpr int kParamFodReleased = 0;

constexpr int kFingerprintAcquiredVendor = 7;
constexpr int kVendorCodeAuthStopped = 44;

constexpr char kDispFeaturePath[] = "/dev/mi_display/disp_feature";

/* Mirrors mi_disp_lhbm.h; the uapi header does not export these bits. */
constexpr int kLocalHbmUiReady = 1 << 3;
constexpr int kFodLowBrightnessCapture = 1 << 2;

constexpr size_t kEventBufferSize = sizeof(struct disp_event) + 64;

constexpr struct disp_base kPrimaryDisplay = {
        .flag = 0,
        .disp_id = MI_DISP_PRIMARY,
};

}  // namespace

class XiaomiManetUdfpsHandler : public UdfpsHandler {
  public:
    void init(fingerprint_device_t* device) override {
        mDevice = device;

        mDispFd = android::base::unique_fd(open(kDispFeaturePath, O_RDWR));
        if (mDispFd < 0) {
            LOG(ERROR) << "failed to open " << kDispFeaturePath;
        }

        std::thread([this]() {
            android::base::unique_fd fd(open(kDispFeaturePath, O_RDWR));
            if (fd < 0) {
                LOG(ERROR) << "failed to open " << kDispFeaturePath << " for events";
                return;
            }

            struct disp_event_req request = {
                    .base = kPrimaryDisplay,
                    .type = MI_DISP_EVENT_FOD,
            };
            if (ioctl(fd.get(), MI_DISP_IOCTL_REGISTER_EVENT, &request) < 0) {
                LOG(ERROR) << "failed to register the FOD display event";
                return;
            }

            struct pollfd eventPoll = {
                    .fd = fd.get(),
                    .events = POLLIN,
                    .revents = 0,
            };

            while (true) {
                if (poll(&eventPoll, 1, -1) < 0) {
                    LOG(ERROR) << "failed to poll the display feature node";
                    continue;
                }

                // The kernel copies a whole event (header + payload) in one go and
                // puts it back if the buffer is too small, so read the full payload
                // rather than peeking at the header first.
                uint8_t buffer[kEventBufferSize];
                ssize_t size = read(fd.get(), buffer, sizeof(buffer));
                if (size < static_cast<ssize_t>(sizeof(struct disp_event))) {
                    LOG(ERROR) << "unexpected display event size: " << size;
                    std::this_thread::sleep_for(std::chrono::milliseconds(10));
                    continue;
                }

                auto* header = reinterpret_cast<struct disp_event*>(buffer);
                if (header->type != MI_DISP_EVENT_FOD) {
                    LOG(ERROR) << "unexpected display event: " << header->type;
                    continue;
                }

                int value = buffer[sizeof(struct disp_event)];
                bool uiReady = value & kLocalHbmUiReady;
                bool lowBrightness = value & kFodLowBrightnessCapture;
                LOG(INFO) << "FOD event: ui ready " << uiReady << ", low brightness "
                          << lowBrightness;

                mDevice->extCmd(mDevice, kCommandNit,
                                uiReady ? (lowBrightness ? kParamNitLowBrightness : kParamNitFod)
                                        : kParamNitOff);
            }
        }).detach();
    }

    void onFingerDown(uint32_t /*x*/, uint32_t /*y*/, float /*minor*/, float /*major*/) override {
        LOG(INFO) << __func__;

        mDevice->extCmd(mDevice, kCommandNit, kParamNitFod);
        mDevice->extCmd(mDevice, kCommandFodPressStatus, kParamFodPressed);
        setLocalHbm(LHBM_TARGET_BRIGHTNESS_WHITE_1000NIT);
    }

    void onFingerUp() override {
        LOG(INFO) << __func__;
        release();
    }

    void onAcquired(int32_t result, int32_t vendorCode) override {
        LOG(INFO) << __func__ << " result: " << result << " vendorCode: " << vendorCode;
        if (result != kFingerprintAcquiredVendor || vendorCode == kVendorCodeAuthStopped) {
            release();
        }
    }

    void onAuthenticationSucceeded() override {
        LOG(INFO) << __func__;
        release();
    }

    void onAuthenticationFailed() override {
        LOG(INFO) << __func__;
        release();
    }

    void cancel() override {
        LOG(INFO) << __func__;
        release();
    }

  private:
    void setLocalHbm(int value) {
        if (mDispFd < 0) {
            return;
        }

        struct disp_local_hbm_req request = {
                .base = kPrimaryDisplay,
                .local_hbm_value = static_cast<__u32>(value),
        };
        if (ioctl(mDispFd.get(), MI_DISP_IOCTL_SET_LOCAL_HBM, &request) < 0) {
            LOG(ERROR) << "failed to set the local HBM target " << value;
        }
    }

    void release() {
        mDevice->extCmd(mDevice, kCommandNit, kParamNitOff);
        mDevice->extCmd(mDevice, kCommandFodPressStatus, kParamFodReleased);
        setLocalHbm(LHBM_TARGET_BRIGHTNESS_OFF_FINGER_UP);
    }

    fingerprint_device_t* mDevice = nullptr;
    android::base::unique_fd mDispFd;
};

static UdfpsHandler* create() {
    return new XiaomiManetUdfpsHandler();
}

static void destroy(UdfpsHandler* handler) {
    delete handler;
}

extern "C" UdfpsHandlerFactory UDFPS_HANDLER_FACTORY = {
        .create = create,
        .destroy = destroy,
};
