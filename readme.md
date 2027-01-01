# Macintosh II for [MiSTer](https://github.com/MiSTer-devel/Main_MiSTer/wiki)

The Apple Macintosh II of 1987, and its FDHD upgrade, on MiSTer FPGA. One core covers both: the system ROM you load decides which one it is.

## What it has

- 68020 CPU with a 68881 FPU
- A choice of MMU: Apple's own address chip (AMU), or a 68851 for A/UX
- 8 MB of memory
- Apple's Macintosh II Video Card: 640x480 in black and white, or 4, 16 or 256 colours or greys
- Sound (Apple Sound Chip)
- One floppy drive: 400K and 800K disks, and 1.44 MB with the FDHD ROM
- Two SCSI hard disks and a CD-ROM drive
- ADB keyboard and mouse
- Settings (PRAM) kept in an image file
- The programmer's interrupt switch, for MacsBug

Not included: serial ports and LocalTalk, Ethernet, CD audio, a second floppy drive, other NuBus cards, and more than 8 MB of memory.

## Setup

1. Copy the newest `MacII_<date>.rbf` from [releases](releases) to `_Computer` on the MiSTer's SD card.
2. Put the ROMs in `games/MACII` (see [ROMs](#roms)).
3. Put a bootable hard disk or floppy image there too, and mount it from the menu (F12).

Mount the start-up disk, then choose **Apply and reset**. Options that wait for a reset show **Changes pending** until then.

## ROMs

ROMs are not included. The core needs three files in `games/MACII`:

| File | Contents | Size |
| --- | --- | --- |
| `boot0.rom` | System ROM, one of the two below | 256 KB |
| `boot2.rom` | ADB transceiver, 342S0440-B; without it the keyboard and mouse don't work | 1 KB |
| `boot3.rom` | Macintosh II Video Card, 342-0008-A | 4 KB |

| System ROM | Machine | Floppies |
| --- | --- | --- |
| `97221136` | Macintosh II FDHD; the same ROM as the IIx, IIcx and SE/30 | 400K, 800K, 1.44 MB |
| `9779d2c4` | The original Macintosh II (Rev B) | 400K, 800K |

`97221136` is the usual choice. To switch, keep the other ROM in the folder and pick it with **Advanced > Load ROM**. The core remembers it and loads it at every start in place of `boot0.rom`, until you pick another.

`scripts/prepare_firmware.py` makes the three files from MAME's ROM sets. It finds each ROM by size and SHA-1, so the names inside the ZIPs don't matter:

```sh
python scripts/prepare_firmware.py macii macii.zip adbmodem.zip nb_m2vc.zip
```

The files go to `firmware/macii/`. Use `macii-revb` in place of `macii` for the original Mac II's ROM.

If you used an older test version of this core, move its `boot1.rom` and `boot2.rom` away first: those names used to hold other cards' ROMs.

## Disks

- **HDD 0** and **HDD 1** (`.img`, `.vhd`, `.hda`) are at SCSI IDs 0 and 1. An image needs an Apple partition map and driver, and [Disk Jockey](https://diskjockey.onegeekarmy.eu/) makes one that has both. Never mount the same file in both slots, and don't use a file that is read-only: the Mac isn't told, and what it writes is lost.
- **BlueSCSI Toolbox** needs a Main build with Mac II shared slot 3 support. Mount HDD 0 and create `games/MACII/shared` for file transfers, or use the shared folder configured in Main. Put disc images in `games/MACII/CD3` for the guest CD changer. The changer works independently of the shared folder. See [the transport and verification notes](docs/BlueSCSI.md).
- **CD** mounts data discs (`.iso`, `.toast`) in the CD-ROM drive at SCSI ID 3. The System needs Apple's CD-ROM extension to read them.
- **Floppies** can be raw images (`.dsk`, `.img`), DiskCopy 4.2 or MOOF. They are write-protected until **Floppy write** is turned on. Set it before you mount the disk, and don't turn it off while the Mac is writing. Eject a disk from within the Mac before mounting another.

Shut the Mac down before you reset the core or switch to another one.

## Menu

- **MMU** picks the AMU, as the Mac II was sold, or the 68851. Mac OS works with either; A/UX needs the 68851.
- **Input > Mouse speed** slows a modern mouse down. **Swap Alt/Win keys** swaps Command and Option: normally Alt is Command and the Windows key is Option.
- **Advanced > PRAM** keeps settings such as the start-up disk and the number of colours. Copy the blank `MacII.nvr` from [releases](releases) to `games/MACII` and pick it once. A new image loads at the next **Apply and reset**.
- **Advanced > Clear PRAM and reset** goes back to default settings and restarts the Mac.
- **Advanced > Interrupt (NMI)** is the programmer's switch.
- **Advanced > After Shut Down** leaves the Mac off, or restarts it. When it is off, **Apply and reset** turns it on again.

## A/UX

A/UX 3.1.1, Apple's Unix, runs from a hard disk image with A/UX installed. Set **MMU** to 68851 and choose **Apply and reset**. If the disk's Mac OS partition has System 7.5.3 on it, A/UX Startup stops with error IN-11; the System 7.0.1 that comes with A/UX works.

Shut A/UX down properly before a reset, because it keeps recent writes in memory.

## Building

Open `MacII.qpf` in Quartus Prime 17.0.2 Lite and compile. No ROM files are needed. The build options are listed at the top of `MacII.sv`. For a Macintosh IIcx or IIx, use Daniel Baum's [MacSE30_MiSTer](https://github.com/MiSTer-devel/MacSE30_MiSTer).

The benches in `sim` run in WSL or Linux with Icarus Verilog or GHDL, and `sim/fpu/run_macii.sh` in ModelSim. `SingleStepTests` holds CPU and FPU tests, with results from a real Mac II. [docs/RELEASE_READINESS.md](docs/RELEASE_READINESS.md) says what has been checked for the release.

## Credits

- **Daniel Baum**: the SE/30 and IIcx core this one is built on ([MacSE30_MiSTer](https://github.com/MiSTer-devel/MacSE30_MiSTer)), including the logic board, video card, floppy, sound, SDRAM controller and the 68030 bus and caches
- **Tobias Gubener**: the TG68K CPU
- **apolkosnik**: its 68030 MMU, which also serves as the 68851 here ([Minimig-AGA_MiSTer](https://github.com/apolkosnik/Minimig-AGA_MiSTer), branch `030_mmu2`)
- **Kitrinx** (Jamie Blanks): the [MC68881](https://github.com/Kitrinx/MC68881)
- **Meauxdal**: the Macintosh II itself (the 68020, AMU and 68851 options, the 68881's connection), MOOF floppies and the menu
- **Dani Sarfati**: an earlier Mac II core, the `SingleStepTests` benches, and work on the CPU and MMU that came by way of the [MacLC](https://github.com/MiSTer-devel/MacLC_MiSTer) and [MacIIvi](https://github.com/danifunker/MacIIvi_MiSTer) cores
- **Sorgelig**: the MiSTer framework and the [MacPlus core](https://github.com/MiSTer-devel/MacPlus_MiSTer), where the SCSI disks started; that core began as **Steve Chamberlin**'s [Plus Too](http://www.bigmessowires.com/plus-too/)
- [MAME](https://github.com/mamedev/mame) and [Snow](https://github.com/twvd/snow), used as references

## Licence

GNU General Public License, version 2 or (at your option) any later version; see [LICENSE](LICENSE). The TG68K files are LGPL 3.0 or later, and `rtl/m68881` is under the [MIT licence](rtl/m68881/LICENSE).
