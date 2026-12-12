#!/usr/bin/env python3
#
# SPDX-FileCopyrightText: 2026 The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#
# Re-apply the libagm.so capture fix after re-extracting the vendor blobs.
#
# vendor/xiaomi/manet/proprietary/ is .gitignored, so every fresh
# extract-files.py run puts the stock libagm.so back and capture goes silent
# again.  Run this script afterwards to restore the two 4-byte patches.
#
# Why the patches exist:
#   AGM derives the capture channel map from the kernel.  This device's
#   lpass_cdc_tx_macro does not implement get_channel_map, so the kernel always
#   returns a zero channel count and the A16/A17 AGM blob trips over it twice:
#
#     0x21EE4  b.hs 0x22724 -> b 0x22724
#              (02 42 00 54 -> 10 02 00 14)  skip the chmap[0] < channels check
#     0x2274C  ldr w7,[x27,#4] -> movz w7,#0x24
#              (67 07 40 B9 -> 87 04 80 52)  hard-code active_channels_mask
#
#   active_channels_mask is a bitmap of enabled DECs.  0x24 = bit2 | bit5 =
#   DEC2 | DEC5, i.e. the analog-mic path (AMIC1 + AMIC5) used by this port.
#   If a future usecase enables a different DEC combination, this fixed mask
#   will be wrong for it.
#
# Patched file: 217,744 bytes, sha256
#   901d5f190314f1dc3958930fec066a47c0ef939254e241539ab2bace7cf3e1d6
#
# Usage:
#   python3 device/xiaomi/manet/tools/patch_libagm.py [--input PATH] [--check]

import argparse
import hashlib
import os
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path

EXPECTED_SIZE = 217744
EXPECTED_SHA256 = '901d5f190314f1dc3958930fec066a47c0ef939254e241539ab2bace7cf3e1d6'

# This script lives at <repo>/device/xiaomi/manet/tools/patch_libagm.py.
# Ascending from the tools directory: tools -> manet -> xiaomi -> device -> repo.
REPO_ROOT = Path(__file__).resolve().parent.parents[3]
DEFAULT_INPUT = REPO_ROOT / 'vendor/xiaomi/manet/proprietary/vendor/lib64/libagm.so'


@dataclass(frozen=True)
class Patch:
    offset: int
    pristine: bytes
    patched: bytes
    what: str


PATCHES = (
    Patch(
        offset=0x20EE4,
        pristine=bytes.fromhex('02 42 00 54'),
        patched=bytes.fromhex('10 02 00 14'),
        what='skip chmap[0] < channels check (b.hs -> b)',
    ),
    Patch(
        offset=0x2174C,
        pristine=bytes.fromhex('67 07 40 B9'),
        patched=bytes.fromhex('87 04 80 52'),
        what='active_channels_mask = 0x24, i.e. DEC2|DEC5 (ldr -> movz)',
    ),
)


def hexstr(raw: bytes) -> str:
    return ' '.join(f'{b:02X}' for b in raw)


def sha256_of(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def classify(data: bytes, patch: Patch) -> str:
    actual = bytes(data[patch.offset:patch.offset + len(patch.pristine)])
    if actual == patch.patched:
        return 'already-patched'
    if actual == patch.pristine:
        return 'pristine'
    return 'unexpected'


def write_atomic(path: Path, data: bytes) -> None:
    """Replace `path` with `data` without ever leaving a half-written blob."""
    fd, tmp_name = tempfile.mkstemp(prefix=path.name + '.', dir=str(path.parent))
    try:
        with os.fdopen(fd, 'wb') as tmp:
            tmp.write(data)
            tmp.flush()
            os.fsync(tmp.fileno())
        os.chmod(tmp_name, path.stat().st_mode & 0o7777)
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def fail(message: str) -> int:
    print(f'error: {message}', file=sys.stderr)
    return 2


def main() -> int:
    parser = argparse.ArgumentParser(
        description='Re-apply the libagm.so capture fix (idempotent).',
    )
    parser.add_argument(
        '--input',
        type=Path,
        default=DEFAULT_INPUT,
        help=f'libagm.so to patch (default: {DEFAULT_INPUT})',
    )
    parser.add_argument(
        '--check',
        action='store_true',
        help='only report the patch state, do not modify the file',
    )
    args = parser.parse_args()

    path: Path = args.input
    if not path.is_file():
        return fail(f'{path}: not a regular file')

    data = bytearray(path.read_bytes())
    if len(data) != EXPECTED_SIZE:
        return fail(
            f'{path}: size is {len(data)} bytes, expected {EXPECTED_SIZE} '
            '(is this the right libagm.so?)'
        )

    states = []
    for patch in PATCHES:
        state = classify(data, patch)
        actual = bytes(data[patch.offset:patch.offset + len(patch.pristine)])
        if state == 'unexpected':
            print(f'[0x{patch.offset:05X}] unexpected: {hexstr(actual)}')
            return fail(
                f'[0x{patch.offset:05X}] unexpected bytes {hexstr(actual)}; '
                f'expecting pristine {hexstr(patch.pristine)} '
                f'or patched {hexstr(patch.patched)}. Refusing to touch the file.'
            )
        states.append(state)
        if args.check:
            print(f'[0x{patch.offset:05X}] {state}: {hexstr(actual)}  ({patch.what})')

    if args.check:
        if all(state == 'already-patched' for state in states):
            overall, status = 'already-patched', 0
        else:
            overall, status = 'pristine', 1
        print(f'{path}: {overall}')
        print(f'sha256:  {sha256_of(data)}')
        print(f'expected: {EXPECTED_SHA256}')
        return status

    changed = 0
    for patch, state in zip(PATCHES, states):
        if state == 'already-patched':
            print(f'[0x{patch.offset:05X}] already patched, skipping')
        else:
            data[patch.offset:patch.offset + len(patch.patched)] = patch.patched
            changed += 1
            print(
                f'[0x{patch.offset:05X}] patched '
                f'{hexstr(patch.pristine)} -> {hexstr(patch.patched)} '
                f'({patch.what})'
            )

    if changed:
        write_atomic(path, bytes(data))
        print(f'{path}: applied {changed} patch(es)')
    else:
        print(f'{path}: already patched, nothing to do')

    digest = sha256_of(bytes(data))
    print(f'sha256:  {digest}')
    print(f'expected: {EXPECTED_SHA256}')
    if digest != EXPECTED_SHA256:
        print(
            'warning: sha256 differs from the known-good build; the file has '
            'additional differences from the stock blob.',
            file=sys.stderr,
        )
    return 0


if __name__ == '__main__':
    sys.exit(main())
