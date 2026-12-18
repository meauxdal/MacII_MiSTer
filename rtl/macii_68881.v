// Macintosh II, Bomarc 820-0228-A sheet 4, I11. SIZE* and A0 are
// strapped high for a 32-bit port. Word CIRs use D31-D16. GLUE muxes
// reads and the BIU already returns 11 on DSACK* when released.
module macii_68881 (
  input clk, ce, ce_n, reset_n,
  input sel, as_n, ds_n, rw,
  input [4:1] a,
  input [31:0] din,
  output [31:0] dout,
  output [1:0] dsack_n, dbg_busy
);
  // SAVESTATE controls the external serial scan port only.
  m68881 #(.SAVESTATE(1'b0)) chip (
    .clk_sys(clk), .ce(ce), .ce_n(ce_n), .reset_n(reset_n),
    .a({a, 1'b1}), .size_n(1'b1), .as_n(as_n), .cs_n(!sel),
    .r_w(rw), .ds_n(ds_n), .d_i(din), .d_o(dout), .d_oe(),
    .dsack_n_o(dsack_n), .dsack_n_oe(), .sense_n(),
    .ss_shift(1'b0), .ss_si(1'b0), .ss_so(), .ss_busy(dbg_busy[1]),
    .ss_ram(1'b0), .ss_ram_addr(3'b0), .ss_ram_we(1'b0),
    .ss_ram_wdata(80'b0), .ss_ram_rdata(), .dbg_apu(dbg_busy[0])
  );
endmodule
