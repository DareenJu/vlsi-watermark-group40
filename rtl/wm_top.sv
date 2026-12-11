// wm_top.sv - Visible Watermarking Processor (VLSI 2026 project)
// Group: 40   IDs: 213534613 207110891   Variant: 7
//
// Top level: fixed port list, plus the wiring of the controller, the
// configuration registers, the two address generators, the Algorithm 1 f(I)
// unit, the Algorithm 2 statistics and factor units, the shared pixel
// datapath and the result buffer.
//
// Both algorithms use the same stream: read -> pixel datapath -> result
// buffer -> write. Algorithm 2 first reads each block once more into the
// statistics unit to compute its two factors.

`include "rtl/wm_defs.svh"

`timescale 1ns/1ps

module wm_top (
	input  logic        clk,         // System clock
	input  logic        rst_n,       // Asynchronous, active low

	// Control and configuration
	input  logic        start,       // One-cycle pulse
	input  logic        mode,        // 0 = Algorithm 1, 1 = Algorithm 2
	input  logic [5:0]  blk_w,       // Image width in 8x8 blocks
	input  logic [5:0]  blk_h,       // Image height in 8x8 blocks
	input  logic [7:0]  alpha_i,     // Q0.8, Algorithm 1 strength
	input  logic [7:0]  alpha_min,   // Q0.8, Algorithm 2
	input  logic [7:0]  alpha_max,   // Q0.8, Algorithm 2
	input  logic [7:0]  beta_min,    // Q0.8, Algorithm 2
	input  logic [7:0]  beta_max,    // Q0.8, Algorithm 2
	input  logic [7:0]  edge_thr,    // Algorithm 2 edge threshold

	// Status
	output logic        busy,        // Operation in progress
	output logic        done,        // One-cycle completion pulse
	output logic        cfg_err,     // Illegal configuration

	// Source memory
	output logic        rd_req,      // Read request
	output logic [15:0] rd_addr,     // Source memory address
	input  logic        rd_gnt,      // Read grant
	input  logic        rd_valid,    // Read response valid
	input  logic [7:0]  rd_host,     // Host pixel
	input  logic [7:0]  rd_wm,       // Watermark pixel

	// Destination memory
	output logic        wr_req,      // Write request
	output logic [15:0] wr_addr,     // Destination memory address
	output logic [7:0]  wr_data,     // Watermarked pixel
	input  logic        wr_gnt       // Write grant
);

	// Configuration signals

	logic        cfg_capture;
	logic        cfg_valid;
	logic        cfg_mode;
	logic [5:0]  cfg_blk_w;
	logic [5:0]  cfg_blk_h;
	logic [7:0]  cfg_alpha_i;
	logic [7:0]  cfg_alpha_min;
	logic [7:0]  cfg_alpha_max;
	logic [7:0]  cfg_beta_min;
	logic [7:0]  cfg_beta_max;
	logic [7:0]  cfg_edge_thr;

	// Address generator signals

	logic read_advance;
	logic read_rewind;
	logic read_last;
	logic block_read_last;

	logic write_advance;
	logic write_last;
	logic block_write_last;

	// Algorithm 2 statistics and factors

	logic                 block_clear;
	logic                 stats_enable;
	logic                 stats_valid;
	logic [`WM_SUM_W-1:0] stat_s;
	logic [`WM_SUM_W-1:0] stat_d;
	logic [`WM_SUM_W-1:0] stat_g;

	logic                 factor_start;
	logic                 factors_valid;
	logic [`WM_FAC_W-1:0] alpha_k;
	logic [`WM_FAC_W-1:0] beta_k;

	// Pixel datapath and result buffer signals

	logic               pixel_enable;
	logic [`WM_F_W-1:0] f_value;
	logic [7:0]         result_pixel;
	logic               result_valid;

	logic               buffer_valid;

	// Configuration registers

	wm_cfg_regs u_cfg_regs (
		.clk           (clk),
		.rst_n         (rst_n),
		.capture       (cfg_capture),

		.mode          (mode),
		.blk_w         (blk_w),
		.blk_h         (blk_h),
		.alpha_i       (alpha_i),
		.alpha_min     (alpha_min),
		.alpha_max     (alpha_max),
		.beta_min      (beta_min),
		.beta_max      (beta_max),
		.edge_thr      (edge_thr),

		.cfg_mode      (cfg_mode),
		.cfg_blk_w     (cfg_blk_w),
		.cfg_blk_h     (cfg_blk_h),
		.cfg_alpha_i   (cfg_alpha_i),
		.cfg_alpha_min (cfg_alpha_min),
		.cfg_alpha_max (cfg_alpha_max),
		.cfg_beta_min  (cfg_beta_min),
		.cfg_beta_max  (cfg_beta_max),
		.cfg_edge_thr  (cfg_edge_thr),
		.cfg_valid     (cfg_valid)
	);

	// Controller FSM

	wm_controller #(
		.BUF_DEPTH (`WM_BUF_DEPTH)
	) u_controller (
		.clk              (clk),
		.rst_n            (rst_n),

		.start            (start),
		.mode             (mode),
		.cfg_valid        (cfg_valid),

		.rd_gnt           (rd_gnt),
		.rd_valid         (rd_valid),
		.wr_gnt           (wr_gnt),

		.read_last        (read_last),
		.write_last       (write_last),
		.block_read_last  (block_read_last),
		.block_write_last (block_write_last),

		.stats_valid      (stats_valid),
		.factors_valid    (factors_valid),
		.buffer_valid     (buffer_valid),

		.busy             (busy),
		.done             (done),
		.cfg_err          (cfg_err),

		.cfg_capture      (cfg_capture),
		.rd_req           (rd_req),
		.wr_req           (wr_req),
		.read_advance     (read_advance),
		.write_advance    (write_advance),
		.read_rewind      (read_rewind),
		.block_clear      (block_clear),
		.stats_enable     (stats_enable),
		.factor_start     (factor_start),
		.pixel_enable     (pixel_enable)
	);

	// Read address generator

	wm_rd_addr_gen u_rd_addr_gen (
		.clk             (clk),
		.rst_n           (rst_n),
		.clear           (cfg_capture),
		.advance         (read_advance),
		.rewind          (read_rewind),

		.blk_w           (cfg_blk_w),
		.blk_h           (cfg_blk_h),

		.rd_addr         (rd_addr),
		.read_last       (read_last),
		.block_read_last (block_read_last)
	);

	// Write address generator

	wm_wr_addr_gen u_wr_addr_gen (
		.clk              (clk),
		.rst_n            (rst_n),
		.clear            (cfg_capture),
		.advance          (write_advance),

		.blk_w            (cfg_blk_w),
		.blk_h            (cfg_blk_h),

		.wr_addr          (wr_addr),
		.write_last       (write_last),
		.block_write_last (block_write_last)
	);

	// Algorithm 1 function LUT

	wm_alg1_f u_alg1_f (
		.host_pixel (rd_host),
		.f_value    (f_value)
	);

	// Algorithm 2 block statistics

	wm_stats u_stats (
		.clk         (clk),
		.rst_n       (rst_n),
		.clear       (block_clear),
		.pixel_valid (stats_enable),
		.host_pixel  (rd_host),

		.S           (stat_s),
		.D           (stat_d),
		.G           (stat_g),
		.stats_valid (stats_valid)
	);

	// Algorithm 2 factor unit

	wm_factor u_factor (
		.clk           (clk),
		.rst_n         (rst_n),
		.clear         (block_clear),
		.start         (factor_start),

		.S             (stat_s),
		.D             (stat_d),
		.G             (stat_g),

		.alpha_min     (cfg_alpha_min),
		.alpha_max     (cfg_alpha_max),
		.beta_min      (cfg_beta_min),
		.beta_max      (cfg_beta_max),
		.edge_thr      (cfg_edge_thr),

		.alpha_k       (alpha_k),
		.beta_k        (beta_k),
		.factors_valid (factors_valid)
	);

	// Pixel datapath

	wm_pixel_datapath u_pixel_datapath (
		.clk          (clk),
		.rst_n        (rst_n),

		.mode         (cfg_mode),
		.pixel_valid  (pixel_enable),
		.host_pixel   (rd_host),
		.wm_pixel     (rd_wm),

		.alpha_i      (cfg_alpha_i),
		.f_value      (f_value),
		.alpha_k      (alpha_k),
		.beta_k       (beta_k),

		.result_pixel (result_pixel),
		.result_valid (result_valid)
	);

	// Result buffer

	wm_result_buffer #(
		.DEPTH (`WM_BUF_DEPTH)
	) u_result_buffer (
		.clk       (clk),
		.rst_n     (rst_n),

		.push      (result_valid),
		.pop       (write_advance),
		.in_pixel  (result_pixel),

		.out_pixel (wr_data),
		.valid     (buffer_valid),
		.ready     ()
	);

endmodule
