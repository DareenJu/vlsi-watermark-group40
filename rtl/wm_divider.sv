// wm_divider.sv - Sequential restoring divider, one quotient bit per cycle
// Needs denominator != 0 and (numerator >> QUO_W) < denominator.

module wm_divider #(
	parameter int NUM_W = 26,               // Numerator width
	parameter int DEN_W = 14,               // Denominator width
	parameter int QUO_W = 13                // Quotient width = number of cycles
) (
	input  logic             clk,           // System clock
	input  logic             rst_n,         // Asynchronous active-low reset
	input  logic             start,         // Start a division (ignored while busy)
	input  logic [NUM_W-1:0] numerator,     // Dividend
	input  logic [DEN_W-1:0] denominator,   // Divisor
	output logic [QUO_W-1:0] quotient,      // Result, valid from done on
	output logic             busy,          // Division in progress
	output logic             done           // One-cycle pulse: quotient is ready
);

	localparam int CNT_W = $clog2(QUO_W + 1);

	logic [DEN_W-1:0] rem_q;
	logic [CNT_W-1:0] left_q;

	logic [CNT_W-1:0] bit_idx;
	logic [DEN_W:0]   shifted;
	logic             fits;        // Denominator fits into shifted
	logic [DEN_W:0]   reduced;     // shifted - denominator

	assign bit_idx = left_q - 1'b1;
	assign shifted = {rem_q, numerator[bit_idx]};
	assign fits    = (shifted >= {1'b0, denominator});
	assign reduced = shifted - {1'b0, denominator};

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			rem_q    <= '0;
			left_q   <= '0;
			quotient <= '0;
			busy     <= 1'b0;
			done     <= 1'b0;

		end else if (busy) begin
			rem_q    <= fits ? reduced[DEN_W-1:0] : shifted[DEN_W-1:0];
			quotient <= {quotient[QUO_W-2:0], fits};
			left_q   <= left_q - 1'b1;

			if (left_q == CNT_W'(1)) begin
				busy <= 1'b0;
				done <= 1'b1;
			end

		end else begin
			done <= 1'b0;

			if (start) begin
				rem_q    <= DEN_W'(numerator[NUM_W-1:QUO_W]);
				left_q   <= CNT_W'(QUO_W);
				quotient <= '0;
				busy     <= 1'b1;
			end
		end
	end

endmodule
