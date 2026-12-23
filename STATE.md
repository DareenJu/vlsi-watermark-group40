# STATE - Stage B, group 40 (updated 22 Dec 2026, 16:30)

Read this first in a new chat. Details live in the files it points to.

## Deadlines
- Stage B due **28 Dec 2026**, we submit **27 Dec**. Stage C (synthesis) due 11 Jan.
- Submission = repo root as a tar: team.txt, stageB.pdf, rtl/, tb/, logs/test.log, cov_report/, formal/.

## Split (agreed)
- **Dareen:** SVA, formal, coverage, verification plan, coverage report.
- **Nour:** interface, driver, monitor, SV reference model, scoreboard, tb_top, tb/tb.f, regression.
- **Together:** planted bugs, bugs found, stageB.pdf (shared Google Doc
  "Stage B – Verification – Group 40 (shared draft)").
- Nour: GitHub invite **still pending** (username Noormahamid); his TB **not started**, no reply
  (22 Dec). Main risk. **Backup TB done: `tb/fallback/`** (class-based, ref model bit-identical to
  the golden on the starter images; Verilator: 11/11 tests PASS, 16/16 planted bugs caught).
  Run on micron: `bash tb/fallback/run.sh` -> logs/test.log, cov_report/ (VCS not yet tried).
  He gets everything he needs from CLAUDE.md and docs/verification_plan.md section 3.

## Done (Dareen's part)
- `docs/verification_plan.md` - coverage plan C1-C28, checker plan K1-K22 (+K19b, K20b),
  section 3 = what Nour's TB must do.
- `tb/wm_sva.sv` - 22 safety properties + covers, ports only, sim + formal. Safety only in
  formal (no fairness). Compiles in VCS.
- `tb/wm_cov.sv` - covergroups for C1-C27, ports only, rebuilds images and block stats
  (matches golden blocks.txt on 128/128 blocks). Compiles in VCS. Needs Nour's tb_top to run.
- `formal/` - run_fpv.tcl (modes: full, small=WxH, mode, live fair / live K), wm_live.sv
  (liveness task), launch.sh, status.sh, mutants/ (16 planted bugs + run_formal.sh).
- `docs/planted_bugs.md` - simulation preview: SVA catches 11/13 protocol bugs on the old
  Stage A tests; the 2 misses are untested illegal starts (blk_w=33, beta order).
- `docs/stageB_report_draft.md` - draft of Dareen's report sections; **[final run]** gaps.

## Formal results (final version of the checkers)
| Run | Proven | Inconclusive | Falsified |
|---|---|---|---|
| One 8x8 block | 19/20 | p_no_long_quiescence (depth 215) | 0 |
| 2x2 alg 1 | 16 | 4 | 0 |
| 2x2 alg 2, 32x1, 1x32 (each alg) | 14 | 6 (depth 77-471) | 0 |
| Liveness unbounded (wm_live) | - | liveness, busy_progress | 0 |
| Bounded liveness K=2, N=550 | - | p_done_bounded, depth 550 | 0 |
| Full size (final, 20 props) | 14 | 6 (depth 80-22148) | 0 |
| Addr props + helper lemma h_inv (22 Dec) | h_inv + rd + wr proven | 0 | 0 |
| => Full size overall | **16/20** | 4 | 0 |

Final reports are in the repo: `formal/results/` (report_*.txt, mut_*.txt). **Formal part complete.**

## Planted bugs in formal (20 Dec): 13/13 protocol bugs caught (docs/planted_bugs.md).
Nothing running. Nour got docs/TB_TASK.md (exact TB spec for his AI).
Majd (20 Dec): add `module load VCFORMAL` after `verif`; contact by email only (majdf@tauex.tau.ac.il).
Updated Stage B/spec/starter on Moodle are identical to ours.

## Next
1. DONE 22 Dec: address properties proven at full size with lemma h_inv (formal/wm_helpers.sv).
   Copy reports wm_fv_helpers_prove, wm_fv_full_hlp into formal/results/ (not yet in repo).
2. VCS regression of the backup TB (23 Dec 02:52): 11/11 PASS, 0 SVA errors; logs/test.log and
   cov_report/ in repo. Coverage: line 100, branch 100, assert 100, cond 98.4, toggle 95.3,
   FSM 71.4 (all states hit; missing = reset in CalcFactor/DrainBlock and in the factor states),
   groups 95.7 (cg_runs gap next_cycle/many, cg_reset computing, 4 cg_cfg alg-2 bins).
   Fixed 23 Dec: new test reset_sweep (reset at every cycle 1..200 of a 1x1 run, 3 variants),
   back_to_back queues configs in advance + a long-gap start, 2 more alg-2 corner configs.
   Local: 12/12 PASS. -> rerun `bash tb/fallback/run.sh`, recommit logs/test.log + cov_report.
   Remaining holes to EXPLAIN in the report: never-toggling top bits (t_q[11:10], mul_p[27],
   div_quotient[12]) = unreachable value ranges; cond 91.7 result_buffer, 93.3 stats.
3. Nour: no TB, no reply. Decide: promote tb/fallback to tb/ (submission needs tb/tb.f, top tb_top).
6. Paste Dareen's sections into the Google Doc; export stageB.pdf; tar; submit 27 Dec.

## Server notes
- Every terminal: `verif`. Shell is tcsh (`>&`; for bash loops use `bash -c '...'`).
- Long jobs: **qsub**, never qrsh (VPN drops). Runs need separate folders (vcst_rtdb lock).
- Work inside the VNC (micron-x04:1) or ssh; PowerShell prompt `PS C:\...` = laptop, not micron.
- RTL is frozen (Stage A); changes only if both agree.
