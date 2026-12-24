// wm_tb_pkg.sv - Class-based verification environment for wm_top (Stage B, B.1).
//
// Structure (as in the HW4 template):
//   wm_cfg        transaction: one start (configuration + host and watermark images)
//   wm_generator  makes wm_cfg objects (constrained random or directed) -> mailbox -> driver
//   wm_driver     drives start and the nine configuration inputs (random while busy = 1)
//   wm_mem        memory model: grants, and the read data exactly one cycle after each
//                 accepted read (random data on rd_host/rd_wm when rd_valid = 0)
//   wm_monitor    samples the ports -> events (start, busy, write, done, cfg_err, reset)
//   wm_ref        reference model in SystemVerilog (real, $pow, $exp), both algorithms,
//                 variant 7 of group 40, written from golden/wm_golden.py
//   wm_scoreboard checks every event against the spec and the reference model (+-2)
//   wm_env        builds everything, forks the run tasks, watchdog
//   wm_test       the tests (+TEST=<name>, +TEST=all for the regression)
// Only the ports of wm_top are used (no hierarchical references into the DUT).
`timescale 1ns/1ps
package wm_tb_pkg;

	// ------------------------------------------------------------------ constants
	localparam int TOL = 2;                     // allowed |got - exact| per pixel (spec 2.4)
	localparam int MAX_PRINT = 10;              // mismatches printed per run
	// Team card of group 40 (golden: team --group 40), variant 7
	localparam bit EDGE_OP  = 1;                // g = max(gh, gv)
	localparam bit EDGE_FAC = 1;                // edge block: alpha_k = alpha_min, beta_k = beta_max
	localparam bit MU_SCALE = 1;                // q = (mu - 0.5)^2
	localparam byte unsigned DEF_ALPHA_I = 6, DEF_ALPHA_MIN = 228, DEF_ALPHA_MAX = 246,
	                         DEF_BETA_MIN = 7, DEF_BETA_MAX = 33, DEF_EDGE_THR = 16;

	typedef enum {CFG_LEGAL, CFG_ILLEGAL, CFG_DEFAULT} cfg_kind_e;
	typedef enum {IMG_RANDOM, IMG_FLAT, IMG_CHECKER, IMG_GRADIENT, IMG_BLOCKY, IMG_SMOOTH,
	              IMG_MIXED, IMG_FILE} img_kind_e;
	typedef enum {GNT_ALWAYS, GNT_RANDOM, GNT_BURSTS} gnt_e;

	string img_dir = "tb/img";                   // +IMG_DIR=<dir> overrides
	int    n_sva_errors = 0;                     // failed assertions, counted by wm_sva

	// ------------------------------------------------------------------ transaction
	class wm_cfg;
		rand bit        mode;
		rand bit [5:0]  blk_w, blk_h;
		rand bit [7:0]  alpha_i, alpha_min, alpha_max, beta_min, beta_max, edge_thr;

		cfg_kind_e      kind = CFG_LEGAL;
		int             max_blk = 4;             // size limit of random legal configurations
		img_kind_e      host_kind = IMG_MIXED, wm_kind = IMG_RANDOM;
		byte unsigned   host_flat = 128, wm_flat = 0;
		string          host_file, wm_file;      // for IMG_FILE (hex, one byte per line)
		byte unsigned   host[], wm[];

		constraint c_legal {
			(kind != CFG_ILLEGAL) -> {
				blk_w inside {[1:32]};  blk_h inside {[1:32]};
				blk_w <= max_blk;       blk_h <= max_blk;
				alpha_min <= alpha_max; beta_min <= beta_max;
			}
		}
		constraint c_illegal {
			(kind == CFG_ILLEGAL) -> !(blk_w inside {[1:32]} && blk_h inside {[1:32]} &&
			                           alpha_min <= alpha_max && beta_min <= beta_max);
		}
		constraint c_default {
			(kind == CFG_DEFAULT) -> {
				alpha_i == DEF_ALPHA_I;     alpha_min == DEF_ALPHA_MIN; alpha_max == DEF_ALPHA_MAX;
				beta_min == DEF_BETA_MIN;   beta_max == DEF_BETA_MAX;   edge_thr == DEF_EDGE_THR;
			}
		}
		// The size limits are hit often: 1 and max_blk
		constraint c_sizes {
			blk_w dist {1 := 2, [2:31] :/ 5, 32 := 1};
			blk_h dist {1 := 2, [2:31] :/ 5, 32 := 1};
		}
		// Refused configurations: legal sizes (then the alpha or beta order is wrong) and the
		// illegal sizes 0, 33 and 34..63
		constraint c_illegal_sizes {
			blk_w dist {0 := 2, [1:32] :/ 8, 33 := 2, [34:63] :/ 2};
			blk_h dist {0 := 2, [1:32] :/ 8, 33 := 2, [34:63] :/ 2};
		}

		// Only the size distribution that fits the kind is active
		function void pre_randomize();
			c_sizes.constraint_mode(kind != CFG_ILLEGAL);
			c_illegal_sizes.constraint_mode(kind == CFG_ILLEGAL);
		endfunction

		function bit is_legal();
			return (blk_w >= 1 && blk_w <= 32 && blk_h >= 1 && blk_h <= 32 &&
			        alpha_min <= alpha_max && beta_min <= beta_max);
		endfunction

		function int width();  return 8 * blk_w; endfunction
		function int height(); return 8 * blk_h; endfunction

		function void set(bit m, int bw, int bh, int ai, int amin, int amax, int bmin, int bmax,
		                  int thr);
			mode = m; blk_w = bw; blk_h = bh; alpha_i = ai; alpha_min = amin; alpha_max = amax;
			beta_min = bmin; beta_max = bmax; edge_thr = thr;
		endfunction

		function void set_default(bit m, int bw, int bh);
			set(m, bw, bh, DEF_ALPHA_I, DEF_ALPHA_MIN, DEF_ALPHA_MAX, DEF_BETA_MIN, DEF_BETA_MAX,
			    DEF_EDGE_THR);
		endfunction

		// Images: W x H, raster order (address = y * W + x, spec rule 3)
		function void make_images();
			if (!is_legal()) begin host = new[0]; wm = new[0]; return; end
			fill(host, host_kind, host_flat, host_file);
			fill(wm,   wm_kind,   wm_flat,   wm_file);
		endfunction

		function void fill(ref byte unsigned img[], input img_kind_e k, byte unsigned flat,
		                   string file);
			int W = width(), H = height();
			int kind_of_block[];
			img = new[W * H];
			if (k == IMG_FILE) begin
				load_file(img, file);
				return;
			end
			// IMG_MIXED: every 8x8 block gets its own kind, so one image covers many block types
			kind_of_block = new[blk_w * blk_h];
			foreach (kind_of_block[i])
				kind_of_block[i] = (k == IMG_MIXED) ? $urandom_range(5) : int'(k);
			for (int by = 0; by < H / 8; by++) begin
				for (int bx = 0; bx < W / 8; bx++) begin
					int  bk   = kind_of_block[by * blk_w + bx];
					int  base = $urandom_range(255);
					int  lvl  = (k == IMG_MIXED) ? pick_level() : base;
					for (int y = 0; y < 8; y++) begin
						for (int x = 0; x < 8; x++) begin
							int X = bx * 8 + x, Y = by * 8 + y, v;
							case (bk)
								0: v = $urandom_range(255);                              // random
								1: v = (k == IMG_FLAT) ? flat : lvl;                     // flat
								2: v = ((X ^ Y) & 1) ? 255 : 0;                          // checkerboard
								3: v = (X * 255 / ((W > 1) ? W - 1 : 1) + Y) % 256;     // gradient
								4: v = lvl;                                              // flat per block
								default: v = clip(base + int'($urandom_range(16)) - 8); // smooth
							endcase
							img[Y * W + X] = v;
						end
					end
				end
			end
		endfunction

		// Levels that hit the corners of Algorithm 2: black, white, mid-grey (mu = 0.5)
		static function int pick_level();
			case ($urandom_range(5))
				0: return 0;
				1: return 255;
				2: return 128;
				default: return $urandom_range(255);
			endcase
		endfunction

		static function int clip(int v);
			return (v < 0) ? 0 : ((v > 255) ? 255 : v);
		endfunction

		static function void load_file(ref byte unsigned img[], input string file);
			logic [7:0] mem [0:65535];
			string path = {img_dir, "/", file};
			int    fd   = $fopen(path, "r");
			if (fd == 0) begin
				// Started from another folder: a generated picture instead, so a correct design still
				// passes and every pixel is still checked against the reference model.
				$display("NOTE: %s not found (run from the top folder, or set +IMG_DIR): generated image used", path);
				foreach (img[i]) img[i] = 8'((i * 7 + (i / 64) * 13 + (i % 5) * 29) % 256);
				return;
			end
			$fclose(fd);
			foreach (mem[i]) mem[i] = 8'h00;
			$readmemh(path, mem);
			foreach (img[i]) img[i] = mem[i];
		endfunction

		function string sprint();
			return $sformatf("mode=%0d blk=%0dx%0d alpha_i=%0d alpha=[%0d,%0d] beta=[%0d,%0d] edge_thr=%0d%s",
			                 mode, blk_w, blk_h, alpha_i, alpha_min, alpha_max, beta_min, beta_max,
			                 edge_thr, is_legal() ? "" : " (illegal)");
		endfunction
	endclass

	// ------------------------------------------------------------------ reference model
	// Exact rule of the spec (Section 2), the same computations as golden/wm_golden.py.
	class wm_ref;
		// Algorithm 1: f(I) = I^(2/3) / 6.0976 for I > 2.2583, else I / 903.3
		static function real alg1_f(real I);
			return (I > 2.2583) ? $pow(I, 2.0 / 3.0) / 6.0976 : I / 903.3;
		endfunction

		// min(255, floor(v + 0.5)) for v >= 0 (Python int() of a positive number)
		static function int round_clamp(real v);
			real r = $floor(v + 0.5);
			return (r > 255.0) ? 255 : int'(r);
		endfunction

		static function int alg1_pixel(int I, int W, int alpha_i);
			return round_clamp(real'(I) + (real'(alpha_i) / 256.0) * real'(W) * alg1_f(real'(I)));
		endfunction

		// Expected image for configuration c and the images host / wm
		static function void compute(bit mode, int bw, int bh, int alpha_i, int amin, int amax,
		                             int bmin, int bmax, int thr, const ref byte unsigned host[],
		                             const ref byte unsigned wm[], ref int exp[]);
			int W = 8 * bw;
			exp = new[W * 8 * bh];
			if (mode == 0) begin
				foreach (exp[a]) exp[a] = alg1_pixel(host[a], wm[a], alpha_i);
				return;
			end
			for (int by = 0; by < bh; by++)
				for (int bx = 0; bx < bw; bx++) begin
					real ak, bk;
					block_factors(host, W, bx, by, amin, amax, bmin, bmax, thr, ak, bk);
					for (int y = 0; y < 8; y++)
						for (int x = 0; x < 8; x++) begin
							int a = (by * 8 + y) * W + bx * 8 + x;
							exp[a] = round_clamp(ak * real'(host[a]) + bk * real'(wm[a]));
						end
				end
		endfunction

		// Algorithm 2, one 8x8 block (golden block_stats)
		static function void block_factors(const ref byte unsigned host[], input int W, int bx,
		                                   int by, int amin, int amax, int bmin, int bmax, int thr,
		                                   output real ak, output real bk);
			int  S = 0, D = 0, G = 0;
			real mu, sigma, q, E, R, a_min, a_max, b_min, b_max;
			bit  is_edge;
			for (int y = 0; y < 8; y++)
				for (int x = 0; x < 8; x++) begin
					int p  = host[(by * 8 + y) * W + bx * 8 + x];
					int gh = (x > 0) ? iabs(p - host[(by * 8 + y) * W + bx * 8 + x - 1]) : 0;
					int gv = (y > 0) ? iabs(p - host[(by * 8 + y - 1) * W + bx * 8 + x]) : 0;
					S += p;
					D += iabs(p - 128);
					G += EDGE_OP ? ((gh > gv) ? gh : gv) : gh + gv;
				end
			mu      = real'(S) / (64.0 * 256.0);
			sigma   = 2.0 * real'(D) / (64.0 * 256.0);
			is_edge = ((G / 64) > thr);                       // floor(G_mu) > edge_thr
			q       = MU_SCALE ? (mu - 0.5) * (mu - 0.5) : (2.0 * mu - 1.0) * (2.0 * mu - 1.0);
			E       = $exp(-q);
			R       = (sigma <= E) ? 1.0 : E / sigma;          // min(1, e^-q / sigma)
			a_min = amin / 256.0; a_max = amax / 256.0; b_min = bmin / 256.0; b_max = bmax / 256.0;
			if (is_edge) begin
				if (EDGE_FAC) begin ak = a_min; bk = b_max; end
				else          begin ak = a_max; bk = b_min; end
			end else begin
				ak = a_min + (a_max - a_min) * R;
				bk = b_min + (b_max - b_min) * sigma * (1.0 - E);
			end
		endfunction

		static function int iabs(int v); return (v < 0) ? -v : v; endfunction
	endclass

	// ------------------------------------------------------------------ monitor events
	typedef enum {EV_RESET, EV_START, EV_BUSY_RISE, EV_BUSY_FALL, EV_WRITE, EV_DONE,
	              EV_CFG_ERR} ev_kind_e;

	class wm_ev;
		ev_kind_e    kind;
		longint      cyc;                         // clock edge where it was sampled
		bit [15:0]   addr;
		bit [7:0]    data;
		bit          mode;                        // start: the sampled configuration
		bit [5:0]    bw, bh;
		bit [7:0]    ai, amin, amax, bmin, bmax, thr;
	endclass

	// ------------------------------------------------------------------ generator
	class wm_generator;
		mailbox #(wm_cfg) mbx;
		int               n_created;

		function new(mailbox #(wm_cfg) mbx);
			this.mbx = mbx;
		endfunction

		// A constrained-random configuration with images (not sent)
		function wm_cfg make(cfg_kind_e kind = CFG_LEGAL, int max_blk = 4, int mode = -1);
			wm_cfg c = new();
			c.kind    = kind;
			c.max_blk = max_blk;
			if (mode < 0) begin
				if (!c.randomize()) $fatal(1, "wm_cfg randomize failed");
			end else begin
				if (!c.randomize() with { mode == local::mode[0]; }) $fatal(1, "wm_cfg randomize failed");
			end
			c.wm_kind = ($urandom_range(3) == 0) ? IMG_MIXED : IMG_RANDOM;
			c.make_images();
			n_created++;
			return c;
		endfunction

		task send(wm_cfg c);
			mbx.put(c);
		endtask
	endclass

	// ------------------------------------------------------------------ memory model + grants
	class wm_mem;
		virtual wm_if.TB vif;
		byte unsigned    host[], wm[];
		int              npix;
		gnt_e            rd_pat = GNT_ALWAYS, wr_pat = GNT_ALWAYS;
		int              rd_p = 70, wr_p = 70;      // percent of cycles with a grant (random)
		bit              rd_gnt_q, wr_gnt_q;
		int              rd_burst, wr_burst;
		longint          n_reads, n_bad_reads;

		function new(virtual wm_if.TB vif);
			this.vif = vif;
		endfunction

		function void load(wm_cfg c);
			host = c.host;
			wm   = c.wm;
			npix = c.host.size();
		endfunction

		function void set_grants(gnt_e rp, int rpp, gnt_e wp, int wpp);
			rd_pat = rp; rd_p = rpp; wr_pat = wp; wr_p = wpp;
		endfunction

		// Slow-down of the grant pattern, for the watchdog
		function int slowdown();
			int f = 1;
			if (rd_pat != GNT_ALWAYS) f = (rd_p > 0) ? 100 / rd_p + 1 : 100;
			if (wr_pat != GNT_ALWAYS && wr_p > 0 && 100 / wr_p + 1 > f) f = 100 / wr_p + 1;
			if (rd_pat == GNT_BURSTS || wr_pat == GNT_BURSTS) f *= 2;
			return f;
		endfunction

		static function bit next_gnt(gnt_e pat, int p, ref int burst);
			case (pat)
				GNT_ALWAYS: return 1'b1;
				GNT_RANDOM: return ($urandom_range(99) < p);
				default: begin                                   // GNT_BURSTS
					if (burst > 0) begin burst--; return 1'b0; end
					if ($urandom_range(199) == 0) begin burst = $urandom_range(200, 64); return 1'b0; end
					return ($urandom_range(99) < p);
				end
			endcase
		endfunction

		task run();
			forever begin
				@(vif.cb);
				if (!vif.rst_n) begin
					rd_gnt_q = 0; wr_gnt_q = 0; rd_burst = 0; wr_burst = 0;
					vif.cb.rd_gnt <= 0; vif.cb.wr_gnt <= 0; vif.cb.rd_valid <= 0;
					vif.cb.rd_host <= $urandom; vif.cb.rd_wm <= $urandom;
					continue;
				end
				// A read is accepted at this edge when rd_req was 1 together with our grant
				if (vif.cb.rd_req && rd_gnt_q) begin
					int a = vif.cb.rd_addr;
					n_reads++;
					vif.cb.rd_valid <= 1'b1;
					if (a < npix) begin
						vif.cb.rd_host <= host[a];
						vif.cb.rd_wm   <= wm[a];
					end else begin
						n_bad_reads++;
						if (n_bad_reads <= MAX_PRINT)
							$error("[MEM] read outside the image: addr %0d, image has %0d pixels", a, npix);
						vif.cb.rd_host <= $urandom;
						vif.cb.rd_wm   <= $urandom;
					end
				end else begin
					vif.cb.rd_valid <= 1'b0;
					vif.cb.rd_host  <= $urandom;                // garbage outside rd_valid (rule 4)
					vif.cb.rd_wm    <= $urandom;
				end
				rd_gnt_q = next_gnt(rd_pat, rd_p, rd_burst);
				wr_gnt_q = next_gnt(wr_pat, wr_p, wr_burst);
				vif.cb.rd_gnt <= rd_gnt_q;
				vif.cb.wr_gnt <= wr_gnt_q;
			end
		endtask
	endclass

	// ------------------------------------------------------------------ driver
	class wm_driver;
		virtual wm_if.TB  vif;
		mailbox #(wm_cfg) mbx;
		wm_mem            mem;
		bit               spam_start;     // start pulses while busy (must be ignored, rule 2.3)
		bit               back_to_back;   // next start in the first idle cycle after done
		int               n_driven, n_spam;
		bit               start_q;
		int               hold;           // idle cycles after a start before the next one

		function new(virtual wm_if.TB vif, mailbox #(wm_cfg) mbx, wm_mem mem);
			this.vif = vif; this.mbx = mbx; this.mem = mem;
		endfunction

		task drive_cfg(wm_cfg c);
			vif.cb.mode      <= c.mode;
			vif.cb.blk_w     <= c.blk_w;
			vif.cb.blk_h     <= c.blk_h;
			vif.cb.alpha_i   <= c.alpha_i;
			vif.cb.alpha_min <= c.alpha_min;
			vif.cb.alpha_max <= c.alpha_max;
			vif.cb.beta_min  <= c.beta_min;
			vif.cb.beta_max  <= c.beta_max;
			vif.cb.edge_thr  <= c.edge_thr;
		endtask

		// All nine configuration inputs random, legal or not (the DUT must use its latched copy)
		task drive_random();
			vif.cb.mode      <= $urandom;
			vif.cb.blk_w     <= $urandom;
			vif.cb.blk_h     <= $urandom;
			vif.cb.alpha_i   <= $urandom;
			vif.cb.alpha_min <= $urandom;
			vif.cb.alpha_max <= $urandom;
			vif.cb.beta_min  <= $urandom;
			vif.cb.beta_max  <= $urandom;
			vif.cb.edge_thr  <= $urandom;
		endtask

		wm_cfg            pending;

		function void flush();
			wm_cfg c;
			pending = null;
			while (mbx.try_get(c)) ;
		endfunction

		task run();
			forever begin
				@(vif.cb);
				if (!vif.rst_n) begin
					vif.cb.start <= 1'b0;
					start_q = 0; hold = 0;
					continue;
				end
				if (pending == null) void'(mbx.try_get(pending));
				if (hold > 0) hold--;
				// busy = 0 in the cycle that just ended (and no start of ours in it), or done in
				// it (then the next cycle is idle): the next cycle can take a start.
				if (pending != null && !start_q && hold == 0 &&
				    (!vif.cb.busy || (back_to_back && vif.cb.done))) begin
					drive_cfg(pending);
					vif.cb.start <= 1'b1;
					if (pending.is_legal()) mem.load(pending);
					start_q  = 1;
					hold     = pending.is_legal() ? 1 : 3;     // cfg_err comes within 2 cycles
					n_driven++;
					pending  = null;
				end else if (spam_start && vif.cb.busy && !vif.cb.done && !start_q) begin
					// busy now and no done: the next cycle is busy too, so this start is ignored
					// half legal (must not restart the run), half illegal (must not raise cfg_err)
					wm_cfg c = new();
					if ($urandom_range(1))
						c.set($urandom, $urandom_range(32, 1), $urandom_range(32, 1), $urandom, 0, 255,
						      0, 255, $urandom);
					else
						c.set($urandom, ($urandom_range(1) ? 0 : $urandom_range(63, 33)),
						      $urandom_range(32, 1), $urandom, 200, 100, 0, 255, $urandom);
					drive_cfg(c);
					vif.cb.start <= 1'b1;
					start_q = 1;
					n_spam++;
				end else begin
					vif.cb.start <= 1'b0;
					start_q = 0;
					drive_random();
				end
			end
		endtask
	endclass

	// ------------------------------------------------------------------ monitor
	class wm_monitor;
		virtual wm_if.MON mon_vif;
		mailbox #(wm_ev)  mbx;
		longint           cyc;

		function new(virtual wm_if.MON mon_vif, mailbox #(wm_ev) mbx);
			this.mon_vif = mon_vif; this.mbx = mbx;
		endfunction

		function void send(ev_kind_e k);
			wm_ev e = new();
			e.kind = k; e.cyc = cyc;
			e.addr = mon_vif.mon_cb.wr_addr; e.data = mon_vif.mon_cb.wr_data;
			e.mode = mon_vif.mon_cb.mode; e.bw = mon_vif.mon_cb.blk_w; e.bh = mon_vif.mon_cb.blk_h;
			e.ai = mon_vif.mon_cb.alpha_i; e.amin = mon_vif.mon_cb.alpha_min;
			e.amax = mon_vif.mon_cb.alpha_max; e.bmin = mon_vif.mon_cb.beta_min;
			e.bmax = mon_vif.mon_cb.beta_max; e.thr = mon_vif.mon_cb.edge_thr;
			void'(mbx.try_put(e));
		endfunction

		task run();
			bit busy_q, in_reset;
			forever begin
				@(mon_vif.mon_cb);
				cyc++;
				if (!mon_vif.rst_n) begin
					if (!in_reset) send(EV_RESET);
					in_reset = 1; busy_q = 0;
					continue;
				end
				in_reset = 0;
				if (mon_vif.mon_cb.start && !mon_vif.mon_cb.busy) send(EV_START);
				if (mon_vif.mon_cb.busy && !busy_q)               send(EV_BUSY_RISE);
				if (!mon_vif.mon_cb.busy && busy_q)               send(EV_BUSY_FALL);
				if (mon_vif.mon_cb.wr_req && mon_vif.mon_cb.wr_gnt) send(EV_WRITE);
				if (mon_vif.mon_cb.done)                          send(EV_DONE);
				if (mon_vif.mon_cb.cfg_err)                       send(EV_CFG_ERR);
				busy_q = mon_vif.mon_cb.busy;
			end
		endtask
	endclass

	// ------------------------------------------------------------------ scoreboard
	class wm_scoreboard;
		mailbox #(wm_ev) mbx;
		wm_mem           mem;
		// current run
		bit              active;
		int              exp[];
		bit              written[];
		int              npix, run_w, n_written, run_err;
		longint          start_cyc, last_wr_cyc, limit;
		bit              run_mode;
		// expectations with a deadline
		bit              wait_rise, wait_err;
		longint          rise_cyc, err_deadline;
		// totals
		int              n_errors, n_runs, n_refused, n_finished, n_aborted;
		longint          n_checks;
		int              max_diff;
		bit              debug;            // +DEBUG: print every event but writes

		function new(mailbox #(wm_ev) mbx, wm_mem mem);
			this.mbx = mbx; this.mem = mem;
		endfunction

		function void error(string msg);
			n_errors++;
			run_err++;
			if (n_errors <= 50) $error("[SB] %s", msg);
		endfunction

		task run();
			wm_ev e;
			forever begin
				mbx.get(e);
				if (debug && e.kind != EV_WRITE)
					$display("[SB] cycle %0d: %s (blk %0dx%0d mode %0d) written %0d/%0d", e.cyc, e.kind.name(),
					         e.bw, e.bh, e.mode, n_written, npix);
				tick(e.cyc);
				case (e.kind)
					EV_RESET:     on_reset();
					EV_START:     on_start(e);
					EV_BUSY_RISE: on_busy_rise(e);
					EV_BUSY_FALL: ;                           // timing checked by the SVA (rule 6)
					EV_WRITE:     on_write(e);
					EV_DONE:      on_done(e);
					EV_CFG_ERR:   on_cfg_err(e);
				endcase
			end
		endtask

		// Called every cycle by the env (and before every event): deadlines and the watchdog
		function void tick(longint now);
			if (wait_rise && now > rise_cyc) begin
				error($sformatf("busy did not rise in the cycle after the accepted start (cycle %0d)", rise_cyc - 1));
				wait_rise = 0;
				if (active) begin active = 0; n_finished++; end
			end
			if (wait_err && now > err_deadline) begin
				error($sformatf("no cfg_err within 2 cycles of the refused start at cycle %0d", err_deadline - 2));
				wait_err = 0;
				n_finished++;
			end
			if (active && now - start_cyc > limit) begin
				error($sformatf("watchdog: run started at cycle %0d has no done after %0d cycles (%0d of %0d pixels written)",
				                start_cyc, limit, n_written, npix));
				active = 0;
				n_finished++;
			end
		endfunction

		function void on_reset();
			if (active) n_aborted++;
			active = 0; wait_rise = 0; wait_err = 0;
		endfunction

		function void on_start(wm_ev e);
			bit legal = (e.bw >= 1 && e.bw <= 32 && e.bh >= 1 && e.bh <= 32 &&
			             e.amin <= e.amax && e.bmin <= e.bmax);
			if (active) begin
				error($sformatf("start accepted at cycle %0d (busy = 0) while a run is still in progress", e.cyc));
				active = 0;
				n_finished++;
			end
			if (!legal) begin
				wait_err = 1;
				err_deadline = e.cyc + 2;
				n_refused++;
				return;
			end
			npix  = 64 * e.bw * e.bh;
			run_w = 8 * e.bw;
			if (npix != mem.npix) begin
				error($sformatf("start accepted at cycle %0d with a %0dx%0d image the testbench did not load (was busy 0 too early?)",
				                e.cyc, e.bw, e.bh));
				return;
			end
			wm_ref::compute(e.mode, e.bw, e.bh, e.ai, e.amin, e.amax, e.bmin, e.bmax, e.thr,
			                mem.host, mem.wm, exp);
			written     = new[npix];
			n_written   = 0;
			run_err     = 0;
			run_mode    = e.mode;
			active      = 1;
			start_cyc   = e.cyc;
			last_wr_cyc = e.cyc;
			limit       = longint'(60) * npix * mem.slowdown() + 20000;
			wait_rise   = 1;
			rise_cyc    = e.cyc + 1;
			n_runs++;
		endfunction

		function void on_busy_rise(wm_ev e);
			if (wait_rise && e.cyc == rise_cyc) begin
				wait_rise = 0;
				return;
			end
			error($sformatf("busy rose at cycle %0d without an accepted start in the cycle before", e.cyc));
		endfunction

		function void on_write(wm_ev e);
			int d;
			if (!active) begin
				error($sformatf("write to %0d at cycle %0d outside a run", e.addr, e.cyc));
				return;
			end
			last_wr_cyc = e.cyc;
			if (e.addr >= npix) begin
				error($sformatf("write outside the image: addr %0d, image has %0d pixels", e.addr, npix));
				return;
			end
			if (written[e.addr]) begin
				error($sformatf("pixel %0d (x=%0d y=%0d) written twice", e.addr, e.addr % run_w, e.addr / run_w));
				return;
			end
			written[e.addr] = 1;
			n_written++;
			n_checks++;
			d = int'(e.data) - exp[e.addr];
			if (d < 0) d = -d;
			if (d > max_diff) max_diff = d;
			if (d > TOL)
				error($sformatf("pixel %0d (x=%0d y=%0d, block %0d,%0d): got %0d, expected %0d (+-%0d), mode %0d",
				                e.addr, e.addr % run_w, e.addr / run_w, (e.addr % run_w) / 8,
				                (e.addr / run_w) / 8, e.data, exp[e.addr], TOL, run_mode));
		endfunction

		function void on_done(wm_ev e);
			if (!active) begin
				error($sformatf("done at cycle %0d without a run", e.cyc));
				return;
			end
			if (n_written != npix)
				error($sformatf("done with %0d of %0d pixels written", n_written, npix));
			if (e.cyc - last_wr_cyc > 16)
				error($sformatf("done %0d cycles after the last write (max 16)", e.cyc - last_wr_cyc));
			active = 0;
			n_finished++;
		endfunction

		function void on_cfg_err(wm_ev e);
			if (wait_err && e.cyc <= err_deadline) begin
				wait_err = 0;
				n_finished++;
				return;
			end
			error($sformatf("cfg_err at cycle %0d without a refused start in the 2 cycles before", e.cyc));
		endfunction

		function void report(string name);
			$display("[SB] %s: %0d runs, %0d refused starts, %0d pixel checks, largest |diff| %0d, %0d errors",
			         name, n_runs, n_refused, n_checks, max_diff, n_errors);
		endfunction
	endclass

	// ------------------------------------------------------------------ environment
	class wm_env;
		virtual wm_if.TB   tb_vif;
		virtual wm_if.MON  mon_vif;
		mailbox #(wm_cfg)  gen2drv;
		mailbox #(wm_ev)   mon2sb;
		wm_generator       gen;
		wm_mem             mem;
		wm_driver          drv;
		wm_monitor         mon;
		wm_scoreboard      sb;

		function new(virtual wm_if.TB tb_vif, virtual wm_if.MON mon_vif);
			this.tb_vif = tb_vif; this.mon_vif = mon_vif;
			gen2drv = new(1);
			mon2sb  = new();
			gen = new(gen2drv);
			mem = new(tb_vif);
			drv = new(tb_vif, gen2drv, mem);
			mon = new(mon_vif, mon2sb);
			sb  = new(mon2sb, mem);
		endfunction

		task run();
			fork
				mem.run();
				drv.run();
				mon.run();
				sb.run();
				forever begin                     // deadlines and watchdog, every cycle
					@(mon_vif.mon_cb);
					sb.tick(mon.cyc);
				end
			join_none
		endtask

		task reset(int n = 5);
			// rst_n changes 3 ns after the clock edge, away from it (spec 6.4)
			#3ns tb_vif.rst_n = 1'b0;
			repeat (n) @(tb_vif.cb);
			#3ns tb_vif.rst_n = 1'b1;
			repeat (2) @(tb_vif.cb);
		endtask

		task cycles(int n);
			repeat (n) @(tb_vif.cb);
		endtask

		// One start; returns when it ended (done, cfg_err, a missed deadline or the watchdog)
		int max_run_cycles = 3_000_000;          // +MAX_RUN_CYCLES=<n>

		task do_run(wm_cfg c);
			int target = sb.n_finished + 1;
			bit timed_out = 0;
			gen.send(c);
			// The outer fork isolates "disable fork": it must not kill the env's run() threads,
			// which are children of the same initial process.
			fork begin
				fork
					wait (sb.n_finished >= target);
					begin
						cycles(max_run_cycles);
						timed_out = 1;
					end
				join_any
				disable fork;
			end join
			if (timed_out) begin
				sb.error($sformatf("timeout: the run did not end in %0d cycles (%s)", max_run_cycles, c.sprint()));
				drv.flush();
				sb.active = 0;
				reset();
			end
			cycles(2);
		endtask
	endclass

	// ------------------------------------------------------------------ tests
	class wm_test;
		wm_env env;
		int    n_tests, n_failed;
		string summary[$];

		function new(wm_env env);
			this.env = env;
		endfunction

		task run(string name);
			string all[$] = '{"default_cfg", "real_images", "random", "sizes", "illegal",
			                  "start_while_busy", "back_to_back", "reset_mid_run", "reset_sweep",
			                  "corners", "stalls", "random_big", "exact_cases",
			                  "level_sweep"};
			if (name == "all") foreach (all[i]) one(all[i]);
			else one(name);
			$display("==================================================================");
			foreach (summary[i]) $display("%s", summary[i]);
			$display("TOTAL: %0d tests, %0d passed, %0d failed -> %s", n_tests, n_tests - n_failed,
			         n_failed, n_failed ? "FAIL" : "PASS");
			$display("==================================================================");
		endtask

		task one(string name);
			int e0 = env.sb.n_errors, r0 = env.sb.n_runs, c0 = env.sb.n_refused;
			longint k0 = env.sb.n_checks;
			longint bad0 = env.mem.n_bad_reads;
			int sva0 = n_sva_errors, n_err;
			string line;
			$display("---- TEST %s ----", name);
			env.drv.spam_start = 0; env.drv.back_to_back = 0;
			env.mem.set_grants(GNT_ALWAYS, 100, GNT_ALWAYS, 100);
			env.sb.max_diff = 0;
			env.reset();
			case (name)
				"default_cfg":      t_default_cfg();
				"real_images":      t_real_images();
				"random":           t_random(40, 4);
				"random_big":       t_random(6, 32);
				"sizes":            t_sizes();
				"illegal":          t_illegal();
				"start_while_busy": t_start_while_busy();
				"back_to_back":     t_back_to_back();
				"reset_mid_run":    t_reset_mid_run();
				"reset_sweep":      t_reset_sweep();
				"corners":          t_corners();
				"stalls":           t_stalls();
				"exact_cases":      t_exact_cases();
				"level_sweep":      t_level_sweep();
				default: $fatal(1, "unknown test %s", name);
			endcase
			env.cycles(5);
			n_tests++;
			// a test passes only without scoreboard, memory and assertion errors
			n_err = env.sb.n_errors - e0 + int'(env.mem.n_bad_reads - bad0) + n_sva_errors - sva0;
			if (n_err != 0) n_failed++;
			line = $sformatf("TEST %-17s %s  (runs %0d, refused %0d, pixel checks %0d, largest |diff| %0d, errors %0d)",
			                 name, (n_err != 0) ? "FAIL" : "PASS",
			                 env.sb.n_runs - r0, env.sb.n_refused - c0, env.sb.n_checks - k0,
			                 env.sb.max_diff, n_err);
			summary.push_back(line);
			$display("%s", line);
		endtask

		// a legal run with the given settings and images
		task legal(bit m, int bw, int bh, img_kind_e hk = IMG_MIXED, img_kind_e wk = IMG_RANDOM,
		           int hflat = 128, int wflat = 0);
			wm_cfg c = new();
			c.set_default(m, bw, bh);
			c.host_kind = hk; c.wm_kind = wk; c.host_flat = hflat; c.wm_flat = wflat;
			c.make_images();
			env.do_run(c);
		endtask

		task random_grants();
			gnt_e p[3] = '{GNT_ALWAYS, GNT_RANDOM, GNT_BURSTS};
			env.mem.set_grants(p[$urandom_range(2)], $urandom_range(90, 20),
			                   p[$urandom_range(2)], $urandom_range(90, 20));
		endtask

		// team default configuration, both modes, random grants
		task t_default_cfg();
			for (int m = 0; m < 2; m++) begin
				env.mem.set_grants(GNT_RANDOM, 70, GNT_RANDOM, 70);
				legal(m, 8, 8);
				legal(m, 3, 5, IMG_RANDOM);
			end
		endtask

		// the starter images (64x64 and 256x256), team default configuration
		task t_real_images();
			for (int m = 0; m < 2; m++) begin
				wm_cfg c = new();
				c.set_default(m, 8, 8);
				c.host_kind = IMG_FILE; c.host_file = "scene64.hex";
				c.wm_kind   = IMG_FILE; c.wm_file   = "wm_tau64.hex";
				c.make_images();
				env.do_run(c);
				c = new();
				c.set_default(m, 8, 8);
				c.host_kind = IMG_FILE; c.host_file = "checker64.hex";
				c.wm_kind   = IMG_FILE; c.wm_file   = "wm_tau64.hex";
				c.make_images();
				env.do_run(c);
				c = new();
				c.set_default(m, 32, 32);
				c.host_kind = IMG_FILE; c.host_file = "scene256.hex";
				c.wm_kind   = IMG_FILE; c.wm_file   = "wm_tau256.hex";
				c.make_images();
				env.mem.set_grants(GNT_RANDOM, 80, GNT_RANDOM, 80);
				env.do_run(c);
			end
		endtask

		// constrained-random legal runs, random grant patterns
		task t_random(int n, int max_blk);
			repeat (n) begin
				random_grants();
				env.do_run(env.gen.make(CFG_LEGAL, max_blk));
			end
		endtask

		// size limits, both modes
		task t_sizes();
			int s[7][2] = '{'{1, 1}, '{32, 1}, '{1, 32}, '{2, 31}, '{31, 2}, '{32, 16}, '{32, 32}};
			for (int m = 0; m < 2; m++)
				foreach (s[i]) begin
					random_grants();
					legal(m, s[i][0], s[i][1]);
				end
		endtask

		// every reason for a refused start (cfg_err, no busy, no request)
		task t_illegal();
			int ill[10][4] = '{'{0, 4, 0, 0}, '{33, 4, 0, 0}, '{63, 4, 0, 0}, '{4, 0, 0, 0},
			                  '{4, 33, 0, 0}, '{4, 63, 0, 0}, '{4, 4, 1, 0}, '{4, 4, 0, 1},
			                  '{0, 0, 1, 1}, '{33, 33, 0, 0}};
			foreach (ill[i]) begin
				for (int m = 0; m < 2; m++) begin
					wm_cfg c = new();
					c.set(m, ill[i][0], ill[i][1], 10, ill[i][2] ? 200 : 100, 150,
					      ill[i][3] ? 90 : 20, 60, 16);
					env.do_run(c);
				end
			end
			repeat (20) env.do_run(env.gen.make(CFG_ILLEGAL));
			// refused start directly followed by a legal one, then a legal run works
			begin
				wm_cfg c = new();
				c.set(1, 33, 2, 10, 100, 150, 20, 60, 16);
				env.do_run(c);
				legal(1, 2, 2);
				legal(0, 2, 2);
			end
		endtask

		// start pulses while busy (reads, writes and the done cycle) must be ignored
		task t_start_while_busy();
			env.drv.spam_start = 1;
			for (int m = 0; m < 2; m++) begin
				random_grants();
				legal(m, 2, 3);
				legal(m, 1, 1);
				env.mem.set_grants(GNT_ALWAYS, 100, GNT_ALWAYS, 100);
				legal(m, 3, 1);
			end
			env.drv.spam_start = 0;
		endtask

		// runs back to back without reset, start in the first idle cycle, with mode changes
		task t_back_to_back();
			int m[6]  = '{0, 1, 1, 0, 0, 1};
			int bw[6] = '{2, 2, 1, 3, 1, 1};
			int bh[6] = '{2, 2, 3, 1, 1, 1};
			int target = env.sb.n_finished + 6;
			env.drv.back_to_back = 1;
			// all six are queued at once, so each next start is ready in the first idle cycle
			fork
				for (int i = 0; i < 6; i++) begin
					wm_cfg c = new();
					c.set_default(m[i], bw[i], bh[i]);
					c.make_images();
					env.gen.send(c);
				end
			join_none
			wait (env.sb.n_finished >= target);
			env.drv.back_to_back = 0;
			// a start long after the last done (gap > 10 cycles)
			env.cycles(20);
			legal(1, 1, 2);
		endtask

		// reset during a run (reads, writes, compute), then full runs
		task t_reset_mid_run();
			int when[4] = '{5, 60, 300, 1500};
			foreach (when[i]) begin
				for (int m = 0; m < 2; m++) begin
					wm_cfg c = new();
					c.set_default(m, 4, 4);
					c.make_images();
					env.gen.send(c);
					env.cycles(when[i]);
					env.reset(3);
					random_grants();
					legal(m, 2, 2);
				end
			end
		endtask

		// Reset at every cycle 1..200 of a 1x1 run: reset reaches every state of the controller and
		// of the factor unit (Algorithm 1; Algorithm 2 with the division; Algorithm 2 without it)
		task t_reset_sweep();
			for (int v = 0; v < 3; v++) begin
				for (int k = 1; k <= 200; k += 1) begin
					wm_cfg c = new();
					if (v == 0) c.set_default(0, 1, 1);
					else c.set_default(1, 1, 1);
					// v = 1: flat black block: D = 8192 > 2E = 6380, so sigma > E, R < 1: divide.
					// (A checkerboard has mu near 0.5: D = 8160 <= 2E = 8192, so it never divides.)
					c.host_kind = (v == 1) ? IMG_FLAT : IMG_SMOOTH;
					c.host_flat = 0;
					c.make_images();
					if (v == 2) foreach (c.host[i]) c.host[i] = 128;   // D = 0: R = 1, never divides
					env.gen.send(c);
					env.cycles(k);
					env.reset(2);
				end
			end
			legal(1, 1, 1);
			legal(0, 1, 1);
		endtask

		// corner images and configurations
		task t_corners();
			wm_cfg c;
			for (int m = 0; m < 2; m++) begin
				legal(m, 2, 2, IMG_FLAT, IMG_RANDOM, 128);
				legal(m, 2, 2, IMG_FLAT, IMG_RANDOM, 0);
				legal(m, 2, 2, IMG_FLAT, IMG_FLAT, 255, 255);
				legal(m, 2, 2, IMG_CHECKER, IMG_FLAT, 0, 255);
				legal(m, 2, 2, IMG_GRADIENT, IMG_RANDOM);
				legal(m, 2, 2, IMG_BLOCKY, IMG_RANDOM);
				legal(m, 2, 2, IMG_SMOOTH, IMG_RANDOM);
			end
			// Algorithm 1 strength limits
			for (int i = 0; i < 2; i++) begin
				c = new(); c.set(0, 2, 2, i ? 255 : 0, 0, 0, 0, 0, 0);
				c.host_kind = IMG_RANDOM; c.make_images(); env.do_run(c);
			end
			// Algorithm 2: edge threshold limits, alpha_min = alpha_max, beta_min = beta_max,
			// all factors at their extremes
			begin
				int a2[8][5] = '{'{0, 255, 0, 255, 0}, '{0, 255, 0, 255, 255}, '{200, 200, 30, 30, 16},
				                 '{255, 255, 255, 255, 16}, '{0, 0, 0, 0, 16}, '{228, 246, 7, 33, 0},
				                 '{253, 254, 0, 2, 8}, '{254, 254, 1, 3, 1}};
				foreach (a2[i]) begin
					c = new(); c.set(1, 3, 2, 6, a2[i][0], a2[i][1], a2[i][2], a2[i][3], a2[i][4]);
					c.host_kind = IMG_MIXED; c.make_images(); env.do_run(c);
				end
			end
		endtask

		// long grant stalls on each port and on both
		task t_stalls();
			for (int m = 0; m < 2; m++) begin
				env.mem.set_grants(GNT_BURSTS, 50, GNT_ALWAYS, 100); legal(m, 2, 2);
				env.mem.set_grants(GNT_ALWAYS, 100, GNT_BURSTS, 50); legal(m, 2, 2);
				env.mem.set_grants(GNT_BURSTS, 30, GNT_BURSTS, 30);  legal(m, 3, 3);
				env.mem.set_grants(GNT_RANDOM, 5, GNT_RANDOM, 5);    legal(m, 1, 1);
			end
		endtask

		// Cases that random stimulus hits only by luck, built exactly (found in the coverage report).
		// Last in the regression, so the random stream of the other tests does not change.
		task t_exact_cases();
			wm_cfg c;
			legal(0, 16, 8);                 // 128 blocks: bit 13 of the pixel count
			legal(0, 32, 8);                 // 256 blocks: bit 14
			// Largest correction in the exponential: S = 60*96 + 4*97 = 6148, so q = 255 (of 4096)
			c = new(); c.set_default(1, 1, 1);
			c.host_kind = IMG_FLAT; c.host_flat = 96; c.make_images();
			for (int i = 0; i < 4; i++) c.host[i] = 97;
			env.do_run(c);
			// Edge block that also has sigma > E: black with one white column, D = 8184, 2E = 7116.
			// The edge rule must win: factors (alpha_min, beta_max), no division.
			c = new(); c.set_default(1, 1, 1);
			c.host_kind = IMG_FLAT; c.host_flat = 0; c.make_images();
			for (int y = 0; y < 8; y++) c.host[8 * y + 3] = 255;
			env.do_run(c);
			legal(1, 1, 1);
		endtask

		// Every pixel level 0..255 through the arithmetic of both algorithms, set up so that an
		// arithmetic error is not hidden by saturation or by black pixels (found by automatic
		// mutation of the RTL: a wrong divider and a wrong e^-q table entry had passed).
		task t_level_sweep();
			wm_cfg c;
			// Algorithm 1: every host level against 64 watermark levels, two strengths
			for (int k = 0; k < 2; k++) begin
				c = new(); c.set(0, 32, 8, k ? 255 : 60, 0, 0, 0, 0, 0);
				c.make_images();
				foreach (c.host[a]) begin c.host[a] = a % 256; c.wm[a] = (a / 256) * 4 + 3; end
				env.do_run(c);
			end
			// Algorithm 2: 256 blocks, block n flat at level n (never an edge block)
			//   k = 0: only beta_k * W  (alpha = 0): sigma * (1 - E) for every mean
			//   k = 1: only alpha_k * I (beta = 0) : R for every mean, with the division
			//   k = 2: like k = 1, with the pixels spread around the level
			for (int k = 0; k < 3; k++) begin
				c = new();
				if (k == 0) c.set(1, 32, 8, 0, 0, 0, 0, 255, 255);
				else        c.set(1, 32, 8, 0, 0, 255, 0, 0, 255);
				c.make_images();
				foreach (c.host[a]) begin
					int n = (a / 2048) * 32 + (a % 256) / 8;
					c.host[a] = (k == 2) ? wm_cfg::clip(n + ((a & 1) ? 24 : -24)) : n;
					c.wm[a]   = 255;
				end
				env.do_run(c);
			end
		endtask
	endclass

endpackage
