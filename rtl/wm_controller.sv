// wm_controller.sv - Controller FSM
// Algorithm 1: ReadPixel, WritePixel.
// Algorithm 2, per 8x8 block: ReadBlock, CalcFactor, WriteBlock, DrainBlock.
// in_flight_q keeps the pixels between read and write at or below BUF_DEPTH.

module wm_controller #(
	parameter int BUF_DEPTH = 8             // Result buffer depth = max pixels in flight
) (
	input  logic clk,                       // System clock
	input  logic rst_n,                     // Asynchronous active-low reset

	// Configuration
	input  logic start,                     // Start pulse from the top level
	input  logic mode,                      // 0 = Algorithm 1, 1 = Algorithm 2 (as driven with start)
	input  logic cfg_valid,                 // The configuration on the inputs is legal

	// Memory handshakes
	input  logic rd_gnt,                    // Read grant
	input  logic rd_valid,                  // Read data valid
	input  logic wr_gnt,                    // Write grant

	// Address generator status
	input  logic read_last,                 // Read address is the last pixel of the image
	input  logic write_last,                // Write address is the last pixel of the image
	input  logic block_read_last,           // Read address is the last pixel of the block
	input  logic block_write_last,          // Write address is the last pixel of the block

	// Datapath status
	input  logic stats_valid,               // Block statistics are complete
	input  logic factors_valid,             // alpha_k and beta_k are ready
	input  logic buffer_valid,              // Result buffer holds a pixel to write

	// Top-level status
	output logic busy,                      // Operation in progress
	output logic done,                      // One-cycle completion pulse
	output logic cfg_err,                   // One-cycle pulse: start refused

	// Control signals
	output logic cfg_capture,               // Latch the configuration, restart the address generators
	output logic rd_req,                    // Read request
	output logic wr_req,                    // Write request
	output logic read_advance,              // A read was accepted
	output logic write_advance,             // A write was accepted
	output logic read_rewind,               // Read the current block again after its last pixel
	output logic block_clear,               // Clear the statistics and factors for a new block
	output logic stats_enable,              // Read data belongs to the statistics
	output logic factor_start,              // Statistics are ready: compute the factors
	output logic pixel_enable               // Read data belongs to the pixel datapath
);

	// Internal declarations

	typedef enum logic [2:0] {
		Init,
		ReadPixel,
		WritePixel,
		ReadBlock,
		CalcFactor,
		WriteBlock,
		DrainBlock,
		DisplayImage
	} state_t;

	state_t state_q, state_d;

	localparam int CNT_W = $clog2(BUF_DEPTH + 1);

	logic [CNT_W-1:0] in_flight_q;

	// Room for one more pixel in flight
	logic             can_read;

	// Illegal start seen in the previous cycle
	logic             cfg_err_q;

	logic             pixel_read;

	assign can_read   = (in_flight_q != CNT_W'(BUF_DEPTH));
	assign pixel_read = read_advance && (state_q != ReadBlock);

	assign read_advance  = rd_req && rd_gnt;
	assign write_advance = wr_req && wr_gnt;

	// State register, in-flight counter, cfg_err

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			state_q     <= Init;
			in_flight_q <= '0;
			cfg_err_q   <= 1'b0;
		end else begin
			state_q   <= state_d;
			cfg_err_q <= (state_q == Init) && start && !cfg_valid;

			if (pixel_read && !write_advance)
				in_flight_q <= in_flight_q + 1'b1;
			else if (!pixel_read && write_advance)
				in_flight_q <= in_flight_q - 1'b1;
		end
	end

	// Next-state logic

	always_comb begin
		state_d = state_q;

		case (state_q)

			Init: begin
				if (start && cfg_valid) begin
					if (mode)
						state_d = ReadBlock;
					else
						state_d = ReadPixel;
				end
			end

			// ----- Algorithm 1 -----

			ReadPixel: begin
				if (read_advance && read_last)
					state_d = WritePixel;
			end

			WritePixel: begin
				// Last write accepted: image is complete
				if (write_advance && write_last)
					state_d = DisplayImage;
			end

			// ----- Algorithm 2 -----

			ReadBlock: begin
				// 64th read of the block accepted
				if (read_advance && block_read_last)
					state_d = CalcFactor;
			end

			CalcFactor: begin
				if (factors_valid)
					state_d = WriteBlock;
			end

			WriteBlock: begin
				// 64th read of the second pass accepted
				if (read_advance && block_read_last)
					state_d = DrainBlock;
			end

			DrainBlock: begin
				// 64th write of the block accepted
				if (write_advance && block_write_last) begin
					if (write_last)
						state_d = DisplayImage;
					else
						state_d = ReadBlock;
				end
			end

			DisplayImage: begin
				state_d = Init;
			end

			default: state_d = Init;

		endcase
	end

	// Output logic

	always_comb begin

		// Default assignments
		busy          = 1'b1;
		done          = 1'b0;
		cfg_capture   = 1'b0;

		rd_req        = 1'b0;
		wr_req        = 1'b0;
		read_rewind   = 1'b0;

		stats_enable  = 1'b0;
		factor_start  = 1'b0;
		pixel_enable  = 1'b0;

		case (state_q)

			Init: begin
				busy = 1'b0;

				if (start && cfg_valid)
					cfg_capture = 1'b1;
			end

			// ----- Algorithm 1 -----

			ReadPixel: begin
				rd_req       = can_read;
				pixel_enable = rd_valid;

				// Write finished pixels at the same time
				wr_req       = buffer_valid;
			end

			WritePixel: begin
				pixel_enable = rd_valid;
				wr_req       = buffer_valid;
			end

			// ----- Algorithm 2 -----

			ReadBlock: begin
				// First pass: the data goes to the statistics
				rd_req       = 1'b1;
				read_rewind  = 1'b1;
				stats_enable = rd_valid;
			end

			CalcFactor: begin
				stats_enable = rd_valid;
				factor_start = stats_valid;
			end

			WriteBlock: begin
				rd_req       = can_read;
				pixel_enable = rd_valid;
				wr_req       = buffer_valid;
			end

			DrainBlock: begin
				pixel_enable = rd_valid;
				wr_req       = buffer_valid;
			end

			DisplayImage: begin
				// busy is still 1 in the done cycle
				done = 1'b1;
			end

			default: begin
			end

		endcase
	end

	assign block_clear = cfg_capture ||
	                     ((state_q == DrainBlock) && write_advance && block_write_last);

	assign cfg_err = cfg_err_q;

endmodule
