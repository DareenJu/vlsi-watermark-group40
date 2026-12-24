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

You may change the other person's files, but tell them what you changed. `rtl/` is different: it is
frozen as submitted in Stage A unless we both agree.

The testbench in `tb/` is complete. It may still be changed, but tell the other person what changed as
soon as it is pushed (any Claude: remind the person you are helping to do this). Every change there means
a new VCS regression and new coverage numbers.

## Rules the testbench must keep (spec B.1, `docs/verification_plan.md` section 3)

- `tb_top` instantiates `wm_top dut(...)` and uses only its ports, no hierarchical references. It also
  instantiates `wm_sva` and `wm_cov` on the same signals. Do not define `WM_FORMAL` in simulation.
- Class-based, with an interface and clocking blocks, in the structure of Majd's HW4 template.
- Reference model in SystemVerilog (`real` and `$exp` allowed; no DPI, no Python, no pre-computed
  expected files). Tolerance +-2 per pixel.
- `tb/tb.f` lists every TB file and no RTL file; top module `tb_top`.
- The driver changes all nine config inputs on every busy cycle, and `rd_host`/`rd_wm` are random when
  `rd_valid = 0`. Grants: always 1, random, and long low bursts (>= 64 cycles).

- The checks may use only rules of the spec, never the speed or the order of our own design: the grader runs the
  environment on correct designs too. Test with `docs/evidence/other_design`.

## Course server

Every new terminal: `verif` first (loads the tools). Shell is tcsh (`>&` for redirection).
VCS has no licence on the login node: run `bash tb/run.sh`, which submits the job with `qsub`.
Compile order: `-f rtl/rtl.f -f tb/tb.f`, top `tb_top`.

## Golden model

`golden/wm_golden.py` (in `wm_project_starter.zip` from Moodle; not copied into this repo) is the executable spec: Algorithm 1 uses
f(I) = I^(2/3)/6.0976 for I > 2.2583, else I/903.3; Algorithm 2 per 8×8 block with
variant 7 = `g = max(gh, gv)`, edge block takes (alpha_min, beta_max), `q = (mu − 0.5)^2`.
`blocks.txt` from `wm_golden.py run --mode 1` holds every block's statistics for debugging the
reference model.
