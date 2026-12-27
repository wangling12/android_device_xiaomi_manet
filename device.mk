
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
    $(LOCAL_PATH)/configs/init/init.manet-charging.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.manet-charging.rc \
    $(LOCAL_PATH)/configs/perf/commonresourceconfigs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/commonresourceconfigs.xml \
    $(LOCAL_PATH)/prebuilt/lib64/libqti-perfd.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libqti-perfd.so \
    $(LOCAL_PATH)/configs/init/ueventd.manet.rc:$(TARGET_COPY_OUT_VENDOR)/etc/ueventd.qcom.userdebug.rc

# Import the LOS24 shared source configuration without its proprietary vendor
# fragment; all Manet blobs are generated under vendor/xiaomi/manet.
$(call inherit-product, device/xiaomi/manet/common.mk)

# gyro_fusion_interface is built from the vendor blob's own soong namespace,
# which PRODUCT_PACKAGES cannot see.  Adding that whole blob namespace to
# PRODUCT_SOONG_NAMESPACES is not an option either: it collides (soong "prefer"
# conflict) with the same-named CAF prebuilt already in the LOS source tree.
# So just copy the .so into /vendor/lib64/hw.  audio.primary.pineapple.so
# depends on it; without it the primary audio HAL fails to dlopen (-19) and
# AudioPolicyManager ends up with no output devices at all.
PRODUCT_COPY_FILES += vendor/xiaomi/sm8650-common/proprietary/vendor/lib64/hw/gyro_fusion_interface.so:$(TARGET_COPY_OUT_VENDOR)/lib64/hw/gyro_fusion_interface.so

# Face unlock
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/init/miface.rc:$(TARGET_COPY_OUT_ODM)/etc/init/miface.rc \
    frameworks/native/data/etc/android.hardware.biometrics.face.xml:$(TARGET_COPY_OUT_ODM)/etc/permissions/android.hardware.biometrics.face.xml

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
# ueventd.manet.rc sets it to 0660 system:system; init.xiaomi.rc from
# sm8650-common widens it to 0666 for the mlipay HAL that also opens it.

# Audio
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/configs/audio/audio_policy_configuration_pineapple_qssi.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio/sku_pineapple_qssi/audio_policy_configuration.xml \
    $(LOCAL_PATH)/configs/audio/mixer_paths_pineapple_mtp.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio/sku_pineapple/mixer_paths_pineapple_mtp.xml \
    $(LOCAL_PATH)/configs/audio/manet-mic-path.sh:$(TARGET_COPY_OUT_VENDOR)/bin/manet-mic-path.sh \
    $(LOCAL_PATH)/prebuilt/bin/tinymix:$(TARGET_COPY_OUT_VENDOR)/bin/tinymix \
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
# Compile the enrollment layout with Settings to resolve its private resources.
PRODUCT_PACKAGE_OVERLAYS += device/xiaomi/manet/overlay/miface
PRODUCT_ENFORCE_RRO_EXCLUDED_OVERLAYS += device/xiaomi/manet/overlay/miface

PRODUCT_PACKAGES += \
    ApertureResManet \
    FrameworksResManet \
    LineagePlatformResManet \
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

# Thirteen vendor libraries link against the unversioned libtinyxml2.so SONAME.
# The factory image resolves it from /system, which the vendor namespace cannot
# see, so ship the library in /vendor under the name they ask for. It cannot be
# a prebuilt module: external/tinyxml2 already owns the libtinyxml2 module name
# and Soong rejects a vendor prebuilt with the same name.
PRODUCT_COPY_FILES += \
    vendor/xiaomi/manet/proprietary/vendor/lib64/libtinyxml2.so:$(TARGET_COPY_OUT_VENDOR)/lib64/libtinyxml2.so

# The QCC.apk manifest for XTRA requires an explicit false value.
# PackageManager skips the package if the property is unset.
PRODUCT_SYSTEM_EXT_PROPERTIES += \
    persist.vendor.sys.location.xtra.native_download=false

# QCC syshal (vendor.xiaomi blob, A16) links against the unversioned
# libprotobuf-cpp-full.so, but Android 17 ships protobuf as
# libprotobuf-cpp-full-6.33.5.so and the soname-only name is gone.
# Ship the Android 16 library alongside it so the HAL can resolve.
PRODUCT_COPY_FILES += \
    device/xiaomi/manet/prebuilt/system_ext/lib64/libprotobuf-cpp-full.so:$(TARGET_COPY_OUT_SYSTEM_EXT)/lib64/libprotobuf-cpp-full.so

# The stock primary audio HAL is an Android 16 blob and is tightly coupled to
# the Android 16 PAL/GSL/GPR/AGM stack: mixing it with the Android 17 versions
# built from qcom-caf crashes in ResourceManager::ResourceManager():
#
#   #05 libar-pal.so (ResourceManager::ResourceManager()+1572)
#   #06 libar-pal.so (ResourceManager::getInstance() (.cfi)+76)
#   #07 libar-pal.so (pal_init.cfi+340)
#   #08 audio.primary.pineapple.so (AudioDevice::Init()+132)
#
# The libar-pal/libagm blobs on this device are already the A16 ones; the four
# missing pieces (gpr/gsl/agmclient/lx-osal) were being filled in from the
# A17 tree. Ship the A16 versions instead, and drop the corresponding built
# modules from PRODUCT_PACKAGES (device/xiaomi/{manet,sm8650-common}/common.mk)
# so nothing overwrites them. libar-gpr from A16 also exports
# gpr_receiver_tid, which is what the HAL was failing to resolve before.
# The rest of the audio library names below come from the factory image, except
# libaudioroute: it does not exist on this device at all. The A16 libar-pal blob
# has DT_NEEDED libaudioroute.so but the factory image never ships one -- PAL
# simply fails audio_route_init() and runs without AudioRoute XML support. A17
# resolves DT_NEEDED at dlopen time, so the absence aborts the HAL, while
# shipping A17's real libaudioroute crashes instead (struct audio_route and
# struct mixer_ctl changed layout between releases):
#
#   #00 libtinyalsa.so        mixer_ctl_get_type
#   #01 libaudioroute.so      audio_route_update_mixer
#   #02 libaudioroute_ext.so  parse_default_ctl
#   #04 libar-pal.so          ResourceManager::init_audio()
#
# libaudioroute.so here is therefore a stub (see audioroute_stub.c next to it,
# built with the tree's clang for aarch64-linux-android) that reproduces the
# factory behaviour: audio_route_init() returns NULL so PAL takes its
# no-AudioRoute path, and every other entry point tolerates the NULL handle.
A16_AUDIO_LIBS := \
    libagm_compress_plugin \
    libagm_mixer_plugin \
    libagm_pcm_plugin \
    libagmclient \
    libar-acdb \
    libar-gpr \
    libar-gsl \
    libats \
    libaudioroute \
    liblx-osal \
    libpalclient

PRODUCT_COPY_FILES += $(foreach l,$(A16_AUDIO_LIBS),\
    device/xiaomi/manet/prebuilt/vendor/lib64/$(l).so:$(TARGET_COPY_OUT_VENDOR)/lib64/$(l).so)
