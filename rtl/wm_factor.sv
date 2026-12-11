// wm_factor.sv - Factor unit: alpha_k and beta_k of one block (Eqns. 4-9)
// One multiplier is shared by all the products, one step per cycle.

`include "rtl/wm_defs.svh"

module wm_factor (
	input  logic                 clk,            // System clock
	input  logic                 rst_n,          // Asynchronous active-low reset
	input  logic                 clear,          // New block: drop factors_valid
	input  logic                 start,          // S, D, G are ready (ignored once valid or running)

	input  logic [`WM_SUM_W-1:0] S,              // Sum of I over the block
	input  logic [`WM_SUM_W-1:0] D,              // Sum of |I - 128| over the block
	input  logic [`WM_SUM_W-1:0] G,              // Sum of gradients over the block

	input  logic [7:0]           alpha_min,      // Q0.8, latched configuration
	input  logic [7:0]           alpha_max,      // Q0.8, latched configuration
	input  logic [7:0]           beta_min,       // Q0.8, latched configuration
	input  logic [7:0]           beta_max,       // Q0.8, latched configuration
	input  logic [7:0]           edge_thr,       // Edge threshold, latched configuration

	output logic [`WM_FAC_W-1:0] alpha_k,        // Scaling factor, unsigned Q0.12
	output logic [`WM_FAC_W-1:0] beta_k,         // Embedding factor, unsigned Q0.12
	output logic                 factors_valid   // alpha_k and beta_k are ready
);

	// Internal declarations

	typedef enum logic [2:0] {
		FIdle,      // Wait for start
		FSquare,    // q = (mu - 0.5)^2
		FExp,       // E = e^-q
		FProduct,   // t = sigma * (1 - E), decide whether to divide
		FBeta,      // beta_k
		FDivide,    // Wait for R = E / sigma
		FAlpha      // alpha_k
	} fstate_t;

	fstate_t state_q, state_d;

	localparam int SUM_W = `WM_SUM_W;
	localparam int EXP_W = `WM_EXP_W;

	localparam logic [`WM_EXP_W-1:0] ONE  = EXP_W'(4096);   // 1.0 in Q1.12
	localparam logic [`WM_SUM_W-1:0] HALF = SUM_W'(8192);   // mu = 0.5 as a block sum

	logic [`WM_SUM_W-1:0] mu_dist;
	logic                 edge_block;     // floor(G / 64) > edge_thr

	logic [`WM_EXP_W-1:0] q_q;            // q scaled by 2^14
	logic [`WM_EXP_W-1:0] exp_value;
	logic [`WM_EXP_W-1:0] e_q;            // e^-q, Q1.12
	logic [11:0]          t_q;            // sigma * (1 - E), Q0.12
	logic                 need_div_q;

	logic                 r_is_one;       // sigma <= E, so R = 1
	logic [`WM_EXP_W-1:0] r_value;        // R, Q1.12

	// Shared multiplier
	logic [13:0]          mul_a;
	logic [13:0]          mul_b;
	logic [27:0]          mul_p;
	logic [27:0]          mul_p_t;        // Product rounded for t
	logic [27:0]          mul_p_fac;

	// Sequential divider
	logic                 div_start;
	logic                 div_done;
	logic [`WM_EXP_W-1:0] div_quotient;

	// Combinational helpers

	assign mu_dist    = S[`WM_SUM_W-1] ? (S - HALF) : (HALF - S);
	assign edge_block = (G[`WM_SUM_W-1:6] > edge_thr);

	assign r_is_one   = ({1'b0, D} <= {1'b0, e_q, 1'b0});
	assign r_value    = need_div_q ? div_quotient : ONE;

	assign div_start  = (state_q == FProduct) && !edge_block && !r_is_one;

	// Exponential and divider

	wm_exp u_exp (
		.q         (q_q),
		.exp_value (exp_value)
	);

	wm_divider #(
		.NUM_W (2 * `WM_EXP_W),
		.DEN_W (`WM_SUM_W),
		.QUO_W (`WM_EXP_W)
	) u_divider (
		.clk         (clk),
		.rst_n       (rst_n),
		.start       (div_start),
		.numerator   ({e_q, {`WM_EXP_W{1'b0}}}),
		.denominator (D),
		.quotient    (div_quotient),
		.busy        (),
		.done        (div_done)
	);

	// Shared multiplier

	always_comb begin
		mul_a = '0;
		mul_b = '0;

		case (state_q)
			FSquare: begin
				mul_a = mu_dist;
				mul_b = mu_dist;
			end

			FProduct: begin
				mul_a = D;
				mul_b = {1'b0, ONE - e_q};
			end

			FBeta: begin
				mul_a = {6'b0, beta_max - beta_min};
				mul_b = {2'b0, t_q};
			end

			FAlpha: begin
				mul_a = {6'b0, alpha_max - alpha_min};
				mul_b = {1'b0, r_value};
			end

			default: begin
			end
		endcase
	end

	// Operands widened to the product width
	assign mul_p     = {14'b0, mul_a} * {14'b0, mul_b};
	assign mul_p_t   = mul_p + 28'd4096;   // Round before >> 13
	assign mul_p_fac = mul_p + 28'd128;    // Round before >> 8

	// State register

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n)
			state_q <= FIdle;
		else
			state_q <= state_d;
	end

	// Next-state logic

	always_comb begin
		state_d = state_q;

		case (state_q)
			FIdle: begin
				if (start && !factors_valid)
					state_d = FSquare;
			end

			FSquare:  state_d = FExp;
			FExp:     state_d = FProduct;
			FProduct: state_d = FBeta;

			FBeta: begin
				if (need_div_q)
					state_d = FDivide;
				else
					state_d = FAlpha;
			end

			FDivide: begin
				if (div_done)
					state_d = FAlpha;
			end

			FAlpha:   state_d = FIdle;
			default:  state_d = FIdle;
		endcase
	end

	// Datapath registers

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			q_q           <= '0;
			e_q           <= '0;
			t_q           <= '0;
			need_div_q    <= 1'b0;
			alpha_k       <= '0;
			beta_k        <= '0;
			factors_valid <= 1'b0;

		end else begin

			if (clear)
				factors_valid <= 1'b0;

			case (state_q)

				// q * 2^14 = mu_dist^2 / 2^14
				FSquare: begin
					q_q <= mul_p[26:14];
				end

				FExp: begin
					e_q <= exp_value;
				end

				FProduct: begin
					t_q        <= mul_p_t[24:13];
					need_div_q <= div_start;
				end

				FBeta: begin
					if (edge_block)
						beta_k <= {beta_max, 4'b0};
					else
						beta_k <= {beta_min, 4'b0} + mul_p_fac[19:8];
				end

				FAlpha: begin
					if (edge_block)
						alpha_k <= {alpha_min, 4'b0};
					else
						alpha_k <= {alpha_min, 4'b0} + mul_p_fac[19:8];

					factors_valid <= 1'b1;
				end

				default: begin
				end

			endcase
		end
	end

endmodule
