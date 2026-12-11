// wm_exp.sv - e^-q for q in 0..0.25
// 17-entry table on q[12:8], linear correction with q[7:0].

`include "rtl/wm_defs.svh"

module wm_exp (
	input  logic [`WM_EXP_W-1:0] q,          // q_k scaled by 2^14: 0..4096 = 0..0.25
	output logic [`WM_EXP_W-1:0] exp_value   // e^-q_k, unsigned Q1.12 (4096 = 1.0)
);

	// round(4096 * e^(-idx/64))
	function automatic logic [`WM_EXP_W-1:0] exp_table (
		input logic [4:0] idx
	);
		case (idx)
			5'd0:    exp_table = 13'd4096;
			5'd1:    exp_table = 13'd4032;
			5'd2:    exp_table = 13'd3970;
			5'd3:    exp_table = 13'd3908;
			5'd4:    exp_table = 13'd3848;
			5'd5:    exp_table = 13'd3788;
			5'd6:    exp_table = 13'd3729;
			5'd7:    exp_table = 13'd3672;
			5'd8:    exp_table = 13'd3615;
			5'd9:    exp_table = 13'd3559;
			5'd10:   exp_table = 13'd3503;
			5'd11:   exp_table = 13'd3449;
			5'd12:   exp_table = 13'd3396;
			5'd13:   exp_table = 13'd3343;
			5'd14:   exp_table = 13'd3291;
			5'd15:   exp_table = 13'd3240;
			default: exp_table = 13'd3190;   // idx 16: q = 0.25
		endcase
	endfunction

	localparam int EXP_W = `WM_EXP_W;

	logic [`WM_EXP_W-1:0] base;         // e^-qh
	logic [20:0]          corr_full;    // base * ql, rounding bit added
	logic [`WM_EXP_W-1:0] corr;         // base * ql, same scale as base

	assign base      = exp_table(q[12:8]);
	assign corr_full = base * q[7:0] + 21'd8192;
	assign corr      = EXP_W'(corr_full[20:14]);
	assign exp_value = base - corr;

endmodule
