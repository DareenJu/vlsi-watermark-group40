# The liveness proof: "every accepted start ends with done" (B.3)

Files: `formal/wm_live_step.sv` (the proof), `formal/wm_live_step_bind.sv`, `formal/run_fpv.tcl`, `formal/launch.sh`.
Run: `bash formal/launch.sh livechain`. **Status, 28 Dec: not closed. VC Formal proved 11 of the 24 steps in 4 hours; the other 13,
including the last one, are inconclusive (none falsified). It is not part of the submission.**

## 1. The steps
Definitions, all from ports: `waiting` = there is a request and no request is granted in this cycle; `work_q` = working
cycles of the run (busy, not done, not waiting; the counter of `p_run_ends` in `tb/wm_sva.sv`); `pend_q` = a start was accepted and
its done has not come. e(0) = a working cycle. e(j) = a working cycle in which the low j bits of `work_q` are all 1.

L(j) is the statement: `pend_q |-> s_eventually (done || e(j))`.

| Step | Assumes | Proves |
|---|---|---|
| 0 | F1, F2, F3, F4, G | L(0) |
| S = 1..22 | F1, F2, L(S-1) | L(S) |
| 23 | F1, F2, F5, L(22) | `start_ok |-> s_eventually done` |

| | Fact | Where it comes from |
|---|---|---|
| F1 | `p_legal_start_busy`: busy rises after an accepted start | proven on wm_top, all sizes |
| F2 | `p_busy_fall_only_after_done`: busy never falls without done | proven on wm_top, all sizes |
| F3, F4 | `p_rd_hold`, `p_wr_hold` (only the request part, which is weaker) | proven on wm_top, all sizes |
| F5 | `p_run_ends`: `work_q <= 64*pixels + 4096` while busy and not done | proven on wm_top, all sizes, with the lemmas h_inv, h_run |
| G | every request is granted in the end | spec 6.3, the environment |

The proofs of F1 to F5 are in `formal/results/report_full_all.txt` (and `report_helpers_prove.txt`, `report_run_prove.txt` for the lemmas).

Why the steps hold. Step 0: a pending run is busy (F1, F2). If it is not working it waits, the request stays (F3, F4) and is
granted in the end (G). Step S: when the low S-1 bits are all 1 and the counter moves, bit S-1 flips; if this happens again and again,
every second time bit S-1 was 1, and that is e(S). Step 23: the first e(22) sets bit 22; a second one would need
`work_q` = 2^23 - 1 = 8,388,607, but F5 allows at most 64*65,536 + 4,096 = 4,198,400. So a run cannot stay pending.

## 2. Assumptions about the environment
- Only G. There is no limit on how long a grant takes, on its pattern, on the image size, on the algorithm or on the configuration.
- F1 to F5 were proven with two assumptions that are rules of the spec: `rd_valid` comes one cycle after an accepted read (rule 4),
  and `start` is a one-cycle pulse (port list). So the final result holds under the same two rules.
- As in all our formal runs, rst_n stays 1 after the reset state. A reset in the middle of a run ends it on purpose (simulation).

## 3. Circular reasoning, vacuity, overflow
- **Circular reasoning.** Each step assumes only the step before it, never its own result or a later one. In `wm_live_chain` every step
  is an instance with free ports of its own, so an assumption of one step cannot help another. F1 to F5 are safety properties, proven
  without any liveness assumption.
- **Vacuity.** The assumed facts are true on the real chip, and it completes runs, so they do not exclude everything. Cover properties
  in each step check that runs happen. The covers and the non-vacuity marks of VC Formal still have to be read in the reports.
- **Overflow and saturation.** `work_q` has 23 bits and stops at 2^23 - 1. The largest allowed value is about half of that,
  so in step 23 it never saturates. Steps 1 to 22 do not use the limit; at saturation all bits are 1, every working cycle is an e(S), and
  the step still holds. `npix_q` has 17 bits; its largest value is 65,536, which fits.

## 4. What runs on what
- `live_chain`: an abstraction. The ports are free inputs, and only F1 to F5 and G are known about them. The result holds for every design
  with these properties, so also for wm_top.
- `live_last`: step 23 on the real wm_top; L(22) is assumed, and it comes from `live_chain`.
- **The proof is therefore compositional.** The direct proof of the same property on wm_top without these facts did not converge
  (`report_live_full.txt`: inconclusive), and the report must keep saying that.

## 5. What was checked before VC Formal
With Yosys and Z3, in a counting form written by hand (a stronger safety version of each step): all 24 steps pass by induction and from reset.
Without F5 step 23 fails, without F3 and F4 step 0 fails, and without F2 step 23 fails, as they should. This is a check of the
argument, not of the SVA text itself.

## 6. What changed in the repo
Compared with commit 361632a: no change in `rtl/`, `tb/`, `logs/`, `cov_report/`, `formal/results/`, the lemmas and the older checkers. New:
the two `wm_live_step` files. `run_fpv.tcl` and `launch.sh` got a new mode; the commands for the older runs are the same.
