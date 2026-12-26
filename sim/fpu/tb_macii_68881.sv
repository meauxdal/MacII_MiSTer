`timescale 1ns/1ps
// Real CPU, GLUE and Mac II socket, with a small always-ready RAM.
module tb_macii_68881;
  parameter MMU851 = 0;
  reg clk=0, phi=0, reset_n=0;
  always #16 clk = !clk;
  always @(posedge clk) phi <= !phi;
  wire [31:0] addr, din, dout, fdata, wdata;
  wire [2:0] fc;
  wire [1:0] siz, ack, fack;
  wire as_n, ds_n, rw, sel, reset_out_n, halted, berr, req, we;
  wire [3:0] be;
  reg [31:0] mem[0:2047];

  tg68k #(.CPU020(1)) cpu (
    .clk(clk), .clk_k(1'b0), .phi1(!phi), .phi2(phi), .reset_n(reset_n),
    .cpu_addr(addr), .cpu_as_n(as_n), .cpu_ds_n(ds_n), .cpu_rw_n(rw),
    .cpu_fc(fc), .cpu_siz(siz), .cpu_dout(dout), .cpu_din(din),
    .dsack_n(ack), .berr(berr), .ipl_n(3'b111), .cdis(1'b1),
    .hmmu_24(!MMU851), .mmu851(MMU851 != 0), .coff(2'b11), .pace_en(1'b0),
    .post_en(1'b1), .reset_out_n(reset_out_n), .halted(halted),
    .cback(1'b0), .xc_en(1'b0), .xc_flush(1'b0), .xc_big(1'b0));
  se30_glue #(.IICX(1)) glue (
    .clk(clk), .c16_en(!phi), .reset_n(reset_n),
    .cpu_addr(addr), .cpu_as_n(as_n), .cpu_ds_n(ds_n), .cpu_rw_n(rw),
    .cpu_fc(fc), .cpu_siz(siz), .cpu_dout(dout), .cpu_din(din),
    .dsack_n(ack), .berr(berr), .overlay(1'b0), .ramsiz(2'b00),
    .ram_req(req), .ram_we(we), .ram_be(be), .ram_wdata(wdata),
    .ram_rdata(mem[addr[12:2]]), .ram_ack(req), .hsync_n(1'b1),
    .fpu_sel(sel), .fpu_dsack_n(fack), .fpu_rdata(fdata));
  macii_68881 fpu (
    .clk(clk), .ce(!phi), .ce_n(phi), .reset_n(reset_n && reset_out_n),
    .sel(sel), .as_n(as_n), .ds_n(ds_n), .rw(rw), .a(addr[4:1]),
    .din(dout), .dout(fdata), .dsack_n(fack));

  integer i;
  reg saw_load=0, saw_store=0, saw_restore=0;
  always @(posedge clk) begin
    if (req && we)
      for (i=0; i<4; i=i+1)
        if (be[i]) mem[addr[12:2]][8*i+:8] <= wdata[8*i+:8];
    if (reset_n && (halted || berr)) $fatal(1,"CPU fault at %h",addr);
    if (sel && fack != 3 && fack !== (addr[4] ? 2'b00 : 2'b01))
      $fatal(1,"wrong port width at %h",addr);
    if (sel && !ds_n && fack == 2'b01) begin
      if (rw && addr[4:1] == 0) begin
        if (din[31:16] == 16'h9608) saw_load <= 1;
        if (din[31:16] == 16'hb104) saw_store <= 1;
      end
      if (!rw && addr[4:1] == 3 && dout[31:16] == 16'h1f18) saw_restore <= 1;
    end
    if ($test$plusargs("trace") && !as_n && !phi)
      $display("%t %h rw=%b ack=%b data=%h",$time,addr,rw,ack,rw?din:dout);
  end

  initial begin
    mem[0]=32'h2000; mem[1]=32'h1000;
    mem['h400]=32'hf23c5400; // FMOVE.D #1,FP0
    mem['h401]=32'h3ff00000;
    mem['h402]=0;
    mem['h403]=32'hf200000e; // FSIN FP0
    mem['h404]=32'hf2000022; // FADD FP0,FP0
    mem['h405]=32'hf2386400; // FMOVE.S FP0,$800.w
    mem['h406]=32'h0800f327; // FSAVE -(SP)
    mem['h407]=32'hf35ff238; // FRESTORE (SP)+, FMOVE.S FP0,$804.w
    mem['h408]=32'h64000804;
    mem['h409]=32'h21cf0808; // MOVE.L SP,$808.w
    mem['h40a]=32'h60fe60fe;
    repeat(20) @(negedge clk);
    reset_n=1;
    repeat(20000) begin
      @(negedge clk);
      if (mem['h202] === 32'h2000) begin
        if (!(saw_load && saw_store && saw_restore))
          $fatal(1,"missing CA transfer response or restore header");
        if (mem['h200] !== 32'h3fd76aa4 || mem['h201] !== 32'h3fd76aa4 ||
            mem['h7f9][31:16] !== 16'h1f18)
          $fatal(1,"results %h %h frame %h",mem['h200],mem['h201],mem['h7f9]);
        $display("PASS Mac II MC68881 MMU851=%0d",MMU851);
        $finish;
      end
    end
    $fatal(1,"timeout at %h",addr);
  end
endmodule
