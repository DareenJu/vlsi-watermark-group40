// wm_helpers.sv - Formal-only helper invariant (lemma) for the two address properties.
//
// p_rd_addr_in_image / p_wr_addr_in_image are true, but at full size the solver cannot reach
// deep enough to prove them (inconclusive at depth ~80). They follow from one exact
// invariant of the address generators, which can be proven by induction:
//   addr      == (by*8 + py) * W + bx*8 + px      (W = 8 * cfg_blk_w)
//   blk_base  ==  by*8 * W     + bx*8
//   bx < cfg_blk_w, by < cfg_blk_h                 (after a configuration was captured)
// plus the link between the checker's latched pixel count and the DUT's latched size.
//
// Flow (two runs, see run_fpv.tcl, WM_FV_HELPERS):
//   1. prove  : h_inv as an assertion. Must come out PROVEN (not inconclusive).
//   2. assume : h_inv as an assumption (+define+WM_HLP_ASSUME), prove the address properties.
// Step 2 is sound only because step 1 proved h_inv for every depth.
//
// This file looks inside wm_top (internal signals), so it is used in formal only; it is not
// part of the port-only checker wm_sva and is never compiled in simulation. RTL unchanged.

module wm_helpers (
	input logic        clk,
	input logic        rst_n,
	input logic        busy,
	input logic        rd_req,
	input logic        wr_req,
	input logic [5:0]  cfg_blk_w,
	input logic [5:0]  cfg_blk_h,
	input logic [16:0] npix_q,        // wm_sva's pixel count, latched at an accepted start
	// read address generator
	input logic [15:0] rd_addr,
	input logic [15:0] rd_base,
	input logic [2:0]  rd_px, rd_py,
	input logic [4:0]  rd_bx, rd_by,
	// write address generator
	input logic [15:0] wr_addr,
	input logic [15:0] wr_base,
	input logic [2:0]  wr_px, wr_py,
	input logic [4:0]  wr_bx, wr_by
);

	logic [31:0] W;
	assign W = 32'(cfg_blk_w) * 32'd8;

	logic captured, size_ok, link_ok, rd_ok, wr_ok, inv;

	// Before the first accepted start the latched size is 0 x 0; after it, 1..32 x 1..32.
	assign captured = (cfg_blk_w != 6'd0);
	assign size_ok  = captured ? (cfg_blk_w inside {[6'd1:6'd32]} && cfg_blk_h inside {[6'd1:6'd32]})
	                           : (cfg_blk_h == 6'd0);

	// The checker's pixel count matches the DUT's latched size; requests only while busy,
	// and busy only after a configuration was captured.
	assign link_ok  = (npix_q == 17'(cfg_blk_w) * 17'(cfg_blk_h) * 17'd64) &&
	                  (!(rd_req || wr_req) || busy) &&
	                  (!busy || captured);

	assign rd_ok = (32'(rd_addr) == (32'(rd_by) * 32'd8 + 32'(rd_py)) * W + 32'(rd_bx) * 32'd8 + 32'(rd_px)) &&
	               (32'(rd_base) ==  32'(rd_by) * 32'd8 * W + 32'(rd_bx) * 32'd8) &&
	               (captured ? ({1'b0, rd_bx} < cfg_blk_w && {1'b0, rd_by} < cfg_blk_h)
	                         : (rd_bx == 0 && rd_by == 0 && rd_px == 0 && rd_py == 0));

	assign wr_ok = (32'(wr_addr) == (32'(wr_by) * 32'd8 + 32'(wr_py)) * W + 32'(wr_bx) * 32'd8 + 32'(wr_px)) &&
	               (32'(wr_base) ==  32'(wr_by) * 32'd8 * W + 32'(wr_bx) * 32'd8) &&
	               (captured ? ({1'b0, wr_bx} < cfg_blk_w && {1'b0, wr_by} < cfg_blk_h)
	                         : (wr_bx == 0 && wr_by == 0 && wr_px == 0 && wr_py == 0));

	assign inv = size_ok && link_ok && rd_ok && wr_ok;

`ifdef WM_HLP_ASSUME
	h_inv: assume property (@(posedge clk) disable iff (!rst_n) inv);
`else
	h_inv: assert property (@(posedge clk) disable iff (!rst_n) inv)
		else $error("helper invariant of the address generators broken");
`endif

endmodule

// Port expressions are resolved inside wm_top, so internal names and u_sva are visible.
bind wm_top wm_helpers u_hlp (
	.clk       (clk),
	.rst_n     (rst_n),
	.busy      (busy),
	.rd_req    (rd_req),
	.wr_req    (wr_req),
	.cfg_blk_w (cfg_blk_w),
	.cfg_blk_h (cfg_blk_h),
	.npix_q    (u_sva.npix_q),
	.rd_addr   (rd_addr),
	.rd_base   (u_rd_addr_gen.blk_base_q),
	.rd_px     (u_rd_addr_gen.px_q),
	.rd_py     (u_rd_addr_gen.py_q),
	.rd_bx     (u_rd_addr_gen.bx_q),
	.rd_by     (u_rd_addr_gen.by_q),
	.wr_addr   (wr_addr),
	.wr_base   (u_wr_addr_gen.blk_base_q),
	.wr_px     (u_wr_addr_gen.px_q),
	.wr_py     (u_wr_addr_gen.py_q),
	.wr_bx     (u_wr_addr_gen.bx_q),
	.wr_by     (u_wr_addr_gen.by_q)
);
