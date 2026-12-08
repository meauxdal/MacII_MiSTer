# Macintosh II for MiSTer

## Build and firmware

The Quartus project is `MacII.qpf`. Its configuration in `MacII.qsf` selects the Macintosh II (`MACII`); defining `MACIICX` instead builds the Macintosh IIcx on the same video-card platform. `MacIIx.qpf` builds the Macintosh IIx (`MACIIX`). The build options are listed at the top of `MacII.sv`. The core loads Apple firmware through MiSTer Main at startup, so building the RBF requires no Apple ROM files. The synthesized FPU uses the project's checked-in microcode.

### Toby SDRAM prototype

For Macintosh II builds, add
`set_global_assignment -name VERILOG_MACRO "TOBY_SDRAM=1"` to
`MacII.qsf` to select SDRAM-backed VRAM. The default uses Toby's existing
packed BRAM backend. The prototype maps the full 512 KiB aperture at
20 MiB in SDRAM and prefetches each line into one of two on-chip buffers.

Run `bash sim/toby/run.sh` with Icarus Verilog and the sibling
`MacSE30_MiSTer_db0` checkout. The bench checks all four depths while
the CPU and disk ports are active. An alternate db0 path can be passed
as the first argument.

### Firmware

Generate the startup files locally with Python 3 and your MAME ROMs. For
example, from the repository root:

```sh
python scripts/prepare_firmware.py macii macii.zip adbmodem.zip nb_m2vc.zip
```

Pass the actual paths to your ZIPs. The script also accepts extracted ROM
files and identifies each dump by size and SHA-1, so ZIP members can be
renamed or stored in a merged set. For other archive formats, extract
the required files first. The default output is `firmware/<target>/`,
which Git ignores. Copy the generated `boot*.rom` files to the
corresponding core folder under MiSTer's `games/`.

The firmware slots follow the db0 SE/30 and IIcx cores. The system ROM
and ADB slots also match the IIci core. MiSTer Main sends each slot at
index `N << 6`.

| Target and MiSTer folder | `boot0.rom` System | `boot1.rom` Built-in video | `boot2.rom` ADB | `boot3.rom` NuBus video |
| --- | --- | --- | --- | --- |
| `macii` / `MACII` | `97221136.rom` (II FDHD, `mac2fdhd`) | Unused | 342S0440-B | Toby |
| `macii-revb` / `MACII` | `9779d2c4.rom` (original II, Rev B, `macii`) | Unused | 342S0440-B | Toby |
| `maciicx` / `MACIICX` | `97221136.rom` (`mac2fdhd` parent or standalone `maciicx`) | Unused | 342S0440-B | Toby |
| `macse30` / `MACSE30` | `97221136.rom` (`mac2fdhd` parent or standalone `macse30`) | `se30vrom.uk6` from `macse30` | 342S0440-B | Unused |

The `MACII` core runs as either Mac II, depending on the system ROM. By default it is a **Mac II FDHD**, Apple's upgrade of the same board, which reads 1.44 MB floppies: the `macii` target writes the universal ROM `97221136.rom` (the same file as the IIx and IIcx) as `boot0.rom`. The Rev B ROM `9779d2c4.rom` (target `macii-revb`) makes it the original Mac II, 800K floppies only; keep a copy in the folder to switch to it. **Advanced > Load ROM** in the OSD loads another `.rom` and remembers it: that ROM then loads at every start in place of `boot0.rom`, until another is chosen. With no choice made, `boot0.rom` loads. Both share the folder's PRAM. Memory stays 8 MB with either ROM: the universal ROM can size larger SIMMs, but with the Mac II's HMMU and no 68851 the machine addresses 24 bits.

ADB is `342s0440-b.bin` from `adbmodem`. Toby is `342-0008-a.bin`
from `nb_m2vc`. Both are used byte for byte as dumped. Older Mac II
installations should move any existing `boot1.rom` and `boot2.rom`
aside before copying the generated files, since those names used to
hold NuBus card dumps.

The `legacy` target writes the Rev B system ROM with an optional fast-boot patch and the High Resolution and 8*24 card declaration ROMs, for porting those two cards (the old NuBus modules that used them were removed on 2026-12-08 and are in the history at `234a0ed`):

```sh
python scripts/prepare_firmware.py legacy macii.zip nb_m2hr.zip nb_mdc824.zip
```

- Built on Daniel Baum's SE/30 and IIcx core (the `se30_*` machine, the TG68K 68030 kernel and its changelog in `TG68K_030_changelog.md`)
- The first version of this repository was forked from [MacPlus](https://github.com/MiSTer-devel/MacPlus_MiSTer); that tree was removed on 2026-12-08
- [snow](https://github.com/twvd/snow) emulator used as reference
