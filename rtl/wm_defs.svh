// wm_defs.svh - Project constants

`ifndef WM_DEFS_SVH
`define WM_DEFS_SVH

// 1 = shared multipliers (default), 0 = separate: +define+WM_SHARE=0
`ifndef WM_SHARE
	`define WM_SHARE 1
`endif

// Result buffer depth
`define WM_BUF_DEPTH 8

// Widths: S/D/G sums, f(I) Q3.9, alpha_k/beta_k Q0.12, q and e^-q Q1.12
`define WM_SUM_W 14
`define WM_F_W   12
`define WM_FAC_W 12
`define WM_EXP_W 13

`endif
