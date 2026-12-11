// wm_result_buffer.sv - Result FIFO in front of the destination memory

module wm_result_buffer #(
	parameter int DEPTH = 8             // Number of pixels the buffer can hold (>= 2)
) (
	input  logic        clk,            // System clock
	input  logic        rst_n,          // Asynchronous active-low reset

	input  logic        push,           // Store in_pixel (only when ready)
	input  logic        pop,            // Remove the oldest pixel (only when valid)
	input  logic [7:0]  in_pixel,       // Pixel from the datapath

	output logic [7:0]  out_pixel,      // Oldest stored pixel
	output logic        valid,          // Buffer holds at least one pixel
	output logic        ready           // Buffer has room for another pixel
);

	localparam int PTR_W = $clog2(DEPTH);
	localparam int CNT_W = $clog2(DEPTH + 1);

	logic [7:0]       mem [0:DEPTH-1];
	logic [PTR_W-1:0] wr_ptr;
	logic [PTR_W-1:0] rd_ptr;
	logic [CNT_W-1:0] count;

	logic do_push;
	logic do_pop;

	assign valid     = (count != '0);
	assign ready     = (count != CNT_W'(DEPTH));
	assign out_pixel = mem[rd_ptr];

	assign do_push   = push && ready;
	assign do_pop    = pop && valid;

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			for (int i = 0; i < DEPTH; i++)
				mem[i] <= 8'd0;

			wr_ptr <= '0;
			rd_ptr <= '0;
			count  <= '0;

		end else begin

			// Write side
			if (do_push) begin
				mem[wr_ptr] <= in_pixel;
				wr_ptr      <= (wr_ptr == PTR_W'(DEPTH - 1)) ? '0 : wr_ptr + 1'b1;
			end

			// Read side
			if (do_pop)
				rd_ptr <= (rd_ptr == PTR_W'(DEPTH - 1)) ? '0 : rd_ptr + 1'b1;

			// Occupancy
			if (do_push && !do_pop)
				count <= count + 1'b1;
			else if (!do_push && do_pop)
				count <= count - 1'b1;

		end
	end

endmodule
