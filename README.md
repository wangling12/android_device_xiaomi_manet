#  Device Tree for Redmi K70 Pro (Manet)

## Spec Sheet

| Feature                 | Specification                                                              |
| :---------------------- | :--------------------------------                                          |
| CPU                     | 1x3.3 GHz Cortex-X4 & 3x3.2 GHz Cortex-A720 & 2x3.0 GHz Cortex-A720 & 2x2.3 GHz Cortex-A520|
| Chipset                 | Qualcomm SM8650-AB Snapdragon 8 Gen 3 (4 nm)                                      |
| GPU                     | Adreno 750                                                                 |
| Memory                  | 12 GB / 16 GB / 24 GB                                                                |
| Shipped Software        | Android 14, HyperOS                                                        |
| Storage                 | 256 GB / 512 GB / 1 TB                                                           |
| Battery                 | 5000 mAh                                                                   |
| Dimensions              | 160.86 x 74.95 x 8.21 mm                                |
| Display                 | 6.67 inches, 3200 x 1440, 120 Hz AMOLED                                   |
| Rear Camera             | 50 MP, f/1.6,  OIS                            |
|                         | 50 MP                                     |
|                         | 12 MP                                                  |
| Front Camera            | 16 MP                                       |
| Release Date            | October 2023              |

## Repositories

This device tree and its kernel, devicetree and module trees are published
under `github.com/wangling12`, not under `LineageOS`. A plain `breakfast manet`
cannot find them: put the manifest from `.repo/local_manifests/manet.xml` in
place before syncing.

## Known limitations

- Screen-off long-press on the fingerprint reader does nothing. The stock
  `sensors.qsh.so` exposes a `xiaomi.sensor.fod_detector` sensor, but activating
  it returns INVALID_OPERATION because the Goodix GT9916 driver does not provide
  the touch-class nodes the Xiaomi HAL expects. The display overlay leaves
  `config_dozeUdfpsLongPressSensorType` unset, so the doze service never asks
  for it. Fingerprint unlock, double-tap wake and AOD are unaffected.
- `vendor.panel.color` / `vendor.panel.vendor` / `vendor.panel.display` stay
  `UNKNOWN`: the stock `init.panel_info.sh` reads them from
  `/sys/class/touch/touch_dev`, which the Goodix driver does not provide.

## Shared code

No AOSP repository is patched or modified by this tree. Everything the port
needs is either configuration in this file's siblings or code that lives here.

**Camera** is configuration only. `vendor.camera.aux.packagelist` (see
`configs/properties/odm.prop`) plus the Aperture RRO under `overlays/` decide
which lenses get their own button. The RRO drops cameras 2, 5 and 6 through
`config_ignoredAuxCameraIds`, leaving three back-facing entry points: id 0
(wide, SAT down to ultra), id 3 (ultra, 1.91 mm) and id 4 (tele, 7.10 mm).
Aperture renders one button per camera because `config_logicalZoomRatios` is
empty, and opens the first back-facing camera, which is id 0 with this list.

**The power HAL** keeps a permanent proximity subscriber alive so
PowerManagerService does not read a value frozen from before the sensor stopped
being sampled. The API for that lives in `libsensorndkbridge`, which
`frameworks/hardware/interfaces` marks `proprietary`: it installs to
`/vendor/lib64` but has no vendor variant, so a `vendor: true` module cannot link
it. `power/power-mode.cpp` resolves the seven ASensor/ALooper entry points with
`dlopen`/`dlsym` instead, and `common.mk` installs the library through
`PRODUCT_PACKAGES` - nothing links it, so that AOSP tree is left alone too.
