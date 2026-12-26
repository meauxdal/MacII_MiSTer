//============================================================================
//  Macintosh II for MiSTer
//
//  The emu shell: the PLL, hps_io, the reset, the ROM downloads, the floppy
//  image chain and the SDRAM controller around rtl/se30_machine.v, the
//  logic board.  The board is Daniel Baum's SE/30 machine (MacSE30_MiSTer)
//  with its NuBus video-card platform; this core builds it as a Macintosh
//  II or IIcx.  Written from Template_MiSTer's emu shell; the reset
//  and download rules follow MacLC_MiSTer.
//
//  Copyright (C) 2026 Daniel Baum
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 2 of the License, or (at your option)
//  any later version.
//
//  This program is distributed in the hope that it will be useful, but WITHOUT
//  ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
//  FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
//  more details.
//
//  You should have received a copy of the GNU General Public License along
//  with this program; if not, write to the Free Software Foundation, Inc.,
//  51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
//============================================================================

module emu
(
	`include "sys/emu_ports.vh"
);

///////// Default values for ports not used in this core /////////

assign ADC_BUS  = 'Z;
assign USER_OUT = '1;
assign {UART_RTS, UART_TXD, UART_DTR} = 0;
assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
assign {DDRAM_CLK, DDRAM_BURSTCNT, DDRAM_ADDR, DDRAM_DIN, DDRAM_BE, DDRAM_RD, DDRAM_WE} = '0;

assign VGA_SL = 0;
assign VGA_F1 = 0;
assign VGA_SCALER  = 0;
assign VGA_DISABLE = 0;
assign HDMI_FREEZE = 0;
assign HDMI_BLACKOUT = 0;
assign HDMI_BOB_DEINT = 0;

// the ASC: signed PCM, left FIFO A / voices 0+1, right B / 2+3
wire [15:0] asc_audio_l, asc_audio_r;
assign AUDIO_S = 1;
assign AUDIO_L = asc_audio_l;
assign AUDIO_R = asc_audio_r;
assign AUDIO_MIX = 0;

// LED_DISK: either drive's motor, under THE MACHINE
assign LED_POWER = 0;
assign LED_USER  = ioctl_download;
assign BUTTONS   = 0;

//////////////////////////////////////////////////////////////////

`include "build_id.v"

///////////////////////   BUILD OPTIONS   ////////////////////////
// Each is a VERILOG_MACRO in the qsf.  The machine, exactly one of:
//   MACII             the Macintosh II: a 68020 behind the HMMU, or a 68851
//                     (OSD "MMU"); 8 MB.  boot0.rom is the universal ROM
//                     ($97221136, the II FDHD) or the original II's Rev B
//                     ($9779D2C4), which sizes only 1 Mbit SIMMs.
//   MACIICX           the Macintosh IIcx: the 68030 and the IIcx ROM.
// Both carry the Macintosh II Video Card (Toby) in NuBus slot $9,
// with its declaration ROM as boot3.rom, and the IIcx's soft power.
//
// Features:
//   SE30_EXT_DRIVE    the external FDHD on the DB-19, its mount and chain
//   SE30_NO_FLOPPY    no internal-drive image chain (the drive stays, empty)
//   SE30_NO_CDROM     no AppleCD SC at SCSI ID 3 (hps_io slot 4)
//   TOBY_SDRAM        MACII only: Toby's VRAM in SDRAM, not block RAM
//
// Debug builds (JTAG probes, scripts/read_probes.tcl):
//   USE_DBG_PROBES    the probe deck and the JTAG memory peek and poke
//   SE30_PERF_PROBES  PSCT, PFPU, PPRF: disk and FPU timing counters
//   SE30_PBER         the last four bus-error exceptions (~1,400 ALMs)
//   SE30_BTRACE       the bus-error trace (~4 M10K)
//   SE30_LEAN_PROBES  only PBLD, the peek and poke and the opt-in groups
//   SE30_LEAN_CPU     with LEAN_PROBES: also PIFA, PLAS, PSTA, PEXC, PTRP,
//                     PFLN
//   SE30_RTRACE       the format $A replay trace (8 M10K; with LEAN_PROBES,
//                     without BTRACE)
//   SE30_JTRACE       the jump-to-low-memory trace (10 M10K; with
//                     LEAN_PROBES)
//   SE30_CARD_PROBE   the video card's PCRD, PCRT and PCRW, without the deck

`ifdef MACII
localparam CPU020 = 1;
`else
localparam CPU020 = 0;
`endif
localparam IICX = 1;                    // se30_machine's card platform flag

`ifdef SE30_EXT_DRIVE
localparam EXT_DRIVE = 1;
`else
localparam EXT_DRIVE = 0;
`endif
`ifdef SE30_NO_CDROM
localparam CDROM_EN = 0;
`else
localparam CDROM_EN = 1;
`endif
`ifdef TOBY_SDRAM
localparam TOBY_SDRAM = CPU020;
`else
localparam TOBY_SDRAM = 0;
`endif

`ifdef SE30_PERF_PROBES
localparam PERF_PROBES = 1;
`else
localparam PERF_PROBES = 0;
`endif
`ifdef SE30_PBER
localparam PBER = 1;
`else
localparam PBER = 0;
`endif
`ifdef SE30_BTRACE
localparam BTRACE = 1;
`else
localparam BTRACE = 0;
`endif
`ifdef SE30_LEAN_PROBES
localparam LEAN = 1;
`else
localparam LEAN = 0;
`endif
`ifdef SE30_LEAN_CPU
localparam LEAN_CPU = 1;
`else
localparam LEAN_CPU = 0;
`endif
`ifdef SE30_RTRACE
localparam RTRACE = 1;
`else
localparam RTRACE = 0;
`endif
`ifdef SE30_JTRACE
localparam JTRACE = 1;
`else
localparam JTRACE = 0;
`endif

localparam CONF_STR = {
`ifdef MACII
	"MACII;;",
`else
	"MACIICX;;",
`endif
`ifdef SE30_EXT_DRIVE
	"S6,DSKIM*DC*MO*,Floppy 1;",
	"S8,DSKIM*DC*MO*,Floppy 2;",
`else
	"S6,DSKIM*DC*MO*,Floppy;",
`endif
	// Live, and off by default to keep images safe
	"O[13],Floppy write,Off,On;",
	"-;",
	"SC0,IMGVHDHDA,HDD (SCSI ID 0);",
	"SC1,IMGVHDHDA,HDD (SCSI ID 1);",
`ifndef SE30_NO_CDROM
	"SC4,ISOTO*,CD-ROM (SCSI ID 3);",
`endif
	"-;",
`ifdef MACII
	// The MMU in the Mac II's socket: the AMU (the HMMU, 24-bit mapping) or
	// a 68851 (the kernel's PMMU, which A/UX needs).  Applied at reset.
	"O[12],MMU,AMU,68851;",
`else
	// Memory: only the sizes the fitted SDRAM holds (menumask, below)
	"h0O[11:10],Memory,8 MB,16 MB;",
	"h1O[11:10],Memory,8 MB,16 MB,32 MB;",
	"h2O[11:10],Memory,8 MB,16 MB,32 MB,64 MB;",
`endif
	"-;",

	"P1,Video;",
	"P1-;",
	"P1O[2:1],Aspect ratio,Original,Full Screen,[ARC1],[ARC2];",
	"P1O[9:8],Scale,Normal,V-Integer,Narrower HV-Integer,Wider HV-Integer;",

	"P2,Input;",
	"P2-;",
	"P2O[7:6],Mouse speed,Normal,/2,/4,/8;",
	"P2O[17],Swap Alt/Win keys,No,Yes;",

	// Load ROM sends a system ROM into boot0's slot (index 0: ext 0, file
	// 0); only ROM, as a second extension would arrive at index $40.  FC
	// remembers the file (<core>.f0) and Main loads it at every start in
	// place of boot0.rom, so the choice sticks.
	"P3,Advanced;",
	"P3-;",
	"P3FC0,ROM,Load ROM;",
	"P3-;",
	"P3SC2,NVR,PRAM image;",
	"P3R[3],Clear PRAM and reset;",
	"P3-;",
	"P3R[14],Interrupt (NMI);",
	"P3O[5],After Shut Down,Stay off,Restart;",

	// The notice takes the blank row's place, so nothing moves
	"H3-;",
	"h3-,Changes pending;",
	"R[0],Apply and reset;",

	"v,0;",
	"V,v",`BUILD_DATE
};

wire   [1:0] buttons;
wire [127:0] status;
wire  [10:0] ps2_key;
wire  [10:0] ps2_key_m;                    // ps2_key after the OSD's "Swap Alt/Win keys"
wire  [24:0] ps2_mouse;
wire  [24:0] ps2_mouse_s;                  // ps2_mouse at the OSD's "Mouse speed"
wire  [32:0] TIMESTAMP;
wire         ioctl_download, ioctl_wr;
wire  [15:0] ioctl_index;
wire  [26:0] ioctl_addr;
wire  [15:0] ioctl_dout;
wire         ioctl_wait;

// The images, by the index used inside the core: 0 the internal floppy, 1
// the external one, 512-byte blocks, read by the loaders and written back
// by the SD writers (the slot's lba is the writer's while it presents a
// block); 2 and 3 the SCSI disks at IDs 0 and 1; 4 the CD-ROM at ID 3,
// read only; 5 the PRAM save image, one sector.
//
// Main's slots differ (the h_* wires below) and follow its Mac SCSI
// family (MacLC.sv VD_*, support/mac): SC0/SC1 the SCSI disks, SC2 the
// PRAM, SC4 the CD, S6 the internal floppy, S8 the external one.  3 and 5
// are held for the family's BlueSCSI Toolbox and CD changer; 7 is unused
// (it shares bit 7 with read-only).  Main's MacII case buffers slots 0-1's
// writes (mac_disk.cpp) and serves the rest generically.
// The data bus is shared; each client takes sd_buff_wr only under its own
// sd_ack.
wire   [5:0] img_mounted;
wire         img_readonly;
wire  [63:0] img_size;
wire  [31:0] sd_lba[6];
wire   [5:0] sd_blk_cnt[6];
wire  [15:0] sd_buff_din[6];
wire   [5:0] sd_rd, sd_wr, sd_ack;
wire         sd_buff_wr;
wire  [12:0] sd_buff_addr;
wire  [15:0] sd_buff_dout;
wire  [31:0] flp_sd_lba, flp2_sd_lba, flp_wr_lba, flp2_wr_lba;
wire         flp_sd_wr, flp2_sd_wr;
wire  [15:0] flp_sd_din, flp2_sd_din;
wire  [95:0] scsi_io_lba;
wire  [47:0] scsi_sd_buff_din;
wire   [2:0] scsi_io_rd, scsi_io_wr;
wire  [17:0] scsi_io_blk_cnt;
assign sd_lba[0]      = flp_sd_wr  ? flp_wr_lba  : flp_sd_lba;
assign sd_lba[1]      = flp2_sd_wr ? flp2_wr_lba : flp2_sd_lba;
assign sd_lba[2]      = scsi_io_lba[31:0];
assign sd_lba[3]      = scsi_io_lba[63:32];
assign sd_lba[4]      = scsi_io_lba[95:64];
assign sd_lba[5]      = 32'd0;                   // the PRAM image: one sector
assign sd_blk_cnt[0]  = 6'd0;
assign sd_blk_cnt[1]  = 6'd0;
assign sd_blk_cnt[2]  = scsi_io_blk_cnt[5:0];    // a SCSI write request's sectors - 1
assign sd_blk_cnt[3]  = scsi_io_blk_cnt[11:6];
assign sd_blk_cnt[4]  = 6'd0;                    // the CD: reads, one sector a request
assign sd_blk_cnt[5]  = 6'd0;
assign sd_buff_din[0] = flp_sd_din;
assign sd_buff_din[1] = flp2_sd_din;
assign sd_buff_din[2] = scsi_sd_buff_din[15:0];
assign sd_buff_din[3] = scsi_sd_buff_din[31:16];
assign sd_buff_din[4] = scsi_sd_buff_din[47:32];
assign sd_buff_din[5] = pram_sd_din;
assign sd_rd[4:2]     = scsi_io_rd;
assign sd_rd[5]       = pram_sd_rd;
assign sd_wr          = {pram_sd_wr, 1'b0, scsi_io_wr[1:0], flp2_sd_wr, flp_sd_wr};   // the CD never writes

// Main's slot j is the core's index q(j): 0->2, 1->3, 2->5, 4->4, 6->0,
// 8->1; slots 3, 5 and 7 are empty
wire   [8:0] h_img_mounted, h_sd_ack;
wire  [31:0] h_sd_lba[9];
wire   [5:0] h_sd_blk_cnt[9];
wire  [15:0] h_sd_buff_din[9];
assign img_mounted      = {h_img_mounted[2], h_img_mounted[4], h_img_mounted[1], h_img_mounted[0], h_img_mounted[8], h_img_mounted[6]};
assign sd_ack           = {h_sd_ack[2], h_sd_ack[4], h_sd_ack[1], h_sd_ack[0], h_sd_ack[8], h_sd_ack[6]};
wire   [8:0] h_sd_rd    = {sd_rd[1], 1'b0, sd_rd[0], 1'b0, sd_rd[4], 1'b0, sd_rd[5], sd_rd[3], sd_rd[2]};
wire   [8:0] h_sd_wr    = {sd_wr[1], 1'b0, sd_wr[0], 1'b0, sd_wr[4], 1'b0, sd_wr[5], sd_wr[3], sd_wr[2]};
assign h_sd_lba[0]      = sd_lba[2];      assign h_sd_blk_cnt[0]  = sd_blk_cnt[2];      assign h_sd_buff_din[0] = sd_buff_din[2];
assign h_sd_lba[1]      = sd_lba[3];      assign h_sd_blk_cnt[1]  = sd_blk_cnt[3];      assign h_sd_buff_din[1] = sd_buff_din[3];
assign h_sd_lba[2]      = sd_lba[5];      assign h_sd_blk_cnt[2]  = sd_blk_cnt[5];      assign h_sd_buff_din[2] = sd_buff_din[5];
assign h_sd_lba[3]      = 32'd0;          assign h_sd_blk_cnt[3]  = 6'd0;               assign h_sd_buff_din[3] = 16'd0;
assign h_sd_lba[4]      = sd_lba[4];      assign h_sd_blk_cnt[4]  = sd_blk_cnt[4];      assign h_sd_buff_din[4] = sd_buff_din[4];
assign h_sd_lba[5]      = 32'd0;          assign h_sd_blk_cnt[5]  = 6'd0;               assign h_sd_buff_din[5] = 16'd0;
assign h_sd_lba[6]      = sd_lba[0];      assign h_sd_blk_cnt[6]  = sd_blk_cnt[0];      assign h_sd_buff_din[6] = sd_buff_din[0];
assign h_sd_lba[7]      = 32'd0;          assign h_sd_blk_cnt[7]  = 6'd0;               assign h_sd_buff_din[7] = 16'd0;
assign h_sd_lba[8]      = sd_lba[1];      assign h_sd_blk_cnt[8]  = sd_blk_cnt[1];      assign h_sd_buff_din[8] = sd_buff_din[1];

wire [15:0] sdram_sz;                   // the fitted module (the memory option, below)
wire [15:0] menumask;

hps_io #(.CONF_STR(CONF_STR), .WIDE(1), .VDNUM(9)) hps_io
(
	.clk_sys(clk_sys),
	.HPS_BUS(HPS_BUS),
	.EXT_BUS(),
	.gamma_bus(),

	.buttons(buttons),
	.status(status),
	.status_menumask(menumask),
	.sdram_sz(sdram_sz),

	.ps2_key(ps2_key),
	.ps2_mouse(ps2_mouse),
	.TIMESTAMP(TIMESTAMP),

	.img_mounted(h_img_mounted),
	.img_readonly(img_readonly),
	.img_size(img_size),
	.sd_lba(h_sd_lba),
	.sd_blk_cnt(h_sd_blk_cnt),
	.sd_rd(h_sd_rd),
	.sd_wr(h_sd_wr),
	.sd_ack(h_sd_ack),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din(h_sd_buff_din),
	.sd_buff_wr(sd_buff_wr),

	.ioctl_download(ioctl_download),
	.ioctl_index(ioctl_index),
	.ioctl_wr(ioctl_wr),
	.ioctl_addr(ioctl_addr),
	.ioctl_dout(ioctl_dout),
	.ioctl_wait(ioctl_wait)
);

///////////////////////   CLOCKS   ///////////////////////////////
// One PLL (rtl/pll): clk_sys is 2 x C16M = 31.3344 MHz, the board's own
// oscillator; clk_mem is 3 x clk_sys for the SDRAM, phase-locked; clk_sdc,
// clk_capa and clk_capb are clk_mem shifted for the SDRAM chip's clock and
// the two read-data captures (rtl/se30_sdram.v's header).  clk_pix is the
// video card's dot clock: its 30.24 MHz (864 x 525 at 66.67 Hz) as near as
// this PLL comes, 30.2153 MHz (-0.082 %).  A separate, exact PLL cannot
// sit where the framework's HDMI clock switch needs it (rtl/pll.v).  phi1
// and phi2 mark C16M's edges, one clk_sys each, alternating.

wire clk_sys, clk_mem, clk_sdc, clk_capa, clk_capb, clk_pix, pll_locked;
pll pll
(
	.refclk(CLK_50M),
	.rst(0),
	.outclk_0(clk_sys),
	.outclk_1(clk_mem),
	.outclk_2(clk_sdc),
	.outclk_3(clk_capa),
	.outclk_4(clk_capb),
	.outclk_5(clk_pix),
	.locked(pll_locked)
);

reg phi = 0;
always @(posedge clk_sys) phi <= ~phi;
wire phi1 = ~phi;
wire phi2 = phi;

reg [1:0] lock_s = 0;
always @(posedge clk_sys) lock_s <= {lock_s[0], pll_locked};

///////////////////////   RESET   ////////////////////////////////
// Held from configuration until boot0.rom has been streamed (without the
// latch the CPU runs whatever the previous core left at the ROM window),
// while any download runs, until the SDRAM's power-up ladder is done, and
// on the framework's reset, the OSD's and the user button's.  The CPU's
// RESET instruction resets the peripherals, never this (the ROM executes
// RESET during boot: feeding it back is an infinite reset loop).
// Held also until the saved PRAM is in the RTC (se30_pram's ready: a load,
// no image, or its backstop), and restarted when a late load or the OSD's
// wipe asks.

// Soft power: Shut Down drives /POWEROFF (VIA2 PB2) low and the supply goes
// off 2 ms later.  Off, the machine is held and the screen dark until the
// keyboard's Power key (the PS/2 ACPI Power key) or the OSD's reset.  With
// the OSD's "After Shut Down" at Restart, the machine restarts instead, as
// a IIcx does with its rear switch locked on.  PRAM is kept, as the battery
// keeps it.
reg         machine_reset_n = 0;
wire        poweroff_req, pwr_off, pwr_restart;
reg         pwr_key_q = 0;
always @(posedge clk_sys) pwr_key_q <= ps2_key[10];
iicx_power iicx_power
(
	.clk(clk_sys), .running(machine_reset_n), .poweroff_req(poweroff_req), .locked(status[5]),
	.power_key(ps2_key[10] != pwr_key_q && ps2_key[9] && ps2_key[8] && ps2_key[7:0] == 8'h37),
	.reset_req(status[0] || buttons[1] || RESET),
	.off(pwr_off), .restart(pwr_restart)
);

reg rom_loaded = 0;
always @(posedge clk_sys) if (ioctl_download && ioctl_index[7:0] == 8'h00) rom_loaded <= 1'b1;

wire trg_hold;                         // the bus-error trigger holds the machine in reset (dbg_probes, SE30_BTRACE)
reg [15:0] rst_cnt = '1;
always @(posedge clk_sys) begin
	if (!lock_s[1] || !rom_loaded || !sdram_ready || status[0] || buttons[1] || RESET || ioctl_download || pk_hold || trg_hold ||
	    !pram_ready || pram_restart || pwr_off || pwr_restart) begin
		rst_cnt <= '1;
		machine_reset_n <= 0;
	end else if (rst_cnt != 0) rst_cnt <= rst_cnt - 1'd1;
	else machine_reset_n <= 1;
end

// The memory option (the IIcx; the Mac II is fixed at 8 MB, as its HMMU
// addresses 24 bits): the SIMMs change only while the machine is held, as
// fitting them is a power-off job; the ROM sizes RAM afresh on every reset,
// so "Reset and apply" is enough.  The OSD offers what the fitted module
// holds (hps_io's sdram_sz, from Main_MiSTer: [15] set, [1:0] 1/2/3 =
// 32/64/128 MB): 8 and 16 MB on a 32 MB module or an unknown one, 32 MB on
// 64 MB (the RAM's second 16 MB at SDRAM 32 MB, rtl/se30_simms.v), 64 MB on
// 128 MB when the training found its second chip clean (c1_ok: the top 16
// MB live there).  The stored choice is clamped to that, so an old setting
// never selects absent RAM.
wire        c1_ok;
wire  [1:0] mem_max = (!sdram_sz[15] || sdram_sz[1:0] < 2'd2) ? 2'd1 :
                      (sdram_sz[1:0] == 2'd2 || !c1_ok)        ? 2'd2 : 2'd3;
wire  [1:0] ram_want = CPU020 ? 2'd0 : (status[11:10] > mem_max) ? mem_max : status[11:10];
reg   [1:0] ram_size = 0;
always @(posedge clk_sys) if (!machine_reset_n) ram_size <= ram_want;
// The Mac II's MMU option (O[12]), held from reset like the memory size
wire        mmu_want = CPU020 && status[12];
reg         mmu851 = 0;
always @(posedge clk_sys) if (!machine_reset_n) mmu851 <= mmu_want;
// "Changes pending" (menumask bit 3) while either differs from what runs,
// or a PRAM image picked in the OSD waits for the reset
wire        pram_pending;
wire        pending = (ram_size != ram_want) || (mmu851 != mmu_want) || pram_pending;
assign      menumask = {12'd0, pending, mem_max == 2'd3, mem_max == 2'd2, mem_max == 2'd1};

///////////////////////   PERSISTENT PRAM   //////////////////////
// The RTC's 256 bytes in one sector of the PRAM image, Main's SC2 (the LC
// core's model): loaded when the image mounts, or at the next reset when it
// is picked in the OSD while the Mac runs; saved ~2 s after the Mac's last
// PRAM write and when the OSD opens; wiped from the OSD.

wire        pram_sd_rd, pram_sd_wr, pram_ready, pram_restart;
wire [15:0] pram_sd_din;
wire        pram_h_we, pram_wr;
wire  [7:0] pram_h_addr, pram_h_wdata, pram_h_raddr, pram_h_rdata;
wire [15:0] dbg_pram;

se30_pram pram (
	.clk(clk_sys), .reset(!lock_s[1]),
	.osd_open(OSD_STATUS), .wipe(status[3]), .running(machine_reset_n), .pending(pram_pending),
	.img_mounted(img_mounted[5]), .img_present(img_size != 64'd0),
	.sd_rd(pram_sd_rd), .sd_wr(pram_sd_wr), .sd_ack(sd_ack[5]), .sd_buff_addr(sd_buff_addr[7:0]),
	.sd_buff_dout(sd_buff_dout), .sd_buff_wr(sd_buff_wr), .sd_buff_din(pram_sd_din),
	.h_we(pram_h_we), .h_addr(pram_h_addr), .h_wdata(pram_h_wdata), .h_raddr(pram_h_raddr),
	.h_rdata(pram_h_rdata), .pram_wr(pram_wr),
	.ready(pram_ready), .restart(pram_restart), .dbg(dbg_pram));

///////////////////////   ROM DOWNLOADS   ////////////////////////
// Main sends bootN.rom with index N << 6: boot0.rom, the system ROM, to
// the SDRAM's ROM region as big-endian words, each holding the HPS
// (ioctl_wait) until the memory has taken it; boot2.rom, the ADB
// transceiver's program (342S0440-B), 512 words of two bytes, low byte
// first, twelve bits used, straight into its store; boot3.rom, the video
// card's declaration ROM.  boot1 (the SE/30's built-in video ROM) is not
// used.

wire boot0 = (ioctl_index[7:0] == 8'h00);
wire boot2 = (ioctl_index[7:0] == 8'h80);
wire boot3 = (ioctl_index[7:0] == 8'hC0);

reg         adb_pm_we = 0;
reg   [8:0] adb_pm_waddr;
reg  [11:0] adb_pm_wdata;
always @(posedge clk_sys) begin
	adb_pm_we <= ioctl_wr && ioctl_download && boot2 && ioctl_addr[26:10] == 0;
	adb_pm_waddr <= ioctl_addr[9:1];
	adb_pm_wdata <= ioctl_dout[11:0];                  // byte 0, the low half, is the word's low byte
end

reg         dl_req = 0;
reg  [23:0] dl_addr;
reg  [15:0] dl_data;
wire        dl_ack;
// boot3.rom: 4 KB, a byte at a time (byte 0 is the low half of each HPS
// word); the card un-reverses and inverts it
reg         cardrom_we = 0, cr_second = 0;
reg  [11:0] cardrom_waddr;
reg   [7:0] cardrom_wdata, cr_hi;
always @(posedge clk_sys) begin
	cardrom_we <= 0;
	if (ioctl_wr && ioctl_download && boot3) begin
		cardrom_we <= 1; cardrom_waddr <= {ioctl_addr[11:1], 1'b0}; cardrom_wdata <= ioctl_dout[7:0];
		cr_hi <= ioctl_dout[15:8]; cr_second <= 1;
	end else if (cr_second) begin
		cardrom_we <= 1; cardrom_waddr <= {cardrom_waddr[11:1], 1'b1}; cardrom_wdata <= cr_hi; cr_second <= 0;
	end
end
assign ioctl_wait = dl_req;

always @(posedge clk_sys) begin
	if (ioctl_wr && ioctl_download && boot0) begin
		dl_req  <= 1;
		dl_addr <= 24'hC00000 + ioctl_addr[18:1];       // word $C00000: 24 MB, above 16 MB of RAM
		dl_data <= {ioctl_dout[7:0], ioctl_dout[15:8]};   // byte 0 is the low half of the HPS word
	end else if (dl_req && dl_ack) dl_req <= 0;
end

///////////////////////   THE FLOPPY   ///////////////////////////
// The internal drive's disk: the loader streams the
// mounted image into SDRAM at word $800000 and says when a whole disk
// is in; the encoder lays the head's cylinder out as the ROM's formatter
// would, a bit a cell, into the track buffers the drive plays; the two
// share the SDRAM's disk port.  They run on the PLL's lock, not the
// machine's reset: a reset keeps the disk in, as it does on a Mac.

wire        flp_reset_n = lock_s[1];
wire        disk_in, img_ds, img_800k, img_tags, img_mfm, img_hd, flp_readonly, flp_loading, disk_eject;
wire  [6:0] disk_cyl, trk_cyl;
wire        trk_valid, trk_side, trk_bit;
wire [22:0] moof_bytes, moof_period;
wire [17:0] moof_cells;
wire [17:0] trk_addr;
wire        ld_req, ld_ack, en_req, en_ack;
wire [23:0] ld_addr, en_addr;
wire [15:0] ld_wdata, en_rdata;
wire        dk_req, dk_we, dk_ack;
wire [23:0] dk_addr;
// the video card's VRAM above its block RAM (TOBY_SDRAM) and its scanout
wire        vr_req, vr_we, vr_ack;
wire [22:0] vr_addr;
wire  [3:0] vr_be;
wire [31:0] vr_wdata, vr_rdata;
wire        sc_req, sc_urgent, sc_take, sc_valid;
wire [22:2] sc_addr;
wire [31:0] sc_data;
wire [15:0] dk_wdata, dk_rdata;
wire [15:0] ld_dbg, en_dbg;
// Each drive's /WRTPRT, which also gates its recording: the image is read-only
// (latched at mount), or the OSD's Floppy write is off.  The option is live,
// but a change waits for half a second with nothing recorded, so that it
// never cuts into a sector or a run of them.  What was recorded before a
// change to Off still goes to the SD card: the chain behind the drive looks
// at the image's own flag only.
reg         flp_write = 0;
reg  [23:0] flp_quiet = '1;
wire        disk_wprot = flp_readonly || !flp_write;
wire        trk_we, trk_wbit, arc_done, arc_side, arc_whole;
wire [17:0] trk_cells, arc_start, arc_end;
wire        enc_hold, enc_idle, dec_bit, ds_eff, flp_dc42;
wire [18:0] dec_addr;
wire  [5:0] hdr_addr;
wire [15:0] hdr_data;
wire [13:0] flp_blks;
wire        sector_req, moof_req, moof_commit;
wire [23:0] sector_addr, moof_addr;
wire [15:0] sector_data, moof_data;
wire [12:0] moof_lba;
wire        de_req, de_ack, wr_req, wr_ack, cm_done, cm_ready;
wire [23:0] de_addr, wr_addr;
wire [15:0] de_wdata, wr_rdata;
wire [11:0] cm_blk;
wire [31:0] de_dbg, wr_dbg;
// The external drive uses words $D00000-$EFFFFF, above the ROM at $C00000.
localparam [23:0] EXT_FLOPPY_BASE = 24'hD00000;
wire        disk2_in, img2_ds, img2_800k, img2_tags, img2_mfm, img2_hd, flp2_readonly, flp2_loading, disk2_eject;
wire  [6:0] disk2_cyl, trk2_cyl;
wire        trk2_valid, trk2_side, trk2_bit;
wire [22:0] moof2_bytes, moof2_period;
wire [17:0] moof2_cells;
wire [17:0] trk2_addr;
wire        ld2_req, ld2_ack, en2_req, en2_ack;
wire [23:0] ld2_addr, en2_addr;
wire [15:0] ld2_wdata, en2_rdata;
wire [15:0] ld2_dbg, en2_dbg, dbg_fdhd2;
wire        disk2_wprot = flp2_readonly || !flp_write;
wire        trk2_we, trk2_wbit, arc2_done, arc2_side, arc2_whole;
wire [17:0] trk2_cells, arc2_start, arc2_end;
wire        de2_req, de2_ack, wr2_req, wr2_ack;
wire [23:0] de2_addr, wr2_addr;
wire [15:0] de2_wdata, wr2_rdata;
wire        enc2_hold, enc2_idle, dec2_bit, ds2_eff, flp2_dc42, cm2_done, cm2_ready;
wire [18:0] dec2_addr;
wire  [5:0] hdr2_addr;
wire [15:0] hdr2_data;
wire [13:0] flp2_blks;
wire        sector2_req, moof2_req, moof2_commit;
wire [23:0] sector2_addr, moof2_addr;
wire [15:0] sector2_data, moof2_data;
wire [12:0] moof2_lba;
wire [11:0] cm2_blk;

always @(posedge clk_sys) begin
	if (trk_we || (EXT_DRIVE && trk2_we)) flp_quiet <= 0;
	else if (!(&flp_quiet)) flp_quiet <= flp_quiet + 1'd1;
	else flp_write <= status[13];
end

// SE30_NO_FLOPPY (room for a debug build): the internal drive's image
// chain is left out - no loader, encoder, decoder or SD writer - so the
// drive stays, always empty, as a machine with no disk inserted
`ifdef SE30_NO_FLOPPY
assign flp_sd_lba   = 32'd0;
assign sd_rd[0]     = 1'b0;
assign disk_in      = 1'b0;
assign img_ds       = 1'b0;
assign img_800k     = 1'b0;
assign img_tags     = 1'b0;
assign img_mfm      = 1'b0;
assign img_hd       = 1'b0;
assign flp_readonly = 1'b0;
assign flp_loading  = 1'b0;
assign hdr_data     = 16'd0;
assign flp_dc42     = 1'b0;
assign flp_blks     = 14'd0;
assign ld_req       = 1'b0;
assign ld_addr      = 24'd0;
assign ld_wdata     = 16'd0;
assign ld_dbg       = 16'd0;
assign trk_cyl      = 7'd0;
assign trk_valid    = 1'b0;
assign trk_bit      = 1'b0;
assign moof_bytes   = 23'd0;
assign moof_period  = 23'd0;
assign moof_cells   = 18'd0;
assign dec_bit      = 1'b0;
assign enc_idle     = 1'b1;
assign en_req       = 1'b0;
assign en_addr      = 24'd0;
assign en_dbg       = 16'd0;
assign ds_eff       = 1'b0;
assign dec_addr     = 19'd0;
assign enc_hold     = 1'b0;
assign de_req       = 1'b0;
assign de_addr      = 24'd0;
assign de_wdata     = 16'd0;
assign cm_done      = 1'b0;
assign cm_blk       = 12'd0;
assign de_dbg       = 32'd0;
assign cm_ready     = 1'b0;
assign hdr_addr     = 6'd0;
assign wr_req       = 1'b0;
assign wr_addr      = 24'd0;
assign flp_wr_lba   = 32'd0;
assign flp_sd_wr    = 1'b0;
assign flp_sd_din   = 16'd0;
assign wr_dbg       = 32'd0;
`else
se30_flp_loader flp_loader
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.img_mounted(img_mounted[0]), .img_size(img_size), .img_readonly(img_readonly),
	.sd_lba(flp_sd_lba), .sd_rd(sd_rd[0]), .sd_ack(sd_ack[0]),
	.sd_buff_addr(sd_buff_addr[7:0]), .sd_buff_dout(sd_buff_dout), .sd_buff_wr(sd_buff_wr),
	.mem_req(ld_req), .mem_addr(ld_addr), .mem_wdata(ld_wdata), .mem_ack(ld_ack),
	.eject(disk_eject), .mac_reset_n(machine_reset_n),
	.disk_in(disk_in), .img_ds(img_ds), .img_800k(img_800k), .img_tags(img_tags),
	.img_mfm(img_mfm), .img_hd(img_hd),
	.moof_bytes(moof_bytes), .moof_period(moof_period),
	.readonly(flp_readonly), .loading(flp_loading),
	.hdr_addr(hdr_addr), .hdr_data(hdr_data), .is_dc42(flp_dc42), .file_blks(flp_blks),
	.dbg(ld_dbg)
);

se30_flp_encoder flp_encoder
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.disk_in(disk_in), .img_ds(ds_eff), .img_tags(img_tags), .img_800k(img_800k),
	.img_mfm(img_mfm), .img_hd(img_hd),
	.cyl(disk_cyl), .trk_cyl(trk_cyl), .trk_valid(trk_valid),
	.trk_addr(trk_addr), .trk_side(trk_side), .trk_bit(trk_bit),
	.moof_bytes(moof_bytes), .moof_cells(moof_cells),
	.arc_done(arc_done), .moof_cancel(img_mounted[0] || flp_loading || flp_readonly),
	.moof_wr_req(moof_req), .moof_wr_addr(moof_addr), .moof_wr_data(moof_data), .moof_wr_ack(de_ack),
	.moof_commit(moof_commit), .moof_lba(moof_lba), .moof_ready(cm_ready),
	.trk_we(trk_we), .trk_wbit(trk_wbit), .hold(enc_hold), .dec_addr(dec_addr), .dec_bit(dec_bit), .enc_idle(enc_idle),
	.mem_req(en_req), .mem_addr(en_addr), .mem_rdata(en_rdata), .mem_ack(en_ack),
	.dbg(en_dbg)
);

// the written cylinder back into the image, and the image back to the SD card
se30_flp_decoder flp_decoder
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.disk_in(disk_in), .loading(flp_loading), .write_ok(!flp_readonly),
	.img_ds(img_ds), .img_800k(img_800k), .img_tags(img_tags), .img_mfm(img_mfm), .img_hd(img_hd), .ds_eff(ds_eff),
	.arc_done(arc_done && moof_bytes == 0), .arc_side(arc_side), .arc_start(arc_start), .arc_end(arc_end),
	.arc_whole(arc_whole), .trk_cells(trk_cells), .cyl(disk_cyl),
	.dec_addr(dec_addr), .dec_bit(dec_bit), .enc_idle(enc_idle), .hold(enc_hold),
	.mem_req(sector_req), .mem_addr(sector_addr), .mem_wdata(sector_data), .mem_ack(de_ack),
	.cm_done(cm_done), .cm_blk(cm_blk), .cm_ready(cm_ready),
	.dbg(de_dbg)
);

assign de_req = moof_req || sector_req;
assign de_addr = moof_req ? moof_addr : sector_addr;
assign de_wdata = moof_req ? moof_data : sector_data;

se30_flp_sdwriter flp_sdwriter
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.img_mounted(img_mounted[0]), .loading(flp_loading), .write_ok(!flp_readonly),
	.dc42(flp_dc42), .img_tags(img_tags), .img_800k(img_800k), .file_blks(flp_blks),
	.moof(moof_bytes != 0),
	.cm_done(moof_commit || cm_done), .cm_blk(moof_commit ? moof_lba : {1'b0, cm_blk}), .cm_ready(cm_ready),
	.flush_req(disk_eject),
	.hdr_addr(hdr_addr), .hdr_data(hdr_data),
	.mem_req(wr_req), .mem_addr(wr_addr), .mem_rdata(wr_rdata), .mem_ack(wr_ack),
	.sd_lba(flp_wr_lba), .sd_wr(flp_sd_wr), .sd_ack(sd_ack[0]),
	.sd_buff_addr(sd_buff_addr[7:0]), .sd_buff_din(flp_sd_din),
	.busy(), .dbg(wr_dbg)
);
`endif

generate if (EXT_DRIVE) begin : ext   // the external drive's chain (the option above)
se30_flp_loader #(.BASE(EXT_FLOPPY_BASE)) flp2_loader
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.img_mounted(img_mounted[1]), .img_size(img_size), .img_readonly(img_readonly),
	.sd_lba(flp2_sd_lba), .sd_rd(sd_rd[1]), .sd_ack(sd_ack[1]),
	.sd_buff_addr(sd_buff_addr[7:0]), .sd_buff_dout(sd_buff_dout), .sd_buff_wr(sd_buff_wr),
	.mem_req(ld2_req), .mem_addr(ld2_addr), .mem_wdata(ld2_wdata), .mem_ack(ld2_ack),
	.eject(disk2_eject), .mac_reset_n(machine_reset_n),
	.disk_in(disk2_in), .img_ds(img2_ds), .img_800k(img2_800k), .img_tags(img2_tags),
	.img_mfm(img2_mfm), .img_hd(img2_hd),
	.moof_bytes(moof2_bytes), .moof_period(moof2_period),
	.readonly(flp2_readonly), .loading(flp2_loading),
	.hdr_addr(hdr2_addr), .hdr_data(hdr2_data), .is_dc42(flp2_dc42), .file_blks(flp2_blks),
	.dbg(ld2_dbg)
);

se30_flp_encoder #(.BASE(EXT_FLOPPY_BASE)) flp2_encoder
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.disk_in(disk2_in), .img_ds(ds2_eff), .img_tags(img2_tags), .img_800k(img2_800k),
	.img_mfm(img2_mfm), .img_hd(img2_hd),
	.cyl(disk2_cyl), .trk_cyl(trk2_cyl), .trk_valid(trk2_valid),
	.trk_addr(trk2_addr), .trk_side(trk2_side), .trk_bit(trk2_bit),
	.moof_bytes(moof2_bytes), .moof_cells(moof2_cells),
	.arc_done(arc2_done), .moof_cancel(img_mounted[1] || flp2_loading || flp2_readonly),
	.moof_wr_req(moof2_req), .moof_wr_addr(moof2_addr), .moof_wr_data(moof2_data), .moof_wr_ack(de2_ack),
	.moof_commit(moof2_commit), .moof_lba(moof2_lba), .moof_ready(cm2_ready),
	.trk_we(trk2_we), .trk_wbit(trk2_wbit), .hold(enc2_hold), .dec_addr(dec2_addr), .dec_bit(dec2_bit), .enc_idle(enc2_idle),
	.mem_req(en2_req), .mem_addr(en2_addr), .mem_rdata(en2_rdata), .mem_ack(en2_ack),
	.dbg(en2_dbg)
);

se30_flp_decoder #(.BASE(EXT_FLOPPY_BASE)) flp2_decoder
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.disk_in(disk2_in), .loading(flp2_loading), .write_ok(!flp2_readonly),
	.img_ds(img2_ds), .img_800k(img2_800k), .img_tags(img2_tags), .img_mfm(img2_mfm), .img_hd(img2_hd), .ds_eff(ds2_eff),
	.arc_done(arc2_done && moof2_bytes == 0), .arc_side(arc2_side), .arc_start(arc2_start), .arc_end(arc2_end),
	.arc_whole(arc2_whole), .trk_cells(trk2_cells), .cyl(disk2_cyl),
	.dec_addr(dec2_addr), .dec_bit(dec2_bit), .enc_idle(enc2_idle), .hold(enc2_hold),
	.mem_req(sector2_req), .mem_addr(sector2_addr), .mem_wdata(sector2_data), .mem_ack(de2_ack),
	.cm_done(cm2_done), .cm_blk(cm2_blk), .cm_ready(cm2_ready),
	.dbg()
);

assign de2_req = moof2_req || sector2_req;
assign de2_addr = moof2_req ? moof2_addr : sector2_addr;
assign de2_wdata = moof2_req ? moof2_data : sector2_data;

se30_flp_sdwriter #(.BASE(EXT_FLOPPY_BASE)) flp2_sdwriter
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.img_mounted(img_mounted[1]), .loading(flp2_loading), .write_ok(!flp2_readonly),
	.dc42(flp2_dc42), .img_tags(img2_tags), .img_800k(img2_800k), .file_blks(flp2_blks),
	.moof(moof2_bytes != 0),
	.cm_done(moof2_commit || cm2_done), .cm_blk(moof2_commit ? moof2_lba : {1'b0, cm2_blk}), .cm_ready(cm2_ready),
	.flush_req(disk2_eject),
	.hdr_addr(hdr2_addr), .hdr_data(hdr2_data),
	.mem_req(wr2_req), .mem_addr(wr2_addr), .mem_rdata(wr2_rdata), .mem_ack(wr2_ack),
	.sd_lba(flp2_wr_lba), .sd_wr(flp2_sd_wr), .sd_ack(sd_ack[1]),
	.sd_buff_addr(sd_buff_addr[7:0]), .sd_buff_din(flp2_sd_din),
	.busy(), .dbg()
);
end else begin : noext   // no external drive: no image, no disk, no port requests
assign flp2_sd_lba   = 32'd0;
assign sd_rd[1]      = 1'b0;
assign disk2_in      = 1'b0;
assign img2_ds       = 1'b0;
assign img2_800k     = 1'b0;
assign img2_tags     = 1'b0;
assign img2_mfm      = 1'b0;
assign img2_hd       = 1'b0;
assign flp2_readonly = 1'b0;
assign flp2_loading  = 1'b0;
assign ld2_req       = 1'b0;
assign ld2_addr      = 24'd0;
assign ld2_wdata     = 16'd0;
assign ld2_dbg       = 16'd0;
assign en2_req       = 1'b0;
assign en2_addr      = 24'd0;
assign en2_dbg       = 16'd0;
assign trk2_cyl      = 7'd0;
assign trk2_valid    = 1'b0;
assign trk2_bit      = 1'b0;
assign moof2_bytes  = 23'd0;
assign moof2_period = 23'd0;
assign moof2_cells  = 18'd0;
assign flp2_wr_lba   = 32'd0;
assign flp2_sd_wr    = 1'b0;
assign flp2_sd_din   = 16'd0;
assign de2_req       = 1'b0;
assign de2_addr      = 24'd0;
assign de2_wdata     = 16'd0;
assign wr2_req       = 1'b0;
assign wr2_addr      = 24'd0;
end endgenerate

se30_flp_dkmux flp_dkmux
(
	.clk(clk_sys), .reset_n(flp_reset_n),
	.ld0_req(ld_req), .ld0_addr(ld_addr), .ld0_wdata(ld_wdata), .ld0_ack(ld_ack),
	.en0_req(en_req), .en0_addr(en_addr), .en0_rdata(en_rdata), .en0_ack(en_ack),
	.ld1_req(ld2_req), .ld1_addr(ld2_addr), .ld1_wdata(ld2_wdata), .ld1_ack(ld2_ack),
	.en1_req(en2_req), .en1_addr(en2_addr), .en1_rdata(en2_rdata), .en1_ack(en2_ack),
	.de0_req(de_req), .de0_addr(de_addr), .de0_wdata(de_wdata), .de0_ack(de_ack),
	.wr0_req(wr_req), .wr0_addr(wr_addr), .wr0_rdata(wr_rdata), .wr0_ack(wr_ack),
	.de1_req(de2_req), .de1_addr(de2_addr), .de1_wdata(de2_wdata), .de1_ack(de2_ack),
	.wr1_req(wr2_req), .wr1_addr(wr2_addr), .wr1_rdata(wr2_rdata), .wr1_ack(wr2_ack),
	.dk_req(dk_req), .dk_we(dk_we), .dk_addr(dk_addr), .dk_wdata(dk_wdata), .dk_rdata(dk_rdata), .dk_ack(dk_ack)
);

///////////////////////   SDRAM   ////////////////////////////////
// rtl/se30_sdram.v.  Its reset is the PLL's lock alone: the ladder is
// content-preserving and the ROM stays in SDRAM across resets, and so does
// the read-capture training's choice:
// cap_sel says which capture it chose, cap_ok which ones passed; both go
// to the probe deck's PSTA.

wire        sdram_ready, cap_sel;
wire  [1:0] cap_ok;
wire [13:0] cap_fail_a, cap_fail_b;
wire        mem_start, mem_req, mem_we, mem_ack;
wire [24:0] mem_addr;
wire  [3:0] mem_be;
wire [31:0] mem_wdata, mem_rdata;

// The JTAG memory peek and poke (the probe deck's
// PPEK/PPOK/PRAW): while pk_hold holds the machine in reset, the poke owns
// the controller's CPU port and its raw experiment port, and on each toggle
// of go reads or writes the longword pk_addr or runs one raw experiment.
// Without the probes the machine owns the ports outright.
wire        pk_hold, pk_start, pk_req, pk_we;
wire [24:0] pk_addr;                    // the 128 MB (chip 1 above longword $1000000)
wire  [3:0] pk_be;
wire [31:0] pk_wdata;
wire        raw_req, raw_ack;
wire [63:0] raw_ctl;
wire [23:0] raw_addr;
wire        dqm_force;
wire        raw_chip;                   // a raw experiment on chip 1

se30_sdram #(.SCANOUT(TOBY_SDRAM)) sdram
(
	.clk(clk_mem), .clk_sys(clk_sys), .clk_sdc(clk_sdc), .clk_capa(clk_capa), .clk_capb(clk_capb), .phi(phi), .reset_n(pll_locked),
	.ready(sdram_ready), .cap_sel(cap_sel), .cap_ok(cap_ok), .cap_fail_a(cap_fail_a), .cap_fail_b(cap_fail_b),
	.c1_ok(c1_ok), .c1_fail(),
	.cpu_start(pk_hold ? pk_start : mem_start), .cpu_req(pk_hold ? pk_req : mem_req),
	.cpu_we(pk_hold ? pk_we : mem_we), .cpu_addr(pk_hold ? pk_addr : mem_addr),
	.cpu_be(pk_hold ? pk_be : mem_be), .cpu_wdata(pk_hold ? pk_wdata : mem_wdata),
	.cpu_rdata(mem_rdata), .cpu_ack(mem_ack),
	.dl_req(dl_req), .dl_addr(dl_addr), .dl_data(dl_data), .dl_ack(dl_ack),
	.dk_req(dk_req), .dk_we(dk_we), .dk_addr(dk_addr), .dk_wdata(dk_wdata), .dk_rdata(dk_rdata), .dk_ack(dk_ack),
	.vr_req(vr_req), .vr_we(vr_we), .vr_addr(vr_addr), .vr_be(vr_be), .vr_wdata(vr_wdata), .vr_rdata(vr_rdata), .vr_ack(vr_ack),
	.sc_req(sc_req), .sc_urgent(sc_urgent), .sc_addr(sc_addr), .sc_take(sc_take), .sc_valid(sc_valid), .sc_data(sc_data),
	.raw_req(raw_req), .raw_ctl(raw_ctl), .raw_addr(raw_addr), .raw_chip(raw_chip), .raw_ack(raw_ack),
	.dbg_dqm_force(dqm_force), .dbg_wr(dbg_sdw),
	.sd_clk(SDRAM_CLK), .sd_cke(SDRAM_CKE), .sd_addr(SDRAM_A), .sd_ba(SDRAM_BA), .sd_dq(SDRAM_DQ),
	.sd_dqm({SDRAM_DQMH, SDRAM_DQML}), .sd_cs_n(SDRAM_nCS), .sd_ras_n(SDRAM_nRAS),
	.sd_cas_n(SDRAM_nCAS), .sd_we_n(SDRAM_nWE)
);

///////////////////////   THE MACHINE   //////////////////////////

wire        vidout, hsync_n, vsync_n, hblank, vblank;
wire [23:0] rgb;
wire [63:0] dbg_card, dbg_tr_data;
wire  [9:0] dbg_tr_addr, dbg_tr_wptr;
wire [31:0] dbg_addr;
wire  [2:0] dbg_fc;
wire  [1:0] dbg_dsack_n;
wire        dbg_as_n, dbg_rw_n, dbg_berr, dbg_halted, reset_out_n;
wire [31:0] dbg_via;
wire [63:0] dbg_regs;
wire [159:0] dbg_trg;
wire   [1:0] dbg_coff;                  // the cache experiment (dbg_probes' PCOF, SE30_BTRACE builds)
wire [63:0] dbg_swim, dbg_adb;
wire [31:0] dbg_rtc;
wire        dbg_swim_vread;
wire [56:0] dbg_exc;
wire [55:0] dbg_mmuf;
wire [96:0] dbg_rpr;                    // RTRACE's taps (dbg_rtrace.v)
wire [106:0] dbg_rpk;
wire [160:0] dbg_jtp;                   // JTRACE's taps (dbg_jtrace.v)
wire [160:0] dbg_jte;
wire [60:0] dbg_sdw;
wire [63:0] dbg_cache;
wire [15:0] dbg_scsi;
wire [31:0] dbg_scc;
wire [31:0] dbg_asc;
wire  [1:0] dbg_fpu;
wire [35:0] dbg_pace;
// PSCS's sector count: the SCSI slots' sd_ack rising edges
reg   [9:0] scsi_sectors = 0;
reg   [1:0] scsi_ack_q = 0;
always @(posedge clk_sys) begin
	scsi_ack_q <= sd_ack[3:2];
	if ((sd_ack[2] && !scsi_ack_q[0]) || (sd_ack[3] && !scsi_ack_q[1])) scsi_sectors <= scsi_sectors + 1'd1;
end

// The OSD's "Mouse speed": the USB mouse's counts divided by 1, 2, 4 or 8
// before the ADB mouse takes them (rtl/se30_adb_dev.v, se30_mouse_speed).
se30_mouse_speed mouse_speed (.clk(clk_sys), .speed(status[7:6]), .ps2_in(ps2_mouse), .ps2_out(ps2_mouse_s));

// The OSD's "Swap Alt/Win keys": Alt gives Option and the Windows keys
// Command, instead of the Apple keyboard's positions.
wire   [8:0] key_sc = ps2_key[8:0];
assign ps2_key_m = {ps2_key[10:9], !status[17] ? key_sc :
                    key_sc == 9'h011 ? 9'h11F : key_sc == 9'h111 ? 9'h127 :
                    key_sc == 9'h11F ? 9'h011 : key_sc == 9'h127 ? 9'h111 : key_sc};

// The programmer's interrupt switch (the OSD's "Interrupt (NMI)"): level 7
// until the CPU acknowledges it, so that one press is one interrupt - the
// kernel takes level 7 again for as long as it is held.  Dropped after 2 ms
// if the CPU never answers (halted, say).
reg         nmi_req = 0, nmi_osd_q = 0;
reg  [15:0] nmi_to = 0;
wire        nmi_iack = dbg_fc == 3'd7 && dbg_addr[19:16] == 4'hF && dbg_addr[3:1] == 3'd7;
always @(posedge clk_sys) begin
	nmi_osd_q <= status[14];
	if (!machine_reset_n) nmi_req <= 0;
	else if (status[14] && !nmi_osd_q) begin
		nmi_req <= 1;
		nmi_to  <= '1;
	end
	else if (nmi_iack || nmi_to == 0) nmi_req <= 0;
	else nmi_to <= nmi_to - 1'd1;
end

se30_machine #(.EXT_DRIVE(EXT_DRIVE), .CDROM_EN(CDROM_EN), .IICX(IICX),
	.CPU020(CPU020), .TOBY_SDRAM(TOBY_SDRAM)) machine
(
	.clk(clk_sys), .clk_k(1'b0), .phi1(phi1), .phi2(phi2), .reset_n(machine_reset_n), .ram_size(ram_size), .mmu851(mmu851),
	.mem_start(mem_start), .mem_req(mem_req), .mem_we(mem_we), .mem_addr(mem_addr),
	.mem_be(mem_be), .mem_wdata(mem_wdata), .mem_rdata(mem_rdata), .mem_ack(mem_ack),
	.declrom_we(1'b0), .declrom_waddr(13'd0), .declrom_wdata(8'd0),   // the SE/30's video ROM: unused
	.cardrom_we(cardrom_we), .cardrom_waddr(cardrom_waddr), .cardrom_wdata(cardrom_wdata), .clk_pix(clk_pix),
	.poweroff_req(poweroff_req),
	.vr_req(vr_req), .vr_we(vr_we), .vr_addr(vr_addr), .vr_be(vr_be), .vr_wdata(vr_wdata), .vr_rdata(vr_rdata), .vr_ack(vr_ack),
	.clk_mem(clk_mem), .scan_reset_n(pll_locked),
	.sc_req(sc_req), .sc_urgent(sc_urgent), .sc_addr(sc_addr), .sc_take(sc_take), .sc_valid(sc_valid), .sc_data(sc_data),
	.vidout(vidout), .rgb(rgb), .dbg_card(dbg_card), .hsync_n(hsync_n), .vsync_n(vsync_n), .hblank(hblank), .vblank(vblank),
	.dbg_tr_addr(dbg_tr_addr), .dbg_tr_data(dbg_tr_data), .dbg_tr_wptr(dbg_tr_wptr),
	.nmi_n(!nmi_req),
	.pace_en(1'b1),
	.dbg_addr(dbg_addr), .dbg_fc(dbg_fc), .dbg_as_n(dbg_as_n), .dbg_rw_n(dbg_rw_n),
	.dbg_dsack_n(dbg_dsack_n), .dbg_berr(dbg_berr), .dbg_halted(dbg_halted), .reset_out_n(reset_out_n),
	.ps2_key(ps2_key_m), .ps2_mouse(ps2_mouse_s), .timestamp(TIMESTAMP),
	.pram_h_we(pram_h_we), .pram_h_addr(pram_h_addr), .pram_h_wdata(pram_h_wdata), .pram_h_raddr(pram_h_raddr),
	.pram_h_rdata(pram_h_rdata), .pram_wr(pram_wr),
	.adb_pm_we(adb_pm_we), .adb_pm_waddr(adb_pm_waddr), .adb_pm_wdata(adb_pm_wdata),
	.disk_in(disk_in), .disk_eject(disk_eject), .disk_cyl(disk_cyl), .trk_cyl(trk_cyl), .trk_valid(trk_valid),
	.trk_addr(trk_addr), .trk_side(trk_side), .trk_bit(trk_bit),
	.moof_period(moof_period), .moof_cells(moof_cells),
	.disk_wprot(disk_wprot), .disk_hd(img_hd), .trk_we(trk_we), .trk_wbit(trk_wbit), .trk_cells(trk_cells),
	.arc_done(arc_done), .arc_side(arc_side), .arc_start(arc_start), .arc_end(arc_end), .arc_whole(arc_whole),
	.disk2_in(disk2_in), .disk2_eject(disk2_eject), .disk2_cyl(disk2_cyl), .trk2_cyl(trk2_cyl), .trk2_valid(trk2_valid),
	.trk2_addr(trk2_addr), .trk2_side(trk2_side), .trk2_bit(trk2_bit),
	.moof2_period(moof2_period), .moof2_cells(moof2_cells),
	.disk2_wprot(disk2_wprot), .disk2_hd(img2_hd), .trk2_we(trk2_we), .trk2_wbit(trk2_wbit), .trk2_cells(trk2_cells),
	.arc2_done(arc2_done), .arc2_side(arc2_side), .arc2_start(arc2_start), .arc2_end(arc2_end), .arc2_whole(arc2_whole),
	.dbg_via(dbg_via), .dbg_regs(dbg_regs), .dbg_trg(dbg_trg), .dbg_coff(dbg_coff), .dbg_exc(dbg_exc), .dbg_mmuf(dbg_mmuf), .dbg_rpr(dbg_rpr), .dbg_rpk(dbg_rpk), .dbg_jtp(dbg_jtp), .dbg_jte(dbg_jte), .dbg_cache(dbg_cache), .dbg_swim(dbg_swim), .dbg_fdhd2(dbg_fdhd2), .dbg_swim_vread(dbg_swim_vread),
	.dbg_adb(dbg_adb), .dbg_rtc(dbg_rtc), .dbg_scsi(dbg_scsi), .dbg_scc(dbg_scc), .dbg_asc(dbg_asc), .dbg_fpu(dbg_fpu), .dbg_pace(dbg_pace),
	.audio_l(asc_audio_l), .audio_r(asc_audio_r),
	.scsi_img_mounted(img_mounted[4:2]), .scsi_img_blocks(img_size[40:9]),
	.scsi_io_lba(scsi_io_lba), .scsi_io_rd(scsi_io_rd), .scsi_io_wr(scsi_io_wr), .scsi_io_blk_cnt(scsi_io_blk_cnt), .scsi_io_ack(sd_ack[4:2]),
	.scsi_sd_buff_addr(sd_buff_addr), .scsi_sd_buff_dout(sd_buff_dout), .scsi_sd_buff_din(scsi_sd_buff_din),
	.scsi_sd_buff_wr(sd_buff_wr),
	.scc_port_in(6'b110_110), .scc_port_out()   // both serial ports empty
);

assign LED_DISK = {1'b0, dbg_swim[15] | dbg_fdhd2[15]};   // either drive's motor (se30_fdhd's dbg[15])

///////////////////////   VIDEO   ////////////////////////////////
// The video card's own dot clock, a pixel every clock (clk_pix, above).
// The syncs are active low; the framework normalises.
assign CLK_VIDEO = clk_pix;
assign CE_PIXEL  = 1'b1;

// 640 x 480 at 4:3.  The framework's video_freak applies the OSD's "Scale"
// (integer scaling; no crop - 480 x 2 already fits 1080p).
wire [1:0] ar = status[2:1];
wire       vga_de = ~(hblank | vblank);
video_freak video_freak
(
	.*,
	.VGA_DE_IN(vga_de),
	.ARX((!ar) ? 12'd4 : (ar - 1'd1)),
	.ARY((!ar) ? 12'd3 : 12'd0),
	.CROP_SIZE(12'd0),
	.CROP_OFF(5'd0),
	.SCALE({1'b0, status[9:8]})
);

assign VGA_HS = hsync_n;
assign VGA_VS = vsync_n;
assign VGA_R  = pwr_off ? 8'd0 : rgb[23:16];                // soft power off: the screen dark
assign VGA_G  = pwr_off ? 8'd0 : rgb[15:8];
assign VGA_B  = pwr_off ? 8'd0 : rgb[7:0];

///////////////////////   PROBES   ///////////////////////////////
// The video card's instrument: PCRD, PCRT and PCRW, read with
// scripts/read_probes.tcl; built with SE30_CARD_PROBE (a debug build, not
// a release).  Independent of the deck below.
`ifdef SE30_CARD_PROBE
reg [63:0] pcrd_r = 0, pcrt_r = 0;
reg [15:0] pcrw_r = 0;
always @(posedge clk_sys) begin pcrd_r <= dbg_card; pcrt_r <= dbg_tr_data; pcrw_r <= {6'd0, dbg_tr_wptr}; end
altsource_probe #(
	.instance_id ("PCRD"), .probe_width (64), .source_width (1),
	.sld_auto_instance_index ("YES")
) cp_pcrd (.probe(pcrd_r), .source(), .source_clk(clk_sys), .source_ena(1'b1));
// the trace: PCRT's source is the entry to read, its probe the entry; PCRW the write pointer
altsource_probe #(
	.instance_id ("PCRT"), .probe_width (64), .source_width (10),
	.sld_auto_instance_index ("YES")
) cp_pcrt (.probe(pcrt_r), .source(dbg_tr_addr), .source_clk(clk_sys), .source_ena(1'b1));
altsource_probe #(
	.instance_id ("PCRW"), .probe_width (16), .source_width (1),
	.sld_auto_instance_index ("YES")
) cp_pcrw (.probe(pcrw_r), .source(), .source_clk(clk_sys), .source_ena(1'b1));
`else
assign dbg_tr_addr = 10'd0;
`endif

// JTAG In-System Probes for the bring-up, read with quartus_stp;
// FPGA-only, behind USE_DBG_PROBES.

`ifdef USE_DBG_PROBES
// the data of the machine's last acknowledged memory read, for PMEM (the
// reset vector should read $4080002A)
reg [31:0] mem_last_rdata = 0;
always @(posedge clk_sys) if (mem_req && mem_ack && !mem_we) mem_last_rdata <= mem_rdata;

// PFLP: the loader's and the encoder's states, the words the
// disk port has moved, and the bytes the ROM has taken from the SWIM's
// data register (its valid reads)
reg  [15:0] flp_words = 0, flp_bytes = 0, flp2_words = 0;
reg         dk_ack_q = 0, dk2_ack_q = 0;
always @(posedge clk_sys) begin
	dk_ack_q <= dk_ack;
	dk2_ack_q <= ld2_ack | en2_ack;
	if (dk_ack && !dk_ack_q) flp_words <= flp_words + 1'd1;
	if ((ld2_ack | en2_ack) && !dk2_ack_q) flp2_words <= flp2_words + 1'd1;   // PFL2: the external drive's
	if (dbg_swim_vread) flp_bytes <= flp_bytes + 1'd1;
end

// PSCT: where the SCSI disk's time goes.  Free-running
// counters on clk_sys; the reader takes the difference of two reads, one
// either side of a test (read_probes.tcl scsitime).  An HPS request is
// timed from the target's io_rd or io_wr rising to sd_ack falling (the
// round trip: Linux's response, then the block's transfer while sd_ack is
// high); one request is in flight at a time per disk, and the two disks'
// slots are taken together (the test uses one).  dbg_scsi[1] is a target's
// hold-off (a data phase waiting on the HPS), dbg_scsi[0] GLUE holding the
// CPU at $50006000 for DRQ.  Since multi-block writes, a write
// request carries sd_blk_cnt + 1 sectors; st_wr_sec counts them.
// Built with SE30_PERF_PROBES only (above).
`ifdef SE30_PERF_PROBES
reg  [39:0] st_clk = 0, st_bsy = 0, st_hold = 0, st_hsw = 0;
reg  [23:0] st_cmd = 0;
reg  [23:0] st_rd_n = 0, st_rd_max = 0, st_wr_n = 0, st_wr_max = 0;
reg  [39:0] st_rd_sum = 0, st_rd_ack = 0, st_wr_sum = 0, st_wr_ack = 0;
reg  [23:0] st_cur = 0;                     // clocks into the request in flight, saturating
reg  [23:0] st_wr_sec = 0;                  // sectors the write requests carried (sd_blk_cnt + 1 each)
reg   [5:0] st_blk = 0;                     // the request in flight's sd_blk_cnt
reg         st_bsy_q = 0, st_ack_q = 0, st_fly = 0, st_fly_wr = 0;
wire        st_bsy_now = |dbg_scsi[15:14];
wire        st_ack     = |sd_ack[3:2];
always @(posedge clk_sys) begin
	st_clk   <= st_clk + 1'd1;
	st_bsy_q <= st_bsy_now;
	st_ack_q <= st_ack;
	if (st_bsy_now) st_bsy <= st_bsy + 1'd1;
	if (st_bsy_now && !st_bsy_q) st_cmd <= st_cmd + 1'd1;
	if (dbg_scsi[1]) st_hold <= st_hold + 1'd1;
	if (dbg_scsi[0]) st_hsw <= st_hsw + 1'd1;
	if (!st_fly) begin
		if (|scsi_io_rd[1:0] || |scsi_io_wr[1:0]) begin   // the disks (the CD is not measured)
			st_fly <= 1; st_fly_wr <= |scsi_io_wr[1:0]; st_cur <= 24'd1;
			st_blk <= scsi_io_wr[1] ? scsi_io_blk_cnt[11:6] : scsi_io_blk_cnt[5:0];
		end
	end else begin
		if (~&st_cur) st_cur <= st_cur + 1'd1;
		if (st_ack) begin
			if (st_fly_wr) st_wr_ack <= st_wr_ack + 1'd1;
			else           st_rd_ack <= st_rd_ack + 1'd1;
		end
		if (st_ack_q && !st_ack) begin
			st_fly <= 0;
			if (st_fly_wr) begin
				st_wr_n   <= st_wr_n + 1'd1;
				st_wr_sec <= st_wr_sec + st_blk + 1'd1;
				st_wr_sum <= st_wr_sum + st_cur;
				if (st_cur > st_wr_max) st_wr_max <= st_cur;
			end else begin
				st_rd_n   <= st_rd_n + 1'd1;
				st_rd_sum <= st_rd_sum + st_cur;
				if (st_cur > st_rd_max) st_rd_max <= st_cur;
			end
		end
	end
end
wire [463:0] scsi_meter = {st_clk, st_bsy, st_hold, st_hsw, st_cmd,
                           st_rd_n, st_rd_sum, st_rd_ack, st_rd_max,
                           st_wr_n, st_wr_sum, st_wr_ack, st_wr_max, st_wr_sec};
`else
wire [463:0] scsi_meter = 464'd0;
`endif

// The peek and poke.  PPEK's source word is {go, hold, we, raw, 3'b0,
// longword address[24:0]}; PPOK's is {25'b0, raw chip, DQM force, odd,
// byte enables[3:0], write data[31:0]}; PRAW's is the controller's raw
// schedule word (its header).  The address reaches the 128 MB and the raw
// chip bit a 128 MB module's second chip.
// A toggle of go while hold is up runs one operation: a read or a write
// through the CPU port as GLUE would (start for one clk_sys, then the
// request until the acknowledge), or a raw experiment at word address
// {longword address, odd}.  PPEK's probe returns {operations done[7:0],
// data[31:0]} in ONE word - the count and the data of the same operation,
// so the reader can never pair a new count with old data; PPKS is status.
wire [31:0] pk_src;
wire [63:0] pok_src, praw_src;
reg  [31:0] pk_data = 0;
reg   [7:0] pk_cnt = 0;
reg   [2:0] pk_st = 0;
reg         pk_go_q = 0, pk_start_r = 0, pk_req_r = 0, raw_req_r = 0;
assign pk_hold  = pk_src[30];
assign pk_we    = pk_src[29];
assign pk_addr  = pk_src[24:0];
assign pk_be    = pok_src[35:32];
assign pk_wdata = pok_src[31:0];
assign pk_start = pk_start_r;
assign pk_req   = pk_req_r;
assign raw_req  = raw_req_r;
assign raw_ctl  = praw_src;
assign raw_addr = {pk_src[22:0], pok_src[36]};
assign raw_chip = pok_src[38];
assign dqm_force = pk_hold && pok_src[37];                   // the mask high (A12:11)
always @(posedge clk_sys) begin
	pk_go_q    <= pk_src[31];
	pk_start_r <= 0;
	case (pk_st)
		3'd0: if (pk_hold && (pk_src[31] != pk_go_q)) begin
			if (pk_src[28]) begin raw_req_r <= 1; pk_st <= 3; end
			else begin pk_start_r <= 1; pk_st <= 1; end
		end
		3'd1: begin pk_req_r <= 1; pk_st <= 2; end
		3'd2: if (mem_ack) begin
			pk_data <= pk_we ? pk_wdata : mem_rdata; pk_req_r <= 0; pk_cnt <= pk_cnt + 1'd1; pk_st <= 0;
		end
		3'd3: if (raw_ack) begin raw_req_r <= 0; pk_data <= mem_rdata; pk_cnt <= pk_cnt + 1'd1; pk_st <= 4; end  // a raw READ's words
		3'd4: if (!raw_ack) pk_st <= 0;                              // the level clears before the next operation
		default: pk_st <= 0;
	endcase
	if (!pk_hold) begin pk_req_r <= 0; raw_req_r <= 0; pk_st <= 0; end
end

dbg_probes #(.PERF_PROBES(PERF_PROBES), .PBER(PBER), .BTRACE(BTRACE), .RTRACE(RTRACE), .JTRACE(JTRACE), .LEAN(LEAN), .LEAN_CPU(LEAN_CPU)) probes
(
	.clk(clk_sys), .phi1(phi1), .reset_n(machine_reset_n),
	.cpu_addr(dbg_addr), .cpu_fc(dbg_fc), .cpu_as_n(dbg_as_n), .cpu_rw_n(dbg_rw_n),
	.dsack_n(dbg_dsack_n), .berr(dbg_berr), .halted(dbg_halted), .sdram_ready(sdram_ready),
	.sdram_cap({cap_sel, ~|cap_ok, cap_ok}),
	.cap_detail({cap_sel, ~|cap_ok, cap_ok, cap_fail_a, cap_fail_b}),
	.mem_last(mem_last_rdata),
	.peek_src(pk_src), .peek_data({pk_cnt, pk_data}),
	.peek_stat({pk_cnt, 2'b0, raw_ack, pk_hold, pk_req_r, pk_st}),
	.poke_src(pok_src), .raw_src(praw_src),
	.rom_loaded(rom_loaded), .via_state(dbg_via), .cpu_regs(dbg_regs), .swim_state(dbg_swim),
	.adb_state(dbg_adb), .rtc_state(dbg_rtc),
	.flp_state({ld_dbg, en_dbg, flp_words, flp_bytes}),
	.flp2_state({ld2_dbg, en2_dbg, dbg_fdhd2, flp2_words}),
	.fwr_state({de_dbg, wr_dbg}),
	.exc_state(dbg_exc), .berr_state(dbg_mmuf),
	.trg_regs(dbg_trg), .trg_hold(trg_hold), .coff(dbg_coff),
	.cache_state(dbg_cache),
	.scsi_state({dbg_scsi, scsi_io_rd[1:0], scsi_io_wr[1:0], sd_ack[3:2], scsi_sectors}),
	.scsi_meter(scsi_meter),
	.scc_state(dbg_scc),
	.asc_state(dbg_asc),
	.fpu_state(dbg_fpu),
	.pace_ev(dbg_pace),
	.rpl_frame(dbg_rpr), .rpl_kwrite(dbg_rpk), .rpl_sdram(dbg_sdw),
	.jt_tap(dbg_jtp), .jt_etap(dbg_jte)
);
`else
assign pk_hold = 1'b0;
assign trg_hold = 1'b0;
assign dbg_coff = 2'b00;
assign pk_start = 1'b0;
assign pk_req = 1'b0;
assign pk_we = 1'b0;
assign pk_addr = 25'd0;
assign pk_be = 4'd0;
assign pk_wdata = 32'd0;
assign raw_req = 1'b0;
assign raw_ctl = 64'd0;
assign raw_addr = 24'd0;
assign raw_chip = 1'b0;
assign dqm_force = 1'b0;
`endif

endmodule
