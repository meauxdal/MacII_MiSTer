`timescale 1ns/1ps

// Fetch the next Toby line into the hidden half of a dual-clock RAM.
// Request parameters stay stable until the completion toggle comes back.
// After a miss, keep the displayed bank and blank the missed line.
module tfb_scan (
  input             clk_mem, clk_pix, reset_n,
  input             line_start, line_end,
  input      [16:0] line_addr,
  input       [7:0] line_words,         // 20, 40, 80 or 160
  input       [7:0] col,
  output reg [31:0] pix_word,
  output reg        line_valid,

  output            sc_req,
  output            sc_urgent,
  output     [16:2] sc_offset,
  input             sc_take,
  input             sc_valid,
  input      [31:0] sc_data
);
  (* ramstyle = "M10K, no_rw_check" *) reg [31:0] line_ram [0:511];
  reg        display_bank, requested, request_toggle, done_toggle;
  reg [17:0] request_addr;              // bank and longword
  reg  [7:0] request_words;
  reg  [1:0] done_sync;
  wire       complete = done_sync[1] == request_toggle;
  always @(posedge clk_pix or negedge reset_n) begin
    if (!reset_n) begin
      display_bank <= 0; line_valid <= 0; requested <= 0;
      request_toggle <= 0; request_addr <= 0; request_words <= 0; done_sync <= 0;
    end else begin
      done_sync <= {done_sync[0], done_toggle};
      if (line_start && complete) begin
        request_addr <= {~display_bank, line_addr};
        request_words <= line_words;
        request_toggle <= ~request_toggle;
        requested <= 1;
      end
      if (line_end) begin
        requested <= 0;
        line_valid <= requested && complete;
        if (requested && complete) display_bank <= ~display_bank;
      end
    end
  end
  always @(posedge clk_pix) pix_word <= line_ram[{display_bank, col}];

  reg  [2:0] req_sync;
  reg        fetching, burst_busy, urgent;
  reg        write_bank;
  reg [16:2] burst_addr;
  reg  [1:0] prefix_words, beat;
  reg  [7:0] words;
  reg  [5:0] burst, bursts;
  reg [10:0] elapsed;
  wire [7:0] word_index = {burst, beat} - {6'd0, prefix_words};
  wire [8:0] rounded_words = {1'b0, request_words} + {7'd0, request_addr[1:0]} + 9'd3;
  assign sc_offset = burst_addr;
  assign sc_req = fetching && !burst_busy;
  // A line has about 2685 memory clocks. Reserve the last 935 for up to
  // 41 bursts at 16 clocks each, CPU grants, refresh and CDC.
  assign sc_urgent = urgent;

  always @(posedge clk_mem) begin
    if (sc_valid && burst_busy && word_index < words)
      line_ram[{write_bank, word_index}] <= sc_data;
  end

  always @(posedge clk_mem or negedge reset_n) begin
    if (!reset_n) begin
      req_sync <= 0; fetching <= 0; burst_busy <= 0; urgent <= 0; done_toggle <= 0;
      burst_addr <= 0; prefix_words <= 0; words <= 0; write_bank <= 0;
      elapsed <= 0; beat <= 0; burst <= 0; bursts <= 0;
    end else begin
      req_sync <= {req_sync[1:0], request_toggle};
      if (!fetching && req_sync[2] != done_toggle) begin
        {write_bank, burst_addr, prefix_words} <= request_addr;
        words <= request_words;
        bursts <= rounded_words[7:2];
        elapsed <= 0;
        burst <= 0;
        fetching <= 1;
      end
      if (fetching && elapsed != 11'h7FF) elapsed <= elapsed + 1'b1;
      if (fetching && elapsed == 11'd1749) urgent <= 1;
      if (sc_take) begin burst_busy <= 1; beat <= 0; end
      if (sc_valid && burst_busy) begin
        beat <= beat + 1'b1;
        if (beat == 2'd3) begin
          burst_busy <= 0;
          burst <= burst + 1'b1;
          burst_addr <= burst_addr + 1'b1;
          if (burst + 6'd1 == bursts) begin
            fetching <= 0;
            urgent <= 0;
            done_toggle <= req_sync[2];
          end
        end
      end
    end
  end
endmodule
