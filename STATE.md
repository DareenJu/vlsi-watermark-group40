# STATE - Stage B, group 40 (updated 23 Dec 2026, 03:10)

Read this first in a new chat. Details live in the files it points to.

## Deadlines
- Stage B due **28 Dec 2026**, we submit **27 Dec**. Stage C (synthesis) due 11 Jan.
- Submission = repo root as a tar: team.txt, stageB.pdf, rtl/, tb/, logs/test.log, cov_report/, formal/.

## Split (agreed 11 Dec) and status
- **Dareen:** SVA, formal, coverage, verification plan, coverage report. **Done** (see below).
- **Nour:** interface, driver, monitor, SV reference model, scoreboard, tb_top, tb/tb.f, regression.
  GitHub invite still pending (username Noormahamid); no TB and no reply as of 23 Dec.
- **Together:** planted bugs, bugs found, stageB.pdf (Google Doc
  "Stage B – Verification – Group 40 (shared draft)").
- **Backup TB built by Dareen: `tb/fallback/`** covers every item of Nour's part (below).
  Decision pending: if nothing from Nour, move tb/fallback to tb/ and email Majd (To) + lecturer (CC),
  facts only (split, dates, what is in the repo), asking how each part is evaluated.

## Backup testbench `tb/fallback/` (class-based, HW4 template structure)
- `wm_if.sv` (cb + mon_cb clocking blocks, TB/MON/DUT modports), `wm_tb_pkg.sv` (wm_cfg with
  constraints, generator, driver, memory model, monitor, wm_ref reference model, scoreboard, env,
  12 tests), `tb_top.sv` (wm_top dut + wm_sva + wm_cov on the same ports), `tb.f`, `img/` (starter
  images as input hex), `run.sh`, `cm_hier.cfg`.
- Reference model `wm_ref`: **bit-identical to golden/wm_golden.py** (scene64, checker64,
  scene256, both modes: 147,456/147,456 pixels identical).
- Tests: default_cfg, real_images, random, random_big, sizes, illegal, start_while_busy,
  back_to_back, reset_mid_run, reset_sweep, corners, stalls (`+TEST=all` = regression).
- Run on micron: `bash tb/fallback/run.sh` (qsub job tb_reg, refuses a double launch)
  -> logs/test.log, logs/compile.log, cov_report/. One test: `bash tb/fallback/run.sh <test> [seed]`.
- Plusargs: +TEST, +SEED, +IMG_DIR (default tb/fallback/img: change if moved to tb/),
  +MAX_RUN_CYCLES, +DEBUG.

## Results
**VCS regression (23 Dec 03:05, in repo): 12/12 PASS, 0 SVA errors, 0 scoreboard errors,
largest |pixel diff| 1.**

Coverage (cov_report/dashboard.txt): **total 98.60** - line 100, cond 98.40, toggle 95.39,
FSM 96.43, branch 100, assert 100, **functional groups 100**.
- Before reset_sweep: FSM 71.43, groups 95.71 (missing: reset in CalcFactor/DrainBlock and in the
  factor states; start in first idle cycle / after a long gap; 4 alg-2 config bins). Closed by
  reset_sweep, the back_to_back fix and 2 more alg-2 corner configs.
- Still open, to EXPLAIN in the report: last FSM transition(s), cond holes (result_buffer 91.67,
  stats 93.33), never-toggling top bits (factor t_q[11:10], mul_p[27], div_quotient[12];
  divider/exp/datapath/addr-gen toggles 85-91%) = value ranges the math cannot reach.

**Formal (all reports in formal/results/):**
| Run | Proven | Inconclusive | Falsified |
|---|---|---|---|
| One 8x8 block | 19/20 | p_no_long_quiescence (depth 215) | 0 |
| 2x2 alg 1 | 16 | 4 | 0 |
| 2x2 alg 2, 32x1, 1x32 (each alg) | 14 | 6 (depth 77-471) | 0 |
| Liveness unbounded (wm_live) | - | liveness, busy_progress | 0 |
| Bounded liveness K=2, N=550 | - | p_done_bounded, depth 550 | 0 |
| Full size (20 props, all together) | 14 | 6 (depth 80-22148) | 0 |
| Addr props alone, full size | - | rd depth 174, wr depth 126 | 0 |
| Helper lemma h_inv (formal/wm_helpers.sv) | **h_inv proven** | 0 | 0 |
| Addr props assuming h_inv | **rd + wr proven** (non-vacuous) | 0 | 0 |
| **=> Full size overall** | **16/20** | 4 | 0 |
h_inv = exact address-generator invariant, formal only (internal signals), RTL untouched; also
checked in random sim (3M cycles, 0 failures; a wrong version fails). Written up in the draft.

**Planted bugs (docs/planted_bugs.md, formal/mutants/make_mutant.py, 16 bugs):**
- Formal: 13/13 protocol bugs caught.
- Simulation with the backup TB (Verilator): **16/16 caught**, incl. the 3 data bugs (only the
  scoreboard sees them). cfg_err_when_busy was missed until the driver also sent illegal starts
  while busy (fixed). Not yet repeated with VCS.

## Next (in order)
1. **B.1 report section for the TB** (architecture, reference model, tests, scoreboard checks) -
   not written yet; draft it from the code.
2. **Coverage-hole explanations** for the report (open items above): read cov_report/ mod*.html.
3. Planted bugs with VCS (same 16 mutants through tb/fallback).
4. "Bugs found" section: no RTL bug found in Stage B; TB bugs found while building (disable fork
   killed the env threads; start-while-busy sent only legal configs).
5. Nour decision -> move tb/fallback to tb/ (fix tb.f paths and img_dir default), rerun run.sh.
6. Paste sections into the Google Doc (docs/stageB_report_draft.md has Dareen's), export
   stageB.pdf, tar, clean-test the tar, submit 27 Dec.

## Server notes
- Connect: TAU VPN, then `ssh dareenjubran@micron-x04.eng.tau.ac.il` (full name needed).
- Every terminal: `verif`, and for formal `module load VCFORMAL`. Shell is tcsh (`>&`; bash loops
  via `bash -c '...'`).
- Paste commands **one line at a time**, wait for the prompt (pasting blocks caused double launches).
- Long jobs: **qsub**, never qrsh (VPN drops). formal/launch.sh and tb/fallback/run.sh refuse to
  start a job that is already queued/running. Formal runs need separate folders (vcst_rtdb lock).
- After submitting, wait until `qstat` is empty before reading logs (else you see the old run).
- PowerShell prompt `PS C:\...` = laptop, not micron. RTL is frozen (Stage A).
- Majd: email only (majdf@tauex.tau.ac.il).
