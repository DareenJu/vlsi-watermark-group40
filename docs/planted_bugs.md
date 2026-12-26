# Planted bugs (B.5) - results so far

The bugs are defined in `formal/mutants/make_mutant.py` (one small, realistic change each,
applied to a copy of the RTL; `rtl/` is never touched). B.5 grades how many buggy designs the
environment catches, in simulation and in formal, while it passes on the correct design.

**Correct design:** 0 assertion firings in all 50 Stage A tests (with and without stalls).

## Simulation preview (Stage A testbench + `tb/wm_sva.sv`, Verilator, 50 tests)

This uses the old Stage A testbench, not the Stage B environment: it shows what the SVA alone
catches with tests that were not written for it. "TB" = the Stage A comparison against the
golden output files.

| Bug | Kind | What it breaks | SVA caught (tests) | Property that fired | TB caught |
|---|---|---|---|---|---|
| no_cfg_err | protocol | illegal start never raises cfg_err | 50/50 | p_illegal_start_err | 50/50 |
| cfg_err_when_busy | protocol | illegal start while busy raises cfg_err | 50/50 | p_cfg_err_only_after_bad_start | 50/50 |
| cfg_err_2cyc | protocol | cfg_err lasts two cycles | 50/50 | p_cfg_err_pulse | 50/50 |
| accept_blk_w_33 | protocol | blk_w = 33 accepted as legal | **0/50** | - | 0/50 |
| refuse_blk_h_32 | protocol | legal blk_h = 32 refused | 10/50 | p_legal_start_busy | 10/50 |
| no_beta_check | protocol | beta_min > beta_max not detected | **0/50** | - | 0/50 |
| rd_req_idle | protocol | rd_req = 1 while idle | 50/50 | p_reset_outputs_zero | 50/50 |
| rd_addr_no_wait | protocol | rd_addr moves before rd_gnt | 13/50 (the stall tests) | p_rd_hold | 13/50 |
| wr_pop_no_wait | protocol | write changes before wr_gnt | 13/50 (the stall tests) | p_wr_hold | 13/50 |
| busy_low_at_done | protocol | busy already 0 in the done cycle | 50/50 | p_busy_at_done | 50/50 |
| no_done | protocol | run ends without done | 50/50 | p_busy_fall_only_after_done | 50/50 |
| done_after_first_write | protocol | alg 1 ends after the first write | 17/50 (alg 1 tests) | p_write_count_at_done | 17/50 |
| factor_deadlock | protocol | alg 2 stuck in the factor step | 33/50 (alg 2 tests) | p_no_long_quiescence | 33/50 (timeout) |
| edge_sum | data | edge operator gh + gv (another variant) | 0/50 (expected) | - | 10/50 |
| edge_ge | data | edge rule >= instead of > | 0/50 (expected) | - | 8/50 |
| alpha_i_not_latched | data | alg 1 uses the live alpha_i | 0/50 (expected) | - | 15/50 |

What this shows:

- The SVA catches 11 of the 13 protocol bugs with tests that were never written for it, and it
  catches the deadlock within 32 cycles instead of waiting for a testbench timeout.
- The 2 it misses, `accept_blk_w_33` and `no_beta_check`, are illegal starts the Stage A tests
  never try. They are coverage holes, not checker holes: plan row C12 (with the new bin for the
  value 33) makes the Stage B tests try them, and formal tries every illegal start anyway.
- The data bugs leave the protocol correct, so the SVA rightly stays silent; only a comparison
  of pixel values catches them. In Stage B that is the scoreboard against the SV reference
  model, with the driver changing the config inputs while busy (plan K8) and the directed
  blocks for the edge boundary (C25).

## Formal (VC Formal, full size, 30 min per bug)

Run with `bash formal/mutants/run_formal.sh`, then `bash formal/mutants/run_formal.sh summary`
(24 Dec 2026, new checker; p_no_long_quiescence with a limit of 64 cycles in these runs). **All 13 protocol bugs caught**, including the two the old simulation tests
missed, because formal tries every illegal start.

| Bug | Falsified properties |
|---|---|
| no_cfg_err | p_illegal_start_err |
| cfg_err_when_busy | p_cfg_err_only_after_bad_start, p_start_while_busy_ignored |
| cfg_err_2cyc | p_cfg_err_pulse |
| accept_blk_w_33 | p_illegal_start_err, p_illegal_no_busy_no_req, p_busy_rise_only_after_start, p_rd/wr_addr_in_image, p_no_extra_write |
| refuse_blk_h_32 | p_legal_start_busy, p_cfg_err_only_after_bad_start |
| no_beta_check | p_illegal_start_err, p_illegal_no_busy_no_req, p_busy_rise_only_after_start, p_rd/wr_addr_in_image, p_no_extra_write, p_write_count_at_done |
| rd_req_idle | p_no_req_when_idle, p_illegal_no_busy_no_req, p_no_req_at_done, p_rd_hold, p_rd_addr_in_image, p_done_within_16, p_no_long_quiescence |
| rd_addr_no_wait | p_rd_hold, p_no_long_quiescence |
| wr_pop_no_wait | p_wr_hold, p_no_long_quiescence |
| busy_low_at_done | p_busy_at_done, p_busy_fall_only_after_done, p_legal_start_busy, p_illegal_start_err |
| no_done | p_busy_fall_only_after_done, p_done_within_16, p_start_while_busy_ignored |
| done_after_first_write | p_write_count_at_done |
| factor_deadlock | p_no_long_quiescence |

The 3 data bugs are not formal targets (the properties check the protocol, not pixel values);
the scoreboard catches them in simulation.

## Simulation with the class-based testbench (tb/, 22 Dec, Verilator 5.054)

Each bug in a copy of the RTL, full regression (`+TEST=all +SEED=1`), stop after 30 errors.
Correct RTL: 11/11 tests PASS, 0 errors. **16 of 16 bugs caught.**

| Bug | Result | Scoreboard msgs | SVA msgs |
|---|---|---|---|
| no_cfg_err | CAUGHT | 15 | 15 |
| cfg_err_when_busy | CAUGHT | 10 | 20 |
| cfg_err_2cyc | CAUGHT | 15 | 15 |
| accept_blk_w_33 | CAUGHT | 7 | 23 |
| refuse_blk_h_32 | CAUGHT | 13 | 12 |
| no_beta_check | CAUGHT | 7 | 23 |
| rd_req_idle | CAUGHT | 18 | 11 |
| rd_addr_no_wait | CAUGHT | 21 | 9 |
| wr_pop_no_wait | CAUGHT | 23 | 7 |
| busy_low_at_done | CAUGHT | 0 | 30 |
| no_done | CAUGHT | 7 | 23 |
| done_after_first_write | CAUGHT | 29 | 1 |
| factor_deadlock | CAUGHT | 0 | 30 |
| edge_sum | CAUGHT | 30 | 0 |
| edge_ge | CAUGHT | 30 | 0 |
| alpha_i_not_latched | CAUGHT | 30 | 0 |

The 3 data bugs (edge_sum, edge_ge, alpha_i_not_latched) keep the protocol correct, so only the
scoreboard against the SV reference model catches them. cfg_err_when_busy was missed until the
driver also sent *illegal* starts while busy (fixed 22 Dec). Repeated on
23 Dec after the move to `tb/`: 16/16 again (Verilator 5.054, stopped at the first error). **VCS on micron,
24 Dec 15:03, new checker: 16/16 caught, correct RTL passes** (`bash formal/mutants/run_sim.sh`,
`logs/planted_bugs.txt`).
