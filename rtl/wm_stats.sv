// wm_stats.sv - Block statistics for Algorithm 2
// S = sum(I), D = sum|I - 128|, G = sum(max(gh, gv)) over one 8x8 block.
// Pixels must arrive in raster order inside the block.

`include "rtl/wm_defs.svh"

module wm_stats (
	input  logic                 clk,          // System clock
	input  logic                 rst_n,        // Asynchronous active-low reset
	input  logic                 clear,        // Start a new block
	input  logic                 pixel_valid,  // host_pixel is the next pixel of the block
	input  logic [7:0]           host_pixel,   // Host pixel I
	output logic [`WM_SUM_W-1:0] S,            // Sum of I over the block, 0..16320
	output logic [`WM_SUM_W-1:0] D,            // Sum of |I - 128|, 0..8192
	output logic [`WM_SUM_W-1:0] G,            // Sum of max(gh, gv), 0..16065
	output logic                 stats_valid   // All 64 pixels are in S, D and G
);

	localparam int SUM_W = `WM_SUM_W;

	// Absolute difference of two pixels
	function automatic logic [7:0] abs_diff (
		input logic [7:0] a,
		input logic [7:0] b
	);
		abs_diff = (a >= b) ? (a - b) : (b - a);
	endfunction

	logic [7:0] line_q [0:7];

	logic [6:0] count_q;

	logic [2:0] x;
	logic [2:0] y;
	logic [7:0] dev;      // |I - 128|
	logic [7:0] gh;       // Horizontal difference
	logic [7:0] gv;       // Vertical difference
	logic [7:0] grad;     // max(gh, gv)

	assign x           = count_q[2:0];
	assign y           = count_q[5:3];
	assign stats_valid = count_q[6];

	assign dev  = abs_diff(host_pixel, 8'd128);
	assign gh   = (x != 3'd0) ? abs_diff(host_pixel, line_q[0]) : 8'd0;
	assign gv   = (y != 3'd0) ? abs_diff(host_pixel, line_q[7]) : 8'd0;
	assign grad = (gh > gv) ? gh : gv;

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			S       <= '0;
			D       <= '0;
			G       <= '0;
			count_q <= '0;

			for (int i = 0; i < 8; i++)
				line_q[i] <= 8'd0;

		end else if (clear) begin
			S       <= '0;
			D       <= '0;
			G       <= '0;
			count_q <= '0;

		end else if (pixel_valid && !stats_valid) begin
			S       <= S + SUM_W'(host_pixel);
			D       <= D + SUM_W'(dev);
			G       <= G + SUM_W'(grad);
			count_q <= count_q + 7'd1;

			line_q[0] <= host_pixel;
			for (int i = 1; i < 8; i++)
				line_q[i] <= line_q[i-1];
		end
	end

endmodule
