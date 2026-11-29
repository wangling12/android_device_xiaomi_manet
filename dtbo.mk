#
# Copyright (C) 2024 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Custom dtbo.img rule for manet (used through BOARD_CUSTOM_DTBOIMG_MK).
#
# Why the stock QCOM path cannot be used here:
# sm8650-common sets BOARD_USES_QCOM_MERGE_DTBS_SCRIPT := true, so the default
# DTBO rule in vendor/lineage/build/tasks/kernel.mk depends on
# $(INSTALLED_DTBIMAGE_TARGET) and expects merge_dtbs.py to populate
# $(DTBS_BASE) and $(DTBS_OUT). The base DTB recipe consumes those two
# directories as its own output, so by the time the stock DTBO rule runs
# $(DTBS_OUT) has already been folded into dtb.img and the `find $(DTBS_OUT)
# ...` in the dtbo recipe expands to a partially consumed or empty list:
#   ValueError: List of dtimages to add to DTBO not provided
# The two settings are mutually exclusive, so the merge path is unusable as-is.
#
# BOARD_CUSTOM_DTBOIMG_MK is checked first in vendor/lineage/build/tasks/kernel.mk
# (before both the merge-script and the make-dtbo-target branches), so this
# file replaces both of them. Both images are source-built: dtb.img from the
# kernel's dtbs target through merge_dtbs.py, dtbo.img from the two overlays
# below. The base DTB lives in boot.img, dtbo.img carries only the overlays.
#
# The sources are compiled by the kernel's `dtbs` target into $(KERNEL_OUT).
# Do not use $(MKDTBOIMG) here: kernel.mk defines it after including this file,
# so it would expand to nothing.
#
# Two overlays are packaged:
#
#   1. manet-sm8650-overlay.dtbo - the full device overlay restored from the
#      stock dtbo.img (display/camera content included). The audio
#      configuration (codec, macros, pinctrl, cs35l43 amplifiers) is merged
#      into the same file as fragments 61-67, so there is no separate audio
#      dtbo.
#      Source: kernel/xiaomi/sm8650-devicetrees/qcom/manet-sm8650-overlay.dts
#
#   2. manet-sde-display-overlay.dtbo - the display overlay rewritten to follow
#      the upstream structure (n11u panel, regulator table, sde_dsi overrides).
#      Source: kernel/xiaomi/sm8650-devicetrees/qcom/display/display/
#              manet-sde-display-overlay.dts
#
# The audio configuration used to be a third, standalone manet-audio.dtbo, but
# it never took effect on the device: the bootloader resolves an overlay's
# external labels against the base DT's __symbols__ only, not against nodes
# added by entries applied before it. The audio overlay referenced
# hap_swr_slave_reg, a label the main overlay introduces and the base DT does
# not have, so the whole entry was silently discarded. Keeping the audio
# fragments in the same file as the main overlay turns every such reference
# into a local fixup the bootloader can always resolve.
#
# Order in the image matters. The bootloader applies the entries in the order
# they appear in dtbo.img, and when two overlays set the same property the one
# applied last wins. The display overlay must therefore come AFTER the main
# overlay so that its sde_dsi / mdss_mdp configuration overrides the older
# values still carried by the main overlay. The base DT
# (01_pineapple_v2.dtb) already carries the audio skeleton
# (spf_core_platform / lpass_cdc / lpi_tlmm / audio_gpr and the hw-vote
# clocks), so pineapple-audio.dtbo is not packaged.
# Do not reorder these arguments.
MANET_DTBO := $(DTBS_BASE)/manet-sm8650-overlay.dtbo

# The display overlay is emitted one directory deeper than its Kbuild entry
# suggests. qcom/display/Kbuild lists it as
#   dtbo-$(CONFIG_ARCH_PINEAPPLE) += display/manet-sde-display-overlay.dtbo
# That `display/` prefix is relative to qcom/display/, while the sources
# themselves live in the nested qcom/display/display/ directory. The resulting
# .dtbo therefore lands in .../qcom/display/display/ - hence the doubled
# `display/display/` segment in the path below.
MANET_DISPLAY_DTBO := $(TARGET_OUT_INTERMEDIATES)/KERNEL_OBJ/arch/$(KERNEL_ARCH)/boot/dts/vendor/qcom/display/display/manet-sde-display-overlay.dtbo

# The recipe of $(INSTALLED_DTBIMAGE_TARGET) runs `make dtbs` and then moves
# every top-level .dtb/.dtbo of .../dts/vendor/qcom into $(DTBS_BASE) before
# running merge_dtbs.py on them. That move is why the bare overlay has to be
# taken from $(DTBS_BASE) and not from $(KERNEL_OUT)/.../qcom/ any more: after
# the move the original path no longer holds the file.
#
# Depending on $(INSTALLED_DTBIMAGE_TARGET) therefore does three things: it
# serializes this rule behind the kernel build that produces the overlays, it
# guarantees the move has already happened, and it makes dtbo.img stale whenever
# the base DTB image is rebuilt. Without that dependency a clean build has no
# rule for the .dtbo files at all.
#
# The display overlay is unaffected by the move: it lives one directory deeper
# (qcom/display/display/) and kernel.mk only moves vendor/*/*.dtbo, so it is
# still read straight from $(KERNEL_OUT).
#
# $(DTBS_BASE)/manet-sm8650-overlay.dtbo is the PRISTINE overlay as compiled by
# dtc -- 410031 bytes, 807 fragments, msm-id <0x22d 0x20000>..., board-id
# <0x08 0x00> -- matching the stock 410475-byte entry. Do NOT use anything from
# $(DTBS_OUT): merge_dtbs.py treats the overlay itself as a base and folds every
# matching techpack into it, producing 878 KB blobs that duplicate the base DT's
# content and get emitted twice.
$(BOARD_PREBUILT_DTBOIMAGE): $(INSTALLED_DTBIMAGE_TARGET)
	mkdir -p $(dir $@)
	$(HOST_OUT_EXECUTABLES)/mkdtboimg create $@ --page_size=$(BOARD_KERNEL_PAGESIZE) \
		$(MANET_DTBO) $(MANET_DISPLAY_DTBO)
