`timescale 1ns/1ps

// Use the db0 SDRAM model with the same pin delays as sim/sdram.
module tb_toby;
  localparam [22:0] BASE = 23'h500000;
  reg clk_mem = 0, clk_sys = 0, clk_pix = 0, phi = 0, reset_n = 0;
  always #5.319 clk_mem = ~clk_mem;
  always #15.957 clk_sys = ~clk_sys;
  always #16.534 clk_pix = ~clk_pix;
  always @(posedge clk_sys) phi <= ~phi;
  reg clk_sdc = 0, clk_capa = 0, clk_capb = 0;
  always @(clk_mem) begin
    clk_sdc <= #1.064 clk_mem;
    clk_capa <= #10.372 clk_mem;
    clk_capb <= #8.377 clk_mem;
  end

  reg cpu_start = 0, cpu_req = 0, cpu_we = 0, dk_req = 0, dk_we = 0;
  reg [31:0] cpu_wdata = 0;
  // Exercise data arriving after the address sample but before the
  // next clk_sys edge (21.3 ns and 31.9 ns respectively).
  wire [31:0] #24 late_wdata = cpu_wdata;
  reg [15:0] dk_wdata = 0;
  wire [31:0] cpu_rdata, vr_wdata, vr_rdata, sc_data;
  wire [15:0] dk_rdata;
  wire cpu_ack, dk_ack, vr_req, vr_we, vr_ack, ready;
  wire sc_req, sc_urgent, sc_take, sc_valid;
  wire [16:0] vr_offset;
  wire [16:2] sc_offset;
  wire [3:0] vr_be;
  wire sd_clk, sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n;
  wire [12:0] sd_addr;
  wire [1:0] sd_ba;
  wire [15:0] sd_dq;
  se30_sdram #(.TR_READS_LOG2(5), .SCANOUT(1)) dut (
    .clk(clk_mem), .clk_sys(clk_sys), .clk_sdc(clk_sdc), .clk_capa(clk_capa), .clk_capb(clk_capb), .phi(phi), .reset_n(reset_n),
    .ready(ready),
    .cpu_start(cpu_start), .cpu_req(cpu_req), .cpu_we(cpu_we), .cpu_addr(25'h100),
    .cpu_be(4'hF), .cpu_wdata(late_wdata), .cpu_rdata(cpu_rdata), .cpu_ack(cpu_ack),
    .dk_req(dk_req), .dk_we(dk_we), .dk_addr(24'h480000),
    .dk_wdata(dk_wdata), .dk_rdata(dk_rdata), .dk_ack(dk_ack),
    .vr_req(vr_req), .vr_we(vr_we), .vr_addr({BASE[22:17], vr_offset}), .vr_be(vr_be),
    .vr_wdata(vr_wdata), .vr_rdata(vr_rdata), .vr_ack(vr_ack),
    .sc_req(sc_req), .sc_urgent(sc_urgent), .sc_addr({BASE[22:17], sc_offset}),
    .sc_take(sc_take), .sc_valid(sc_valid), .sc_data(sc_data),
    .dl_req(1'b0), .dl_addr(24'd0), .dl_data(16'd0),
    .raw_req(1'b0), .raw_ctl(64'd0), .raw_addr(24'd0), .raw_chip(1'b0), .dbg_dqm_force(1'b0),
    .sd_clk(sd_clk), .sd_cke(sd_cke), .sd_cs_n(sd_cs_n), .sd_ras_n(sd_ras_n),
    .sd_cas_n(sd_cas_n), .sd_we_n(sd_we_n), .sd_addr(sd_addr), .sd_ba(sd_ba), .sd_dq(sd_dq)
  );

  wire chip_clk, cke, cs_n, ras_n, cas_n, we_n, oe;
  wire [12:0] chip_addr;
  wire [1:0] bank;
  wire [15:0] dq_chip, dq_out;
  assign #4 chip_clk = sd_clk;
  assign #4 {cke, cs_n, ras_n, cas_n, we_n, chip_addr, bank} =
            {sd_cke, sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n, sd_addr, sd_ba};
  assign #4 oe = dut.dq_oe;
  assign #4 dq_out = dut.dq_out;
  assign dq_chip = oe ? dq_out : 16'hzzzz;
  assign #2 sd_dq = dut.dq_oe ? 16'hzzzz : dq_chip;
  sdram_model #(.COL_BITS(9)) chip (
    .clk(chip_clk), .cke(cke), .cs_n(cs_n), .ras_n(ras_n), .cas_n(cas_n), .we_n(we_n),
    .addr(chip_addr), .ba(bank), .dqm(chip_addr[12:11]), .dq(dq_chip)
  );
  always @(oe or chip.dq_drv)
    if (oe === 1'b1 && chip.dq_drv !== 16'hzzzz) $fatal(1, "SDRAM data drivers overlapped");

  reg sel = 0, rw = 0, rom_we = 0;
  reg [19:0] addr = 0;
  reg [3:0] be = 0;
  reg [31:0] wdata = 0;
  wire [31:0] rdata;
  wire [23:0] rgb;
  wire ack, irq_n, hblank, vblank;
  nubus_tfb #(.SDRAM_VRAM(1)) card (
    .clk(clk_sys), .reset_n(reset_n), .nb_tick(1'b1),
    .sel(sel), .rw(rw), .addr(addr), .be(be), .wdata(wdata), .rdata(rdata), .ack(ack), .irq_n(irq_n),
    .rom_we(rom_we), .rom_waddr(12'h000), .rom_wdata(8'h1E),
    .up_req(vr_req), .up_we(vr_we), .up_addr(vr_offset), .up_be(vr_be), .up_wdata(vr_wdata),
    .up_rdata(vr_rdata), .up_ack(vr_ack),
    .clk_mem(clk_mem), .scan_reset_n(reset_n), .sc_req(sc_req), .sc_urgent(sc_urgent),
    .sc_offset(sc_offset), .sc_take(sc_take), .sc_valid(sc_valid), .sc_data(sc_data),
    .clk_pix(clk_pix), .r(rgb[23:16]), .g(rgb[15:8]), .b(rgb[7:0]), .hblank(hblank), .vblank(vblank)
  );

  task card_cycle(input is_read, input [19:0] a, input [3:0] lanes,
                  input [31:0] data, output [31:0] result);
    integer clocks;
    begin
      @(negedge clk_sys); rw = is_read; addr = a; be = lanes; wdata = data;
      @(negedge clk_sys); sel = 1; clocks = 0;
      while (!ack && clocks < 780) begin @(negedge clk_sys); clocks = clocks + 1; end
      if (!ack) begin
        $display("scan burst %d/%d beat %d, request words %d, depth %d",
                 card.g_sdram_scan.scan.burst, card.g_sdram_scan.scan.bursts, card.g_sdram_scan.scan.beat,
                 card.g_sdram_scan.scan.request_words, card.depth_p);
        $fatal(1, "Toby access to %h timed out: state=%d vr_req=%b vr_ack=%b sampled=%b got=%b ticks=%d scan=%b",
               a, dut.state, vr_req, vr_ack, dut.vr_req_q, card.up_got, card.tk, sc_urgent);
      end
      result = rdata;
      sel = 0;
    end
  endtask

  reg traffic = 0;
  integer cpu_ops = 0, cpu_late = 0, cpu_worst = 0, disk_ops = 0;
  integer urgent_bursts = 0;
  always @(posedge clk_mem) if (sc_take && sc_urgent) urgent_bursts = urgent_bursts + 1;
  initial forever begin : cpu_stream
    integer clocks;
    wait (traffic);
    @(posedge clk_sys); while (phi) @(posedge clk_sys);
    #1 cpu_we = !cpu_we; cpu_start = 1;
    if (cpu_we) cpu_wdata = cpu_wdata + 32'h12345678;
    @(posedge clk_sys); #1 cpu_start = 0; cpu_req = 1;
    clocks = 1;
    do begin @(posedge clk_sys); clocks = clocks + 1; end
    while (phi || clocks < 4 || !cpu_ack);
    if (!cpu_we && cpu_rdata !== cpu_wdata) $fatal(1, "CPU read got %h expected %h", cpu_rdata, cpu_wdata);
    cpu_ops = cpu_ops + 1;
    if (clocks > 4) cpu_late = cpu_late + 1;
    if (clocks > cpu_worst) cpu_worst = clocks;
    #1 cpu_req = 0;
    repeat (3) @(posedge clk_sys);
  end
  initial forever begin
    wait (traffic);
    @(negedge clk_sys); dk_we = !dk_we; dk_req = 1;
    if (dk_we) dk_wdata = dk_wdata + 16'h4321;
    @(negedge clk_sys); while (!dk_ack) @(negedge clk_sys);
    if (!dk_we && dk_rdata !== dk_wdata) $fatal(1, "disk read got %h expected %h", dk_rdata, dk_wdata);
    disk_ops = disk_ops + 1;
    dk_req = 0;
    while (dk_ack) @(negedge clk_sys);
  end

  function [31:0] pattern(input integer word_addr);
    pattern = (32'h9E3779B1 * word_addr) ^ 32'hC3A65A81;
  endfunction
  integer depth, row, word_col, x, first_word, stride, pixels = 0, urgent_before;
  reg [31:0] result, expected_word;
  reg [7:0] shifted, index;
  reg [23:0] expected_rgb;
  localparam [15:0] PAGE = 16'h20FD; // unaligned, crossing a physical SDRAM row
  localparam LINES = 12;
  initial begin
    #120 reset_n = 1;
    wait (ready);
    @(negedge clk_sys); rom_we = 1;
    @(negedge clk_sys); rom_we = 0;
    card_cycle(1, 20'hFFFFC, 4'h8, 0, result);
    if (result !== 32'hE1000000) $fatal(1, "declaration ROM %h", result);
    card_cycle(0, 20'hA0000, 4'h8, 0, result);
    @(negedge clk_pix); card.hc = 10'd860; card.vc = 10'd479;
    wait (!irq_n);
    card_cycle(1, 20'hD0000, 4'h1, 0, result);
    if (result !== 1) $fatal(1, "VBL status %h", result);
    card_cycle(0, 20'hA0004, 4'h8, 0, result);
    if (!irq_n) $fatal(1, "VBL interrupt did not clear");

    // Test both ends of the aperture through the card and real SDRAM port.
    for (word_col = 0; word_col <= 1; word_col = word_col + 1) begin
      card_cycle(0, word_col == 0 ? 20'h00000 : 20'h7FFFC, 4'hF, 32'h11223344, result);
      card_cycle(0, word_col == 0 ? 20'h00001 : 20'h7FFFD, 4'b0101, 32'hAABBCCDD, result);
      card_cycle(1, word_col == 0 ? 20'h00000 : 20'h7FFFC, 4'hF, 0, result);
      if (result !== 32'h11BB33DD) $fatal(1, "VRAM lane readback %h", result);
    end
    // Preload a distinct palette. Existing NuBus tests exercise DAC programming.
    for (x = 0; x < 256; x = x + 1) card.clut[x] = {x[7:0], ~x[7:0], x[7:0] ^ 8'h5A};
    card_cycle(0, 20'h80008, 4'h8, {~PAGE[15:8], 24'd0}, result);
    card_cycle(0, 20'h8000C, 4'h8, {~PAGE[7:0], 24'd0}, result);
    traffic = 1;
    for (depth = 0; depth < 4; depth = depth + 1) begin
      stride = 32 << depth;
      for (row = 0; row < LINES; row = row + 1) begin
        first_word = int'(PAGE) + row * stride;
        for (word_col = 0; word_col < (20 << depth); word_col = word_col + 1) begin
          expected_word = pattern(first_word + word_col);
          chip.mem[(BASE + first_word + word_col) * 2] = expected_word[31:16];
          chip.mem[(BASE + first_word + word_col) * 2 + 1] = expected_word[15:0];
        end
      end
      card_cycle(0, 20'h8003C, 4'h8, {2'b11, ~depth[1:0], 28'hFFFFFFF}, result);
      // Skip undisplayed test lines and the vertical blanking interval.
      @(negedge clk_pix); card.hc = 0; card.vc = 524;
      urgent_before = urgent_bursts;
      for (row = 0; row < LINES; row = row + 1) begin
        wait (card.vc == row && card.hc == 0);
        @(negedge clk_pix);
        if (card.line_valid !== 1'b1) $fatal(1, "depth %0d line %0d missed its deadline", depth, row);
        repeat (3) @(negedge clk_pix); // pixel 0 has passed the RGB pipeline
        for (x = 0; x < 640; x = x + 1) begin
          expected_word = pattern(int'(PAGE) + row * stride + (x >> (5 - depth)));
          // Pick the pixel bits by position, then put them at the top of the CLUT index.
          shifted = (expected_word << ((x << depth) & 31)) >> 24;
          index = ~shifted & (8'hFF << (8 - (1 << depth)));
          expected_rgb = {index, ~index, index ^ 8'h5A};
          if (rgb !== expected_rgb || hblank || vblank)
            $fatal(1, "depth %0d pixel (%0d,%0d): got %h expected %h", depth, x, row, rgb, expected_rgb);
          pixels = pixels + 1;
          @(negedge clk_pix);
        end
      end
      @(negedge clk_pix);
      // Let the fetch for the pending (unchecked) line return before moving video counters.
      wait (card.hc == 10'd854);
      $display("PASS %0d bpp: %0d lines, %0d priority bursts", 1 << depth, LINES, urgent_bursts - urgent_before);
    end
    if (chip.errors != 0 || chip.max_ref_gap > 7812.5 || chip.refreshes < 5)
      $fatal(1, "chip errors %0d refreshes %0d max gap %0.1f ns", chip.errors, chip.refreshes, chip.max_ref_gap);
    if (urgent_bursts == 0 || cpu_ops < 200 || disk_ops < 200)
      $fatal(1, "insufficient contention coverage");
    if (cpu_worst > 60)
      $fatal(1, "CPU waited %0d C16M during scanout", cpu_worst / 2);
    $display("PASS %0d pixels, CPU %0d cycles (%0d delayed, worst %0d C16M), disk %0d words, refresh gap %0.1f ns",
             pixels, cpu_ops, cpu_late, cpu_worst / 2, disk_ops, chip.max_ref_gap);
    $finish;
  end
  initial #2500000 $fatal(1, "Toby bench timeout");
endmodule
