// tb_top.sv - Top of the Stage B testbench (B.1).
// Clock, interface, wm_top dut(...) on the interface signals (ports only), the protocol
// checker wm_sva and the coverage collector wm_cov on the same signals, and the env.
// Plusargs: +TEST=<name> (default all), +SEED=<n>, +IMG_DIR=<dir>, +MAX_RUN_CYCLES=<n>.
`timescale 1ns/1ps
module tb_top;
	import wm_tb_pkg::*;

	localparam time CLK_PERIOD = 10ns;
	logic clk = 1'b0;
	always #(CLK_PERIOD / 2) clk = ~clk;

	wm_if bus (clk);

	wm_top dut (
		// Clock and reset
		.clk        (clk),
		.rst_n      (bus.rst_n),
		// Configuration
		.start      (bus.start),
		.mode       (bus.mode),
		.blk_w      (bus.blk_w),
		.blk_h      (bus.blk_h),
		.alpha_i    (bus.alpha_i),
		.alpha_min  (bus.alpha_min),
		.alpha_max  (bus.alpha_max),
		.beta_min   (bus.beta_min),
		.beta_max   (bus.beta_max),
		.edge_thr   (bus.edge_thr),
		// Status
		.busy       (bus.busy),
		.done       (bus.done),
		.cfg_err    (bus.cfg_err),
		// Read channel
		.rd_req     (bus.rd_req),
		.rd_addr    (bus.rd_addr),
		.rd_gnt     (bus.rd_gnt),
		.rd_valid   (bus.rd_valid),
		.rd_host    (bus.rd_host),
		.rd_wm      (bus.rd_wm),
		// Write channel
		.wr_req     (bus.wr_req),
		.wr_addr    (bus.wr_addr),
		.wr_data    (bus.wr_data),
		.wr_gnt     (bus.wr_gnt)
	);

	// Protocol checker (SVA, spec 4.2) and functional coverage, ports only
	wm_sva u_sva (
		.clk(clk), .rst_n(bus.rst_n), .start(bus.start), .mode(bus.mode),
		.blk_w(bus.blk_w), .blk_h(bus.blk_h), .alpha_i(bus.alpha_i),
		.alpha_min(bus.alpha_min), .alpha_max(bus.alpha_max), .beta_min(bus.beta_min),
		.beta_max(bus.beta_max), .edge_thr(bus.edge_thr),
		.busy(bus.busy), .done(bus.done), .cfg_err(bus.cfg_err),
		.rd_req(bus.rd_req), .rd_addr(bus.rd_addr), .rd_gnt(bus.rd_gnt), .rd_valid(bus.rd_valid),
		.rd_host(bus.rd_host), .rd_wm(bus.rd_wm),
		.wr_req(bus.wr_req), .wr_addr(bus.wr_addr), .wr_data(bus.wr_data), .wr_gnt(bus.wr_gnt));

	wm_cov u_cov (
		.clk(clk), .rst_n(bus.rst_n), .start(bus.start), .mode(bus.mode),
		.blk_w(bus.blk_w), .blk_h(bus.blk_h), .alpha_i(bus.alpha_i),
		.alpha_min(bus.alpha_min), .alpha_max(bus.alpha_max), .beta_min(bus.beta_min),
		.beta_max(bus.beta_max), .edge_thr(bus.edge_thr),
		.busy(bus.busy), .done(bus.done), .cfg_err(bus.cfg_err),
		.rd_req(bus.rd_req), .rd_addr(bus.rd_addr), .rd_gnt(bus.rd_gnt), .rd_valid(bus.rd_valid),
		.rd_host(bus.rd_host), .rd_wm(bus.rd_wm),
		.wr_req(bus.wr_req), .wr_addr(bus.wr_addr), .wr_data(bus.wr_data), .wr_gnt(bus.wr_gnt));

	wm_env  env;
	wm_test test;

	initial begin
		string  test_name = "all";
		int     seed = 1;
		string  image_dir_arg;
		int     max_cycles_arg;
		void'($value$plusargs("TEST=%s", test_name));
		void'($value$plusargs("SEED=%d", seed));
		if ($value$plusargs("IMG_DIR=%s", image_dir_arg)) img_dir = image_dir_arg;
		process::self().srandom(seed);
		$display("tb_top: TEST=%s SEED=%0d", test_name, seed);

		// Assert reset and initialize configuration inputs.
		bus.rst_n = 1'b0;
		{bus.start, bus.mode, bus.blk_w, bus.blk_h, bus.alpha_i, bus.alpha_min, bus.alpha_max,
		 bus.beta_min, bus.beta_max, bus.edge_thr} = '0;
		// Initialize memory responses.
		{bus.rd_gnt, bus.rd_valid, bus.rd_host, bus.rd_wm, bus.wr_gnt} = '0;

		// Construct and configure the environment.
		env = new(bus.TB, bus.MON);
		if ($value$plusargs("MAX_RUN_CYCLES=%d", max_cycles_arg)) env.max_run_cycles = max_cycles_arg;
		env.sb.debug = $test$plusargs("DEBUG");
		test = new(env);
		// Start the environment, execute the test, and report results.
		env.run();
		test.run(test_name);
		env.sb.report(test_name);
		$finish;
	end
endmodule
