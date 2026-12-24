// wm_sva.sv - Protocol checker for wm_top (Section 4.2 of the spec)
//
// Uses only the ports of wm_top (B.1, B.3). In simulation, tb_top instantiates it next to
// the DUT and connects it to the same signals. In VC Formal it is bound to wm_top
// (formal/wm_sva_bind.sv). The assumptions about the environment are compiled only when
// WM_FORMAL is defined, because in simulation the testbench itself drives the inputs.
//
// Each property has a comment saying, in plain words, which rule it checks.

// Every failed assertion prints its rule. In simulation it is also counted, so the testbench can
// fail the test (formal has no testbench package, there the action block is not used).
`ifdef WM_FORMAL
	`define SVA_FAIL(MSG) $error(MSG);
`else
	`define SVA_FAIL(MSG) begin wm_tb_pkg::n_sva_errors++; $error(MSG); end
`endif

module wm_sva (
	input logic        clk,
	input logic        rst_n,
	// configuration inputs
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
	// status outputs
	input logic        busy,
	input logic        done,
	input logic        cfg_err,
	// read port
	input logic        rd_req,
	input logic [15:0] rd_addr,
	input logic        rd_gnt,
	input logic        rd_valid,
	input logic [7:0]  rd_host,
	input logic [7:0]  rd_wm,
	// write port
	input logic        wr_req,
	input logic [15:0] wr_addr,
	input logic [7:0]  wr_data,
	input logic        wr_gnt
);

	// ------------------------------------------------------------------------------------
	// Helper logic (ports only)
	// ------------------------------------------------------------------------------------

	// Rule 2: a configuration is legal when 1 <= blk_w, blk_h <= 32,
	// alpha_min <= alpha_max and beta_min <= beta_max (in both modes).
	logic cfg_legal;
	assign cfg_legal = (blk_w >= 6'd1) && (blk_w <= 6'd32) &&
	                   (blk_h >= 6'd1) && (blk_h <= 6'd32) &&
	                   (alpha_min <= alpha_max) && (beta_min <= beta_max);

	// A start is looked at only when busy = 0.
	logic start_ok, start_bad;
	assign start_ok  = start && !busy &&  cfg_legal;   // accepted start
	assign start_bad = start && !busy && !cfg_legal;   // refused start

	// Number of pixels of the current image (W * H = 64 * blk_w * blk_h, up to 65,536),
	// captured from the inputs when a start is accepted, because the inputs may change later.
	logic [16:0] npix_q;
	// Mode of the current run, captured the same way (for the cover properties).
	logic        mode_q;
	// Accepted writes since the accepted start.
	logic [16:0] wr_cnt_q;

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			npix_q   <= '0;
			mode_q   <= 1'b0;
			wr_cnt_q <= '0;
		end else if (start_ok) begin
			npix_q   <= 17'(blk_w) * 17'(blk_h) * 17'd64;
			mode_q   <= mode;
			wr_cnt_q <= '0;
		end else if (wr_req && wr_gnt) begin
			wr_cnt_q <= wr_cnt_q + 17'd1;
		end
	end

	// Liveness bookkeeping: quiet_q = busy cycles in a row, up to now, with no request and no done;
	// work_q = busy cycles of this run in which the chip was not just waiting for a grant.
`ifndef WM_QUIET_MAX
	`define WM_QUIET_MAX 1024
`endif
	localparam int QUIET_MAX = `WM_QUIET_MAX;
	logic        waiting;
	logic [10:0] quiet_q;
	logic [22:0] work_q;

	assign waiting = (rd_req || wr_req) && !(rd_req && rd_gnt) && !(wr_req && wr_gnt);

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			quiet_q <= '0;
			work_q  <= '0;
		end else begin
			if (busy && !done && !rd_req && !wr_req)
				quiet_q <= (quiet_q == 11'(QUIET_MAX)) ? 11'd0 : quiet_q + 11'd1;
			else
				quiet_q <= '0;

			if (start_ok)
				work_q <= '0;
			else if (busy && !done && !waiting && work_q != '1)
				work_q <= work_q + 23'd1;
		end
	end

	// The write being accepted in this cycle is the last pixel of the image.
	logic last_wr;
	assign last_wr = wr_req && wr_gnt && (wr_cnt_q + 17'd1 == npix_q);

	// ------------------------------------------------------------------------------------
	// Rule 1: while rst_n = 0, all outputs are 0
	// ------------------------------------------------------------------------------------

	// Simulation only: VC Formal holds rst_n = 1 after its reset state (sim_save_reset), so
	// in formal this property could never trigger and would be reported vacuous. In formal,
	// every proof starts from the reset state itself.
`ifndef WM_FORMAL
	p_reset_outputs_zero: assert property (@(posedge clk)
		!rst_n |-> (!busy && !done && !cfg_err && !rd_req && rd_addr == '0 &&
		            !wr_req && wr_addr == '0 && wr_data == '0))
		else `SVA_FAIL("SVA rule 1: an output is not 0 during reset")
`endif

	// ------------------------------------------------------------------------------------
	// Rule 2: start
	// ------------------------------------------------------------------------------------

	// 2.1 A legal start with busy = 0 makes busy rise in the next cycle.
	p_legal_start_busy: assert property (@(posedge clk) disable iff (!rst_n)
		start_ok |=> busy)
		else `SVA_FAIL("SVA rule 2.1: busy did not rise after a legal start")

	// busy rises only in the cycle after an accepted start.
	p_busy_rise_only_after_start: assert property (@(posedge clk) disable iff (!rst_n)
		$rose(busy) |-> $past(start_ok))
		else `SVA_FAIL("SVA rule 2.1: busy rose without an accepted start")

	// 2.2 An illegal start makes cfg_err pulse within 2 cycles.
	p_illegal_start_err: assert property (@(posedge clk) disable iff (!rst_n)
		start_bad |-> ##[1:2] cfg_err)
		else `SVA_FAIL("SVA rule 2.2: no cfg_err within 2 cycles of an illegal start")

	// 2.2 After an illegal start busy stays 0 and no request is made.
	p_illegal_no_busy_no_req: assert property (@(posedge clk) disable iff (!rst_n)
		start_bad |=> (!busy && !rd_req && !wr_req))
		else `SVA_FAIL("SVA rule 2.2: busy or a request after an illegal start")

	// cfg_err comes only 1 or 2 cycles after an illegal start, never during a run.
	p_cfg_err_only_after_bad_start: assert property (@(posedge clk) disable iff (!rst_n)
		cfg_err |-> (!busy && ($past(start_bad, 1) || $past(start_bad, 2))))
		else `SVA_FAIL("SVA rule 2.2: cfg_err without an illegal start")

	// cfg_err is a one-cycle pulse: one pulse per refused start. It may be 1 again in the
	// next cycle only if another refused start came in this cycle.
	p_cfg_err_pulse: assert property (@(posedge clk) disable iff (!rst_n)
		cfg_err |=> (!cfg_err || $past(start_bad)))
		else `SVA_FAIL("SVA rule 2.2: cfg_err longer than one cycle")

	// 2.3 A start while busy = 1 is ignored: no cfg_err, and the run goes on. The one
	// exception is the done cycle: there busy falls next as usual (rule 6), and the start
	// must not begin a new run (p_busy_rise_only_after_start catches that).
	p_start_while_busy_ignored: assert property (@(posedge clk) disable iff (!rst_n)
		(start && busy) |=> (!cfg_err && (busy || $past(done))))
		else `SVA_FAIL("SVA rule 2.3: a start while busy was not ignored")

	// ------------------------------------------------------------------------------------
	// Rule 3: every address is inside the image (pixel (X, Y) at Y*W + X < W*H)
	// ------------------------------------------------------------------------------------

	p_rd_addr_in_image: assert property (@(posedge clk) disable iff (!rst_n)
		rd_req |-> (17'(rd_addr) < npix_q))
		else `SVA_FAIL("SVA rule 3: read address outside the image")

	p_wr_addr_in_image: assert property (@(posedge clk) disable iff (!rst_n)
		wr_req |-> (17'(wr_addr) < npix_q))
		else `SVA_FAIL("SVA rule 3/5: write address outside the image")

	// ------------------------------------------------------------------------------------
	// Rule 4: reads
	// ------------------------------------------------------------------------------------

	// Once rd_req is 1, rd_req and rd_addr stay unchanged until the read is accepted.
	p_rd_hold: assert property (@(posedge clk) disable iff (!rst_n)
		(rd_req && !rd_gnt) |=> (rd_req && $stable(rd_addr)))
		else `SVA_FAIL("SVA rule 4: rd_req or rd_addr changed before the read was accepted")

	// ------------------------------------------------------------------------------------
	// Rule 5: writes
	// ------------------------------------------------------------------------------------

	// Once wr_req is 1, wr_req, wr_addr and wr_data stay unchanged until accepted.
	p_wr_hold: assert property (@(posedge clk) disable iff (!rst_n)
		(wr_req && !wr_gnt) |=> (wr_req && $stable(wr_addr) && $stable(wr_data)))
		else `SVA_FAIL("SVA rule 5: a write changed before it was accepted")

	// Never more writes than pixels in the image.
	p_no_extra_write: assert property (@(posedge clk) disable iff (!rst_n)
		(wr_req && wr_gnt) |-> (wr_cnt_q < npix_q))
		else `SVA_FAIL("SVA rule 5: more writes than pixels")

	// When done comes, exactly W*H writes were accepted.
	p_write_count_at_done: assert property (@(posedge clk) disable iff (!rst_n)
		done |-> (wr_cnt_q == npix_q))
		else `SVA_FAIL("SVA rule 5: done came before every pixel was written")

	// ------------------------------------------------------------------------------------
	// Rule 6: done
	// ------------------------------------------------------------------------------------

	// done is a one-cycle pulse.
	p_done_pulse: assert property (@(posedge clk) disable iff (!rst_n)
		done |=> !done)
		else `SVA_FAIL("SVA rule 6: done longer than one cycle")

	// busy is 1 in the done cycle and 0 in the next.
	p_busy_at_done: assert property (@(posedge clk) disable iff (!rst_n)
		done |-> busy ##1 !busy)
		else `SVA_FAIL("SVA rule 6: busy is wrong around done")

	// busy falls only right after done.
	p_busy_fall_only_after_done: assert property (@(posedge clk) disable iff (!rst_n)
		$fell(busy) |-> $past(done))
		else `SVA_FAIL("SVA rule 6: busy fell without done")

	// No request while busy = 0 (so none after done, and none after an illegal start).
	p_no_req_when_idle: assert property (@(posedge clk) disable iff (!rst_n)
		!busy |-> (!rd_req && !wr_req))
		else `SVA_FAIL("SVA rule 6: a request while busy = 0")

	// done comes at most 16 cycles after the last write is accepted.
	p_done_within_16: assert property (@(posedge clk) disable iff (!rst_n)
		last_wr |-> ##[1:16] done)
		else `SVA_FAIL("SVA rule 6: no done within 16 cycles of the last write")

	// No request in the done cycle itself: the run is over when done pulses.
	p_no_req_at_done: assert property (@(posedge clk) disable iff (!rst_n)
		done |-> (!rd_req && !wr_req))
		else `SVA_FAIL("SVA rule 6: a request in the done cycle")

	// ------------------------------------------------------------------------------------
	// Liveness of a run (B.3), as two properties a tool can prove and a simulation can check
	// ------------------------------------------------------------------------------------
	// Both limits are far above what any reasonable design needs, because the spec sets no speed:
	// a slower correct chip must pass. (Our design: at most 21 quiet cycles, about 8 per pixel.)

	// No internal deadlock: a busy chip never goes QUIET_MAX cycles with no request and no done.
	p_no_long_quiescence: assert property (@(posedge clk) disable iff (!rst_n)
		quiet_q < 11'(QUIET_MAX))
		else `SVA_FAIL("SVA rule 6: busy for too long with no request and no done")

	// Every run ends: the cycles of a run that are not spent waiting for a grant are limited by
	// the image size. Grants always come in the end (spec 6.3), so the waiting is finite too, and
	// the run must reach done.
	p_run_ends: assert property (@(posedge clk) disable iff (!rst_n)
		(busy && !done) |-> (work_q <= {npix_q, 6'd0} + 23'd4096))
		else `SVA_FAIL("SVA rule 6: the run does not end")

`ifndef WM_FORMAL
	// Simulation only (formal has no X): after reset, the control outputs are never X/Z,
	// and the address and data of a request are known. Catches a register with no reset.
	p_no_x_outputs: assert property (@(posedge clk) disable iff (!rst_n)
		!$isunknown({busy, done, cfg_err, rd_req, wr_req}) &&
		(!rd_req || !$isunknown(rd_addr)) &&
		(!wr_req || !$isunknown({wr_addr, wr_data})))
		else `SVA_FAIL("SVA rules 1-5: an output is X or Z")
`endif

`ifdef WM_FORMAL
	// ------------------------------------------------------------------------------------
	// Assumptions about the environment (formal only). This file is the SAFETY task: no
	// fairness here, so every property above is proven even for a memory that never grants.
	// The liveness of a run (every accepted start ends with done) is its own task, with the
	// fairness it needs: formal/wm_live.sv.
	// ------------------------------------------------------------------------------------

	// The memory returns rd_valid exactly one cycle after each accepted read (rule 4).
	a_rd_valid: assume property (@(posedge clk) disable iff (!rst_n)
		rd_valid == $past(rd_req && rd_gnt));

	// start is a one-cycle pulse (port list).
	a_start_pulse: assume property (@(posedge clk) disable iff (!rst_n)
		start |=> !start);

`ifdef WM_FORMAL_SMALL
	// Smaller formal runs. Accepted starts use images of at most WM_FV_MAX_W x WM_FV_MAX_H
	// blocks (default one 8 x 8 block: a whole run is 71 cycles in alg 1 or 143-155 in alg 2,
	// within the depth the tool reaches, so the counter and address properties can close).
	// 32 x 1 and 1 x 32 take the address counters to their maximum width or height with 2048
	// pixels instead of 65536. Only ACCEPTED starts are limited: illegal starts and starts
	// while busy stay completely free, so the cfg_err and start rules are checked on every
	// configuration. WM_FV_MODE, if defined, fixes the algorithm of every start.
`ifndef WM_FV_MAX_W
	`define WM_FV_MAX_W 1
`endif
`ifndef WM_FV_MAX_H
	`define WM_FV_MAX_H 1
`endif
	localparam int FV_MAX_W = `WM_FV_MAX_W;
	localparam int FV_MAX_H = `WM_FV_MAX_H;
	a_small_image: assume property (@(posedge clk) disable iff (!rst_n)
		start_ok |-> (blk_w <= FV_MAX_W && blk_h <= FV_MAX_H));
`ifdef WM_FV_MODE
	// (With one algorithm fixed, the other algorithm's done cover is unreachable: expected.)
	localparam logic FV_MODE = `WM_FV_MODE;
	a_one_mode: assume property (@(posedge clk) disable iff (!rst_n)
		start_ok |-> (mode == FV_MODE));
`endif
`endif
`endif

	// ------------------------------------------------------------------------------------
	// Cover properties: show that each interesting case really happens
	// ------------------------------------------------------------------------------------

	c_legal_start:       cover property (@(posedge clk) disable iff (!rst_n) start_ok);
	c_illegal_start:     cover property (@(posedge clk) disable iff (!rst_n) start_bad);
	c_start_while_busy:  cover property (@(posedge clk) disable iff (!rst_n) start && busy);
	c_start_at_done:     cover property (@(posedge clk) disable iff (!rst_n) start && done);
	c_bad_then_good:     cover property (@(posedge clk) disable iff (!rst_n)
	                                     start_bad ##[1:$] start_ok);
	c_rd_stall:          cover property (@(posedge clk) disable iff (!rst_n) rd_req && !rd_gnt);
	c_wr_stall:          cover property (@(posedge clk) disable iff (!rst_n) wr_req && !wr_gnt);
	c_done_alg1:         cover property (@(posedge clk) disable iff (!rst_n) done && !mode_q);
	c_done_alg2:         cover property (@(posedge clk) disable iff (!rst_n) done &&  mode_q);

endmodule
