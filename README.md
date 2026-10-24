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

## Patches

This device tree ships patches for AOSP repositories under `patches/`. They are
not applied automatically, so run `patches/apply_patches.sh` once after every
`repo sync`:

```bash
./patches/apply_patches.sh
```

The script is idempotent - already-applied patches are skipped. Current patches:

- `0001-Aperture-prefer-logical-camera-with-most-physicals.patch`: adds
  `physicalCameraIds` to Aperture's camera model and prefers the logical camera
  with the most physical cameras, so the triple-camera variant backing the
  tele lens is the one that opens (`packages/apps/Aperture`).

Only Aperture is patched. The framework-side camera filtering is left alone:
`vendor.camera.aux.packagelist` (see `configs/properties/odm.prop`) already
controls which packages may open the auxiliary logical cameras.
