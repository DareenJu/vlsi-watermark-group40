# Testbench task (Noor) - exactly what to create

Give this whole file to your AI. Everything else in the repo already exists; do not change
`rtl/`, `tb/wm_sva.sv`, `tb/wm_cov.sv`, `formal/` or `docs/`.

## Files to create

| File | Content |
|---|---|
| `tb/wm_if.sv` | interface `wm_if (input logic clk)` |
| `tb/wm_tb_pkg.sv` | package `wm_tb_pkg`: classes below |
| `tb/tb_top.sv` | module `tb_top` |
| `tb/tb.f` | file list (TB files only, no RTL) |
| `tb/run.sh` | compile + run one test, and run the regression |
| `logs/test.log` | output of the full regression |

## Rules (spec B.1 - graded)
- `tb_top` instantiates `wm_top dut(...)` and uses **only its ports**. No hierarchical references.
- Class-based, with the interface and clocking blocks. Mailboxes between classes.
- Reference model **in SystemVerilog** (`real`, `$exp`, `$pow` allowed). **No DPI, no Python,
  no pre-computed expected files.** Must follow `golden/wm_golden.py` of the starter kit exactly
  (variant 7: g = max(gh, gv); edge block takes (alpha_min, beta_max); q = (mu - 0.5)^2).
- A written pixel passes if |wr_data - expected| <= 2.

## 1. `tb/wm_if.sv` (same style as Majd's HW4 `fifo_if.sv`)
- Signals = every port of `wm_top` (copy the port list of `tb/wm_sva.sv`), plus `rst_n`.
- `clocking cb @(posedge clk); default input #1step output #1;` outputs: start, mode, blk_w,
  blk_h, alpha_i, alpha_min, alpha_max, beta_min, beta_max, edge_thr, rd_gnt, rd_valid,
  rd_host, rd_wm, wr_gnt; inputs: all DUT outputs.
- `clocking mon_cb @(posedge clk); default input #1step;` all signals as inputs.
- modports `TB (clocking cb, output rst_n)`, `MON (clocking mon_cb, input rst_n)`, `DUT`.

## 2. `tb/wm_tb_pkg.sv` classes
- **`wm_cfg`** (transaction): rand mode, blk_w, blk_h, alpha_i, alpha_min, alpha_max,
  beta_min, beta_max, edge_thr; host and watermark images (byte arrays, W*H each, W = 8*blk_w,
  H = 8*blk_h); flag `legal`. Constraints selectable: legal / illegal / team default
  (6, 228, 246, 7, 33, 16).
- **`wm_mem`** (memory model, drives the read port): answers each accepted read
  (rd_req && rd_gnt) with rd_valid = 1 and the pixel at rd_addr **exactly one cycle later**.
  When rd_valid = 0 it drives **random values** on rd_host / rd_wm.
- **`wm_driver`**: drives start (one-cycle pulse) and the config. **While busy = 1 it changes
  all nine config inputs to random values every cycle.** Drives rd_gnt and wr_gnt with a
  selectable pattern: always 1 / random with probability p / long low bursts of 64-200 cycles.
- **`wm_monitor`**: records every accepted write (wr_req && wr_gnt: address, data), done,
  cfg_err; sends them to the scoreboard.
- **`wm_ref`** (reference model): computes the expected image from the config and images.
  Also returns per block: edge, floor(G/64), sum gh vs sum gv, sigma == 0, R < 1; and per pixel
  the value before clamping (used for coverage).
- **`wm_scoreboard`**: for each accepted write: |got - expected| <= 2, address written only once
  (W*H bitmap); at done: every pixel written. Counts errors, prints PASS/FAIL per test.
- **`wm_env`**: builds everything, forks the run tasks, a **watchdog** (fail if no done/cfg_err
  within a time limit).

## 3. `tb/tb_top.sv`
- Clock, `wm_if bus(clk)`, `wm_top dut(...)` connected to `bus` signals, the env.
- Also, next to the DUT, connected to the same signals with every port:
  `wm_sva u_sva (...)` and `wm_cov u_cov (...)` (both already in `tb/`).
- Test selected with `+TEST=<name>`, seed with `+SEED=<n>`.

## 4. Tests (all must PASS on the current RTL)
Random tests in both modes and many sizes (1..32 blocks each side, including 32x32, 32x1, 1x32),
each grant pattern, plus these directed tests:
- every illegal start: blk_w = 0, blk_w = **33**, blk_w = 63, blk_h = 0, blk_h = **33**,
  alpha_min > alpha_max, beta_min > beta_max, several at once - expect cfg_err, no busy;
- start while busy (during reads, during writes, **in the done cycle**) - must be ignored;
- two runs back to back without reset, with a mode change;
- an illegal start followed by a legal one;
- reset in the middle of a run, then a full run;
- images: flat all-128, flat all-0, flat all-255, checkerboard 0/255, alpha_i = 0 and 255,
  edge_thr = 0 and 255, alpha_min = alpha_max, beta_min = beta_max.

## 5. `tb/tb.f` and running
- `tb/tb.f`: `tb/wm_if.sv tb/wm_tb_pkg.sv tb/wm_sva.sv tb/wm_cov.sv tb/tb_top.sv` (no RTL).
- Compile (from repo root, after `verif`):
  `vcs -sverilog -assert svaext -timescale=1ns/1ps +incdir+. -f rtl/rtl.f -f tb/tb.f -top tb_top -cm line+cond+fsm+tgl+branch+assert -o simv`
- Run on the server through `qrsh -V -cwd -b y -q normal ...` (long ones with `qsub`).
- Regression: every test, write all output to `logs/test.log`, with one PASS/FAIL line per test
  and a total at the end. Coverage database `simv.vdb` (Dareen makes the report from it).

## Done = 
All tests PASS, 0 SVA errors, `logs/test.log` committed, everything pushed to the repo.
