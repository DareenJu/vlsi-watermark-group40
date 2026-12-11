// wm_pixel_datapath.sv - Pixel datapath, 3 pipeline stages
// WM_SHARE = 1: both algorithms use the same two multipliers.
// WM_SHARE = 0: each algorithm has its own.

`include "rtl/wm_defs.svh"

module wm_pixel_datapath (
	input  logic                 clk,            // System clock
	input  logic                 rst_n,          // Asynchronous active-low reset

	input  logic                 mode,           // 0 = Algorithm 1, 1 = Algorithm 2 (latched)
	input  logic                 pixel_valid,    // host_pixel and wm_pixel are valid
	input  logic [7:0]           host_pixel,     // Host pixel I
	input  logic [7:0]           wm_pixel,       // Watermark pixel W

	input  logic [7:0]           alpha_i,        // Algorithm 1 strength, Q0.8 (latched)
	input  logic [`WM_F_W-1:0]   f_value,        // f(I) of host_pixel, unsigned Q3.9
	input  logic [`WM_FAC_W-1:0] alpha_k,        // Algorithm 2 scaling factor, Q0.12
	input  logic [`WM_FAC_W-1:0] beta_k,         // Algorithm 2 embedding factor, Q0.12

	output logic [7:0]           result_pixel,   // Watermarked pixel IW
	output logic                 result_valid    // result_pixel is valid
);

	// Clamp a value to the 8-bit pixel range
	function automatic logic [7:0] saturate (
		input logic [12:0] value
	);
		saturate = (value > 13'd255) ? 8'd255 : value[7:0];
	endfunction

	// Valid bits of stage 1 and stage 2
	logic s1_valid;
	logic s2_valid;

	// Stage 3 result before the output register
	logic [12:0] pixel_value;

	// Valid pipeline and output register

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			s1_valid     <= 1'b0;
			s2_valid     <= 1'b0;
			result_valid <= 1'b0;
			result_pixel <= 8'd0;
		end else begin
			s1_valid     <= pixel_valid;
			s2_valid     <= s1_valid;
			result_valid <= s2_valid;

			if (s2_valid)
				result_pixel <= saturate(pixel_value);
		end
	end

	// Multipliers

	generate
		if (`WM_SHARE) begin : g_shared

			// One pair of multipliers for both algorithms

			logic [11:0] m1_a;         // alpha_i or beta_k
			logic [19:0] m1_p;         // M1 product
			logic [15:0] m2_x;
			logic [11:0] m2_y;
			logic [27:0] m2_p;         // M2 product

			logic [19:0] s1_m1;        // Stage 1: M1 product
			logic [7:0]  s1_host;      // Stage 1: I
			logic [11:0] s1_f;         // Stage 1: f(I)

			logic [27:0] s2_m2;        // Stage 2: M2 product
			logic [19:0] s2_carry;

			logic [28:0] addend;       // Term added to M2 in stage 3
			logic [28:0] rounding;     // Half of the last kept bit
			logic [28:0] total;        // M2 + addend + rounding

			assign m1_a = mode ? beta_k : {4'b0, alpha_i};
			assign m1_p = {8'b0, m1_a} * {12'b0, wm_pixel};

			assign m2_x = mode ? {8'b0, s1_host} : s1_m1[15:0];
			assign m2_y = mode ? alpha_k : s1_f;
			assign m2_p = {12'b0, m2_x} * {16'b0, m2_y};

			assign addend   = mode ? {9'b0, s2_carry}
			                       : {4'b0, s2_carry[7:0], 17'b0};
			assign rounding = mode ? 29'd2048 : 29'd65536;
			assign total    = {1'b0, s2_m2} + addend + rounding;

			assign pixel_value = mode ? total[24:12] : {1'b0, total[28:17]};

			always_ff @(posedge clk or negedge rst_n) begin
				if (!rst_n) begin
					s1_m1    <= '0;
					s1_host  <= '0;
					s1_f     <= '0;
					s2_m2    <= '0;
					s2_carry <= '0;
				end else begin
					if (pixel_valid) begin
						s1_m1   <= m1_p;
						s1_host <= host_pixel;
						s1_f    <= f_value;
					end

					if (s1_valid) begin
						s2_m2    <= m2_p;
						s2_carry <= mode ? s1_m1 : {12'b0, s1_host};
					end
				end
			end

		end else begin : g_separate

			// Algorithm 1: its own two multipliers

			logic [15:0] a1_s1_prod;   // Stage 1: alpha_i * W
			logic [7:0]  a1_s1_host;   // Stage 1: I
			logic [11:0] a1_s1_f;      // Stage 1: f(I)
			logic [27:0] a1_s2_prod;   // Stage 2: alpha_i * W * f(I)
			logic [7:0]  a1_s2_host;   // Stage 2: I
			logic [28:0] a1_total;

			assign a1_total = {1'b0, a1_s2_prod} + {4'b0, a1_s2_host, 17'b0} + 29'd65536;

			// Algorithm 2: its own two multipliers

			logic [19:0] a2_s1_host;   // Stage 1: alpha_k * I
			logic [19:0] a2_s1_wm;     // Stage 1: beta_k * W
			logic [20:0] a2_s2_sum;

			assign pixel_value = mode ? {4'b0, a2_s2_sum[20:12]}
			                          : {1'b0, a1_total[28:17]};

			always_ff @(posedge clk or negedge rst_n) begin
				if (!rst_n) begin
					a1_s1_prod <= '0;
					a1_s1_host <= '0;
					a1_s1_f    <= '0;
					a1_s2_prod <= '0;
					a1_s2_host <= '0;
					a2_s1_host <= '0;
					a2_s1_wm   <= '0;
					a2_s2_sum  <= '0;
				end else begin
					if (pixel_valid && !mode) begin
						a1_s1_prod <= {8'b0, alpha_i} * {8'b0, wm_pixel};
						a1_s1_host <= host_pixel;
						a1_s1_f    <= f_value;
					end

					if (s1_valid && !mode) begin
						a1_s2_prod <= {12'b0, a1_s1_prod} * {16'b0, a1_s1_f};
						a1_s2_host <= a1_s1_host;
					end

					if (pixel_valid && mode) begin
						a2_s1_host <= {8'b0, alpha_k} * {12'b0, host_pixel};
						a2_s1_wm   <= {8'b0, beta_k} * {12'b0, wm_pixel};
					end

					if (s1_valid && mode)
						a2_s2_sum <= {1'b0, a2_s1_host} + {1'b0, a2_s1_wm} + 21'd2048;
				end
			end

		end
	endgenerate

endmodule
