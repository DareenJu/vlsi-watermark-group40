// wm_if.sv - Interface of wm_top for the class-based testbench (Stage B, B.1).
// Same structure as the HW4 template: a clocking block for the driver (cb), one for the
// monitor (mon_cb), and the TB / MON / DUT modports.
`timescale 1ns/1ps
interface wm_if (input logic clk);
	logic        rst_n;
	// configuration and start
	logic        start;
	logic        mode;
	logic [5:0]  blk_w, blk_h;
	logic [7:0]  alpha_i, alpha_min, alpha_max, beta_min, beta_max, edge_thr;
	// status
	logic        busy, done, cfg_err;
	// read port
	logic        rd_req;
	logic [15:0] rd_addr;
	logic        rd_gnt, rd_valid;
	logic [7:0]  rd_host, rd_wm;
	// write port
	logic        wr_req;
	logic [15:0] wr_addr;
	logic [7:0]  wr_data;
	logic        wr_gnt;

	// Driver and memory model: inputs sampled just before the edge, outputs driven 1 ns after it.
	clocking cb @(posedge clk);
		default input #1step output #1;
		output start, mode, blk_w, blk_h, alpha_i, alpha_min, alpha_max, beta_min, beta_max,
		       edge_thr, rd_gnt, rd_valid, rd_host, rd_wm, wr_gnt;
		input  busy, done, cfg_err, rd_req, rd_addr, wr_req, wr_addr, wr_data;
	endclocking

	// Monitor: every signal is an input, sampled just before the edge.
	clocking mon_cb @(posedge clk);
		default input #1step;
		input start, mode, blk_w, blk_h, alpha_i, alpha_min, alpha_max, beta_min, beta_max,
		      edge_thr, busy, done, cfg_err, rd_req, rd_addr, rd_gnt, rd_valid, rd_host, rd_wm,
		      wr_req, wr_addr, wr_data, wr_gnt;
	endclocking

	modport TB  (clocking cb, output rst_n);
	modport MON (clocking mon_cb, input rst_n);
	modport DUT (input  clk, rst_n, start, mode, blk_w, blk_h, alpha_i, alpha_min, alpha_max,
	                    beta_min, beta_max, edge_thr, rd_gnt, rd_valid, rd_host, rd_wm, wr_gnt,
	             output busy, done, cfg_err, rd_req, rd_addr, wr_req, wr_addr, wr_data);
endinterface
