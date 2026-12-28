# STATE - Stage B, group 40 (updated 26 Dec 2026, 15:00)

Whole-project status: `STATUS.md`. This file: Stage B details, for a new chat. Details live in the files it points to.

## Deadlines
- Stage B due **28 Dec 2026**, we submit **27 Dec**. Stage C (synthesis) due 11 Jan.
- Submission = repo root as `wm_G40_stageB.tar.gz`: team.txt, stageB.pdf, rtl/, tb/, logs/test.log, cov_report/, formal/.

## What the official PDFs require (read 24 Dec; the PDFs are on Moodle, not in the repo)
- B.3: prove the Section 4.2 rules with VC Formal **and** the liveness "every accepted start ends with done"; the
  properties use only the ports of wm_top. (Our lemmas look inside, they are proof steps; the report says so.)
- B.5: graded by how many buggy designs we catch **while passing a correct design** (it may not work like ours), coverage,
  B.1, B.3, the plan and the document. 8 points off per day late.
- B.4 + 8.1: tb/, logs/test.log, cov_report/, all formal files and results, stageB.pdf, team.txt (group number, then both
  IDs). Archive `wm_G40_stageB.tar.gz`. Must run from a clean copy.
- stageB.pdf: plan (two tables), structure of the environment, bugs found in our own RTL, coverage with every hole
  explained, formal properties with results; plus names and IDs, final workspace path, waveforms or key prints, schematic view.
- 6.4: reset changes away from the clock edge. No oral exam. Stages weigh 20 / 20 / 60.

## Read this before trusting the results below
All results are from the 24 Dec checker (commit 17bbb7d), except the formal size sweep (2x2, 32x1, 1x32), the
one-block liveness runs and the address properties run alone. Those are only a comparison. "20/20" is the old set; there are 21 now.

## Split (agreed 11 Dec)
- **Dareen:** SVA, formal, coverage, verification plan, coverage report.
- **Noor:** interface, driver, monitor, SV reference model, scoreboard, tb_top, tb/tb.f, regression.
- **Together:** planted bugs, bugs found, stageB.pdf (Google Doc
  "Stage B – Verification – Group 40 (shared draft)").
- All parts are in the repo. Open tasks: `STATUS.md`.

## Testbench `tb/` (class-based, HW4 template structure)
- `wm_if.sv` (cb + mon_cb clocking blocks, TB/MON/DUT modports), `wm_tb_pkg.sv` (wm_cfg with
  constraints, generator, driver, memory model, monitor, wm_ref reference model, scoreboard, env,
  14 tests), `tb_top.sv` (wm_top dut + wm_sva + wm_cov on the same ports), `tb.f`, `img/` (starter
  images as input hex), `run.sh`, `cm_hier.cfg`.
- Reference model `wm_ref`: **bit-identical to golden/wm_golden.py** (scene64, checker64,
  scene256, both modes: 147,456/147,456 pixels identical).
- Tests: default_cfg, real_images, random, random_big, sizes, illegal, start_while_busy,
  back_to_back, reset_mid_run, reset_sweep, corners, stalls, exact_cases, level_sweep (`+TEST=all` = regression).
- Run on micron: `bash tb/run.sh` (qsub job tb_reg, refuses a double launch)
  -> logs/test.log, logs/compile.log, cov_report/. One test: `bash tb/run.sh <test> [seed]`.
- Plusargs: +TEST, +SEED, +IMG_DIR (default tb/img),
  +MAX_RUN_CYCLES, +DEBUG.

## Results
**Final VCS regression (24 Dec, 14 tests, new checker, in repo): 14/14 PASS, 0 SVA errors, 0 scoreboard errors,
largest |pixel diff| 1, 742 runs (368 completed, 374 reset on purpose), 580,639 pixel checks.** Planted bugs 16/16
with the new checker too (VCS, 24 Dec 15:03), correct RTL passes.

Coverage (cov_report/dashboard.txt): **total 98.74** - line 100, cond 96.83, toggle 94.94,
FSM 100, branch 99.39, assert 100, functional groups 100. Open items checked: only the unreachable
ones of report section 6 are left (the drop from 99.12 is only the two new counters of wm_sva).
- Test 13, `exact_cases`, builds 4 cases that random data had hit only by luck.
- Audit 23 Dec: 21 random seeds (1-21) and WM_SHARE=0 pass (Verilator); no latches, no
  combinational loops, no multiple drivers (Yosys); fixed-point arithmetic vs exact rule: alg 1 all
  16.8M inputs, alg 2 300M random pixels, never more than 1 off. Automatic mutation found a testbench gap
  (divider, e^-q table), closed by test 14 `level_sweep`.
- Golden model (23 Dec, `docs/evidence/golden_check.py <wm_golden.py> 1 2 3`): wm_ref identical on 1,101 images /
  1,772,608 pixels, chip at most 1 off; tb/img hex files identical to the starter PNGs; ports identical
  to the starter wm_top; team card of group 40 = our variant 7 and defaults.
- All remaining holes are unreachable; each one is explained with its bound in the report draft,
  section 6 (bounds checked exhaustively in C and with temporary monitors in simulation).

**Formal (all reports in formal/results/):**
| Run | Proven | Inconclusive | Falsified |
|---|---|---|---|
| One 8x8 block, 24 Dec checker | 15/21 | 6 (depth 79-1030) | 0 |
| Liveness unbounded, full size, both lemmas, 24 Dec | - | both | 0 |
| 2x2 alg 1 | 16 | 4 | 0 |
| 2x2 alg 2, 32x1, 1x32 (each alg) | 14 | 6 (depth 77-471) | 0 |
| Liveness unbounded (wm_live) | - | liveness, busy_progress | 0 |
| Bounded liveness K=2, N=550 | - | p_done_bounded, depth 550 | 0 |
| Full size, no lemma, 24 Dec checker | 14/21 | 7 (depth 80-21114), the 7 that the lemmas prove | 0 |
| Addr props alone, full size | - | rd depth 174, wr depth 126 | 0 |
| Helper lemma h_inv (formal/wm_helpers.sv) | **h_inv proven** | 0 | 0 |
| Addr props assuming h_inv | **rd + wr proven** (non-vacuous) | 0 | 0 |
| Second lemma h_run, then 5 run properties + h_run_ends, 24 Dec | **all proven** | 0 | 0 |
| **=> Full size overall, 24 Dec checker** | **21/21** | 0 | 0 |
**Second lemma h_run (formal/wm_helpers_run.sv), 23 Dec, for the last 4 (p_no_extra_write,
p_write_count_at_done, p_done_within_16, p_no_long_quiescence): inductive with yosys-smtbmc + z3 on
the real control logic at full size (statistics values left free, pixel arithmetic cut), and holds in
the full simulation regression. **VC Formal, 23 Dec: h_run proven, then all four + h_run_ends
proven, non-vacuous. => 20/20 safety properties at full size.** Reports:
report_run_prove.txt, report_full_run.txt. (Only the two liveness runs stay inconclusive.)**
h_inv = exact address-generator invariant, formal only (internal signals), RTL untouched; also
checked in random sim (3M cycles, 0 failures; a wrong version fails). Written up in the draft.

**Planted bugs (docs/planted_bugs.md, formal/mutants/make_mutant.py, 16 bugs):**
- Formal: 13/13 protocol bugs caught.
- Simulation (VCS, 24 Dec, new checker): 16/16 caught, correct RTL passes (logs/planted_bugs.txt). The 3 data bugs
  are seen only by the scoreboard.

## Next (in order) - after the check against the Stage B PDF, 24 Dec
What changed on 24 Dec: p_no_long_quiescence limit 32 -> 1024 (a slower correct design failed every test); new p_run_ends
(liveness as a ports-only safety property); reset away from the clock edge; a missing image no longer stops the run;
archive name wm_G40_stageB.tar.gz. Checked here: 14/14, a second correct design 14/14
(docs/evidence/other_design), both lemmas and all run properties inductive at full size (Yosys + Z3).
1. DONE 24 Dec: regression; planted bugs in VCS 16/16; formal helpers_prove (h_inv), run_prove (h_run, 417 s),
   full_hlp (2/2), full_run (6/6, with p_run_ends): all proven. Seen 26 Dec: formal planted bugs 13/13, small 15/21
   (6 inconclusive), live_full 2 inconclusive, 0 falsified. full 14/21, the other 7 proven
   with the lemmas => 21/21 at full size.
2. Already started, do not start again (kept for reference): `module load VCFORMAL`, `bash formal/launch.sh helpers`, `... run` (3 jobs), `... full`, `... small`,
   `bash formal/mutants/run_formal.sh`. live_full may stay inconclusive; p_run_ends is the proof.
3. Copy full, small, live_full and the 13 mutant reports into formal/results/: DONE. The report text is final.
   DONE 26 Dec: `bash formal/launch.sh all` = one run, all 21 properties, both lemmas: 21/21 proven, 0 inconclusive
   (report_full_all.txt); it is the main row of the report table. All reports are in formal/results/ (a1084fe).
   26 Dec: Dareen has the whole report as a Word file (plan tables, schematics, IDs inside; not in the repo).
   28 Dec: extra liveness attempt `launch.sh livechain` (docs/evidence/liveness_proof.md), VC Formal, 4 h: 11 of 24 steps proven,
   13 inconclusive incl. the final one; on wm_top inconclusive; 0 falsified, all non-vacuous. NOT used in the submission: the report keeps
   the liveness argument with p_run_ends. The archive is built from commit 361632a (without wm_live_step) + the final stageB.pdf.
4. Google Doc: report + plan tables + names and IDs + workspace path + waveform or key prints + schematics
   (Section 8.1), both read it, export stageB.pdf to the repo root, commit.
5. `bash make_submission.sh`, run the unpacked copy on micron. Target 26 Dec, submit 27 Dec.

## Server notes
- Connect: TAU VPN, then `ssh <TAU username>@micron-x04.eng.tau.ac.il` (full name needed).
- Every terminal: `verif`, and for formal `module load VCFORMAL`. Shell is tcsh (`>&`; bash loops
  via `bash -c '...'`).
- Paste commands **one line at a time**, wait for the prompt (pasting blocks caused double launches).
- Long jobs: **qsub**, never qrsh (VPN drops). formal/launch.sh and tb/run.sh refuse to
  start a job that is already queued/running. Formal runs need separate folders (vcst_rtdb lock).
- After submitting, wait until `qstat` is empty before reading logs (else you see the old run).
- PowerShell prompt `PS C:\...` = laptop, not micron. RTL is frozen (Stage A).
- Majd: email only (majdf@tauex.tau.ac.il).
