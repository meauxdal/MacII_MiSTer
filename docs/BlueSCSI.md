# Mac II BlueSCSI services

The Mac II follows the LC shared slot 3 protocol. Both services require matching Main support for the exact core name MACII. Main versions with only the earlier Mac II disk support leave both services unavailable. Earlier Mac II cores ignore slot 3 announcements. Neither side needs a slot 5 fallback.

| Guest service | SCSI target | Slot 3 announcement | LBA bit 31 |
| --- | --- | --- | --- |
| File transfer | HDD 0 at ID 0 | 0x88 when the shared folder exists | 0 |
| CD changer | CD drive at ID 3 | 0x08 independently of the shared folder | 1 |

The announcement values are UIO_SET_SDSTAT payloads. Bit 7 distinguishes the services only during the slot 3 mount pulse. The target latches readiness across guest resets. Main removes the LBA tag before calling the handler. CD image reads still use slot 4. Slot 5 is unused and the external floppy stays on slot 8.

## Implementation

The transport in [scsi.v](../rtl/scsi.v) and [slot mux](../rtl/mac_toolbox_slot.sv) derive from MacLC_MiSTer revision fc5c5b3. Mac II retains its 53C80, disk buffers and CD command set. Each service uses a separate ring buffer. The slot mux keeps ACK and data with the selected target through the last word. BSY stays asserted throughout the SCSI command.

The file service supports LIST, GET, COUNT, SEND PREP/DATA/END, debug and device info. The changer supports LIST, SET NEXT and COUNT even with no CD inserted. The vendor commands use ten-byte CDBs. MODE SENSE page 0x31 identifies a ready service. File transfer requires a mounted HDD 0. The CD target can report its normal initial UNIT ATTENTION before responding to a probe.

SEND drains payload blocks before publishing the command. The first 496 payload bytes share the command block. A stopped upload returns CHECK CONDITION. The synchronous byte path captures the length during the status read and checks that all three header words arrived. An incomplete header triggers another status read without replaying the command.

## Verification

Run `bash sim/toolbox/run.sh` from the repository root with Icarus Verilog. The bench drives the SCSI initiator pins and emulates Main's sector transfers. It checks independent readiness, target isolation, discovery, both transfer directions across a buffer wrap, CD control, truncated status, stalled upload, bus reset and ordinary INQUIRY. It also elaborates the no-CD configuration.

On hardware, boot first without a shared folder. Check that the changer works independently, including an empty CD3 directory. Then enable the folder, transfer a file in both directions and compare its contents. Switch between two known discs from the guest and verify the mounted volume changes. Recheck disk boot, PRAM and both floppies. Repeat with an older Main to verify ordinary storage without the services.
