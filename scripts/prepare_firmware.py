#!/usr/bin/env python3
"""Generate local Mac II core firmware from MAME ZIPs or extracted ROM files."""

import argparse
import hashlib
import sys
import zipfile
from pathlib import Path


MACII = ("9779d2c4.rom", 0x40000, "db6b504744281369794e26ba71a6e385cf6227fa")
MAC030 = ("97221136.rom", 0x40000, "753b94351d94c369616c2c87b19d568dc5e2764e")
SE30_VIDEO = ("se30vrom.uk6", 0x2000, "584201cc67d9452b2488f7aaaf91619ed8ce8f03")
ADB = ("342s0440-b.bin", 0x400, "4a35a44605073ae6076a0292e2056ee4d938d1bd")
TOBY = ("342-0008-a.bin", 0x1000, "abe85d8a882bb2b8187a28bd6707fc2f5d77eedd")
HIRES = ("341-0660.bin", 0x2000, "37c59f38ae34021d0cb86c2e76a598b7e6077c0d")
MDC824 = ("3410868.bin", 0x8000, "4d3c0632711b7b31c8e0c5cfdd7ec1904f178336")

TARGETS = {
    # The MACII core defaults to the II FDHD (universal ROM); macii-revb gives
    # the original Mac II's Rev B ROM instead.
    "macii": {"boot0.rom": MAC030, "boot2.rom": ADB, "boot3.rom": TOBY},
    "macii-revb": {"boot0.rom": MACII, "boot2.rom": ADB, "boot3.rom": TOBY},
    "maciicx": {"boot0.rom": MAC030, "boot2.rom": ADB, "boot3.rom": TOBY},
    "macse30": {"boot0.rom": MAC030, "boot1.rom": SE30_VIDEO, "boot2.rom": ADB},
    "legacy": {"boot0.rom": MACII, "341-0660.bin": HIRES, "3410868.bin": MDC824},
}


def read_roms(paths, required):
    wanted = {sha1 for _, _, sha1 in required}
    sizes = {size for _, size, _ in required}
    found = {}

    def record(data):
        digest = hashlib.sha1(data).hexdigest()
        if digest in wanted:
            found[digest] = data

    for path in paths:
        if path.suffix.lower() == ".zip":
            with zipfile.ZipFile(path) as archive:
                for member in archive.infolist():
                    if not member.is_dir() and member.file_size in sizes:
                        record(archive.read(member))
        elif path.stat().st_size in sizes:
            record(path.read_bytes())

    missing = [f"{name} (SHA-1 {sha1})" for name, _, sha1 in required if sha1 not in found]
    if missing:
        raise ValueError("missing or incorrect MAME ROMs: " + ", ".join(missing))
    return found


def word_hex(data):
    return b"".join(data[i:i + 2].hex().encode("ascii") + b"\n"
                    for i in range(0, len(data), 2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=TARGETS)
    parser.add_argument("inputs", type=Path, nargs="+", help="MAME ZIPs or extracted ROM files")
    parser.add_argument("--output-root", type=Path,
                        default=Path(__file__).resolve().parents[1] / "firmware")
    args = parser.parse_args()

    required = TARGETS[args.target]
    output = args.output_root / args.target
    try:
        roms = read_roms(args.inputs, required.values())
        files = {name: roms[rom[2]] for name, rom in required.items()}
        if args.target == "legacy":
            # Same checksum and branch patches as patch_rom_nomemtest.sh.
            patched = bytearray(files["boot0.rom"])
            for offset, value in ((0x002, 0xc4), (0x0ec, 0x60), (0x1a8, 0x60)):
                patched[offset] = value
            files["boot0-nomemtest.rom"] = bytes(patched)
            files["boot1.hex"] = word_hex(files["341-0660.bin"])
            files["boot2.hex"] = word_hex(files["3410868.bin"])

        # Validate every input and existing output before writing the set.
        for name, data in files.items():
            path = output / name
            if path.exists() and path.read_bytes() != data:
                raise ValueError(f"existing output differs: {path}")
        output.mkdir(parents=True, exist_ok=True)
        for name, data in files.items():
            path = output / name
            try:
                with path.open("xb") as handle:
                    handle.write(data)
            except FileExistsError:
                if path.read_bytes() != data:
                    raise
    except (OSError, ValueError, zipfile.BadZipFile, RuntimeError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1

    print(f"{output}: {', '.join(files)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
