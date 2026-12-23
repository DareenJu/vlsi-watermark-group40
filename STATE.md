# STATE - Stage B, group 40 (updated 23 Dec 2026, 03:40)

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
- **Testbench: Dareen's backup TB is now the official one, in `tb/`** (moved from tb/fallback on
  23 Dec). It covers every item of Nour's part. Still open: the email to Majd (To) + lecturer (CC),
  facts only (split, dates, what is in the repo), asking how each part is evaluated.

## Testbench `tb/` (class-based, HW4 template structure)
- `wm_if.sv` (cb + mon_cb clocking blocks, TB/MON/DUT modports), `wm_tb_pkg.sv` (wm_cfg with
  constraints, generator, driver, memory model, monitor, wm_ref reference model, scoreboard, env,
  12 tests), `tb_top.sv` (wm_top dut + wm_sva + wm_cov on the same ports), `tb.f`, `img/` (starter
  images as input hex), `run.sh`, `cm_hier.cfg`.
- Reference model `wm_ref`: **bit-identical to golden/wm_golden.py** (scene64, checker64,
  scene256, both modes: 147,456/147,456 pixels identical).
- Tests: default_cfg, real_images, random, random_big, sizes, illegal, start_while_busy,
  back_to_back, reset_mid_run, reset_sweep, corners, stalls (`+TEST=all` = regression).
- Run on micron: `bash tb/run.sh` (qsub job tb_reg, refuses a double launch)
  -> logs/test.log, logs/compile.log, cov_report/. One test: `bash tb/run.sh <test> [seed]`.
- Plusargs: +TEST, +SEED, +IMG_DIR (default tb/img),
  +MAX_RUN_CYCLES, +DEBUG.

## Results
**VCS regression (23 Dec 03:05, in repo, from BEFORE the move and the two test changes below; must be rerun): 12/12 PASS, 0 SVA errors, 0 scoreboard errors,
largest |pixel diff| 1.**

Coverage (cov_report/dashboard.txt): **total 98.60** - line 100, cond 98.40, toggle 95.39,
FSM 96.43, branch 100, assert 100, **functional groups 100**.
- Before reset_sweep: FSM 71.43, groups 95.71 (missing: reset in CalcFactor/DrainBlock and in the
  factor states; start in first idle cycle / after a long gap; 4 alg-2 config bins). Closed by
  reset_sweep, the back_to_back fix and 2 more alg-2 corner configs.
- Changed 23 Dec 03:40, passed in Verilator (12/12), **not yet in VCS**: reset_sweep variant 1 now
  uses a flat black block (the checkerboard never divided, so FDivide->FIdle was hit only by luck);
  `sizes` has 32x16 (toggles npix_q[15]). Expect FSM 100.
- All other holes are unreachable; each one is explained with its bound in the report draft,
  section 6 (bounds checked exhaustively in C and with temporary monitors in simulation).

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
  while busy (fixed). Repeated 23 Dec from tb/: 16/16 (Verilator). VCS: not yet run.

## Next (in order)
1. micron: `git pull`, `verif`, `bash tb/run.sh`; when qstat is empty, `tail -20 logs/run_job.log`
   must show 12/12 PASS; commit logs/test.log, logs/compile.log, cov_report.
2. micron: `bash formal/mutants/run_sim.sh`; when done, `... run_sim.sh summary` must show 16 of 16
   and correct RTL passed; commit logs/planted_bugs.txt. (Script tested with Verilator only.)
3. Fill the **[final run]** marks in docs/stageB_report_draft.md (sections 4, 5.4, 6), delete the marks.
4. Google Doc: paste the draft and the plan tables, both read it, export stageB.pdf to the repo root,
   commit.
5. `bash make_submission.sh` (check the archive name against Moodle), then run the unpacked copy on
   micron as it prints. Target 26 Dec, submit 27 Dec.
6. Email to Majd about the split (Dareen decides).

## Server notes
- Connect: TAU VPN, then `ssh dareenjubran@micron-x04.eng.tau.ac.il` (full name needed).
- Every terminal: `verif`, and for formal `module load VCFORMAL`. Shell is tcsh (`>&`; bash loops
  via `bash -c '...'`).
- Paste commands **one line at a time**, wait for the prompt (pasting blocks caused double launches).
- Long jobs: **qsub**, never qrsh (VPN drops). formal/launch.sh and tb/run.sh refuse to
  start a job that is already queued/running. Formal runs need separate folders (vcst_rtdb lock).
- After submitting, wait until `qstat` is empty before reading logs (else you see the old run).
- PowerShell prompt `PS C:\...` = laptop, not micron. RTL is frozen (Stage A).
- Majd: email only (majdf@tauex.tau.ac.il).
