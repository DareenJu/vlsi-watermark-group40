// Watermark processor testbench interface.
`timescale 1ns/1ps

interface wm_if (input logic clk);

    // Reset
    logic        rst_n;

    // Configuration
    logic        start;
    logic        mode;
    logic [5:0]  blk_w;
    logic [5:0]  blk_h;
    logic [7:0]  alpha_i;
    logic [7:0]  alpha_min;
    logic [7:0]  alpha_max;
    logic [7:0]  beta_min;
    logic [7:0]  beta_max;
    logic [7:0]  edge_thr;

    // DUT status
    logic        busy;
    logic        done;
    logic        cfg_err;

    // Memory read interface
    logic        rd_req;
    logic [15:0] rd_addr;
    logic        rd_gnt;
    logic        rd_valid;
    logic [7:0]  rd_host;
    logic [7:0]  rd_wm;

    // Memory write interface
    logic        wr_req;
    logic [15:0] wr_addr;
    logic [7:0]  wr_data;
    logic        wr_gnt;

    // Driver and memory model: sample before the edge, drive 1 ns after it.
    clocking cb @(posedge clk);
        default input #1step output #1;

        // Configuration
        output start, mode;
        output blk_w, blk_h;
        output alpha_i;
        output alpha_min, alpha_max;
        output beta_min, beta_max;
        output edge_thr;

        // Memory responses
        output rd_gnt, rd_valid;
        output rd_host, rd_wm;
        output wr_gnt;

        // DUT status and requests
        input busy, done, cfg_err;
        input rd_req, rd_addr;
        input wr_req, wr_addr, wr_data;
    endclocking

    // Monitor: sample all transaction signals before the rising edge.
    clocking mon_cb @(posedge clk);
        default input #1step;

        // Configuration
        input start, mode;
        input blk_w, blk_h;
        input alpha_i;
        input alpha_min, alpha_max;
        input beta_min, beta_max;
        input edge_thr;

        // DUT status
        input busy, done, cfg_err;

        // Memory read interface
        input rd_req, rd_addr;
        input rd_gnt, rd_valid;
        input rd_host, rd_wm;

        // Memory write interface
        input wr_req, wr_addr;
        input wr_data, wr_gnt;
    endclocking

    // Reset is accessed directly because it is asynchronous.
    modport TB (
        clocking cb,
        output rst_n
    );

    modport MON (
        clocking mon_cb,
        input rst_n
    );

    modport DUT (
        input clk, rst_n,
        input start, mode,
        input blk_w, blk_h,
        input alpha_i,
        input alpha_min, alpha_max,
        input beta_min, beta_max,
        input edge_thr,
        input rd_gnt, rd_valid,
        input rd_host, rd_wm,
        input wr_gnt,
        output busy, done, cfg_err,
        output rd_req, rd_addr,
        output wr_req, wr_addr, wr_data
    );

endinterface
