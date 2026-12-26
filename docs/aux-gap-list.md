# A/UX on the Mac II: what it needs, what the core lacks

Audit of 2026-12-07. Goal: make the Mac II core complete enough to run A/UX, then use A/UX as the acceptance test for our 68020 (`CPU020` on the SE/30 kernel), the one CPU in the workspace not yet proven. Fixes found here go to MacLC later through Codex's refactor.

## What A/UX asks of a Mac II (primary sources)

Sources: A/UX installation guides and release notes in `RetroDocs/apple/bitsavers/pdf/apple/mac/a_ux` (1.0 Installation Guide 030-3253-A, 1.0 Release Notes Nov 87, 2.0 Installation Guide 030-0754-A, 3.0 Installation Guide 1992), MAME `src/mame/apple/macii.cpp` (master, read 2026-12-07), and our Snow fork (`snow/core/src/emulator/mod.rs`, `cpu_m68k/pmmu/mmu851.rs`).

- **A 68851 PMMU in place of the AMU.** Every release says so for the original II (1.0 guide p. 3, 2.0 guide p. 1-11, 3.0 guide p. 1-2). Without one the A/UX Startup application stops with "No PMMU / Can NOT launch an A/UX kernel" (1.0 guide p. 26, 2.0 guide A-4, 3.0 guide C-2). The IIx and later have the PMMU on the 68030.
- **RAM:** 2 MB for A/UX 1.0, 4 MB for 2.0, 8 MB for 3.0's installer ("I'm sorry, but this machine has only x megabytes", 3.0 guide C-2). 8 MB is enough for every release; more is comfort, not a requirement.
- **An FPU:** the 3.0 guide makes it a requirement (the IIsi needs one added; "NoFPU", C-2). The II ships with a 68881. The 1.0 kernel prints "MC68881 Floating Point Coprocessor ID %d" at boot (release notes table 6-1), so it talks to the FPU early.
- **Storage:** a SCSI disk, 80 MB minimum, 160 MB recommended for 3.0; installing 3.0 needs a SCSI CD-ROM (or a preinstalled disk image).
- **Video:** a NuBus video card (the II has no on-board video). A/UX's console uses Apple's cards; the Toby card (`nubus_tfb.v`) in slot $9 is one.
- **Kernel self-checks to expect:** "CPU can't page fault properly" (a catastrophic panic, 1.0 release notes table 6-1) is the first place a broken 68020/68851 bus-error restart shows. Autoconfiguration probes every NuBus slot at boot and panics on an unexpected interrupt from an empty slot.
- **MAME's model:** `macii` is `M68020PMMU` (a 68020 with a 68851); the AMU machine is the separate `maciihmu`, whose HMMU is on with VIA2 PB3 low. RAM options: `macii` 1M-8M ("The original Mac II will go off the rails if it sees RAM greater than 8MB", the Rev A/B ROM); `mac2fdhd` (universal ROM) up to 128M. Six slots $9-$E; slot IRQs on VIA2 PA0-PA5, summary on VIA2 CA1; SCSI IRQ on VIA2 CB2, DRQ via the pseudo-DMA helper. No FPU device in that file.
- **Snow models the same machine:** Mac II / II FDHD as a 68020 with a 68881 and an optional 68851 (`add_68851()`, `mmu851.rs`, which notes the 68030 MMU is a subset of the 68851 plus TT registers). It is the oracle for every step below.

## What the core has today

- **CPU:** the SE/30 kernel with `CPU020`: CPU type "10", so the 68030 PMMU (`TG68K_PMMU_030.vhd`) is still synthesized, but every CpID 0 opcode takes the F-line (`TG68KdotC_Kernel.vhd:9121-9131`), as a II with the AMU does. The HMMU (`rtl/hmmu.v`, inside `rtl/tg68k/tg68k.v:221-232`) maps 24-bit addresses when VIA2 PB3 is low.
- **FPU:** the SE/30's cycle-level MC68882 (`rtl/fpu/se30_fpu.v`) on the coprocessor interface; it identifies as a 68882 (FSAVE idle $1F38, busy $1FD4).
- **RAM:** pinned to 8 MB for `CPU020` (`MacII.sv:507`), since the HMMU addresses 24 bits.
- **NuBus:** six slots ($9-$E) on the IIcx NuChip model (`iicx_nuchip.v`): empty slots time out after 256 NuBus clocks and bus-error; slot $9 holds the Toby card (or High-Res / 8*24), its IRQ on VIA2.
- **SCSI:** db0's 53C80 and GLUE paths (`se30_scsi.v`, `se30_ncr53c80.v`; DRQ on VIA2 CA2). The same stack runs A/UX on db0's SE/30, and NetBSD 11.1 on our IIx.

## Gaps, by how much they block A/UX

1. **68851 PMMU (blocking).** Nothing answers CpID 0, so the ROM finds no PMMU and A/UX refuses to start. The 030 MMU in the kernel covers most of it (TC, CRP, SRP, table walks, PMOVE, PFLUSH, PTEST, PLOAD, the ATC). Missing for a 68851: the CpID 0 opcodes reaching the MMU under `CPU020`; the HMMU switched off when the 68851 is fitted (the AMU socket holds the 68851); the 68851-only registers (PCSR, CAL, VAL, SCC, AC, BAD0-7, BAC0-7, DRP; the PMMU file says they were dropped as unused on the Amiga, `TG68K_PMMU_030.vhd:132`) and instructions (PVALID, PBcc, PDBcc, PScc, PTRAPcc, PSAVE, PRESTORE, PFLUSHR, PFLUSHS); no TT0/TT1 on a 68851 (an F-line or ignore, to be checked). The Snow trace (below) settles which of these A/UX uses: few of them. Proposal: a runtime OSD option, "MMU: AMU / 68851", in the one MACII RBF (the logic is already in the build, so it should cost little area).
2. **RAM above 8 MB (not blocking).** Needs the 68851 with the universal ROM; the Rev B ROM must stay at 8 MB (MAME's note). With the 68851 option on and boot0 the universal ROM, offer 16/32/64 MB as the IIcx build does, clamped to the SDRAM module.
3. **68881 identity (not blocking, accuracy).** A/UX also supports the 68882 (it runs on the IIx), so this does not stop the test, but the II's FPU is a 68881: FSAVE frames $1F18 (idle) and $1FB4 (busy), and no 68882 concurrency. A `FPU881` parameter in `se30_fpu.v` under `CPU020`. Worth doing before calling the 020 "proven", because A/UX's context switch FSAVEs and FRESTOREs the frame on every process switch.
4. **68020 paths A/UX exercises (unknown until it runs).** Bus errors from the MMU on a 68020 (format $A/$B frames, SSW, data output buffer), instruction restart through RTE, MOVES, CAS/CAS2, cpSAVE/cpRESTORE of the FPU across a page fault. These are the 020 bugs the test is meant to find; each crash gets a bench in `sim/cpu020` and a line in the component map.
5. **NuBus and SCSI (expected to work; verify).** Empty-slot timeouts, slot IRQs and the 53C80 are db0's and proven under A/UX on the SE/30 and NetBSD on our IIx. Verify on the IIx first. Open: Toby card SDRAM timing (`TOBY_SDRAM`, clk_mem hold −0.547 ns at A02).

## 68851 scope (Snow trace, 2026-12-07)

How it was taken: our Snow fork's headless runner (`mac-tests/runner`, `RUNNER_PMMU=1`, 8 MB, the Mac II v2 ROM `9779D2C4`, the Macintosh II Video Card in slot 9, the unmodified `AUX_3_1_1GB` image at SCSI 0), with a temporary hook that logs every CpID 0 instruction (the F000 group, and any CpID 0 opcode that takes the F-line) and the descriptor type of every table the walk reads. Not committed to Snow. In about 2.4 billion cycles the ROM boots, System 7.0.1 starts A/UX Startup, the kernel takes over at about 560 M cycles and runs to `init` (Snow then shows "INIT: Command is respawning too rapidly", a Snow-side issue). That covers the ROM, Mac OS, the A/UX kernel's MMU setup and some 3500 context switches; not the A/UX Finder. A second run on the image the first one left dirty stopped in A/UX Startup's fsck, so use a fresh copy each time.

Every form that ran (68851 encoding; n = count in the clean run):

| Who | Opcode / ext | Instruction | n | 030 PMMU today |
|---|---|---|---|---|
| ROM | F008 4200 | PMOVE TC,A0 (the PMMU probe, $40803B06) | 1 | **F-line**: An is not a 030 PMOVE mode |
| ROM | F000 4000 | PMOVE D0,TC | 705 | **F-line**: Dn |
| ROM | F01F 4C00 | PMOVE (A7)+,CRP | 352 | **F-line**: (An)+ |
| ROM / Mac OS | F028 4000, 4200, 4E00 | PMOVE (d16,A0),TC; PMOVE TC,(d16,A0); PMOVE CRP,(d16,A0) | 2329, 2, 1 | ok |
| Mac OS / kernel | F010 4C00, F012 4C00, F010 4200, F010 4800 | PMOVE (A0),CRP; (A2),CRP; TC,(A0); (A0),SRP | 1169, 3543, 1, 1 | ok |
| kernel | F017 4000 | PMOVE #imm,TC | 1 | **F-line**: immediate |
| kernel | F010 0A00 | PMOVE TT0,(A0): the kernel's 030 probe | 1 | **must become F-line** with the 68851 (Snow traps it, and the kernel then takes its 68851 path) |
| kernel | F000 2400 | PFLUSHA | 173 | ok |
| kernel | F000 3494 | PFLUSHS #4,#4 (mode 101) | 1415 | **F-line**: 68851-only mode |
| kernel | F010 3893 | PFLUSH #3,#4,(A0) | 1680 | ok |
| kernel | F010 3CF5 | PFLUSHS #5,#7,(A0) (mode 111) | 3543 | **F-line**: 68851-only mode |
| kernel | F010 A000 | PFLUSHR (A0) | 49 | **F-line**: 68851-only |
| kernel | F010 9D08 | PTESTW D0,(A0),#7,A0 | 6715 | ok (FC from Dn, level 7, A-register return) |
| kernel | F011 6200 | PMOVE PSR,(A1) (same encoding as MMUSR) | 6715 | ok; PSR $0203 after the PTEST (M, 3 levels), the same bits as the 030's MMUSR |

Register values: the ROM's 24-bit mode TC $80F84500 (32K pages, IS 8, 4/5 index bits) with CRP $7FFF0202_40800050 (tables in ROM); Mac OS's SwapMMUMode also loads TC $02024080 (E=0, so never checked); the kernel loads SRP $007F0202_0015B000, then TC $82C07760 (E, SRE, 4K pages, IS 0, TIA/TIB/TIC 7/7/6), and a CRP per process ($007F0002_xxxxxx00). Both root pointers have the 68851's SG bit (bit 9) set, which the 030 PMMU clears as reserved: harmless, as SG only marks ATC entries as shared, and with no shared entries PFLUSHS is PFLUSH. Every table walked is short format (DT=2, 4-byte descriptors) at every level: no long-format tables.

Never used: CAL, VAL, SCC, AC, BAD0-7, BAC0-7, DRP, PCSR, PVALID, PBcc, PDBcc, PScc, PTRAPcc, PSAVE, PRESTORE, PLOAD. Not captured: the value the ROM puts in MMUType ($0CB1), since the hook can't read RAM; the probe at $40803B06 is where the ROM decides.

So step 2 is a small delta on the 030 PMMU, all gated by the "68851" option under `CPU020`: let CpID 0 general ops (the F000 group only; other CpID 0 forms stay F-line) reach the PMMU; accept PMOVE with Dn and An (TC, PSR; 32-bit and smaller registers), (An)+ and #imm; accept PFLUSH modes 101 and 111 as their non-S twins, with bit 8 as the fourth mask bit; PFLUSHR as an 8-byte EA read plus a full ATC flush (no root pointer cache to model); F-line on the TT0/TT1 PMOVEs; switch the HMMU off. Then step 4 of the gaps above, 68020 bus-error restart under the MMU, is what A/UX tests next: the kernel takes page faults from this point on.

## Runs

- **2026-12-07, IIx A00 (mister-bedroom), `AUX_3_1_1GB_753.vhd`** (the Shoebill A/UX 3.1 image with System 7.5.3 on its Mac OS partition): 7.5.3 boots; A/UX Startup stops with **IN-11 "Can't find out about memory layout"** ("Either virtual memory is turned on or something else is confusing the shell's attempts to understand the memory layout"). Not a core fault: the same image's A/UX partitions with the original System 7.0.1 get past it (next run). A/UX Startup 3.1 does not cope with 7.5.3.
- **2026-12-07, IIx A00, `AUX_3_1_1GB.vhd`** (the unmodified Shoebill image, System 7.0.1): 7.0.1 boots to the Finder on the IIx (the "7.0.1 is not supported on this Macintosh" seen earlier was not the IIx A00 build), A/UX Startup starts on its own (Workgroup Server 95 banner, A/UX 3.1.1), runs its check (fsck) in a few minutes, then "Loading…" (the kernel) at about 1 % a minute. db0's SE/30 saw the same slow check and a stalled load on this image (SE30_PLAN KNOWN ISSUES 15: an early AppleCD driver with no disc stalls the Mac), and A/UX 3.1 then ran there. After about 25 minutes "Launching…" handed over to the kernel: its console text showed only as garbled strips along the top line (to check: the console drawing at a depth the Toby card isn't in), then **A/UX's Finder came up** with the `/` volume beside Macintosh HD, and the pointer moves. So the II-family board (NuBus, Toby card, SCSI, VIA2, 68882) carries A/UX 3.1 with the 68030; the A/UX failure seen before 2026-12-07 was the 7.5.3 Mac OS partition. Restart works (the user, by hand), but everything is very slow: a lead for later (SCSI throughput or the target's timing under A/UX), since a real IIx is far quicker. Not yet checked: CommandShell and Shut Down, because MiSTerKVMS mouse clicks do not register on the core (moves do), so the menus need a person at the mouse. Use `AUX_3_1_1GB.vhd` (System 7.0.1), never the 7.5.3 variant.

## Proposed order

0. **A/UX on the IIx (no RTL).** Done 2026-12-07; the IIx build has since been removed from this repo (Daniel's IIcx core covers it). `MacIIx.qpf` A00 already boots 7.5.3 and NetBSD; A/UX there checks NuBus, SCSI, VIA2 and video on the II-family board with the proven 030 before the 020 is in the picture. Needs media (below).
1. **Trace A/UX on Snow's Mac II with a 68851** (no RTL): log every CpID 0 opcode and PMMU register A/UX and the ROM use, and how the ROM sets MMUType. This fixes the 68851 scope. Done 2026-12-07: see "68851 scope" above (MMUType's value still open).
2. **68851 under `CPU020`** as an OSD option, with a `sim/cpu020` bench for each instruction and register from step 1, plus an MMU fault/restart bench on the 020. RTL in, 2026-12-07, not yet built: OSD "MMU: AMU / 68851" (status bit 12, applied at reset) drives the kernel's `PMMU851` and turns the HMMU off (`tg68k.v`). The kernel takes the delta above; `sim/cpu020/gen851.py` checks every traced form (TC from D0, #imm; TC to A1, D2; CRP through (A2)+, (A7)+, (A3), -(A5); PFLUSHA, PFLUSHS both modes, PFLUSH <ea>, PFLUSHR; PSR) and the F-lines (TT0, PScc, Dn to CRP), with 0, 1 and 3 wait states. Limits: #imm only for TC, PFLUSHR only (An), no PC-relative sources, no FC3. Still to do: the fault/restart bench (the kernel's table walker isn't in this bench), and the hardware run.
3. **RAM above 8 MB** with the 68851 and the universal ROM.
4. **68881 identity** in `se30_fpu.v`.
5. **A/UX on the II with the 68851**: every crash is a 020 or chipset bug, fixed with a bench and recorded for the MacLC port.

Media question for the user: which A/UX releases are on hand (2.0.1, 3.0, 3.0.1, 3.1.1), as CD images, install floppies, or a preinstalled disk image?
