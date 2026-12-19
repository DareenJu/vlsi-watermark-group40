#!/usr/bin/env python3
"""make_mutant.py - planted bugs ("mutants") for Stage B (B.5).

Each mutant is one small, realistic change to a copy of the RTL. The real rtl/ is never
touched. B.5 grades how many buggy designs the environment catches (simulation and formal)
while it passes on the correct design.

  python3 -I formal/mutants/make_mutant.py --list
  python3 -I formal/mutants/make_mutant.py <name> <folder>     # patches <folder>/rtl in place

kind: "formal" = a ports-only protocol bug, expected to be caught by the SVA in formal and in
simulation; "sim" = a data bug (wrong pixel values): the protocol stays correct, so only the
scoreboard against the reference model can catch it.
"""
import sys
from pathlib import Path

MUTANTS = [
    # name, kind, file, old text, new text, what it breaks, expected catcher
    ("no_cfg_err", "formal", "wm_controller.sv",
     "cfg_err_q <= (state_q == Init) && start && !cfg_valid;",
     "cfg_err_q <= 1'b0;",
     "an illegal start never raises cfg_err", "p_illegal_start_err"),
    ("cfg_err_when_busy", "formal", "wm_controller.sv",
     "cfg_err_q <= (state_q == Init) && start && !cfg_valid;",
     "cfg_err_q <= start && !cfg_valid;",
     "an illegal start while busy raises cfg_err (must be ignored)", "p_cfg_err_only_after_bad_start"),
    ("cfg_err_2cyc", "formal", "wm_controller.sv",
     "assign cfg_err = cfg_err_q;",
     "logic cfg_err_q2; always_ff @(posedge clk or negedge rst_n) if (!rst_n) cfg_err_q2 <= 1'b0; "
     "else cfg_err_q2 <= cfg_err_q; assign cfg_err = cfg_err_q || cfg_err_q2;",
     "cfg_err lasts two cycles", "p_cfg_err_pulse"),
    ("accept_blk_w_33", "formal", "wm_cfg_regs.sv",
     "blk_w >= 6'd1 && blk_w <= 6'd32",
     "blk_w >= 6'd1 && blk_w <= 6'd33",
     "blk_w = 33 is accepted as legal", "p_illegal_no_busy_no_req"),
    ("refuse_blk_h_32", "formal", "wm_cfg_regs.sv",
     "blk_h >= 6'd1 && blk_h <= 6'd32",
     "blk_h >= 6'd1 && blk_h < 6'd32",
     "the legal maximum blk_h = 32 is refused", "p_legal_start_busy"),
    ("no_beta_check", "formal", "wm_cfg_regs.sv",
     "(beta_min <= beta_max);",
     "1'b1;",
     "beta_min > beta_max is not detected", "p_illegal_start_err"),
    ("rd_req_idle", "formal", "wm_controller.sv",
     "rd_req        = 1'b0;",
     "rd_req        = 1'b1;",
     "rd_req is 1 while idle", "p_no_req_when_idle"),
    ("rd_addr_no_wait", "formal", "wm_top.sv",
     ".advance         (read_advance),",
     ".advance         (rd_req),",
     "rd_addr moves on before rd_gnt", "p_rd_hold"),
    ("wr_pop_no_wait", "formal", "wm_top.sv",
     ".pop       (write_advance),",
     ".pop       (wr_req),",
     "the write data/address change before wr_gnt", "p_wr_hold"),
    ("busy_low_at_done", "formal", "wm_controller.sv",
     "done = 1'b1;",
     "done = 1'b1; busy = 1'b0;",
     "busy is already 0 in the done cycle", "p_busy_at_done"),
    ("no_done", "formal", "wm_controller.sv",
     "done = 1'b1;",
     "done = 1'b0;",
     "a run ends (busy falls) without done", "p_busy_fall_only_after_done"),
    ("done_after_first_write", "formal", "wm_controller.sv",
     "if (write_advance && write_last)\n\t\t\t\t\tstate_d = DisplayImage;",
     "if (write_advance)\n\t\t\t\t\tstate_d = DisplayImage;",
     "alg 1 ends after the first write", "p_write_count_at_done"),
    ("factor_deadlock", "formal", "wm_controller.sv",
     "if (factors_valid)\n\t\t\t\t\tstate_d = WriteBlock;",
     "if (1'b0)\n\t\t\t\t\tstate_d = WriteBlock;",
     "alg 2 never leaves the factor step (deadlock)", "p_no_long_quiescence"),
    # data bugs: the protocol stays correct, only the scoreboard can see them
    ("edge_sum", "sim", "wm_stats.sv",
     "assign grad = (gh > gv) ? gh : gv;",
     "assign grad = gh + gv;",
     "edge operator is gh + gv instead of max(gh, gv) (another variant)", "scoreboard"),
    ("edge_ge", "sim", "wm_factor.sv",
     "(G[`WM_SUM_W-1:6] > edge_thr)",
     "(G[`WM_SUM_W-1:6] >= edge_thr)",
     "edge rule uses >= instead of >", "scoreboard (C25 boundary)"),
    ("alpha_i_not_latched", "sim", "wm_top.sv",
     ".alpha_i      (cfg_alpha_i),",
     ".alpha_i      (alpha_i),",
     "alg 1 uses the live alpha_i input, not the latched one", "scoreboard (K8)"),
]


def find(name):
    for m in MUTANTS:
        if m[0] == name:
            return m
    sys.exit(f"unknown mutant {name}; see --list")


def main():
    if len(sys.argv) == 2 and sys.argv[1] == "--list":
        for name, kind, f, _o, _n, what, catch in MUTANTS:
            print(f"{name:24s} {kind:6s} {f:20s} {what}  [{catch}]")
        return
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    name, folder = sys.argv[1], Path(sys.argv[2])
    _n, _k, fname, old, new, _w, _c = find(name)
    path = folder / "rtl" / fname
    text = path.read_text()
    count = text.count(old)
    if count != 1:
        sys.exit(f"{name}: expected the original text once in {fname}, found {count}")
    path.write_text(text.replace(old, new))
    print(f"{name}: patched {path}")


if __name__ == "__main__":
    main()
