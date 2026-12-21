`timescale 1ns/1ps
module tb_asc;
  reg clk = 0, reset_n = 0, strobe = 0, rw = 1;
  reg [11:0] addr = 0;
  reg [7:0] wdata = 0;
  wire [7:0] rdata;
  wire irq_n;
  wire [31:0] dbg;
  wire signed [15:0] left, right;
  always #5 clk = !clk;
  se30_asc dut(.clk(clk), .reset_n(reset_n), .c16_en(1'b1), .sel(1'b1),
    .strobe(strobe), .rw(rw), .addr(addr), .wdata(wdata), .rdata(rdata),
    .irq_n(irq_n), .dbg(dbg), .audio_l(left), .audio_r(right));

  task automatic put(input [11:0] a, input [7:0] data);
    addr = a; wdata = data; rw = 0; strobe = 1;
    @(negedge clk);
    strobe = 0; rw = 1;
  endtask

  // Inspect the bus before the read strobe acknowledges the events.
  task automatic check_status(input [7:0] expected);
    addr = 12'h804;
    #1;
    if (rdata !== expected || irq_n !== (expected == 0))
      $fatal(1, "status %h irq_n %b, expected status %h", rdata, irq_n, expected);
  endtask

  task automatic check_depth(input [10:0] depth);
    if (dbg[25:4] !== {depth, depth})
      $fatal(1, "expected %d samples per FIFO, got %d/%d", depth, dbg[25:15], dbg[14:4]);
  endtask

  initial begin
    repeat (2) @(negedge clk);
    reset_n = 1;
    put('h801, 1);
    put('h802, 2); // stereo
    put('h806, 'he0);
    put('h000, 0);
    put('h400, 0);
    put('h803, 'h80); // end of sound test, no intervening status read
    check_depth(0);
    check_status(0);

    // One sample plays during the 1030 writes at one byte per C16M.
    repeat (515) begin
      put('h000, 'h81);
      put('h400, 'h7f);
    end
    if (left !== 252 || right !== -252) $fatal(1, "first stereo sample %d/%d", left, right);
    check_depth(514);
    repeat (704) @(negedge clk);
    check_depth(513);
    check_status(0);
    repeat (704) @(negedge clk);
    check_depth(512);
    check_status(5);
    put('h000, 'h81);
    put('h400, 'h7f);
    check_status(5);
    strobe = 1;
    @(negedge clk);
    strobe = 0;
    check_status(0);
    $display("PASS ASC clear, stereo playback, half-empty threshold, refill and acknowledgement");
    $finish;
  end
endmodule
