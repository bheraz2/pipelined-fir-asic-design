// =============================================================================
// fir4.sv — 4-tap symmetric FIR low-pass filter (Verilog-2001)
//
// Coefficients: [1, 3, 3, 1] / 8
// y[n] = ( x[n] + x[n-3] + 3*(x[n-1] + x[n-2]) ) / 8
//
// Each pipeline stage is a registered sub-module with EXACT minimum
// bit-widths — no redundant sign-extension bits that Genus could
// optimize away (causing LEC key-point count mismatches).
//
// Width analysis (exact minimums — verified against Genus range analysis):
//   x: signed 8-bit  (-128..+127)
//   sum_a = x+x:     signed 9-bit  (-256..+254)    ← fits [-256,+255]
//   sum_b = x+x:     signed 9-bit  (-256..+254)    ← fits [-256,+255]
//   prod_b = 3*sb:   signed 11-bit (-768..+762)    ← fits [-1024,+1023]
//   total = sa+pb:   signed 11-bit (-1024..+1016)  ← fits [-1024,+1023]
//   norm = tot>>>3:  signed 8-bit  (-128..+127)
//   y: signed 11-bit (norm sign-extended at top level)
//
// Pipeline: 3 stages.  Latency: 3 clocks.  Target: 300 MHz.
// =============================================================================


// ─── Stage 1: two pre-adds, exact 9-bit output ─────────────────────────────
module fir4_stage1 (
    input  wire        clk,
    input  wire        rst_b,
    input  wire        valid_in,
    input  wire [7:0]  x0, x1, x2, x3,   // unsigned ports (sign in MSB)
    output reg  [8:0]  sum_a,             // exact: max ±256 fits [8:0]
    output reg  [8:0]  sum_b,
    output reg         valid_out
);
    // Sign-extend 8→9 explicitly (1 bit, not 2)
    wire [8:0] e0 = {x0[7], x0};
    wire [8:0] e1 = {x1[7], x1};
    wire [8:0] e2 = {x2[7], x2};
    wire [8:0] e3 = {x3[7], x3};

    wire [8:0] sa = e0 + e3;
    wire [8:0] sb = e1 + e2;

    always @(posedge clk or negedge rst_b) begin
        if (!rst_b) begin
            sum_a     <= 9'd0;
            sum_b     <= 9'd0;
            valid_out <= 1'b0;
        end else begin
            valid_out <= valid_in;
            sum_a     <= sa;
            sum_b     <= sb;
        end
    end
endmodule


// ─── Stage 2: multiply sum_b by 3 (exact 11-bit), pass sum_a (9-bit) ──────
module fir4_stage2 (
    input  wire        clk,
    input  wire        rst_b,
    input  wire        valid_in,
    input  wire [8:0]  sum_a_in,
    input  wire [8:0]  sum_b_in,
    output reg  [8:0]  sum_a_out,         // passthrough, stays 9-bit
    output reg  [10:0] prod_b_out,        // exact: max ±768 fits [10:0]
    output reg         valid_out
);
    // Sign-extend sum_b from 9→11 for the multiply
    wire [10:0] sb_wide = {{2{sum_b_in[8]}}, sum_b_in};
    wire [10:0] sb_x2   = {sb_wide[9:0], 1'b0};   // <<1 (explicit)
    wire [10:0] pb      = sb_wide + sb_x2;          // sum_b * 3

    always @(posedge clk or negedge rst_b) begin
        if (!rst_b) begin
            sum_a_out  <= 9'd0;
            prod_b_out <= 11'd0;
            valid_out  <= 1'b0;
        end else begin
            valid_out  <= valid_in;
            sum_a_out  <= sum_a_in;
            prod_b_out <= pb;
        end
    end
endmodule


// ─── Stage 3: final add + right-shift, exact 8-bit output ──────────────────
module fir4_stage3 (
    input  wire        clk,
    input  wire        rst_b,
    input  wire        valid_in,
    input  wire [8:0]  sum_a_in,          // 9-bit
    input  wire [10:0] prod_b_in,         // 11-bit
    output reg  [7:0]  result,            // exact: max ±127 fits [7:0]
    output reg         valid_out
);
    // Sign-extend sum_a from 9→11 for the final add
    wire [10:0] sa_wide = {{2{sum_a_in[8]}}, sum_a_in};
    wire [10:0] total   = sa_wide + prod_b_in;

    // Arithmetic right-shift by 3: total[10:3]
    // total[10] is the sign bit → correct for >>>3
    always @(posedge clk or negedge rst_b) begin
        if (!rst_b) begin
            result    <= 8'd0;
            valid_out <= 1'b0;
        end else begin
            valid_out <= valid_in;
            result    <= total[10:3];   // arithmetic right-shift by 3
        end
    end
endmodule


// ─── Top-level ──────────────────────────────────────────────────────────────
module fir4 (
    input  wire        clk,
    input  wire        rst_b,
    input  wire        valid_in,
    input  wire [7:0]  x,
    output wire        valid_out,
    output wire [10:0] y,

    input  wire        scan_en,
    input  wire        test_mode,
    input  wire        scan_in,
    output wire        scan_out
);

`ifndef DFT_INSERTION
    assign scan_out = 1'b0;
`endif

    // Delay line
    reg [7:0] x_d1, x_d2, x_d3;

    always @(posedge clk or negedge rst_b) begin
        if (!rst_b) begin
            x_d1 <= 8'd0;
            x_d2 <= 8'd0;
            x_d3 <= 8'd0;
        end else if (valid_in) begin
            x_d1 <= x;
            x_d2 <= x_d1;
            x_d3 <= x_d2;
        end
    end

    // Stage 1
    wire [8:0] s1_sum_a, s1_sum_b;
    wire       s1_valid;

    fir4_stage1 u_stage1 (
        .clk(clk), .rst_b(rst_b), .valid_in(valid_in),
        .x0(x), .x1(x_d1), .x2(x_d2), .x3(x_d3),
        .sum_a(s1_sum_a), .sum_b(s1_sum_b), .valid_out(s1_valid)
    );

    // Stage 2
    wire [8:0]  s2_sum_a;
    wire [10:0] s2_prod_b;
    wire        s2_valid;

    fir4_stage2 u_stage2 (
        .clk(clk), .rst_b(rst_b), .valid_in(s1_valid),
        .sum_a_in(s1_sum_a), .sum_b_in(s1_sum_b),
        .sum_a_out(s2_sum_a), .prod_b_out(s2_prod_b), .valid_out(s2_valid)
    );

    // Stage 3
    wire [7:0] s3_result;
    wire       s3_valid;

    fir4_stage3 u_stage3 (
        .clk(clk), .rst_b(rst_b), .valid_in(s2_valid),
        .sum_a_in(s2_sum_a), .prod_b_in(s2_prod_b),
        .result(s3_result), .valid_out(s3_valid)
    );

    // Sign-extend 8→11 for the output port (pure wiring, no flops)
    assign y         = {{3{s3_result[7]}}, s3_result};
    assign valid_out = s3_valid;

endmodule
