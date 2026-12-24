// wm_helpers_run.sv - Second formal-only lemma: the bookkeeping of a whole run (h_run).
//
// Needed for p_run_ends and the four properties that stay inconclusive at full size, because a run is up to
// 65,536 pixels long: p_no_extra_write, p_write_count_at_done, p_done_within_16 and
// p_no_long_quiescence. h_run says, for every state of the controller:
//   - pixels: the in-flight counter equals the pixels in the pipeline plus the result buffer;
//   - position: the write position in the image equals the checker's count of accepted writes,
//     and the read position is exactly the in-flight pixels ahead of it;
//   - reads: algorithm 1 reads every pixel once, algorithm 2 twice (rd_cnt_q);
//   - work: the cycles of a run that are not a wait for a grant are limited by its transfers;
//   - time: the number of cycles since the last request (quiet_q) is at most 21, step by step
//     through the factor unit and the divider.
// One step of the clock keeps it true, so it can be proven by induction at every image size.
//
// Flow (run_fpv.tcl, WM_FV_HELPERS):
//   1. prove     : h_inv (wm_helpers.sv)                      - proven 22 Dec
//   2. prove_run : h_inv assumed, h_run asserted              - must come out PROVEN
//   3. assume_run: h_inv and h_run assumed, the five properties and h_run_ends asserted
// Step 3 is sound only because steps 1 and 2 are full proofs.
//
// Internal signals, so formal only, like wm_helpers.sv. The RTL is not changed.

module wm_helpers_run (
	input logic        clk,
	input logic        rst_n,
	input logic        busy,
	input logic        done,
	input logic        rd_req,
	input logic        rd_gnt,
	input logic        rd_valid,
	input logic        wr_req,
	input logic [5:0]  w,             // latched image size in blocks
	input logic [5:0]  h,
	input logic [16:0] npix_q,        // wm_sva: pixels of the image
	input logic [16:0] wr_cnt_q,      // wm_sva: accepted writes
	input logic [10:0] sva_quiet_q,   // wm_sva: quiet cycles in a row
	input logic [22:0] work_q,        // wm_sva: cycles of the run not spent waiting for a grant
	// controller
	input logic [2:0]  state,
	input logic [3:0]  in_flight,
	// address generators
	input logic [2:0]  rd_px, rd_py,
	input logic [4:0]  rd_bx, rd_by,
	input logic [2:0]  wr_px, wr_py,
	input logic [4:0]  wr_bx, wr_by,
	// pixel pipeline and result buffer
	input logic        s1, s2, s3,
	input logic [3:0]  buf_cnt,
	// statistics, factor unit, divider
	input logic [6:0]  st_cnt,
	input logic [2:0]  fstate,
	input logic        need_div,
	input logic        fac_valid,
	input logic        div_busy,
	input logic        div_done,
	input logic [3:0]  div_left
);

	// State codes of wm_controller and wm_factor (same order as their enum types)
	localparam logic [2:0] Init = 3'd0, ReadPixel = 3'd1, WritePixel = 3'd2, ReadBlock = 3'd3,
	                       CalcFactor = 3'd4, WriteBlock = 3'd5, DrainBlock = 3'd6, DisplayImage = 3'd7;
	localparam logic [2:0] FIdle = 3'd0, FSquare = 3'd1, FExp = 3'd2, FProduct = 3'd3,
	                       FBeta = 3'd4, FDivide = 3'd5, FAlpha = 3'd6;

	// ------------------------------------------------------------------ helper registers
	logic        acc_q;         // a read was accepted in the previous cycle
	logic [17:0] rd_cnt_q;      // reads accepted in this run
	logic [5:0]  quiet_q;       // busy cycles in a row, up to now, with no request and no done

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			acc_q    <= 1'b0;
			rd_cnt_q <= '0;
			quiet_q  <= '0;
		end else begin
			acc_q <= rd_req && rd_gnt;

			if (!busy)
				rd_cnt_q <= '0;
			else if (rd_req && rd_gnt)
				rd_cnt_q <= rd_cnt_q + 18'd1;

			if (busy && !done && !rd_req && !wr_req)
				quiet_q <= (quiet_q == 6'd63) ? 6'd63 : quiet_q + 6'd1;
			else
				quiet_q <= '0;
		end
	end

	// ------------------------------------------------------------------ positions
	logic [5:0]  rpos, wpos;            // pixel inside the block
	logic [10:0] nblk, rblk, wblk;      // blocks of the image, block number
	logic [17:0] ridx, widx, npix;      // pixel number in processing order
	logic [2:0]  stages;                // pixels in the pipeline registers
	logic [2:0]  wait_n;                // cycles until the oldest of them reaches the buffer
	logic        same_blk, next_blk, wr_last_blk, wr_last_col;

	assign rpos = {rd_py, rd_px};
	assign wpos = {wr_py, wr_px};
	assign nblk = {5'd0, w} * {5'd0, h};
	assign rblk = {6'd0, rd_by} * {5'd0, w} + {6'd0, rd_bx};
	assign wblk = {6'd0, wr_by} * {5'd0, w} + {6'd0, wr_bx};
	assign ridx = {1'b0, rblk, rpos};
	assign widx = {1'b0, wblk, wpos};
	assign npix = {1'b0, nblk, 6'd0};

	assign stages = {2'b0, acc_q} + {2'b0, s1} + {2'b0, s2} + {2'b0, s3};
	assign wait_n = s3 ? 3'd1 : s2 ? 3'd2 : s1 ? 3'd3 : acc_q ? 3'd4 : 3'd0;

	assign wr_last_col = ({1'b0, wr_bx} == w - 6'd1);
	assign wr_last_blk = wr_last_col && ({1'b0, wr_by} == h - 6'd1);
	assign same_blk    = (rd_bx == wr_bx) && (rd_by == wr_by);
	assign next_blk    = wr_last_col ? (rd_bx == 5'd0 && {1'b0, rd_by} == {1'b0, wr_by} + 6'd1)
	                                 : ({1'b0, rd_bx} == {1'b0, wr_bx} + 6'd1 && rd_by == wr_by);

	// ------------------------------------------------------------------ the invariant
	logic pipe_ok, fac_rest, drain_time, calc_ok, state_ok, run_inv;

	// In-flight counter = pipeline + buffer (never more than the 8 places of the buffer)
	assign pipe_ok  = ({1'b0, in_flight} == {2'b0, stages} + {1'b0, buf_cnt}) && (in_flight <= 4'd8);
	// Factor unit and divider at rest
	assign fac_rest = (fstate == FIdle) && !div_busy && !div_done;
	// While the last pixels drain: at most 4 quiet cycles until the buffer has a pixel
	assign drain_time = (quiet_q <= 6'd4) &&
	                    (buf_cnt != 4'd0 || quiet_q + {3'd0, wait_n} <= 6'd4);

	// The factor computation, cycle by cycle (quiet_q is the time since the last read)
	always_comb begin
		case (fstate)
			FIdle:    calc_ok = !div_busy && !div_done &&
			                    (fac_valid ? (!acc_q && quiet_q <= 6'd20) : (quiet_q == {5'd0, !acc_q}));
			FSquare:  calc_ok = !fac_valid && !acc_q && !div_busy && !div_done && quiet_q == 6'd2;
			FExp:     calc_ok = !fac_valid && !acc_q && !div_busy && !div_done && quiet_q == 6'd3;
			FProduct: calc_ok = !fac_valid && !acc_q && !div_busy && !div_done && quiet_q == 6'd4;
			FBeta:    calc_ok = !fac_valid && !acc_q && !div_done && quiet_q == 6'd5 &&
			                    (need_div ? (div_busy && div_left == 4'd13) : !div_busy);
			FDivide:  calc_ok = !fac_valid && !acc_q &&
			                    (div_busy ? (!div_done && div_left >= 4'd1 && div_left <= 4'd12 &&
			                                 quiet_q + {2'd0, div_left} == 6'd18)
			                              : (div_done && quiet_q == 6'd18));
			FAlpha:   calc_ok = !fac_valid && !acc_q && !div_busy && !div_done &&
			                    (quiet_q == 6'd6 || quiet_q == 6'd19);
			default:  calc_ok = 1'b0;
		endcase
	end

	always_comb begin
		case (state)
			Init, DisplayImage:
				state_ok = (in_flight == 4'd0) && (stages == 3'd0) && (buf_cnt == 4'd0) && fac_rest &&
				           (quiet_q == 6'd0) &&
				           (state == Init || ({1'b0, wr_cnt_q} == npix && rd_cnt_q <= {npix[16:0], 1'b0}));

			ReadPixel:
				state_ok = pipe_ok && fac_rest && !fac_valid && (quiet_q == 6'd0) &&
				           (ridx == widx + {14'd0, in_flight}) &&
				           ({1'b0, wr_cnt_q} == widx) && (rd_cnt_q == ridx);

			WritePixel:
				state_ok = pipe_ok && fac_rest && !fac_valid && drain_time && (in_flight != 4'd0) &&
				           (widx + {14'd0, in_flight} == npix) &&
				           ({1'b0, wr_cnt_q} == widx) && (rd_cnt_q == npix);

			ReadBlock:
				state_ok = (in_flight == 4'd0) && !s1 && !s2 && !s3 && (buf_cnt == 4'd0) && fac_rest &&
				           !fac_valid && (quiet_q == 6'd0) && same_blk && (wpos == 6'd0) &&
				           (st_cnt <= 7'd64) && (st_cnt + {6'd0, acc_q} == {1'b0, rpos}) &&
				           ({1'b0, wr_cnt_q} == widx) && (rd_cnt_q == {wblk, 1'b0, rpos});

			CalcFactor:
				state_ok = (in_flight == 4'd0) && !s1 && !s2 && !s3 && (buf_cnt == 4'd0) && calc_ok &&
				           same_blk && (wpos == 6'd0) && (rpos == 6'd0) &&
				           (st_cnt + {6'd0, acc_q} == 7'd64) &&
				           ({1'b0, wr_cnt_q} == widx) && (rd_cnt_q == {wblk, 1'b1, 6'd0});

			WriteBlock:
				state_ok = pipe_ok && fac_rest && fac_valid && (quiet_q <= 6'd21) && same_blk &&
				           ({1'b0, rpos} == {1'b0, wpos} + {3'd0, in_flight}) &&
				           ({1'b0, wr_cnt_q} == widx) && (rd_cnt_q == {wblk, 1'b1, rpos});

			DrainBlock:
				state_ok = pipe_ok && fac_rest && drain_time && (in_flight != 4'd0) &&
				           ({1'b0, wpos} + {3'd0, in_flight} == 7'd64) &&
				           (wr_last_blk || (next_blk && rpos == 6'd0)) &&
				           ({1'b0, wr_cnt_q} == widx) && (rd_cnt_q == {wblk, 7'd0} + 18'd128);

			default:
				state_ok = 1'b0;
		endcase
	end

	// Work done so far: every cycle that is not a wait has a transfer or is quiet. Quiet cycles: at
	// most 4 before a pixel is written (drain_q) and 21 per block for the factors (calc_n blocks).
	logic [2:0]  drain_q;
	logic [22:0] work_max;
	logic [10:0] calc_n;

	assign drain_q = (buf_cnt != 4'd0) ? 3'd4 : (state == WritePixel || state == DrainBlock) ? quiet_q[2:0] : 3'd0;
	assign calc_n  = (state == ReadBlock || state == CalcFactor) ? wblk :
	                 (state == WriteBlock || state == DrainBlock) ? wblk + 11'd1 :
	                 (state == DisplayImage) ? nblk : 11'd0;
	assign work_max = {5'd0, rd_cnt_q} + 23'd5 * {6'd0, wr_cnt_q} + {20'd0, drain_q} + 23'd21 * {12'd0, calc_n} +
	                  ((state == CalcFactor) ? {17'd0, quiet_q} : 23'd0);

	assign run_inv = state_ok && (sva_quiet_q == {5'd0, quiet_q}) &&
	                 (!busy || (work_q <= work_max && {1'b0, npix_q} == npix)) && (rd_valid == acc_q) &&
	                 (busy == (state != Init)) && (done == (state == DisplayImage)) &&
	                 (!busy || (w != 6'd0 && h != 6'd0));

`ifndef WM_HLP_NO_SVA
`ifdef WM_HLP_RUN_ASSUME
	h_run: assume property (@(posedge clk) disable iff (!rst_n) run_inv);

	// A run cannot go on forever: at most W*H writes and 2*W*H reads, never more than 21 quiet
	// cycles between requests. With grants that always come, every run therefore reaches done.
	h_run_ends: assert property (@(posedge clk) disable iff (!rst_n)
		busy |-> ({1'b0, wr_cnt_q} <= npix && rd_cnt_q <= {npix[16:0], 1'b0} && quiet_q <= 6'd21));
`else
	h_run: assert property (@(posedge clk) disable iff (!rst_n) run_inv)
		else $error("helper invariant of a run broken");
`endif
`endif

endmodule

`ifndef WM_HLP_NO_SVA
bind wm_top wm_helpers_run u_run (
	.clk       (clk),
	.rst_n     (rst_n),
	.busy      (busy),
	.done      (done),
	.rd_req    (rd_req),
	.rd_gnt    (rd_gnt),
	.rd_valid  (rd_valid),
	.wr_req    (wr_req),
	.w         (cfg_blk_w),
	.h         (cfg_blk_h),
	.npix_q    (u_sva.npix_q),
	.wr_cnt_q  (u_sva.wr_cnt_q),
	.sva_quiet_q (u_sva.quiet_q),
	.work_q    (u_sva.work_q),
	.state     (u_controller.state_q),
	.in_flight (u_controller.in_flight_q),
	.rd_px     (u_rd_addr_gen.px_q),
	.rd_py     (u_rd_addr_gen.py_q),
	.rd_bx     (u_rd_addr_gen.bx_q),
	.rd_by     (u_rd_addr_gen.by_q),
	.wr_px     (u_wr_addr_gen.px_q),
	.wr_py     (u_wr_addr_gen.py_q),
	.wr_bx     (u_wr_addr_gen.bx_q),
	.wr_by     (u_wr_addr_gen.by_q),
	.s1        (u_pixel_datapath.s1_valid),
	.s2        (u_pixel_datapath.s2_valid),
	.s3        (u_pixel_datapath.result_valid),
	.buf_cnt   (u_result_buffer.count),
	.st_cnt    (u_stats.count_q),
	.fstate    (u_factor.state_q),
	.need_div  (u_factor.need_div_q),
	.fac_valid (u_factor.factors_valid),
	.div_busy  (u_factor.u_divider.busy),
	.div_done  (u_factor.u_divider.done),
	.div_left  (u_factor.u_divider.left_q)
);
`endif
