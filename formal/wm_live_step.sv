// wm_live_step.sv - Unbounded liveness of a run (B.3), proven from properties that are already proven.
//
// The direct proof on the whole chip does not converge: a run can be 65,536 pixels long and every
// grant can be delayed. But the argument itself needs no pixels, only the ports and these facts:
//   p_legal_start_busy, p_busy_fall_only_after_done, p_rd_hold, p_wr_hold, p_run_ends
//                              proven on wm_top for every legal size (report_full_all.txt)
//   every request is granted eventually     spec 6.3 (the same assumption as in wm_live.sv)
//
// work_q is the counter of p_run_ends (same code as in tb/wm_sva.sv): the cycles of the run that are
// not just waiting for a grant. Let e(0) be such a working cycle, and e(j) a working cycle in which
// the low j bits of work_q are all 1, so that bit j flips. The proof is a chain of 24 small steps:
//   STEP 0        a pending run has e(0) again and again      (requests are held, grants come)
//   STEP 1..22    e(S-1) again and again => e(S) again and again         (one counter bit each)
//   STEP 23       e(22) again and again is impossible, because p_run_ends limits work_q
//                 => every accepted start ends with done:  p_liveness_start_done
// Every step assumes only the result of the step before it, so nothing is assumed in a circle.
//
// Used in two ways (formal/run_live_chain.tcl):
//   wm_live_chain   all 24 steps, each with ports of its own that are free inputs. What is proven
//                   there holds for every design with the five properties, so also for wm_top.
//   bind to wm_top  only STEP 23, on the real chip (formal/wm_live_step_bind.sv).

module wm_live_step #(
	parameter int STEP = 23
) (
	input logic       clk,
	input logic       rst_n,
	input logic       start,
	input logic [5:0] blk_w,
	input logic [5:0] blk_h,
	input logic [7:0] alpha_min,
	input logic [7:0] alpha_max,
	input logic [7:0] beta_min,
	input logic [7:0] beta_max,
	input logic       busy,
	input logic       done,
	input logic       rd_req,
	input logic       rd_gnt,
	input logic       wr_req,
	input logic       wr_gnt
);

	logic cfg_legal, start_ok, waiting;
	assign cfg_legal = (blk_w >= 6'd1) && (blk_w <= 6'd32) &&
	                   (blk_h >= 6'd1) && (blk_h <= 6'd32) &&
	                   (alpha_min <= alpha_max) && (beta_min <= beta_max);
	assign start_ok  = start && !busy && cfg_legal;
	assign waiting   = (rd_req || wr_req) && !(rd_req && rd_gnt) && !(wr_req && wr_gnt);

	// As in wm_sva: size of the image and working cycles of the run.
	logic [16:0] npix_q;
	logic [22:0] work_q;
	// A run was accepted and its done has not come yet.
	logic        pend_q;

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			npix_q <= '0;
			work_q <= '0;
			pend_q <= 1'b0;
		end else begin
			if (start_ok)
				npix_q <= 17'(blk_w) * 17'(blk_h) * 17'd64;

			if (start_ok)
				work_q <= '0;
			else if (busy && !done && !waiting && work_q != '1)
				work_q <= work_q + 23'd1;

			if (done)
				pend_q <= 1'b0;
			else if (start_ok)
				pend_q <= 1'b1;
		end
	end

	// e(j): a working cycle in which the low j bits of work_q are all 1
	localparam int J_IN  = (STEP == 0) ? 0 : STEP - 1;
	localparam int J_OUT = (STEP > 22) ? 22 : STEP;
	logic        e0, e_in, e_out;
	logic [22:0] ones_in, ones_out;
	assign ones_in  = work_q | ({23{1'b1}} << J_IN);
	assign ones_out = work_q | ({23{1'b1}} << J_OUT);
	assign e0       = busy && !done && !waiting;
	assign e_in     = e0 && (&ones_in);
	assign e_out    = e0 && (&ones_out);

	// SVA begin
	// ------------------------------------------------------------------------------------
	// Assumed: proven on wm_top (the hold properties without the address and data part)
	// ------------------------------------------------------------------------------------
	a_legal_start_busy: assume property (@(posedge clk) disable iff (!rst_n)
		start_ok |=> busy);
	a_busy_fall_only_after_done: assume property (@(posedge clk) disable iff (!rst_n)
		$fell(busy) |-> $past(done));

	generate
		if (STEP == 0) begin : g_first
			a_rd_hold: assume property (@(posedge clk) disable iff (!rst_n)
				(rd_req && !rd_gnt) |=> rd_req);
			a_wr_hold: assume property (@(posedge clk) disable iff (!rst_n)
				(wr_req && !wr_gnt) |=> wr_req);
			// Spec 6.3: every request is granted in the end.
			a_rd_gnt_fair: assume property (@(posedge clk) disable iff (!rst_n)
				rd_req |-> s_eventually rd_gnt);
			a_wr_gnt_fair: assume property (@(posedge clk) disable iff (!rst_n)
				wr_req |-> s_eventually wr_gnt);
		end else begin : g_next
			// The result of the step before
			a_step_before: assume property (@(posedge clk) disable iff (!rst_n)
				pend_q |-> s_eventually (done || e_in));
		end

		if (STEP < 23) begin : g_step
			p_step: assert property (@(posedge clk) disable iff (!rst_n)
				pend_q |-> s_eventually (done || e_out));
		end else begin : g_last
			a_run_ends: assume property (@(posedge clk) disable iff (!rst_n)
				(busy && !done) |-> (work_q <= {npix_q, 6'd0} + 23'd4096));
			p_liveness_start_done: assert property (@(posedge clk) disable iff (!rst_n)
				start_ok |-> s_eventually done);
		end
	endgenerate

	// The runs this step reasons about really happen.
	c_run_ends:  cover property (@(posedge clk) disable iff (!rst_n) pend_q && done);
	c_run_works: cover property (@(posedge clk) disable iff (!rst_n) pend_q && e0);
	// SVA end

endmodule

// All 24 steps. Every step has its own free ports, so an assumption of one step says nothing about
// the ports of another.
module wm_live_chain (
	input logic             clk,
	input logic             rst_n,
	input logic [23:0]      start, busy, done, rd_req, rd_gnt, wr_req, wr_gnt,
	input logic [23:0][5:0] blk_w, blk_h,
	input logic [23:0][7:0] alpha_min, alpha_max, beta_min, beta_max
);
	for (genvar s = 0; s < 24; s++) begin : g_s
		wm_live_step #(.STEP(s)) u_step (
			.clk(clk), .rst_n(rst_n), .start(start[s]), .blk_w(blk_w[s]), .blk_h(blk_h[s]),
			.alpha_min(alpha_min[s]), .alpha_max(alpha_max[s]),
			.beta_min(beta_min[s]), .beta_max(beta_max[s]), .busy(busy[s]), .done(done[s]),
			.rd_req(rd_req[s]), .rd_gnt(rd_gnt[s]), .wr_req(wr_req[s]), .wr_gnt(wr_gnt[s]));
	end
endmodule
