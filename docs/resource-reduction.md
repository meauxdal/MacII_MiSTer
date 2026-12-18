# Mac II resource reduction plan

## Objective and baseline

Route the full Macintosh II design reliably and close setup and hold at the existing clocks. Keep reset-selectable AMU/68851, 68881, both SCSI disks, CD, floppy formats and writeback, SDRAM Toby and current MiSTer outputs. Preserve the shared CPU's 68030 behavior. Keep cycle counts, fault semantics and timing exceptions intact. Leave upstream `sys/` untouched.

Use 80–82% ALM utilization as a planning target, roughly 3,100–3,900 fewer ALMs than the failed seed 2 placement. Local congestion and actual timing decide acceptance. Lower utilization alone cannot guarantee a route.

| Reference | What it establishes |
| --- | --- |
| Dec 14, 2026 MacII | Last complete route, 37,392 ALMs. Slow 100°C setup WNS/TNS −2.195/−99.323 ns, slow −40°C WNS −0.771 ns, minimum hold +0.089 ns. Worst path crossed the CPU bitfield unit. |
| After `23735f1`, seed 1 | Routing failed at 37,444 ALMs. 478 of 497 unrouted signals were under the kernel. Peak vertical interconnect usage was 95.3%. |
| Same RTL, seed 2 | Routing failed at 37,463/41,910 ALMs, 4,004/4,191 LABs occupied and 96.8% peak vertical usage. 248/553 M10Ks and 44/112 DSPs used. |
| `2d0d33e`, seed 1 restored | Starting RTL with shared coprocessor register reads. GHDL analysis passed. No fit yet. Use this revision for paired comparisons. |

The failed fit attributes roughly 15,703 ALMs to the CPU, including 7,786 in the kernel itself, 4,968 in the PMMU and 1,801 in the ALU. The FPU uses 5,520. These are hierarchy totals from placement, not projected savings. The last RBF and STA predate both CPU edits.

## First experiment — PMMU address matching

The [PMMU](../rtl/tg68k/TG68K_PMMU_030.vhd) has a four-entry fast set backed by 22 associative ATC entries. Each lookup can fan a 32-bit address out to every entry, with variable alignment per entry. Reducing replicated compare logic here targets the congested CPU while retaining capacity. First establish how much the synthesizer already shares.

1. **Map concurrent requests.** Trace `align_addr`, `atc_shift`, `atc_log_base` and all hit consumers. Tabulate each request's guard, address, function code, result, priority and side effects. Include live translation, level-zero PTEST, saved-address retry, PLOAD, fill, fault replacement and address-qualified PFLUSH. Check overlap across clocked processes and independent IF blocks. A later assignment overriding a result may leave earlier side effects active.
2. **Measure before editing.** Use identical synthesis settings and hierarchy for baseline and candidate. Compare combinational cells, registers, muxes and fan-out when available. Inspect whether repeated saved-address comparisons already collapse. A generic synthesis count is a relative indicator only. Report unavailable measurements explicitly.
3. **Change one cone.** Keep the fast set and live lookup independent at first. Try sharing the input address of demonstrably exclusive maintenance lookups before the 22 comparisons. Keep operation-specific valid, FC, masked FC, fault, modified and protection rules local. If concurrency precludes sharing, try factoring per-entry alignment masks across addresses. Avoid registering a new stage or adding a high-fan-out select to the fast path.
4. **Check equivalence.** Compare each match vector, winning index and side effects against the original, including multiple matches, shifts 0 through 32, variable page sizes, stale invalid entries and flush races. Cover write to a clean page, protection faults, cached bus errors, miss/refill, replacement, PTEST status, PLOAD and selective flush. Check cycle-by-cycle physical address, completion, MMUSR, bus requests and fast-set invalidation. Exercise both 68851 and 68030 modes. The [CPU probe](../sim/cpu020/gen851.py) keeps TC disabled. It cannot establish walker or ATC correctness. Use a focused translation-enabled comparison or proof for changed logic.
5. **Decide.** Retain a candidate only with a credible reduction and matching behavior. If synthesis already shares the logic or the new select dominates delay, move to CPU writeback. Defer moving ATC payloads to M10Ks until read latency, reset, port conflicts and simultaneous fill/lookup are accounted for.

## Remaining strategies in priority order

| Area | Experiment | Main risk or stop condition |
| --- | --- | --- |
| [Kernel writeback](../rtl/tg68k/TG68KdotC_Kernel.vhd) | Map the ordered writes to `v_regfile`. Share data and byte enables for exclusive writers. Separate A7 overrides and review the 512-bit restart snapshot. | Preserve concurrent writes to different registers, same-register priority, partial writes, stack swaps and snapshot of the merged value. A serial restore would change timing. |
| [FPU](../rtl/fpu/se30_fpu_apu.v) | Inspect the 86-bit operand muxes, shifters and arithmetic. Check DSP mapping of suitable arithmetic and storage inference before changing the microcode interface. | The APU uses about 3,387 ALMs and zero DSPs. Spare DSPs do not imply a compatible operation. Preserve rounding, exceptions, busy frames and execution timing. |
| [SCSI](../rtl/se30_scsi.v) | Share command decode or transfer control across the two disks and CD. Keep device state and buffers separate. | A target may still have outstanding I/O after releasing the bus. Check interleaved selections, writes, sense state and CD commands. |
| Floppy and reset distribution | Inspect track-buffer banking and write enables. Seed 2 reports fan-out above 1,000 on `tb_d`, `wbit_r` and kernel Reset. Consider local enables or equivalent bank layouts. | Preserve simultaneous access, bit timing, reset release and writeback. Replication can improve routing while increasing ALMs. |
| [Quartus settings](../MacII.qsf) | Compare balanced synthesis, packing effort or aggressive routability individually against fixed RTL. Inspect duplication before disabling it. | Denser packing can increase local congestion. Reject timing regressions and avoid seed sweeps as a substitute for area measurements. |

## Measurement and release gates

Keep one change per comparison. Record revision, Quartus version, macros, seed, device, constraints and report timestamps. For an authorized [MacII project](../MacII.qpf) comparison, use seed 1 and identical settings. Record ALMs by entity, LAB occupancy, RAM/DSP counts, peak horizontal and vertical routing, high fan-out nets and unrouted signals. Without a matched baseline, attribute any gains to the combined changes only.

After a successful route check fresh setup WNS/TNS and failing endpoints at all corners, hold, recovery, removal and pulse width. Revisit the CPU bitfield path, PMMU paths and SDRAM crossings. A failed route supplies no new timing result. Recent attempts took 29–54 minutes, with the last successful flow taking 45 minutes.

Before accepting a hardware release, check AMU cold boot and disk I/O, 68851 translation and fault recovery with a suitable workload, FPU save/restore, and any changed peripherals. Keep hardware observations distinct from simulation and timing results.
