// wm_cfg_regs.sv - Configuration registers
// Visible Watermarking Processor
//
// Validates incoming configuration combinationally
// and stores configuration when capture is asserted.

module wm_cfg_regs (
	input  logic        clk,            // System clock
	input  logic        rst_n,          // Asynchronous active-low reset
	input  logic        capture,        // Capture configuration

	// Configuration inputs
	input  logic        mode,           // Algorithm selection
	input  logic [5:0]  blk_w,          // Image width in blocks
	input  logic [5:0]  blk_h,          // Image height in blocks
	input  logic [7:0]  alpha_i,        // Algorithm 1 strength
	input  logic [7:0]  alpha_min,      // Minimum alpha
	input  logic [7:0]  alpha_max,      // Maximum alpha
	input  logic [7:0]  beta_min,       // Minimum beta
	input  logic [7:0]  beta_max,       // Maximum beta
	input  logic [7:0]  edge_thr,       // Edge threshold

	// Latched configuration
	output logic        cfg_mode,       // Latched algorithm selection
	output logic [5:0]  cfg_blk_w,      // Latched image width
	output logic [5:0]  cfg_blk_h,      // Latched image height
	output logic [7:0]  cfg_alpha_i,    // Latched Algorithm 1 strength
	output logic [7:0]  cfg_alpha_min,  // Latched minimum alpha
	output logic [7:0]  cfg_alpha_max,  // Latched maximum alpha
	output logic [7:0]  cfg_beta_min,   // Latched minimum beta
	output logic [7:0]  cfg_beta_max,   // Latched maximum beta
	output logic [7:0]  cfg_edge_thr,   // Latched edge threshold
	output logic        cfg_valid       // Incoming configuration is legal
);

	// =========================================
	// Combinational configuration validation
	// =========================================

	assign cfg_valid = (blk_w >= 6'd1 && blk_w <= 6'd32) &&
					   (blk_h >= 6'd1 && blk_h <= 6'd32) &&
					   (alpha_min <= alpha_max) &&
					   (beta_min <= beta_max);

	// =========================================
	// Sequential configuration registers
	// =========================================

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			cfg_mode      <= 1'b0;
			cfg_blk_w     <= 6'd0;
			cfg_blk_h     <= 6'd0;
			cfg_alpha_i   <= 8'd0;
			cfg_alpha_min <= 8'd0;
			cfg_alpha_max <= 8'd0;
			cfg_beta_min  <= 8'd0;
			cfg_beta_max  <= 8'd0;
			cfg_edge_thr  <= 8'd0;

		end else if (capture) begin
			cfg_mode      <= mode;
			cfg_blk_w     <= blk_w;
			cfg_blk_h     <= blk_h;
			cfg_alpha_i   <= alpha_i;
			cfg_alpha_min <= alpha_min;
			cfg_alpha_max <= alpha_max;
			cfg_beta_min  <= beta_min;
			cfg_beta_max  <= beta_max;
			cfg_edge_thr  <= edge_thr;
		end
	end

endmodule