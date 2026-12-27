# Release readiness

Updated 2026-12-25. This is the first release. Nothing in `rtl` or `MacII.sv` changes from here on unless a test fails, because any change means a new build and new tests.

## Candidate

`MacII_A16_20261225.rbf`, built from 032eb66 with Quartus 17.0.2, seed 1. SHA-256 `6acff74bf008206ecf3ef9446a8ed04c36b720ab8109e03f6fdbf114a74cb537`. It is on both MiSTers in `_Alt-II`.

- **Timing:** met at all four corners. Worst setup +0.293 ns (94 MHz SDRAM clock, slow 100 C), HDMI +0.385 ns, worst hold +0.094 ns.
- **Size:** 35,480 of 41,910 ALMs (85 %), 219 of 553 RAM blocks.
- **Debug:** no probes. Options set: `MACII`, `TOBY_SDRAM`, `MISTER_DISABLE_ALSA`.
- `sys` is identical to the upstream template (d6324f2, 2026-11-20).

Changes since A14, the last build with a long soak: the new menu, live Floppy write (off by default), key swap, NMI, a picked PRAM image waits for reset, and more fitter margin on the HDMI scaler. The 68882 fixes in 121add9 don't affect this core, which uses the 68881.

## Simulation

Run on 2026-12-25 on the source of A16. All pass.

- [x] CPU, AMU and 68851 (`sim/cpu020/run.sh`): 42 pass. 12 cases are marked known, the same as before. They turn translation on under a running instruction stream.
- [x] 68881 in the machine (`sim/fpu/run_macii.sh`): both MMU settings.
- [x] FPU state frames (`sim/fpu/run.sh`), sound (`sim/asc/run.sh`), PRAM (`sim/pram/run.sh`, 57 checks).
- Not run: `sim/toby` and `sim/machine`. They need a checkout that no longer exists.

## Tests on hardware

Elle, 2026-12-27: "mac ii is all good, automated testing on hardware passed". Which of the items below that run covered was not listed, so the boxes are left as they were. All of these are for A16.

- [ ] **Mac OS, MMU on AMU:** cold boot to the Finder under System 7.5.5. Try 1, 4 and 256 colours, and play an alert sound twice.
- [ ] **PRAM:** pick `releases/MacII.nvr` while the Mac runs. The Mac keeps running and **Changes pending** shows. **Apply and reset** loads it. Change the start-up disk or colours, reload the core, and check that the change stuck. Then **Clear PRAM and reset**.
- [ ] **Floppy write:** with it off, a disk mounts locked. With it on, on a disposable image, create a folder, eject, remount and find it. Then switch it both ways with a disk in: from off to on, the disk may stay locked until it is ejected.
- [ ] **NMI and key swap:** one press enters MacsBug once and `g` resumes. The swap exchanges Command and Option.
- [ ] **Load ROM:** `9779d2c4` starts and reads an 800K disk. Then go back to `97221136`.
- [ ] **CD-ROM:** an ISO mounts and a file copies off it.
- [ ] **A/UX, MMU on 68851:** 3.1.1 boots to its Finder and shuts down cleanly.
- [ ] **Stock Main 20261203:** the Mac starts, and hard disk writes, a floppy, the CD-ROM and PRAM work. Everyone will run this until our Main patch is accepted.
- [ ] **Soak:** a few hours idle and in use on AMU, and overnight under A/UX. A14 ran about 24 hours without a crash, after one idle crash on Daniel's MiSTer that nobody has reproduced.

If it crashes with MacsBug installed, photograph the registers before any reset, then run `dm a6-2e0 2e0`, `dm a6 40` and `hc`.

## Known limits

- 8 MB of memory with either ROM and either MMU.
- A hard disk image that is read-only on the SD card looks writable to the Mac, and what it writes is lost (`rtl/scsi.v`, MODE SENSE always reports "not protected"). Found by reading the code.
- The SDRAM read capture is outside the timing report. The core picks one of two capture clocks at start-up by testing the memory. `MacII.sdc` names `scripts/sta_corners.tcl` for checking it, but that script is not in this repository.
- On stock Main there is no default PRAM image: it has to be picked once. There is also no hard disk write buffer, so writes may be slower.
- No serial ports, LocalTalk, Ethernet, CD audio, second floppy drive or other NuBus cards.

## Before publishing

- [x] Files that belong to others, and a list of private network addresses, are out of the current version (2026-12-25): Motorola's 68020 and 68881 manuals, a copied web page, `docs/My Mac II specs.md`, and the six test hard disk images with Apple's SCSI driver. They are still in the public history, so a MiSTer-devel repository should start without it.
- [x] `releases/empty_hdd.zip`, which has Apple's SCSI driver too, and the unused `bin2dsk.sh` are out as well (2026-12-25). The readme points to Disk Jockey for blank disks.
- [ ] Copy A16 to `releases/MacII_20261225.rbf`, unchanged.
- [ ] Bring `main` up to `drop-iix`. It is a fast-forward.
- [ ] The core has no MiSTer-devel repository yet. It joins the official distribution once it has one.
- [ ] Our Main patch (`f57c078` on `pr/mac-cores`) can follow later if the stock Main test passes.
