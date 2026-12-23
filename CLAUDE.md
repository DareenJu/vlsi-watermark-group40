# Notes for whoever works in this repo (Noor, Dareen, and any Claude helping either of us)

**Required first step: read `STATUS.md` (what is done and what is not, for the whole project) before
any other work here, and tell the person you are helping which open tasks are theirs. If your work
changes a status, update `STATUS.md` in the same commit.**

VLSI 2026 course project, group 40, variant 7: the visible-watermarking processor `wm_top`.
Stage B (verification) is due 28 Dec 2026; we submit on 27 Dec. Read `README.md` for the
layout and the rules we agreed on, then this file.

## Who does what in Stage B (agreed 11 Dec; current open tasks are in `STATUS.md`)

- **Noor:** interface with clocking blocks, transaction, generator, driver, monitor,
  SystemVerilog reference model, scoreboard, regression (`logs/test.log`), `tb/tb.f`, `tb_top`.
- **Dareen:** SVA (`tb/wm_sva.sv`), VC Formal (`formal/`), functional coverage, the verification
  plan (`docs/verification_plan.md`), coverage report (`cov_report/`).
- **Together:** planted bugs, bugs found, `stageB.pdf` (shared Google Doc).

Work only in your own files. To change the other person's file or anything in `rtl/`, ask
first (the RTL is frozen as submitted in Stage A unless we both agree).

**Update 23 Dec:** `tb/` now holds a complete testbench built by Dareen (see STATE.md). Noor: to
replace or change it, agree with Dareen first.

## Read before writing the testbench

1. **`docs/verification_plan.md`, section 3**: what the driver, the reference model and the
   scoreboard must do so that the checkers and the coverage work. In short:
   - the driver changes all nine config inputs on every busy cycle (the DUT must use its
     latched copy), and drives random data on `rd_host`/`rd_wm` when `rd_valid = 0`;
   - grant patterns on `rd_gnt` and `wr_gnt`: always 1, random, and long low bursts (≥ 64 cycles);
   - directed tests: every illegal start (incl. blk_w = 33 and blk_h = 33 exactly), start while busy (incl. the done cycle), back-to-back
     runs, reset while busy, flat all-128 / all-0 / all-255 blocks, a checkerboard;
   - the reference model exposes per block `edge`, `floor(G_mu)`, gh-sum vs gv-sum,
     `sigma == 0`, `R < 1`, and per pixel the exact value before clamping;
   - the scoreboard keeps a W·H written-bitmap and reports |got − exact| per pixel;
   - a watchdog fails a run that never reaches done.
2. **Spec B.1** (`Stage B` pdf): `tb_top` instantiates `wm_top dut(...)` and uses only its ports,
   no hierarchical references; class-based with an interface and clocking blocks; reference
   model in SystemVerilog (real and `$exp` allowed; no DPI, no Python, no pre-computed expected
   files); ±2 tolerance; `tb/tb.f` lists every TB file and no RTL file; top module `tb_top`.
3. **Structure the TA expects**: follow Majd's HW4 template (`HW4/starter`: `fifo_if.sv`,
   `fifo_tb_pkg.sv`, `tb_top.sv`):
   - interface `wm_if (input logic clk)` with clocking block `cb` for the driver
     (`default input #1step output #1`), clocking block `mon_cb` for the monitor (all inputs,
     `#1step`), and modports `TB` (clocking cb, output rst_n), `MON` (clocking mon_cb, input rst_n),
     `DUT`;
   - a package `wm_tb_pkg` with the classes: transaction, generator, driver, monitor,
     reference model, scoreboard (with its covergroup if any), `env` that builds them and
     forks their `run()` tasks; mailboxes between them;
   - `tb_top`: clock, interface, `wm_top dut(...)` connected to the interface signals, `env`.
4. **Hook for Dareen's files:** `tb_top` also instantiates the protocol checker next to the DUT,
   connected to the same signals: `wm_sva u_sva (.clk(clk), .rst_n(bus.rst_n), .start(bus.start), ...)`
   with every `wm_top` port. List `tb/wm_sva.sv` in `tb/tb.f`. The coverage collector (`wm_cov`,
   coming next) is hooked the same way. Do not define `WM_FORMAL` in simulation.

## Course server

Every new terminal: `verif` first (loads the tools). Shell is tcsh (`>&` for redirection).
Compile and run through `qrsh -V -cwd -b y -q normal ...`; VCS has no licence on the login node.
Compile order: `-f rtl/rtl.f -f tb/tb.f`, top `tb_top`.

## Golden model

`golden/wm_golden.py` (in `wm_project_starter.zip` from Moodle; not copied into this repo) is the executable spec: Algorithm 1 uses
f(I) = I^(2/3)/6.0976 for I > 2.2583, else I/903.3; Algorithm 2 per 8×8 block with
variant 7 = `g = max(gh, gv)`, edge block takes (alpha_min, beta_max), `q = (mu − 0.5)^2`.
`blocks.txt` from `wm_golden.py run --mode 1` holds every block's statistics for debugging the
reference model.
