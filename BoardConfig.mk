#
# Copyright (C) 2023 The Android Open Source Project
#
# SPDX-License-Identifier: Apache-2.0
#

DEVICE_PATH := device/xiaomi/manet
# Opt into the OSS kernel path so sm8650-common's BoardConfigCommon sets up
# TARGET_KERNEL_SOURCE / TARGET_KERNEL_CONFIG / TARGET_KERNEL_EXT_MODULES.
# Must be set before the common BoardConfig is included.
TARGET_OPT_IN_OSS_KERNEL := true
# Inherit from sm8650-common
include device/xiaomi/sm8650-common/BoardConfigCommon.mk

BOARD_VENDOR_KERNEL_MODULES_LOAD += mi_thermal_interface.ko

# Manet uses the partition geometry from its stock firmware, which differs
# from the generic LOS24 pineapple common profile.
BOARD_DTBOIMG_PARTITION_SIZE := 20971520
BOARD_SUPER_PARTITION_SIZE := 9126805504
BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 9116319744

# sm8650-common sizes product as "tree size x1.1 + 1.19G OTA reserve" and
# leaves the slack inside super unassigned. Full GApps do not fit the
# resulting 1.6G, so pin the partition instead: super has ~2.4G headroom
# and 3G still leaves ~1G for Virtual A/B snapshots. config.mk rejects a
# pinned size next to a reserved size, so drop the latter explicitly.
BOARD_PRODUCTIMAGE_PARTITION_RESERVED_SIZE :=
BOARD_PRODUCTIMAGE_PARTITION_SIZE := 3221225472

# Double-tap-to-wake writes the Goodix driver's sysfs directly; keep the
# implementation local so the shared common tree stays device-agnostic.
SOONG_CONFIG_NAMESPACES += qtipower
SOONG_CONFIG_qtipower += mode_ext_lib
SOONG_CONFIG_qtipower_mode_ext_lib := power_mode_ext

# Expose the Goodix high-touch polling control through the Lineage Xiaomi
# touch service. The stock THP configuration uses 240 Hz normally and 480 Hz
# for the high-touch/game profile.
SOONG_CONFIG_NAMESPACES += XIAOMI_TOUCH
SOONG_CONFIG_XIAOMI_TOUCH += HIGH_TOUCH_POLLING_PATH
SOONG_CONFIG_XIAOMI_TOUCH_HIGH_TOUCH_POLLING_PATH := /sys/devices/platform/goodix_ts.0/high_touch_polling

DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += \
    hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml \
    $(DEVICE_PATH)/configs/vintf/compatibility_matrix.mlipay-hidl.xml

# Display density (matches the stock manet profile)
TARGET_SCREEN_DENSITY := 560

# Dtb/o: both images are built from kernel/xiaomi/sm8650-devicetrees.
#
# BOARD_USES_QCOM_MERGE_DTBS_SCRIPT (set in sm8650-common) makes kernel.mk run
# QCOM's merge_dtbs.py over every DTB produced by the kernel's dtbs target and
# every DTBO under dts/vendor, keyed by qcom,msm-id and qcom,board-id, then
# concatenate the results into dtb.img. That overlay pass is what supplies the
# nodes a bare SoC base lacks: 47 qcom,gpu-pwrlevel entries, 10 iova-mem-map
# nodes, the ipclite signals, audio/WSA and camera CSIPHY nodes, thermal cdevs.
#
# dtbo.img needs its own rule: kernel.mk's stock DTBO path depends on the merge
# script having populated $(DTBS_OUT), which never happens when the base DTB
# goes through merge_dtbs.py itself. dtbo.mk replaces that path and packs the
# two source-built overlays directly.
TARGET_NEEDS_DTBOIMAGE := true
BOARD_CUSTOM_DTBOIMG_MK := device/xiaomi/manet/dtbo.mk

# Kernel: the Image and the vendor modules are both built from source.
# sm8650-common's BoardConfigCommon owns TARGET_KERNEL_SOURCE,
# TARGET_KERNEL_CONFIG (gki_defconfig + vendor/pineapple_GKI.config +
# vendor/xiaomi/sm8650_GKI.config + vendor/manet_GKI.config) and
# TARGET_KERNEL_EXT_MODULES; the module load lists live in the root of
# device/xiaomi/sm8650-common (modules.load.*, modules.blocklist).
#
# clang 17 enables stricter diagnostics (-Wdefault-const-init-*-unsafe,
# -Wuninitialized-const-pointer) than this GKI tree satisfies.
TARGET_KERNEL_ADDITIONAL_FLAGS := KCFLAGS=-Wno-error

# OTA
TARGET_OTA_ASSERT_DEVICE := manet

# Properties
# Keep the property baseline paired with manet's stock audio, Bluetooth and
# modem blobs. Filter only these two common inputs; ODM, product and system_ext
# properties continue to come from the LOS24 shared tree.
TARGET_SYSTEM_PROP := $(filter-out $(COMMON_PATH)/configs/properties/system.prop,$(TARGET_SYSTEM_PROP))
TARGET_VENDOR_PROP := $(filter-out $(COMMON_PATH)/configs/properties/vendor.prop,$(TARGET_VENDOR_PROP))
TARGET_SYSTEM_PROP += $(DEVICE_PATH)/configs/properties/system-common.prop
TARGET_VENDOR_PROP += $(DEVICE_PATH)/configs/properties/vendor-common.prop
TARGET_ODM_PROP += $(DEVICE_PATH)/configs/properties/odm.prop
TARGET_SYSTEM_PROP += $(DEVICE_PATH)/configs/properties/system.prop

# SEPolicy
BOARD_VENDOR_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/vendor
BOARD_ODM_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/odm
SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/system_ext/private

# Inherit from the proprietary version
include vendor/xiaomi/manet/BoardConfigVendor.mk
