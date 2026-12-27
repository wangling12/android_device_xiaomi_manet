#!/usr/bin/env -S PYTHONPATH=../../../tools/extract-utils python3
#
# SPDX-FileCopyrightText: 2024 The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#

from hashlib import sha256
from struct import pack
from xml.etree import ElementTree

import extract_utils.tools
from extract_utils.bp_builder import FileBpBuilder
from extract_utils.bp_encoder import BpJSONEncoder
from extract_utils.elf_parser import ELFFile, EM
from extract_utils.fixups_blob import (
    blob_fixup,
    blob_fixups_user_type,
)
from extract_utils.fixups_lib import (
    lib_fixup_remove,
    lib_fixup_remove_arch_suffix,
    lib_fixup_remove_proto_version_suffix,
    lib_fixups_user_type,
    libs_clang_rt_ubsan,
)
from extract_utils.main import (
    ExtractUtils,
    ExtractUtilsModule,
)
from extract_utils.makefiles import write_packages_inclusion

namespace_imports = [
    'device/xiaomi/manet',
    'device/xiaomi/sm8650-common',
    'vendor/xiaomi/sm8650-common',
    'hardware/qcom-caf/wlan',
    'hardware/qcom-caf/sm8650',
    'hardware/xiaomi',
    'vendor/qcom/opensource/commonsys-intf/display',
    'vendor/qcom/opensource/dataservices',
]

# Old OS4 callers allocate 0x108 bytes. The ComponentStore shipped by LOS
# requires 0x120 bytes, with RefBase at +0x110.
# Match the allocation PC, operator new call and two following instructions.
C2_STORE_SITES = {
    'vendor.dolby.media.c2@1.0-service': (0x1120, 0x94000253, 0x910003e8, 0xaa0003f3),
    'vendor.qti.media.c2@1.0-service': (0x29c8, 0x94000203, 0xaa0003f5, 0xf9400296),
    'vendor.qti.media.c2audio@1.0-service': (0x60b4, 0x94000454, 0xaa0003f4, 0xf94002b6),
}


def blob_fixup_c2_store(ctx, file, file_path, **kwargs):
    pc, *tail = C2_STORE_SITES[file.basename]
    old = pack('<4I', 0x52802100, *tail)  # mov w0, #0x108
    new = pack('<4I', 0x52802400, *tail)  # mov w0, #0x120
    with open(file_path, 'r+b') as f:
        data = f.read()
        if not data.startswith(b'\x7fELF\x02\x01'):
            raise ValueError(f'{file.basename}: expected little-endian ELF64')
        elf = ELFFile(f)
        if elf.machine != EM.AARCH64:
            raise ValueError(f'{file.basename}: expected AArch64')
        offset, _ = elf.address_to_offset(pc, len(old))
        if (offset is None or not data.startswith((old, new), offset)
                or data.count(old) + data.count(new) != 1):
            raise ValueError(f'{file.basename}: unknown or ambiguous allocation at {pc:#x}')
        if data.startswith(old, offset):
            f.seek(offset)
            f.write(new[:4])


def media_codecs_fixup():
    return blob_fixup().regex_replace(
        '.*media_codecs_(google_audio|google_c2|google_telephony|google_video|vendor_audio).*\\n',
        '',
    )


def blob_fixup_dolby_include(ctx, file, file_path, **kwargs):
    anchor = 'media_codecs_c2_audio.xml'
    dolby = 'media_codecs_dolby_audio.xml'
    with open(file_path, 'rb') as f:
        data = f.read()
    root = ElementTree.fromstring(data)
    includes = [node.get('href') for node in root.findall('Include')]
    if root.tag != 'MediaCodecs':
        raise ValueError(f'{file.basename}: expected MediaCodecs root')
    if includes.count(dolby) > 1:
        raise ValueError(f'{file.basename}: duplicate Dolby Include')
    if dolby in includes:
        return
    if includes.count(anchor) != 1:
        raise ValueError(f'{file.basename}: expected one active {anchor} Include')

    # Preserve stock formatting and skip matching lines in comments or nested elements.
    anchor_line = f'    <Include href="{anchor}" />\n'.encode()
    dolby_line = f'    <Include href="{dolby}" />\n'.encode()
    offset = 0
    for line in data.splitlines(keepends=True):
        offset += len(line)
        if line != anchor_line:
            continue
        updated = data[:offset] + dolby_line + data[offset:]
        if ElementTree.fromstring(updated).find(f'Include[@href="{dolby}"]') is not None:
            with open(file_path, 'wb') as f:
                f.write(updated)
            return
    raise ValueError(f'{file.basename}: unsupported {anchor} Include format')


def blob_fixup_spatializer(ctx, file, file_path, **kwargs):
    from pathlib import Path

    # Pin OS4's active policy so byte edits cannot hit comments or another module.
    patched = 'ffd653ac1ad9a61753ffe654fcf8332781deecbe52c03b518f21e2668f762f28'
    path = Path(file_path)
    data = path.read_bytes()
    digest = sha256(data).hexdigest()
    if digest == patched:
        return
    if digest != 'd3f67c44c4411eca015abb8da33e8bc494d7236ad7a07ce138c822948e101302':
        raise ValueError(f'{file.basename}: unexpected or partially patched pineapple policy')

    # Copy only the QSSI spatial port and append to supported primary routes.
    anchor = b'                <mixPort name="hifi_playback" role="source" />\n'
    port = b"""                <mixPort name="spatial output" role="source" flags="AUDIO_OUTPUT_FLAG_SPATIALIZER">
                    <profile name="" format="AUDIO_FORMAT_PCM_16_BIT"
                             samplingRates="48000" channelMasks="AUDIO_CHANNEL_OUT_STEREO"/>
                </mixPort>
"""
    data = data.replace(anchor, anchor + port, 1)
    for sink in ('Speaker', 'Wired Headset', 'Wired Headphones', 'USB Headset Out',
                 'BT A2DP Out', 'BT A2DP Headphones'):
        start = data.index(f'<route type="mix" sink="{sink}"'.encode())
        end = data.index(b'"/>', start)
        data = data[:end] + b',spatial output' + data[end:]
    if sha256(data).hexdigest() != patched:
        raise ValueError(f'{file.basename}: unexpected spatializer fixup result')
    path.write_bytes(data)


def blob_fixup_gralloc_029(ctx, file, file_path, *args, **kwargs):
    with open(file_path, 'rb') as f:
        data = bytearray(f.read())
    data[0x7ceb + 0x19] = 0xb5
    with open(file_path, 'wb') as f:
        f.write(data)

def lib_fixup_vendor_suffix(lib: str, partition: str, *args, **kwargs):
    return f'{lib}-{partition}' if partition == 'vendor' else None

def lib_fixup_system_ext_suffix(lib: str, partition: str, *args, **kwargs):
    return f'{lib}-system_ext' if partition == 'system_ext' else None

def lib_fixup_system_ext_protobuf(lib: str, partition: str, *args, **kwargs):
    return 'libprotobuf-cpp-full-21.7' if partition == 'system_ext' else None

lib_fixups: lib_fixups_user_type = {
    # UBSan-instrumented blobs link against the arch-specific clang runtime,
    # while the Soong module is called libclang_rt.ubsan_standalone
    libs_clang_rt_ubsan: lib_fixup_remove_arch_suffix,
    # OS4 blobs link the versioned protobuf soname,
    # while the Soong module is libprotobuf-cpp-full
    'libprotobuf-cpp-full-6.33.5': lib_fixup_remove_proto_version_suffix,
    (
        'android.hardware.graphics.composer3-V1-ndk',
        'android.hardware.graphics.allocator-V1-ndk',
        'android.hardware.graphics.composer3-V2-ndk',
        'libmilut',
        'libmips',
        'libmisr',
        'libagmmixer',
        'vendor.qti.hardware.display.composer3-V1-ndk',
    ): lib_fixup_remove,
    (
        'vendor.qti.hardware.qccsyshal@1.0',
        'vendor.qti.hardware.qccsyshal@1.1',
        'vendor.qti.hardware.qccsyshal@1.2',
        'vendor.qti.qccvndhal_aidl-V1-ndk',
    ): lib_fixup_system_ext_suffix,
    'libprotobuf-cpp-full': lib_fixup_system_ext_protobuf,
    (
        'vendor.qti.diaghal@1.0',
        'vendor.qti.imsrtpservice@3.0',
        'vendor.qti.imsrtpservice@3.1',
        'vendor.qti.ImsRtpService-V1-ndk',
    ): lib_fixup_vendor_suffix,
}

blob_fixups: blob_fixups_user_type = {
    # MiFace supplies native_handle_t outputs to the OS4 camera NDK.
    (
        'odm/bin/hw/mifaced',
        'odm/lib64/libmiface.so',
    ): blob_fixup()
        .replace_needed('libcamera2ndk_vendor.so', 'libcamera2ndk_miface.so'),
    'vendor/etc/audio/sku_pineapple/audio_policy_configuration.xml': blob_fixup()
        .call(blob_fixup_spatializer, need_tmp_dir=False),
    # Manet lacks both charger debug nodes. Their waits stall init for 30s + 2s.
    'vendor/etc/init/hw/init.batterysecret.rc': blob_fixup()
        .regex_replace(
            r'(?m)^    wait /sys/class/qcom-battery/double85 30\n'
            r'    wait /sys/class/qcom-battery/remove_temp_limit 2\n'
            r'    chmod 0664 /sys/class/qcom-battery/double85\n'
            r'    chmod 0664 /sys/class/qcom-battery/remove_temp_limit\n'
            r'    write /dev/kmsg "<3>init\.batterysecret\.rc: the double85 and '
            r'remove_temp_limit node now already exist"\n'
            r'    write /sys/class/qcom-battery/double85 \$\{persist\.sys\.charger\.double85\}\n'
            r'    write /sys/class/qcom-battery/remove_temp_limit \$\{persist\.sys\.charger\.remove_temp_limit\}\n',
            '',
        )
        .regex_replace(
            r'(?m)^on property:persist\.sys\.charger\.(double85|remove_temp_limit)=([01])\n'
            r'    write /dev/kmsg "<3>init\.batterysecret\.rc: persist\.sys\.charger\.\1 changed: \2"\n'
            r'    write /sys/class/qcom-battery/\1 \2\n\n',
            '',
        ),
    # QCC waits for session 101's directory before registering services.
    'vendor/etc/init/init.qccvendor.rc': blob_fixup()
        .regex_replace(
            r'(?m)^(    mkdir /data/vendor/qcc 0770 system system\n)'
            r'(?=    mkdir /data/vendor/qcc/shared 0770 system system$)',
            r'\1    mkdir /data/vendor/qcc/down 0770 system system\n'
            r'    mkdir /data/vendor/qcc/down/101 0770 system system\n',
        ),
    # Manet lacks the Metis module targeted by perf2's writepid.
    'vendor/etc/init/vendor.qti.hardware.perf2-hal-service.rc': blob_fixup()
        .regex_replace(
            r'(?m)^    writepid /sys/module/metis/parameters/common_persist_vip_task\n',
            '',
        ),
    # libar-pal must keep DT_NEEDED libaudioroute.so: the image ships our stub
    # under that exact name (device.mk A16_AUDIO_LIBS) and nothing ships a
    # suffixed variant, so renaming it makes audio.primary.pineapple.so fail
    # to dlopen and leaves the primary HW module unloadable (-19 ENODEV).
    'vendor/lib64/libar-pal.so': blob_fixup()
        .replace_needed('liblx-osal.so', 'liblx-osal-manet.so'),
    'vendor/lib64/liblx-osal-manet.so': blob_fixup()
        .fix_soname(),
    (
        'odm/etc/camera/enhance_motiontuning.xml',
        'odm/etc/camera/night_motiontuning.xml',
        'odm/etc/camera/motiontuning.xml'
    ): blob_fixup()
        .regex_replace('xml=version', 'xml version'),
    (
        'odm/lib64/libcamxcommonutils.so',
        'vendor/lib64/libcameraopt.so',
    ): blob_fixup()
        .add_needed('libprocessgroup_shim.so'),
    # Preserve the OTA allocator dependency set.  Rewriting V1 to V2 here
    # corrupts pipeline teardown under the Lineage camera provider.
    (
        'odm/lib64/hw/com.qti.chi.override.so',
        'odm/lib64/libchifeature2.so',
    ): blob_fixup()
        .add_needed('libprocessgroup_shim.so'),
    # CamX teardown double-frees this descriptor under Aperture.  Match the
    # surrounding instructions (ldr x0,[x21] / cbz / bl _ZdlPv / ldr w11 /
    # str xzr,[x21]) instead of the BL bytes, which are PC-relative and move
    # between blobs, and turn the delete into a NOP so the second free never
    # happens; the descriptor is leaked, which is cheaper than aborting the
    # camera provider on every lens switch.
    'odm/lib64/hw/camera.qcom.so': blob_fixup()
        .add_needed('libprocessgroup_shim.so')
        .binary_regex_replace(
            rb'\xa0\x02\x40\xf9\x60\xff\xff\xb4[\x00-\xff]{4}\x6b\x12\x40\xb9',
            b'\xa0\x02\x40\xf9\x60\xff\xff\xb4\x1f\x20\x03\xd5\x6b\x12\x40\xb9',
        ),
    # Avoid the vendor smooth-switch teardown race on the Lineage provider.
    # Keep multi-camera enabled: disabling it removes the ultrawide physical
    # camera from the logical camera controls on manet.
    'odm/etc/camera/camxoverridesettings.txt': blob_fixup()
        .regex_replace(
            'enableEarlyPipelineActivate=TRUE',
            'enableEarlyPipelineActivate=FALSE',
        )
        .regex_replace(
            'isSwitchAnimationSupported=TRUE',
            'isSwitchAnimationSupported=FALSE',
        )
        .regex_replace(
            'multiCameraEnable=FALSE',
            'multiCameraEnable=TRUE',
        )
        .regex_replace(
            'sessionMaxFlushWaitTime=1000',
            'sessionMaxFlushWaitTime=5000',
        ),
    'odm/lib64/com.qti.feature2.anchorsync.so': blob_fixup()
        .replace_needed('libtinyxml2.so', 'libtinyxml2-v34.so'),
    'odm/lib64/camera/plugins/com.xiaomi.plugin.anchor.so': blob_fixup()
        .replace_needed('libtinyxml2.so', 'libtinyxml2-v34.so'),
    'odm/lib64/hw/camera.xiaomi.so': blob_fixup()
        .add_needed('libprocessgroup_shim.so')
        .replace_needed('libui.so', 'libui-v34.so')
        .binary_regex_replace(
            b'\x00\x20\x80\x52\xf9\x03\x05\xaa',
            b'\x00\xa6\x81\x52\xf9\x03\x05\xaa',
        )
        .binary_regex_replace(
            b'\x00\x20\x80\x52\x08\x15\x40\xf9',
            b'\x00\xa6\x81\x52\x08\x15\x40\xf9',
        )
        .binary_regex_replace(
            b'\x00\x20\x80\x52\xf5\x03\x05\xaa',
            b'\x00\xa6\x81\x52\xf5\x03\x05\xaa',
        )
        .binary_regex_replace(
            b'\x00\x20\x80\x52\xf5\x03\x02\xaa',
            b'\x00\xa6\x81\x52\xf5\x03\x02\xaa',
        ),
    (
        'vendor/bin/hw/vendor.qti.media.c2@1.0-service',
        'vendor/bin/hw/vendor.dolby.media.c2@1.0-service',
        'vendor/bin/hw/vendor.qti.media.c2audio@1.0-service',
    ): blob_fixup()
        .call(blob_fixup_c2_store, need_tmp_dir=False)
        .add_needed('libshim.so'),
    (
        'vendor/etc/media_codecs.xml',
        'vendor/etc/media_codecs_pineapple.xml',
    ): media_codecs_fixup()
        .call(blob_fixup_dolby_include, need_tmp_dir=False),
    (
        'vendor/etc/media_codecs_pineapple_vendor.xml',
        'vendor/etc/media_codecs_pineapple_vendor_without_dvenc.xml',
    ): media_codecs_fixup(),
    'vendor/lib64/vendor.libdpmframework.so': blob_fixup()
        .add_needed('libhidlbase_shim.so')
        .add_needed('libbinder_shim.so'),
    (
        'vendor/lib64/libqcc_sdk.so',
        'vendor/lib64/libqms_xiaomi.so',
        'vendor/lib64/libqms_client.so',
        'vendor/bin/qcc-vendor',
        'vendor/bin/xtra-daemon',
        'vendor/bin/qms',
        'vendor/bin/cnd',
    ): blob_fixup()
        .add_needed('libbinder_shim.so'),
    'vendor/lib64/libqcodec2_core.so': blob_fixup()
        .add_needed('libcodec2_shim.so'),
    (
        'vendor.qti.hardware.display.composer-service',
        'vendor/lib64/libsnapdragoncolor-manager.so',
        'vendor/lib64/libdpps.so',
        'vendor/bin/poweropt-service',
    ): blob_fixup()
        .replace_needed('libtinyxml2.so', 'libtinyxml2_1.so'),
    (
        'vendor/lib64/libVoiceSdk.so',
        'vendor/lib64/libcapiv2uvvendor.so',
        'vendor/lib64/liblistensoundmodel2vendor.so',
    ): blob_fixup()
        .replace_needed('libtensorflowlite_c.so', 'libtensorflowlite_c_vendor.so'),
    # libar-gpr from A16 exports gpr_receiver_tid, so no shim is needed.
    'vendor/lib64/hw/audio.primary.pineapple.so': blob_fixup()
        .add_needed('libprocessgroup_shim.so'),
    'vendor/lib64/libxlog.so': blob_fixup()
        .replace_needed(
            'vendor.xiaomi.hardware.mediaeventgatherservice-V1-ndk.so',
            'vendor.xiaomi.hardware.mediaeventgatherservice-V1-ndk_vendor.so',
        ),
    'vendor/lib64/libgrallocutils.so': blob_fixup()
        .call(blob_fixup_gralloc_029),
}


def write_camera_extensions(ctx, packages):
    # Prefer the stock implementation over the global AOSP sample. Unlike
    # dex_import, java_import supplies the paths required by optional_uses_libs.
    jar = blobs.file_list.all_files.get_file(
        'vendor/framework/androidx.camera.extensions.impl.jar'
    )
    (
        FileBpBuilder(
            jar, 0, packages.vendor_prop_rel_sub_path, BpJSONEncoder(legacy=ctx.legacy)
        )
        .set_rule_name('java_import')
        .name(jar.root)
        .set_owner(packages.vendor)
        .owner()
        .prefer()
        .jars()
        .set('sdk_version', 'current')
        .set('installable', True)
        # Soong's D8 wrapper skips embedded DEX and merges it back unchanged.
        .set('compile_dex', True)
        .specific()
        .write(ctx.bp_out)
    )
    write_packages_inclusion([jar.root], ctx.product_mk_out)


module = ExtractUtilsModule(
    'manet',
    'xiaomi',
    blob_fixups=blob_fixups,
    lib_fixups=lib_fixups,
    namespace_imports=namespace_imports,
    check_elf=True,
    add_firmware_proprietary_file=True,
    skip_main_proprietary_file=True,
)
blobs = module.add_proprietary_file(
    'proprietary-files.txt', pre_makefile_generation_fn=write_camera_extensions
)


def _apply_libagm_patch():
    """Re-apply the libagm.so capture fix after the blobs are extracted.

    vendor/xiaomi/manet/proprietary/ is not tracked, so every run of this
    script puts the stock libagm.so back. The A16 AGM blob then trips over the
    zero channel map this device's tx_macro returns. See tools/patch_libagm.py
    for what the two 4-byte patches do.
    """
    import subprocess
    from pathlib import Path

    root = Path(__file__).resolve().parents[3]
    script = Path(__file__).resolve().parent / 'tools' / 'patch_libagm.py'
    blob = root / 'vendor' / 'xiaomi' / 'manet' / 'proprietary' / 'vendor' / 'lib64' / 'libagm.so'
    if not blob.is_file():
        print(f'skipping libagm patch: {blob} not found')
        return
    subprocess.run([str(script), '--input', str(blob)], check=True)


if __name__ == '__main__':
    utils = ExtractUtils.device(module)
    utils.run()
    _apply_libagm_patch()
