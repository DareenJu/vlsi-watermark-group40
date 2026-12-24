// wm_live.sv - Liveness of a run, as its own formal task (Stage B, B.3)
//
// Kept apart from wm_sva so the tool spends a whole run on this one question: does every
// accepted start end with done? Ports of wm_top only. Two modes:
//
//   default           unbounded liveness  start_ok |-> s_eventually done,
//                     under request fairness (every request is granted eventually, spec 6.3).
//   WM_LIVE_BOUNDED   bounded liveness    start_ok |-> ##[1:N] done,
//                     if every request is granted within WM_LIVE_K cycles. A safety
//                     property, so the tool can close it; a supplement to the unbounded
//                     one, not a replacement (a stall longer than K is not covered).
//
// Both modes use images of one 8 x 8 block, like the small run of wm_sva. The fairness per
// request is sound here because the design holds rd_req/wr_req until the grant, which is
// proven in the main run (p_rd_hold, p_wr_hold).

`ifndef WM_LIVE_K
	`define WM_LIVE_K 2
`endif

module wm_live (
	input logic        clk,
	input logic        rst_n,
	input logic        start,
	input logic        mode,
	input logic [5:0]  blk_w,
	input logic [5:0]  blk_h,
	input logic [7:0]  alpha_i,
	input logic [7:0]  alpha_min,
	input logic [7:0]  alpha_max,
	input logic [7:0]  beta_min,
	input logic [7:0]  beta_max,
	input logic [7:0]  edge_thr,
	input logic        busy,
	input logic        done,
	input logic        cfg_err,
	input logic        rd_req,
	input logic [15:0] rd_addr,
	input logic        rd_gnt,
	input logic        rd_valid,
	input logic [7:0]  rd_host,
	input logic [7:0]  rd_wm,
	input logic        wr_req,
	input logic [15:0] wr_addr,
	input logic [7:0]  wr_data,
	input logic        wr_gnt
);

	logic cfg_legal, start_ok;
	assign cfg_legal = (blk_w >= 6'd1) && (blk_w <= 6'd32) &&
	                   (blk_h >= 6'd1) && (blk_h <= 6'd32) &&
	                   (alpha_min <= alpha_max) && (beta_min <= beta_max);
	assign start_ok  = start && !busy && cfg_legal;

	// ------------------------------------------------------------------------------------
	// Environment
	// ------------------------------------------------------------------------------------

	// The memory returns rd_valid exactly one cycle after each accepted read (rule 4).
	a_rd_valid: assume property (@(posedge clk) disable iff (!rst_n)
		rd_valid == $past(rd_req && rd_gnt));

	// start is a one-cycle pulse.
	a_start_pulse: assume property (@(posedge clk) disable iff (!rst_n)
		start |=> !start);

	// Accepted starts use images of one 8 x 8 block (illegal starts stay free). WM_LIVE_FULL: every
	// legal size (used together with the proven lemmas, run_fpv.tcl WM_FV_HELPERS = live).
`ifndef WM_LIVE_FULL
	a_one_block: assume property (@(posedge clk) disable iff (!rst_n)
		start_ok |-> (blk_w == 6'd1 && blk_h == 6'd1));
`endif

`ifdef WM_LIVE_BOUNDED
	// ------------------------------------------------------------------------------------
	// Bounded liveness
	// ------------------------------------------------------------------------------------

	localparam int K = `WM_LIVE_K;

	// Without stalls a one-block run takes 71 cycles (alg 1) or 143 (alg 2, the shortest path
	// formal found); with the division of the factor unit (dark or bright blocks) about 155.
	// Alg 2 makes 128 reads + 64 writes per block (two read passes), alg 1 64 + 64; each can
	// wait up to K cycles: 155 + 192 * K. N = 150 + K * 192 + 16 covers it (550 for K = 2).
	localparam int N = 150 + K * 192 + 16;

	a_rd_gnt_within_k: assume property (@(posedge clk) disable iff (!rst_n)
		rd_req |-> ##[0:K] rd_gnt);
	a_wr_gnt_within_k: assume property (@(posedge clk) disable iff (!rst_n)
		wr_req |-> ##[0:K] wr_gnt);

	p_done_bounded: assert property (@(posedge clk) disable iff (!rst_n)
		start_ok |-> ##[1:N] done)
		else $error("bounded liveness: no done within N cycles of an accepted start");
`else
	// ------------------------------------------------------------------------------------
	// Unbounded liveness
	// ------------------------------------------------------------------------------------

	// Fairness per request (spec 6.3): every request is granted eventually.
	a_rd_gnt_fair: assume property (@(posedge clk) disable iff (!rst_n)
		rd_req |-> s_eventually rd_gnt);
	a_wr_gnt_fair: assume property (@(posedge clk) disable iff (!rst_n)
		wr_req |-> s_eventually wr_gnt);

	p_liveness_start_done: assert property (@(posedge clk) disable iff (!rst_n)
		start_ok |-> s_eventually done);

	// Progress milestones: a busy chip eventually moves (transfer or done).
	p_busy_progress: assert property (@(posedge clk) disable iff (!rst_n)
		(busy && !done) |-> s_eventually (done || (rd_req && rd_gnt) || (wr_req && wr_gnt)));
`endif

	// The runs this task reasons about really happen (not vacuous).
	c_read:     cover property (@(posedge clk) disable iff (!rst_n) rd_req && rd_gnt);
	c_write:    cover property (@(posedge clk) disable iff (!rst_n) wr_req && wr_gnt);
	c_rd_stall: cover property (@(posedge clk) disable iff (!rst_n) rd_req && !rd_gnt);
	c_wr_stall: cover property (@(posedge clk) disable iff (!rst_n) wr_req && !wr_gnt);
	c_complete: cover property (@(posedge clk) disable iff (!rst_n) start_ok ##[1:$] done);

endmodule
