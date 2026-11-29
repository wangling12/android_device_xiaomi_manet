
#
# Copyright (C) 2023 The Android Open Source Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Sensors
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/display/spr_cfg_xiaomi_n11u_42_02_0a_cmd_mode_dsc_dsi_panel.xml:$(TARGET_COPY_OUT_VENDOR)/etc/spr_cfg_xiaomi_n11u_42_02_0a_cmd_mode_dsc_dsi_panel.xml \
    $(LOCAL_PATH)/configs/init/init.manet-display.rc:$(TARGET_COPY_OUT_ODM)/etc/init/init.manet-display.rc \
    $(LOCAL_PATH)/configs/init/init.manet-audio.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.manet-audio.rc \
    $(LOCAL_PATH)/configs/init/ueventd.manet.rc:$(TARGET_COPY_OUT_VENDOR)/etc/ueventd.qcom.userdebug.rc

# Import the LOS24 shared source configuration without its proprietary vendor
# fragment; all Manet blobs are generated under vendor/xiaomi/manet.
$(call inherit-product, device/xiaomi/manet/common.mk)

# Fingerprint
# The Goodix HAL uses Xiaomi's extended v2 fingerprint_device_t ABI.
$(call soong_config_set,XIAOMI_BIOMETRICS_FINGERPRINT,IMPL_VER,V2)

PRODUCT_BROKEN_VERIFY_USES_LIBRARIES := true

# UDFPS handler and the Xiaomi mlipay HAL.
PRODUCT_PACKAGES += \
    libudfpshandler.manet \
    vendor.lineage.touch-service.xiaomi \
    libmlipay@1.1-prebuilt \
    mlipayd@1.1 \
    mlipay-hidl-1.1-rc \
    manifest_vendor.xiaomi.hardware.mlipay-hidl.xml

# Install Xiaomi's ABI-matched HIDL interface prebuilts directly; adding the
# generated source HIDL modules would create duplicate vendor output paths.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/prebuilts/mlipay-hidl/vendor/lib64/vendor.xiaomi.hardware.mlipay@1.0.so:$(TARGET_COPY_OUT_VENDOR)/lib64/vendor.xiaomi.hardware.mlipay@1.0.so \
    $(LOCAL_PATH)/prebuilts/mlipay-hidl/vendor/lib64/vendor.xiaomi.hardware.mlipay@1.1.so:$(TARGET_COPY_OUT_VENDOR)/lib64/vendor.xiaomi.hardware.mlipay@1.1.so

# Fingerprint
# /dev/goodix_fp is created 0600 root:root, but the Goodix HAL runs as user
# "system" and crashes (null device, then SIGSEGV) when it cannot open the node.
# The node permission is fixed via the shared ueventd rule in sm8650-common
# (ueventd.qcom.rc), which applies when the driver probes the node late in boot.

# Audio
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/audio/audio_policy_configuration_pineapple_qssi.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio/sku_pineapple_qssi/audio_policy_configuration.xml \
    $(LOCAL_PATH)/configs/audio/usecaseKvManager.xml:$(TARGET_COPY_OUT_VENDOR)/etc/usecaseKvManager.xml \
    $(LOCAL_PATH)/configs/audio/mixer_paths_pineapple_mtp.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio/sku_pineapple/mixer_paths_pineapple_mtp.xml \
    $(LOCAL_PATH)/configs/audio/resourcemanager_pineapple_mtp_vendor.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio/sku_pineapple/resourcemanager_pineapple_mtp.xml \
    $(LOCAL_PATH)/configs/audio/mixer_paths_pineapple_mtp.xml:$(TARGET_COPY_OUT_ODM)/etc/audio/sku_pineapple/mixer_paths_pineapple_mtp.xml \
    $(LOCAL_PATH)/configs/audio/resourcemanager_pineapple_mtp.xml:$(TARGET_COPY_OUT_ODM)/etc/audio/sku_pineapple/resourcemanager_pineapple_mtp.xml \
    $(LOCAL_PATH)/configs/audio/mixer_paths_overlay_static.xml:$(TARGET_COPY_OUT_ODM)/etc/audio/sku_pineapple/mixer_paths_overlay_static.xml \
    $(LOCAL_PATH)/configs/audio/mixer_paths_overlay_dynamic.xml:$(TARGET_COPY_OUT_ODM)/etc/audio/sku_pineapple/mixer_paths_overlay_dynamic.xml \
    $(LOCAL_PATH)/configs/audio/audio-test-config:$(TARGET_COPY_OUT_ODM)/etc/audio-test-config

# QSPA selects the Qualcomm IMS/QTI telephony APK set through read-only boot
# properties. Keep the default profile explicitly selected for this device.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/qspa/qspa_system.rc:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/init/qspa_system.rc \
    $(LOCAL_PATH)/configs/qspa/qspa_default.rc:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/qspa/qspa_default.rc

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH)

# Overlays
PRODUCT_PACKAGES += \
    FrameworksResManet \
    NfcResManet \
    SecureElementResTarget \
    SettingsOverlayManet \
    SettingsProviderResManet \
    SystemUIResManet \
    WifiResManet

# Lineage compat shims and VNDK34 prebuilts needed by the A16 blobs
PRODUCT_PACKAGES += \
    libui-v34 \
    libprocessgroup_shim \
    libcodec2_shim \
    libtinyxml2-v34 \
    libshim \
    libbinder_shim.vendor \
    libcamera_metadata_shim \
    libhidlbase_shim

# The blob for vendor.xiaomi.hardware.mediaeventgatherservice is packaged as
# ...-V1-ndk_vendor.so (module name suffix added by extract_utils) while its
# SONAME is ...-V1-ndk.so. libxlog.so -> audio.primary.pineapple.so resolve the
# library by file name, so ship it under the SONAME name as well.
PRODUCT_COPY_FILES += \
    vendor/xiaomi/manet/proprietary/vendor/lib64/vendor.xiaomi.hardware.mediaeventgatherservice-V1-ndk_vendor.so:$(TARGET_COPY_OUT_VENDOR)/lib64/vendor.xiaomi.hardware.mediaeventgatherservice-V1-ndk.so

# QCC syshal (vendor.xiaomi blob, A16) links against the unversioned
# libprotobuf-cpp-full.so, but Android 17 ships protobuf as
# libprotobuf-cpp-full-6.33.5.so and the soname-only name is gone.
# Ship the Android 16 library alongside it so the HAL can resolve.
PRODUCT_COPY_FILES += \
    device/xiaomi/manet/prebuilt/system_ext/lib64/libprotobuf-cpp-full.so:$(TARGET_COPY_OUT_SYSTEM_EXT)/lib64/libprotobuf-cpp-full.so
