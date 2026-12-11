// wm_rd_addr_gen.sv - Read address generator
// Walks the image block by block. rewind repeats the current block.

module wm_rd_addr_gen (
	input  logic        clk,               // System clock
	input  logic        rst_n,             // Asynchronous active-low reset
	input  logic        clear,             // Return to the first pixel of the image
	input  logic        advance,           // The current address was accepted
	input  logic        rewind,            // After a block, repeat it instead of moving on
	input  logic [5:0]  blk_w,             // Image width in 8x8 blocks, 1..32 (latched)
	input  logic [5:0]  blk_h,             // Image height in 8x8 blocks, 1..32 (latched)
	output logic [15:0] rd_addr,           // Address of the current pixel
	output logic        read_last,         // rd_addr is the last pixel of the image
	output logic        block_read_last    // rd_addr is the last pixel of the current block
);

	logic [2:0]  px_q;          // Column inside the block
	logic [2:0]  py_q;          // Row inside the block
	logic [4:0]  bx_q;          // Block column
	logic [4:0]  by_q;          // Block row
	logic [15:0] blk_base_q;

	logic        line_end;
	logic        last_col;
	logic        last_row;
	logic [15:0] line_step;
	logic [15:0] next_base;

	assign line_end  = (px_q == 3'd7);
	assign last_col  = ({1'b0, bx_q} == blk_w - 6'd1);
	assign last_row  = ({1'b0, by_q} == blk_h - 6'd1);

	assign block_read_last = line_end && (py_q == 3'd7);
	assign read_last       = block_read_last && last_col && last_row;

	assign line_step = {7'b0, blk_w, 3'b0} - 16'd7;
	assign next_base = blk_base_q + 16'd8;

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			rd_addr    <= 16'd0;
			blk_base_q <= 16'd0;
			px_q       <= 3'd0;
			py_q       <= 3'd0;
			bx_q       <= 5'd0;
			by_q       <= 5'd0;

		end else if (clear) begin
			rd_addr    <= 16'd0;
			blk_base_q <= 16'd0;
			px_q       <= 3'd0;
			py_q       <= 3'd0;
			bx_q       <= 5'd0;
			by_q       <= 5'd0;

		end else if (advance) begin

			if (!block_read_last) begin
				// Inside the block
				px_q <= px_q + 3'd1;

				if (line_end) begin
					py_q    <= py_q + 3'd1;
					rd_addr <= rd_addr + line_step;
				end else begin
					rd_addr <= rd_addr + 16'd1;
				end

			end else if (rewind) begin
				// Same block again
				px_q    <= 3'd0;
				py_q    <= 3'd0;
				rd_addr <= blk_base_q;

			end else if (!read_last) begin
				// Next block
				px_q <= 3'd0;
				py_q <= 3'd0;

				if (last_col) begin
					bx_q       <= 5'd0;
					by_q       <= by_q + 5'd1;
					rd_addr    <= rd_addr + 16'd1;
					blk_base_q <= rd_addr + 16'd1;
				end else begin
					bx_q       <= bx_q + 5'd1;
					rd_addr    <= next_base;
					blk_base_q <= next_base;
				end
			end

		end
	end

endmodule
