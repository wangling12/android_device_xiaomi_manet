# SPDX-License-Identifier: Apache-2.0
"""Check a built manet product without changing device settings or starting any HAL."""

import argparse
import json
from pathlib import Path
import re
import subprocess


PANEL = "xiaomi_n11u_42_02_0a_cmd_mode_dsc_dsi_panel"
MODES = {258: "Vivid", 256: "Saturated", 257: "Standard",
         269: "Original", 268: "P3", 267: "sRGB"}


def read_array(dump, name):
    match = re.search(r"array/" + name + r"\s+\(\) \(array\) size=\d+\s+(\[[^]]*\])", dump)
    if not match:
        raise ValueError(f"Missing default array {name}")
    return json.loads(match[1])


def check(product, aapt2):
    packages = (product / "product_packages.txt").read_text().split()
    installed = (product / "installed-files-system_ext.txt").read_text()
    if "XiaomiParts" in packages or "XiaomiParts.apk" in installed:
        raise ValueError("XiaomiParts would add a second display controller")

    def resources(module):
        if module not in packages:
            raise ValueError(f"Missing product package {module}")
        apk = product / "odm/overlay" / (module + ".apk")
        return subprocess.check_output([aapt2, "dump", "resources", apk], text=True)

    framework = resources("FrameworksResXiaomi")
    settings = resources("SettingsResXiaomi")
    modes = read_array(framework, "config_availableColorModes")
    if modes != list(MODES) or read_array(settings, "config_color_mode_options_values") != modes:
        raise ValueError("Unexpected mode IDs or fallback order")
    if read_array(settings, "config_color_mode_options_strings") != list(MODES.values()):
        raise ValueError("Settings labels do not match the panel modes")
    if not re.search(r"integer/config_accessibilityColorMode\s+\(\) 2\s", framework):
        raise ValueError("Unexpected accessibility override")
    defaults = (product / "odm/etc/build.prop").read_text().splitlines()
    if f"persist.sys.sf.native_mode={modes[0]}" not in defaults:
        raise ValueError("SF default differs from the framework fallback")
    vendor = (product / "vendor/build.prop").read_text().splitlines()
    if "ro.surface_flinger.has_wide_color_display=true" not in vendor:
        raise ValueError("Missing wide color configuration")

    # SF collects vendor SDR intents from SRGB and selects a match per output gamut.
    calibration = product / "odm/etc/display" / f"qdcm_calib_data_{PANEL}.json"
    profiles = json.loads(calibration.read_text())[PANEL]
    intents = set()
    for profile in profiles.values():
        if isinstance(profile, dict) and profile.get("DynamicRange") == "SDR":
            app = profile["Applicability"]
            intents.add((app["RenderIntent"], app["ColorPrimaries"]))
    for mode in modes:
        for gamut in ("sRGB", "P3"):
            if (mode, gamut) not in intents:
                raise ValueError(f"Missing {gamut} SDR intent {mode} in {calibration.name}")


def check_hwc(log):
    # This boot log has adjacent, counted sRGB and P3 lists in one millisecond.
    # The binder thread can change between lists, but not within a list.
    prefix = (r"(\d\d-\d\d \d\d:\d\d:\d\d\.\d{3}) +(\d+) +(\d+) I SDM +: "
              r"HWCColorModeStc::GetRenderIntent")
    count = re.compile(prefix + r"Count: mode: ([79]) supported rendering intent count = (\d+)")
    entry = re.compile(prefix + r"s: Color mode = ([79]) is supported with render intent = (0|[1-9]\d*)")
    required = {str(mode) for mode in MODES}
    srgb = current = None
    with log.open(errors="replace") as lines:
        for line in lines:
            line = line.rstrip("\n")
            if header := count.fullmatch(line):
                if current or header[4] != "9" or header.groups()[:2] != srgb:
                    srgb = None
                current = header.groups()[:4]
                expected = int(header[5])
                values = set()
                continue
            row = entry.fullmatch(line)
            if not row or row.groups()[:4] != current or row[5] in values:
                srgb = current = None
                continue
            values.add(row[5])
            if len(values) == expected:
                if row[4] == "9" and srgb and required <= values:
                    return
                srgb = current[:2] if row[4] == "7" and required <= values else None
                current = None
    raise ValueError("No complete paired HWC enumeration with all manet SDR intents")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("product", type=Path, help="out/target/product/manet")
    parser.add_argument("--aapt2", default="aapt2")
    parser.add_argument("--hwc-log", type=Path,
                        help="check adjacent counted sRGB/P3 lists in a threadtime boot log")
    args = parser.parse_args()
    try:
        check(args.product, args.aapt2)
        if args.hwc_log:
            check_hwc(args.hwc_log)
            print("HWC reported all six SDR intents for sRGB and P3. "
                  "This does not verify a screen mode switch.")
    except ValueError as error:
        parser.error(str(error))
    print("manet SDR color mode configuration passed")
