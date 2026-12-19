// wm_cov.sv - Functional coverage collector for wm_top (verification plan, section 1)
//
// Uses only the ports of wm_top, like wm_sva. tb_top instantiates it next to the DUT and
// connects it to the same signals. Each covergroup is named after the plan rows it collects
// (C1..C27), so the coverage report maps straight back to the plan.
//
// The data coverage of Algorithm 2 (C24-C27) needs the statistics of every 8x8 block. This
// module rebuilds the host and watermark images from the accepted reads, and at done computes
// the statistics of every block with the exact formulas of the golden model (real and $exp are
// allowed in the testbench). So it does not depend on the scoreboard or the reference model.
// C28 (|got - exact|) is collected by the scoreboard.

module wm_cov (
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

	// Team default configuration of group 40 (team card)
	localparam int DEF_AI   = 6;
	localparam int DEF_AMIN = 228;
	localparam int DEF_AMAX = 246;
	localparam int DEF_BMIN = 7;
	localparam int DEF_BMAX = 33;
	localparam int DEF_THR  = 16;

	// Saturation limit for the stall counters (anything >= 64 lands in the same bin)
	localparam int STALL_MAX = 1000;

	// ------------------------------------------------------------------------------------
	// Start classification (same definitions as wm_sva)
	// ------------------------------------------------------------------------------------

	logic cfg_legal, start_ok, start_bad;
	assign cfg_legal = (blk_w >= 6'd1) && (blk_w <= 6'd32) &&
	                   (blk_h >= 6'd1) && (blk_h <= 6'd32) &&
	                   (alpha_min <= alpha_max) && (beta_min <= beta_max);
	assign start_ok  = start && !busy &&  cfg_legal;
	assign start_bad = start && !busy && !cfg_legal;

	// Reason of a refused start: 0..5 = one reason, 6 = two or more at once
	function automatic int bad_reason();
		bit [5:0] r;
		r[0] = (blk_w == 6'd0);
		r[1] = (blk_w > 6'd32);
		r[2] = (blk_h == 6'd0);
		r[3] = (blk_h > 6'd32);
		r[4] = (alpha_min > alpha_max);
		r[5] = (beta_min > beta_max);
		if ($countones(r) > 1) return 6;
		for (int i = 0; i < 6; i++) if (r[i]) return i;
		return 6;
	endfunction

	// ------------------------------------------------------------------------------------
	// Covergroups
	// ------------------------------------------------------------------------------------

	// C1-C11: configuration, sampled at every accepted start
	covergroup cg_cfg with function sample(bit m, bit [5:0] bw, bit [5:0] bh, bit [7:0] ai,
	                                       bit [7:0] amin, bit [7:0] amax, bit [7:0] bmin,
	                                       bit [7:0] bmax, bit [7:0] thr,
	                                       bit a_eq, bit b_eq, bit is_def);
		option.per_instance = 1;
		option.name = "C1_C11_configuration";
		cp_mode:     coverpoint m  { bins alg1 = {0}; bins alg2 = {1}; }
		cp_blk_w:    coverpoint bw { bins one = {1}; bins b2_15 = {[2:15]}; bins b16_31 = {[16:31]}; bins max = {32}; }
		cp_blk_h:    coverpoint bh { bins one = {1}; bins b2_15 = {[2:15]}; bins b16_31 = {[16:31]}; bins max = {32}; }
		cp_w_corner: coverpoint bw { bins one = {1}; bins max = {32}; }
		cp_h_corner: coverpoint bh { bins one = {1}; bins max = {32}; }
		x_shape:     cross cp_mode, cp_w_corner, cp_h_corner;
		cp_alpha_i:  coverpoint ai iff (m == 1'b0) {
			bins zero = {0}; bins low = {[1:5]}; bins team = {[6:12]}; bins high = {[13:254]}; bins max = {255}; }
		cp_alpha_min: coverpoint amin iff (m) {
			bins zero = {0}; bins low = {[1:223]}; bins team = {[224:252]}; bins high = {[253:254]}; bins max = {255}; }
		cp_alpha_max: coverpoint amax iff (m) {
			bins zero = {0}; bins low = {[1:223]}; bins team = {[224:252]}; bins high = {[253:254]}; bins max = {255}; }
		cp_alpha_eq: coverpoint a_eq iff (m) { bins equal = {1}; }
		cp_beta_min: coverpoint bmin iff (m) {
			bins zero = {0}; bins low = {[1:3]}; bins team = {[4:48]}; bins high = {[49:254]}; bins max = {255}; }
		cp_beta_max: coverpoint bmax iff (m) {
			bins zero = {0}; bins low = {[1:3]}; bins team = {[4:48]}; bins high = {[49:254]}; bins max = {255}; }
		cp_beta_eq:  coverpoint b_eq iff (m) { bins equal = {1}; }
		cp_edge_thr: coverpoint thr iff (m) {
			bins zero = {0}; bins low = {[1:15]}; bins dflt = {16}; bins high = {[17:254]}; bins max = {255}; }
		cp_default:  coverpoint is_def { bins team_default = {1}; }
		x_default:   cross cp_mode, cp_default;
	endgroup

	// C12: refused starts, one bin per reason
	covergroup cg_bad_start with function sample(int reason, bit [5:0] bw, bit [5:0] bh);
		option.per_instance = 1;
		option.name = "C12_refused_start";
		cp_reason: coverpoint reason {
			bins blk_w_zero = {0}; bins blk_w_big = {1}; bins blk_h_zero = {2}; bins blk_h_big = {3};
			bins alpha_order = {4}; bins beta_order = {5}; bins several = {6}; }
		// The value just above the limit (33) is where an off-by-one in the legality check hides.
		cp_blk_w_bad: coverpoint bw iff (bw == 0 || bw > 32) { bins zero = {0}; bins just_above = {33}; bins far = {[34:63]}; }
		cp_blk_h_bad: coverpoint bh iff (bh == 0 || bh > 32) { bins zero = {0}; bins just_above = {33}; bins far = {[34:63]}; }
	endgroup

	// C13: start while busy, by phase of the run
	covergroup cg_busy_start with function sample(int phase);
		option.per_instance = 1;
		option.name = "C13_start_while_busy";
		cp_phase: coverpoint phase {
			bins reads_pending = {0}; bins writes_pending = {1}; bins done_cycle = {2}; bins computing = {3}; }
	endgroup

	// C14, C15: runs that follow a done or a refused start
	covergroup cg_runs with function sample(bit after_done, int gap, bit mode_changed, bit after_bad);
		option.per_instance = 1;
		option.name = "C14_C15_back_to_back";
		cp_gap:          coverpoint gap iff (after_done) { bins next_cycle = {1}; bins few = {[2:10]}; bins many = {[11:$]}; }
		cp_mode_changed: coverpoint mode_changed iff (after_done) { bins changed = {1}; }
		cp_after_bad:    coverpoint after_bad { bins refused_then_legal = {1}; }
	endgroup

	// C16: stall cycles before each accepted read
	covergroup cg_rd_stall with function sample(int n);
		option.per_instance = 1;
		option.name = "C16_read_stall";
		cp_len: coverpoint n { bins none = {0}; bins one = {1}; bins few = {[2:7]}; bins mid = {[8:63]}; bins many = {[64:$]}; }
	endgroup

	// C17: stall cycles before each accepted write
	covergroup cg_wr_stall with function sample(int n);
		option.per_instance = 1;
		option.name = "C17_write_stall";
		cp_len: coverpoint n { bins none = {0}; bins one = {1}; bins few = {[2:7]}; bins mid = {[8:63]}; bins many = {[64:$]}; }
	endgroup

	// C18, C19: what the two ports do in each busy cycle
	covergroup cg_ports with function sample(int kind, bit backpressure);
		option.per_instance = 1;
		option.name = "C18_C19_read_write_overlap";
		cp_kind: coverpoint kind {
			bins read_only = {0}; bins write_only = {1}; bins both = {2}; bins waiting = {3};
			ignore_bins no_request = {4}; }
		cp_backpressure: coverpoint backpressure { bins reads_paused_by_write_stall = {1}; }
	endgroup

	// C20: reset, by what the chip was doing
	covergroup cg_reset with function sample(int phase);
		option.per_instance = 1;
		option.name = "C20_reset";
		cp_phase: coverpoint phase {
			bins idle = {0}; bins reading = {1}; bins writing = {2}; bins stalled = {3}; bins computing = {4}; }
	endgroup

	// C21, C22: the pixel values the memory returns
	covergroup cg_pixels with function sample(bit [7:0] host, bit [7:0] wm);
		option.per_instance = 1;
		option.name = "C21_C22_pixel_values";
		cp_host: coverpoint host { bins black = {0}; bins grey = {[1:254]}; bins white = {255}; }
		cp_wm:   coverpoint wm   { bins empty = {0}; bins grey = {[1:254]}; bins full = {255}; }
	endgroup

	// C23, C24 (Algorithm 1): branch of f(I), clamped output, per pixel
	covergroup cg_alg1 with function sample(bit linear_part, bit saturated);
		option.per_instance = 1;
		option.name = "C23_C24_alg1_pixels";
		cp_branch:    coverpoint linear_part { bins power_part = {0}; bins linear_part = {1}; }
		cp_saturated: coverpoint saturated   { bins clamped_at_255 = {1}; }
	endgroup

	// C24-C27 (Algorithm 2): block type, edge-rule boundary, edge operator, ratio branch
	covergroup cg_alg2 with function sample(bit is_edge, int boundary, int dominant, bit both_terms,
	                                        int ratio, bit saturated);
		option.per_instance = 1;
		option.name = "C24_C27_alg2_blocks";
		cp_edge:       coverpoint is_edge { bins non_edge = {0}; bins edge_block = {1}; }
		cp_boundary:   coverpoint boundary {
			bins gmu_equals_thr_not_edge = {1}; bins gmu_thr_plus_1_edge = {2}; ignore_bins away = {0}; }
		cp_dominant:   coverpoint dominant { bins gh_sum_larger = {0}; bins gv_sum_larger = {1}; bins equal = {2}; }
		cp_both_terms: coverpoint both_terms { bins max_differs_from_sum = {1}; }
		cp_ratio:      coverpoint ratio iff (!is_edge) { bins sigma_zero = {0}; bins r_equals_1 = {1}; bins r_below_1 = {2}; }
		cp_saturated:  coverpoint saturated { bins clamped_at_255 = {1}; }
	endgroup

	cg_cfg        u_cg_cfg        = new();
	cg_bad_start  u_cg_bad_start  = new();
	cg_busy_start u_cg_busy_start = new();
	cg_runs       u_cg_runs       = new();
	cg_rd_stall   u_cg_rd_stall   = new();
	cg_wr_stall   u_cg_wr_stall   = new();
	cg_ports      u_cg_ports      = new();
	cg_reset      u_cg_reset      = new();
	cg_pixels     u_cg_pixels     = new();
	cg_alg1       u_cg_alg1       = new();
	cg_alg2       u_cg_alg2       = new();

	// ------------------------------------------------------------------------------------
	// State of the current run (ports only)
	// ------------------------------------------------------------------------------------

	// Configuration latched at the accepted start (the inputs may change afterwards)
	logic       c_mode;
	logic [5:0] c_bw, c_bh;
	logic [7:0] c_ai, c_amin, c_amax, c_bmin, c_bmax, c_thr;
	logic       run_active;     // between an accepted start and its done (cleared by reset)

	// Images rebuilt from the accepted reads
	logic [7:0]  host_mem [0:65535];
	logic [7:0]  wm_mem   [0:65535];
	logic        rd_pend;       // a read was accepted in the previous cycle
	logic [15:0] rd_pend_addr;

	// Counters
	int  rd_stall_n, wr_stall_n;  // stall cycles of the pending request
	int  gap_n;                   // cycles since the last done
	logic seen_done;              // a run has ended since reset
	logic prev_bad;               // the last start before this one was refused
	logic prev_mode;              // mode of the previous run

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			run_active   <= 1'b0;
			rd_pend      <= 1'b0;
			rd_pend_addr <= '0;
			rd_stall_n   <= 0;
			wr_stall_n   <= 0;
			gap_n        <= 0;
			seen_done    <= 1'b0;
			prev_bad     <= 1'b0;
			prev_mode    <= 1'b0;
			{c_mode, c_bw, c_bh, c_ai, c_amin, c_amax, c_bmin, c_bmax, c_thr} <= '0;
		end else begin
			if (start_ok) begin
				{c_mode, c_bw, c_bh} <= {mode, blk_w, blk_h};
				{c_ai, c_amin, c_amax, c_bmin, c_bmax, c_thr} <=
					{alpha_i, alpha_min, alpha_max, beta_min, beta_max, edge_thr};
				run_active <= 1'b1;
				prev_bad   <= 1'b0;
				prev_mode  <= mode;
			end else if (start_bad) begin
				prev_bad   <= 1'b1;
			end
			if (done) begin
				run_active <= 1'b0;
				seen_done  <= 1'b1;
			end

			// Read data arrive exactly one cycle after the accepted read
			rd_pend      <= rd_req && rd_gnt;
			rd_pend_addr <= rd_addr;
			if (rd_pend && rd_valid) begin
				host_mem[rd_pend_addr] <= rd_host;
				wm_mem[rd_pend_addr]   <= rd_wm;
			end

			if (rd_req && rd_gnt)                         rd_stall_n <= 0;
			else if (rd_req && rd_stall_n < STALL_MAX)    rd_stall_n <= rd_stall_n + 1;
			if (wr_req && wr_gnt)                         wr_stall_n <= 0;
			else if (wr_req && wr_stall_n < STALL_MAX)    wr_stall_n <= wr_stall_n + 1;

			if (done)                                     gap_n <= 1;
			else if (gap_n != 0 && gap_n < STALL_MAX)     gap_n <= gap_n + 1;
		end
	end

	// Values of the last clock edge, for sampling the reset (the outputs clear asynchronously)
	logic busy_q, rd_req_q, rd_gnt_q, wr_req_q, wr_gnt_q;
	always_ff @(posedge clk) begin
		{busy_q, rd_req_q, rd_gnt_q, wr_req_q, wr_gnt_q} <= {busy, rd_req, rd_gnt, wr_req, wr_gnt};
	end

	// ------------------------------------------------------------------------------------
	// Sampling, once per clock edge out of reset
	// ------------------------------------------------------------------------------------

	always @(posedge clk) begin
		if (rst_n) begin
			if (start_ok) begin
				u_cg_cfg.sample(mode, blk_w, blk_h, alpha_i, alpha_min, alpha_max, beta_min,
				                beta_max, edge_thr, alpha_min == alpha_max, beta_min == beta_max,
				                alpha_i == DEF_AI && alpha_min == DEF_AMIN && alpha_max == DEF_AMAX &&
				                beta_min == DEF_BMIN && beta_max == DEF_BMAX && edge_thr == DEF_THR);
				u_cg_runs.sample(seen_done, gap_n, mode != prev_mode, prev_bad);
			end
			if (start_bad)
				u_cg_bad_start.sample(bad_reason(), blk_w, blk_h);
			if (start && busy)
				u_cg_busy_start.sample(done ? 2 : rd_req ? 0 : wr_req ? 1 : 3);

			if (rd_req && rd_gnt) u_cg_rd_stall.sample(rd_stall_n);
			if (wr_req && wr_gnt) u_cg_wr_stall.sample(wr_stall_n);

			if (busy)
				u_cg_ports.sample((rd_req && rd_gnt && wr_req && wr_gnt) ? 2 :
				                  (rd_req && rd_gnt)                     ? 0 :
				                  (wr_req && wr_gnt)                     ? 1 :
				                  (rd_req || wr_req)                     ? 3 : 4,
				                  wr_req && !wr_gnt && !rd_req);

			if (rd_pend && rd_valid)
				u_cg_pixels.sample(rd_host, rd_wm);

			if (done && run_active)
				analyse_image();
		end
	end

	// C20: reset, sampled when rst_n falls, from the values of the last clock edge
	always @(negedge rst_n) begin
		if (busy_q !== 1'b1)                                          u_cg_reset.sample(0);
		else if ((rd_req_q && !rd_gnt_q) || (wr_req_q && !wr_gnt_q))  u_cg_reset.sample(3);
		else if (rd_req_q)                                            u_cg_reset.sample(1);
		else if (wr_req_q)                                            u_cg_reset.sample(2);
		else                                                          u_cg_reset.sample(4);
	end

	// ------------------------------------------------------------------------------------
	// Image analysis at done: the exact formulas of golden/wm_golden.py, variant 7
	// ------------------------------------------------------------------------------------

	function automatic real alg1_f(int I);
		if (I > 2.2583) return $pow(real'(I), 2.0 / 3.0) / 6.0976;
		else            return real'(I) / 903.3;
	endfunction

	task automatic analyse_image();
		int W, H;
		W = 8 * c_bw;
		H = 8 * c_bh;
		if (!c_mode) begin
			// Algorithm 1: every pixel
			for (int a = 0; a < W * H; a++) begin
				int  I, Wm;
				real v;
				I  = host_mem[a];
				Wm = wm_mem[a];
				v  = I + (c_ai / 256.0) * Wm * alg1_f(I);
				u_cg_alg1.sample(I <= 2, v + 0.5 >= 256.0);
			end
		end else begin
			// Algorithm 2: every 8x8 block
			for (int by = 0; by < c_bh; by++) begin
				for (int bx = 0; bx < c_bw; bx++) begin
					int  S, D, G, GH, GV, gmu, p, gh, gv, boundary, dominant, ratio;
					bit  is_edge, both_terms, sat;
					real mu, sigma, q, E, R, ak, bk;
					S = 0; D = 0; G = 0; GH = 0; GV = 0; both_terms = 0;
					for (int y = 0; y < 8; y++) begin
						for (int x = 0; x < 8; x++) begin
							int a;
							a  = (8 * by + y) * W + (8 * bx + x);
							p  = host_mem[a];
							S += p;
							D += (p >= 128) ? p - 128 : 128 - p;
							gh = (x > 0) ? ((p >= host_mem[a - 1]) ? p - host_mem[a - 1] : host_mem[a - 1] - p) : 0;
							gv = (y > 0) ? ((p >= host_mem[a - W]) ? p - host_mem[a - W] : host_mem[a - W] - p) : 0;
							G  += (gh > gv) ? gh : gv;          // variant 7: max(gh, gv)
							GH += gh;
							GV += gv;
							if (gh > 0 && gv > 0) both_terms = 1;
						end
					end
					gmu      = G / 64;                          // floor(G_mu)
					is_edge  = (gmu > c_thr);
					boundary = (gmu == c_thr) ? 1 : (gmu == c_thr + 1) ? 2 : 0;
					dominant = (GH > GV) ? 0 : (GV > GH) ? 1 : 2;
					mu       = S / 16384.0;
					sigma    = 2.0 * D / 16384.0;
					q        = (mu - 0.5) * (mu - 0.5);         // variant 7: (mu - 0.5)^2
					E        = $exp(-q);
					R        = (sigma <= E) ? 1.0 : E / sigma;
					ratio    = (D == 0) ? 0 : (sigma <= E) ? 1 : 2;
					if (is_edge) begin                          // variant 7: (alpha_min, beta_max)
						ak = c_amin / 256.0;
						bk = c_bmax / 256.0;
					end else begin
						ak = c_amin / 256.0 + (c_amax - c_amin) / 256.0 * R;
						bk = c_bmin / 256.0 + (c_bmax - c_bmin) / 256.0 * sigma * (1.0 - E);
					end
					sat = 0;
					for (int y = 0; y < 8; y++)
						for (int x = 0; x < 8; x++) begin
							int a;
							a = (8 * by + y) * W + (8 * bx + x);
							if (ak * host_mem[a] + bk * wm_mem[a] + 0.5 >= 256.0) sat = 1;
						end
`ifdef WM_COV_DEBUG
					$display("COVDBG %0d %0d S=%0d D=%0d G=%0d gmu=%0d is_edge=%0d ak=%.4f bk=%.4f",
					         bx, by, S, D, G, gmu, is_edge, ak, bk);
`endif
					u_cg_alg2.sample(is_edge, boundary, dominant, both_terms, ratio, sat);
				end
			end
		end
	endtask

endmodule
