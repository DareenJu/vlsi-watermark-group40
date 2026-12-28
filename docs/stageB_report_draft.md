# Stage B report (draft)

**Cover (required by Section 8.1):** Group 40, variant 7. Noor Mahameed, ID [fill in]; Dareen Jubran, ID [fill in].
Final workspace: `/project/verif/users/dareenjubran/ws/vlsi-watermark-group40` [check that the TA can read it].

Final text for the shared Google Doc; the numbers are from the runs of 24 Dec 2026. The verification plan tables are in
`docs/verification_plan.md` and go into the document as they are.

---

## 1. Verification plan

The plan has two tables (B.2): the functional coverage plan (rows C1-C28) and the checker plan
(rows K1-K23, K19b, K20b). Every row says where it lives in the environment: a covergroup of `wm_cov`, a
property of `wm_sva`, or the scoreboard. The plan was written first, and the checkers and the
coverage were built from it.

Two ideas shaped it:

- **Every checker needs a test that reaches it.** A property that never triggers catches
  nothing, so each K row names the scenario that exercises it, and the C rows measure that
  those scenarios really happened. Examples: the hold-until-grant rules (K10, K12) are only
  exercised by grant stalls (C16, C17); the illegal-start rules (K4, K5) only by illegal starts
  (C12), including the value just above the limit (blk_w = 33).
- **Some checks depend on what the driver does.** The DUT must work from its latched
  configuration, which can only be seen if the driver changes the configuration inputs while
  the chip is busy (K8). It must ignore the read data outside `rd_valid`, which can only be
  seen if the driver puts garbage there (K11). Section 3 of the plan lists these requirements
  on the testbench.

[paste the two tables from docs/verification_plan.md]

**Completion criteria.** Verification is complete when every test passes with no assertion error, every bin of the
functional coverage plan is hit, every code coverage hole is explained, every property is proven or its result is
explained, and every planted bug is caught. All of these are met (Sections 3 to 6).

---

## 2. Protocol assertions (SVA)

`tb/wm_sva.sv` is a checker module with every port of `wm_top` as an input and nothing else
(B.1, B.3). The same file is used in simulation (instantiated next to the DUT in `tb_top`) and
in formal (attached with `bind`). Each rule of Section 4.2 has at least one property.

| Property | Spec rule | Checks | Sim | Formal |
|---|---|---|---|---|
| p_reset_outputs_zero | 1 | every output is 0 at every clock edge while rst_n = 0 | yes | - (1) |
| p_legal_start_busy | 2.1 | a legal start makes busy rise in the next cycle | yes | yes |
| p_busy_rise_only_after_start | 2.1 | busy rises only after an accepted start | yes | yes |
| p_illegal_start_err | 2.2 | an illegal start makes cfg_err pulse within 2 cycles | yes | yes |
| p_illegal_no_busy_no_req | 2.2 | after an illegal start: no busy, no request | yes | yes |
| p_cfg_err_only_after_bad_start | 2.2 | cfg_err only 1-2 cycles after an illegal start | yes | yes |
| p_cfg_err_pulse | 2.2 | cfg_err is a one-cycle pulse | yes | yes |
| p_start_while_busy_ignored | 2.3 | a start while busy is ignored, including in the done cycle | yes | yes |
| p_rd_addr_in_image | 3 | rd_addr < W·H whenever rd_req | yes | yes |
| p_wr_addr_in_image | 3 | wr_addr < W·H whenever wr_req | yes | yes |
| p_rd_hold | 4 | rd_req and rd_addr hold until rd_gnt | yes | yes |
| p_wr_hold | 5 | wr_req, wr_addr and wr_data hold until wr_gnt | yes | yes |
| p_no_extra_write | 5 | never more writes than pixels | yes | yes |
| p_write_count_at_done | 5, 6 | exactly W·H writes when done comes | yes | yes |
| p_done_pulse | 6 | done is a one-cycle pulse | yes | yes |
| p_busy_at_done | 6 | busy = 1 in the done cycle, 0 in the next | yes | yes |
| p_busy_fall_only_after_done | 6 | busy falls only right after done | yes | yes |
| p_no_req_when_idle | 6 | no request while busy = 0 | yes | yes |
| p_done_within_16 | 6 | done at most 16 cycles after the last accepted write | yes | yes |
| p_no_req_at_done | 6 | no request in the done cycle | yes | yes |
| p_no_long_quiescence | 6 | a busy chip is never 1024 cycles in a row without a request or done (no internal deadlock) | yes | yes |
| p_run_ends | 6 | the cycles of a run that are not spent waiting for a grant are at most 64 per pixel + 4096: every run ends | yes | yes |
| p_no_x_outputs | 1-5 | after reset the control outputs are never X/Z, nor the address and data of a request | yes | - (2) |
| p_liveness_start_done | 6 | every accepted start ends with done | watchdog | yes (`wm_live.sv`) |
| p_done_bounded | 6 | done within N cycles if grants come within K cycles | - | yes (`wm_live.sv`) |

(1) VC Formal holds rst_n = 1 after its reset state, so the property could never trigger;
every formal proof starts from the reset state itself. (2) Formal has no X values.

The properties need a little state of their own, all built from the ports: the image size
W·H = 64·blk_w·blk_h captured at the accepted start (17 bits, so that 256×256 = 65536 fits), and
a count of accepted writes. Nine cover properties show that the interesting cases are reachable:
legal and illegal starts, a start while busy, a start in the done cycle, an illegal start
followed by a legal one, read and write stalls, and a complete run in each algorithm.

---

## 3. Formal verification (VC Formal)

**Setup.** `formal/run_fpv.tcl` loads the RTL with the checker and its bind file, defines the
clock and the active-low reset, and starts every proof from the reset state. All properties
use only the ports of `wm_top` (B.3). The environment assumptions are rules of the spec:

- `rd_valid` is 1 exactly one cycle after each accepted read (rule 4);
- `start` is a one-cycle pulse;
- liveness task only: every pending read or write request is eventually granted (6.3).

Safety and liveness are separate tasks. The safety task (`tb/wm_sva.sv`, 21 properties in
formal) has no fairness assumption, so its results hold for any grant behaviour. The liveness
task (`formal/wm_live.sv`) adds the fairness it needs. Further runs restrict the accepted image
size or the algorithm to study proof convergence; illegal starts stay unrestricted in all runs.

**Results.** "Yes" under Formal in the table of Section 2 means the property was checked in
formal; the result of each run is below.

| Task | Scope | Properties | Proven | Inconclusive (depth) | Falsified |
|---|---|---|---|---|---|
| **All safety properties in one run, with both lemmas** | **all legal sizes** | **21** | **21** | **0** | **0** |
| Safety, ports only, no lemma | all legal sizes | 21 | 14 | 7 (80–21114) | 0 |
| Address properties, with helper lemma | all legal sizes | 2 (+ lemma) | 2 + lemma | 0 | 0 |
| Five run properties (with p_run_ends) and h_run_ends, with the second lemma | all legal sizes | 6 (+ lemma) | 6 + lemma | 0 | 0 |
| Liveness, unbounded, with both lemmas | all legal sizes, fair grants | 2 | 0 | 2 | 0 |
| Safety, no lemma | one 8×8 block | 21 | 15 | 6 (79–1030) | 0 |
| Safety, no lemma (*) | 2×2 blocks, alg 1 | 20 | 16 | 4 | 0 |
| Safety, no lemma (*) | 2×2 alg 2; 32×1 and 1×32, each alg | 20 | 14 each | 6 each (77–471) | 0 |
| Liveness, unbounded | one block, fair grants | 2 | 0 | 2 | 0 |
| Liveness, bounded | one block, grants within 2 cycles | 1 | 0 | 1 (550) | 0 |

No property was falsified in any run. (*) These rows were run with an earlier version of the checker, without
p_run_ends and with a limit of 32 cycles instead of 1024 in p_no_long_quiescence. They only study
convergence: the proofs at full size cover every smaller size too. The first row
is the main result (`report_full_all.txt`); it counts because both lemmas are proven themselves (rows 3 and 4).

**Ports only (B.3).** All properties, including p_run_ends, use only the ports of `wm_top`. The two lemmas
are not properties of the interface but steps of the proof: they look at internal registers, are used only in
formal, and are themselves proven. Without them the ports-only result at full size is the second row.

**Proof convergence.** The properties that depend on address progression, on counting the
writes, or on the end of a run did not converge at full size on their own within the time given. A
maximum-size image has 65,536 pixels, so a run is far longer than the depth the tool reaches.
Even on one block six of the 21 did not converge in two hours (with the earlier checker, only one of 20), so a
smaller image does not solve the problem. We closed all seven at full size with two lemmas.

**Address properties proven at full size with a helper lemma.** Run alone, the two address
properties reached depth 174 (read) and 126 (write) without a violation (`report_full_only_*.txt`; 80 when all properties run together), which is shorter than
some complete runs. We therefore proved them with a lemma (proof decomposition). The lemma
`h_inv` (`formal/wm_helpers.sv`, formal only, RTL unchanged) states the exact invariant of the
two address generators: every cycle, `addr = (by·8 + py)·W + bx·8 + px`, the block base is
`by·8·W + bx·8`, the block counters stay inside the image, and the checker's latched pixel count
equals the DUT's latched size. Step 1 proved `h_inv` for every depth (proven, not bounded).
Step 2 assumed `h_inv` and proved `p_rd_addr_in_image` and `p_wr_addr_in_image` for every depth
(both proven, non-vacuous). Step 2 is sound because step 1 is a full proof. The lemma looks at
internal signals, so it is kept apart from the ports-only checker `wm_sva`, which remains the
portable check of the protocol. Before the formal run, `h_inv` was also checked in a random
simulation (3 million cycles, 351 runs): no failure, and a deliberately wrong version of it
failed at once, so the check is live. The size sweep (32×1, 1×32 and 2×2
blocks) was run before the lemmas and is kept in the table as a comparison.
In simulation, the same properties were checked in the full Stage B regression (Section 5), which
includes the maximum sizes 256×256, 256×8 and 8×256, both algorithms, grant stalls and resets; no
assertion violation was observed. This adds confidence but is not an exhaustive proof.
Covers and vacuity checks show that the properties are really triggered (all non-vacuous) and
that a complete run is reachable in each algorithm.

**The other five properties: a second lemma.** `p_no_extra_write`, `p_write_count_at_done`,
`p_done_within_16`, `p_no_long_quiescence` and `p_run_ends` depend on a whole run, up to 65,536 pixels, so
searching deeper cannot settle them. The lemma `h_run` (`formal/wm_helpers_run.sv`) describes every state of
the controller exactly: the in-flight counter equals the pixels in the pipeline plus the buffer;
the write position equals the number of accepted writes; the read position is ahead of it by the
in-flight pixels; and the time without a request is followed step by step through the factor unit
and the divider (at most 21 cycles). It also bounds the work of a run by its reads, writes and blocks, which
proves p_run_ends. One clock step preserves it, so it is provable by induction
for every image size. As before, VC Formal first proved `h_run` with `h_inv` assumed, and then the five
properties and `h_run_ends` with both assumed (all proven, the properties non-vacuous). **With this, all safety
properties are proven for every legal image size.** The first version of the lemma was refused by the prover, because
three of its own sums could overflow; that was corrected in the lemma, not in the RTL. As a check
that it is not trivially true, it fails on four of our planted bugs, and with the bound 20 instead
of 21 it fails in simulation.

**Liveness.** "Every accepted start ends with done" is checked as an unbounded property
(`s_eventually done`) under request fairness. The fairness is sound because the design holds
each request until it is granted (p_rd_hold, p_wr_hold, proven). A bounded version checks that
one block completes within N = 550 cycles when every request is granted within K = 2 cycles.
The deadline is chosen from the design: about 155 cycles without stalls (longest path: the
factor unit with a division) plus (128 reads + 64 writes) × 2 cycles of grant wait = 539,
rounded up to 550. Both stayed inconclusive with no violation; the bounded one was explored to
the full 550-cycle depth. The bounded form would not replace the unbounded requirement: it
says nothing about longer stalls. Separately, p_no_long_quiescence checks
that the chip never stops silently.

**The end of every run, proven at every size.** `p_run_ends` turns liveness into a safety property that the
tool can prove. It counts the cycles of a run in which the chip is *not* just waiting for a grant, and
says that this count is limited by the size of the image. If a run never reached `done`, one of two things
would have to happen: the count grows without end, which p_run_ends excludes; or the chip waits forever for a
grant, which Section 6.3 excludes, because a request is held until it is granted (p_rd_hold, p_wr_hold) and every
request is granted in the end. So every accepted start ends with `done`, for every legal size and every grant pattern
of the spec. This is about runs without a reset: formal holds rst_n = 1 after the reset state, and a reset
ends a run on purpose (checked in simulation). The limit (64 cycles per pixel + 4096) is far above what our design needs
(about 8 per pixel), because the spec sets no speed: it is a generous watchdog threshold, not a rule of the spec. For comparison, Table A1 of
Stage A gives these total times, with grants always available, for partial credit:

| | Slowest in Table A1 | Limit of p_run_ends |
|---|---|---|
| Algorithm 1 (N pixels) | 4·N + 32 cycles | 64·N + 4096 cycles |
| Algorithm 2 (B blocks) | 320·B + 32 cycles | 4096·B + 4096 cycles |

The limit of p_no_long_quiescence (1024 cycles in a row without a request) is a watchdog threshold of the same kind. Table A1
says nothing about it directly; we chose it far above the 21 cycles of our design.

**Every pixel exactly once.** The write count alone does not show this: a design could write one
address twice and skip another. In simulation the scoreboard keeps one bit per pixel. In formal it
follows from the two lemmas: the accepted writes are numbered 0, 1, 2, ... W·H - 1, `h_run` ties each number to
one position (block, row, column), and `h_inv` ties each position to one address.

---

## 4. Planted bugs (B.5)

We planted 16 bugs, each one small, realistic change in a copy of the RTL
(`formal/mutants/make_mutant.py`; `rtl/` itself is never touched). 13 break the protocol; 3 are
data bugs that leave the protocol correct and only change pixel values.

| Bug | What it breaks | Formal | Simulation | First check that fired in simulation |
|---|---|---|---|---|
| no_cfg_err | an illegal start never raises cfg_err | caught | caught | p_illegal_start_err |
| cfg_err_when_busy | an illegal start while busy raises cfg_err | caught | caught | p_cfg_err_only_after_bad_start |
| cfg_err_2cyc | cfg_err lasts two cycles | caught | caught | p_cfg_err_pulse |
| accept_blk_w_33 | blk_w = 33 is accepted | caught | caught | p_busy_rise_only_after_start |
| refuse_blk_h_32 | the legal blk_h = 32 is refused | caught | caught | p_legal_start_busy |
| no_beta_check | beta_min > beta_max is accepted | caught | caught | p_busy_rise_only_after_start |
| rd_req_idle | rd_req = 1 while idle | caught | caught | p_reset_outputs_zero |
| rd_addr_no_wait | rd_addr moves on before rd_gnt | caught | caught | p_rd_hold |
| wr_pop_no_wait | write address and data change before wr_gnt | caught | caught | p_wr_hold |
| busy_low_at_done | busy is already 0 in the done cycle | caught | caught | p_busy_at_done |
| no_done | the run ends without done | caught | caught | p_busy_fall_only_after_done |
| done_after_first_write | alg 1 ends after the first write | caught | caught | p_write_count_at_done |
| factor_deadlock | alg 2 never leaves the factor step | caught | caught | p_no_long_quiescence |
| edge_sum | edge operator gh + gv instead of max(gh, gv) | - | caught | scoreboard |
| edge_ge | edge rule >= instead of > | - | caught | scoreboard |
| alpha_i_not_latched | alg 1 uses the live alpha_i input | - | caught | scoreboard |

Formal catches 13 of 13 protocol bugs (30 minutes per bug, full size; in these runs p_no_long_quiescence uses
a limit of 64 cycles instead of 1024, so that a deadlock is found at a depth the tool reaches) and simulation catches 16 of 16. The unchanged RTL passes
both. The simulation column is from VCS (`logs/planted_bugs.txt`).

- **The two methods complement each other.** The data bugs are not formal targets, because the
  properties check the protocol and not pixel values; only the scoreboard sees them. In the other
  direction, formal found `accept_blk_w_33` and `no_beta_check` without anyone writing a test for
  them, while our Stage A tests plus the assertions missed both (11 of 13), because those tests
  never tried these illegal starts.
- **A planted bug improved the testbench.** `cfg_err_when_busy` was first missed in simulation:
  the driver sent only legal starts while the chip was busy. It now sends legal and illegal ones.

- **No false alarms on another correct design.** The environment must pass a correct design, and that design
  need not work like ours. We wrote a second, behavioural `wm_top` that follows the spec in a very different way (one read
  at a time, blocks and pixels in reverse order, repeated reads, `cfg_err` after 2 cycles, `done` after 16, and
  300 or 900 cycles of computation per block). It passes 14 of 14 tests (Verilator, `docs/evidence/other_design/`).
- **Automatic mutation** (`docs/evidence/auto_mutate_results.txt`)**.** Besides the bugs we chose, a script changed one operator or constant of the
  RTL at a random place, 144 times in the code that is in use, and ran the regression on each
  (Verilator). 121 were caught. We reviewed the other 23. For 22 the output does not change, or a
  pixel changes by no more than the tolerance of 2, so they are not errors under the spec. One is a
  real error that the tests miss: one wrong entry of the f(I) table (I = 168), which makes the pixel 3 off
  for 74 of the 65,536 combinations of alpha_i and W at that level. Our own table does not have this error:
  algorithm 1 was compared with the exact rule for all 16.8 million inputs (`docs/evidence/arith_check.c`). The first round also exposed a real gap,
  which the test `level_sweep` closes (Section 7, problem 6).

---

## 5. Testbench (B.1)

### 5.1 Architecture

`tb_top` holds the clock, the interface `wm_if`, the DUT, and next to it the protocol checker
`wm_sva` and the coverage collector `wm_cov`. All three modules are connected to the same interface
signals. The testbench uses only the ports of `wm_top`; it has no hierarchical reference into the
design. The classes are in the package `wm_tb_pkg`.

![](tb_structure.png)

CAPTION Structure of the testbench. The driver and the memory model drive the interface through `cb`; the monitor only reads it, through `mon_cb`.


| Class | Role |
|---|---|
| `wm_cfg` | transaction: one start, with the nine configuration values and the two images; constraints for legal, illegal and team-default configurations |
| `wm_generator` | creates random configurations and sends configurations to the driver through a mailbox |
| `wm_driver` | drives `start` and the configuration inputs |
| `wm_mem` | memory model: grants on both ports, read data one cycle after each accepted read |
| `wm_monitor` | turns port activity into events (start, busy, write, done, cfg_err, reset) and sends them to the scoreboard through a mailbox |
| `wm_ref` | reference model |
| `wm_scoreboard` | checks every event |
| `wm_env`, `wm_test` | build and start everything; the tests |

The driver and the memory model use the clocking block `cb` (inputs sampled `#1step` before the
clock edge, outputs driven 1 ns after it), and the monitor uses `mon_cb`, so there are no races with
the DUT.

Two choices make hidden bugs visible:

- **The configuration inputs are random in every cycle in which no start is driven**, including
  while the chip is busy. A design that reads a live input instead of its latched copy gives wrong
  pixels (this is how `alpha_i_not_latched` is caught).
- **`rd_host` and `rd_wm` are random whenever `rd_valid` = 0**, so a design that samples them in
  the wrong cycle fails.

Grants follow one of three patterns, chosen for each port separately: always 1, random with a given
probability, or random with bursts of 64-200 cycles without a grant.

### 5.2 Reference model

`wm_ref` computes the exact result in SystemVerilog with `real`, `$pow` and `$exp`, with no DPI, no
Python and no file of expected results. Algorithm 1 is computed per pixel. Algorithm 2 computes S, D
and G for each 8x8 block, then mu, sigma, E = e^-q, R, and from them alpha_k and beta_k, with the
rules of our variant 7: g = max(gh, gv), an edge block takes (alpha_min, beta_max), and
q = (mu - 0.5)^2. We compared it with the course's golden
model (`wm_golden.py`, group 40) on every completed run of the full regression, with three seeds: 1,101 images
and 1,772,608 pixels, both algorithms, all identical. On the same images the chip is never more than 1 away from
the golden model (`docs/evidence/golden_check.py`, `golden_results.txt`; Verilator).

The design itself works in fixed point, so it may differ from the exact result by up to 2 (the
spec's tolerance).

### 5.3 What the scoreboard checks

- `busy` rises in the cycle after a legal start, and never without one.
- A refused start gives `cfg_err` within 2 cycles, and `cfg_err` never appears otherwise.
- Each write is inside the image, inside a run, and to a pixel that was not written before.
- Each written pixel is within 2 of the reference model.
- At `done` every pixel has been written, at most 16 cycles after the last write.
- A failed assertion also fails the test.
- A watchdog, scaled to the image size and the grant pattern, fails a run that never ends.

### 5.4 Tests

| Test | What it does |
|---|---|
| default_cfg | team configuration, both algorithms, random grants |
| real_images | the starter images, 64x64 and 256x256, both algorithms |
| random | 40 random legal configurations and grant patterns, up to 4x4 blocks |
| random_big | 6 random configurations, up to 32x32 blocks |
| sizes | 1x1, 32x1, 1x32, 2x31, 31x2, 32x16 and 32x32 blocks, both algorithms |
| illegal | each reason for a refusal (0, 33 and 63 blocks, alpha and beta order), combinations, 20 random ones, then legal runs |
| start_while_busy | legal and illegal starts during a run must be ignored |
| back_to_back | starts in the first idle cycle after done, without reset, with changes of algorithm; one start after a long gap |
| reset_mid_run | reset during a run, then a full run |
| reset_sweep | 600 one-block runs, each reset 1 to 200 cycles after it was sent (three variants), then two full runs; the three earliest resets come before the start |
| corners | flat 0, 128 and 255, checkerboard, gradient; factors and thresholds at their limits |
| stalls | long grant stalls on each port and on both |
| level_sweep | every pixel level 0-255 through both algorithms, set up so that saturation or black pixels cannot hide an arithmetic error |
| exact_cases | four cases that random stimulus reached only by luck, built exactly (Section 6) |

**Result:** 14 of 14 tests pass, with 0 assertion errors and 0 scoreboard errors. The largest
difference from the exact result is 1. The regression accepted 742 starts:
368 runs completed and 374 were interrupted by a reset on purpose. It also had 41 refused starts and
580,639 pixel checks.

### 5.5 Key prints and waveforms

End of `logs/test.log`, 24 Dec 2026 (0 assertion errors, 0 scoreboard errors):

```
TEST back_to_back      PASS  (runs 7, refused 0, pixel checks 1152, largest |diff| 1, errors 0)
TEST corners           PASS  (runs 24, refused 0, pixel checks 7168, largest |diff| 1, errors 0)
TEST default_cfg       PASS  (runs 4, refused 0, pixel checks 10112, largest |diff| 1, errors 0)
TEST exact_cases       PASS  (runs 5, refused 0, pixel checks 24768, largest |diff| 1, errors 0)
TEST illegal           PASS  (runs 2, refused 41, pixel checks 512, largest |diff| 0, errors 0)
TEST level_sweep       PASS  (runs 5, refused 0, pixel checks 81920, largest |diff| 1, errors 0)
TEST random            PASS  (runs 40, refused 0, pixel checks 15616, largest |diff| 1, errors 0)
TEST random_big        PASS  (runs 6, refused 0, pixel checks 43072, largest |diff| 1, errors 0)
TEST real_images       PASS  (runs 6, refused 0, pixel checks 147456, largest |diff| 1, errors 0)
TEST reset_mid_run     PASS  (runs 16, refused 0, pixel checks 3391, largest |diff| 1, errors 0)
TEST reset_sweep       PASS  (runs 599, refused 0, pixel checks 21088, largest |diff| 1, errors 0)
TEST sizes             PASS  (runs 14, refused 0, pixel checks 220800, largest |diff| 1, errors 0)
TEST stalls            PASS  (runs 8, refused 0, pixel checks 2304, largest |diff| 1, errors 0)
TEST start_while_busy  PASS  (runs 6, refused 0, pixel checks 1280, largest |diff| 1, errors 0)
TOTAL: 14 tests, 14 passed, 0 failed -> PASS
```

**Waveforms.** Two views in Verdi of the test `back_to_back`, which starts seven runs without a reset between them.

![](wave_all_runs.png)

CAPTION All seven runs: one `start` and one `done` per run. Runs 1, 4 and 5 use Algorithm 1 and read and write without a break. Runs 2, 3, 6 and 7 use Algorithm 2: each block is read twice, first for its statistics and then for its pixels, so the writes come in bursts. The last run starts after a gap.

![](wave_next_start.png)

CAPTION The end of run 1 and the start of run 2. The last pixel of the 256 is written (address ff), `done` is high for one cycle, `busy` falls, and the next `start` is accepted in the first idle cycle.

### 5.6 Schematic view of the design

**[paste the hierarchical and flattened schematics from the Stage A report: the RTL has not changed]**

---

## 6. Coverage results

Final VCS regression, 24 Dec 2026, 14 tests:

| | Total | Line | Condition | Toggle | FSM | Branch | Assertions | Functional groups |
|---|---|---|---|---|---|---|---|---|
| **The chip (`tb_top.dut`)** | **98.70** | 100 | 98.17 | 95.35 | 100 | 100 | - | - |
| Whole report: the chip, our checker `wm_sva` and the functional groups | 98.74 | 100 | 96.83 | 94.94 | 100 | 99.39 | 100 | 100 |

The first row is the `dut` line of the hierarchy, the second is the dashboard, both in `cov_report/`. The chip row has
no assertions or functional groups, because these are in `wm_sva` and `wm_cov`.

![](cov_verdi.png)

![](cov_verdi_zoom.png)

CAPTION The same coverage data in Verdi: the full screen, and the table enlarged. Its `tb_top` score, 98.53, is the average without the functional groups (100); with them it is the 98.74 of the dashboard.

![](cov_verdi_groups.png)

CAPTION Functional coverage in Verdi: all 120 bins of the 11 groups are covered (U is uncovered, C is covered, X is excluded).

![](cov_verdi_modules.png)

CAPTION Coverage of each module. Line, FSM and branch are 100 in every module of the design. The open toggle and condition items (red) are explained below, module by module; `wm_sva` is our own checker.

The first regression reached 94.40, with 71.43 on FSM transitions and 95.71 on the functional groups.
The report showed which situations were missing, and we added tests for them: a reset in every
state of both state machines, a start in the first idle cycle after done and one after a long gap,
extreme factor values, and an image with 512 blocks.

Comparing two regressions showed one more weakness: four items were covered in one run and open in
the next, because only random data reached them. They are reachable, so we did not explain them away;
the test `exact_cases` now builds each one: images of 128 and 256 blocks (two bits of the pixel
count), the largest correction in the exponential (q = 255/16384), and an edge block that also has
sigma > E, where the edge rule must win and no division may start.

### Holes that remain, and why

We looked at every uncovered item. None of them can be reached by a legal use of the chip, for
one of three reasons: the bit is constant in the RTL (first table); its value has an upper bound, which we
derived from the arithmetic and evaluated over all input values with a small program (second table,
`docs/evidence/bounds.c`); or it follows from the proven lemma `h_run` (third table).

**Toggle: bits that are constant by construction**

| Signal | Reason |
|---|---|
| wm_divider `numerator[12:0]` | the numerator is E followed by 13 zeros |
| address generators: `blk_base_q[2:0]`, `next_base[2:0]` | a block always starts at a multiple of 8 |
| address generators: `line_step[2:0]` | the step is 8·blk_w - 7, so its low bits are always 001 |
| wm_sva `npix_q[5:0]` | the image has 64·blk_w·blk_h pixels, a multiple of 64 |
| wm_pixel_datapath `rounding` except bits 11 and 16 | it is 2^11 or 2^16, depending on the algorithm |
| wm_pixel_datapath `addend[28:25]` | the added term has at most 25 bits |

**Toggle: bits above the largest possible value**

| Signal | Largest value | Needed to set the bit |
|---|---|---|
| wm_factor `t_q[11:10]` | sigma·(1 - E) = 906 (D = 8192, E = 3190) | 1024 |
| wm_factor `mul_p[27]`, `mul_p_t[27]`, `mul_p_fac[27]` | product 8192² = 2^26, plus rounding | 2^27 |
| wm_factor / wm_divider `quotient[12]` | 4095: it divides only when sigma > E, so R < 1 | 4096 |
| wm_divider `rem_q[13]` | 8190: the remainder is smaller than D, at most 8192 | 8192 |
| wm_divider `shifted[14]` | 16380 | 16384 |
| wm_exp `corr[12:7]` | 64 | 128 |
| wm_pixel_datapath `total[28]` | 253,078,321 (I = W = alpha_i = 255) | 2^28 = 268,435,456 |

We kept these bits because they come from the natural width of each operation. They cost little,
and synthesis can remove the constant ones.

**Condition: guards that never have to act**

| Condition not seen | Why it cannot happen |
|---|---|
| wm_result_buffer: `push` while full | the controller allows at most 8 pixels between read and write, the depth of the buffer |
| wm_result_buffer: `pop` while empty | `wr_req` is the buffer's own `valid`, so a write is accepted only when a pixel is there |
| wm_stats: a pixel after the 64th | the controller reads exactly 64 pixels per statistics pass and clears the unit before the next one |

**Our own checker (`wm_sva`), not the chip**

The report also measures the code of the checker. The two counters that watch for a run that never ends are
only partly used, because no run of a working chip gets near their limits. The total was 99.12 before these counters were added,
and the open items of the chip itself are the same as before.

| Not covered in wm_sva | Why |
|---|---|
| `quiet_q[10:5]`, and its restart at 1024 | the chip is quiet for at most 21 cycles in a row (lemma `h_run`) |
| `work_q[22:18]`, and its stop at the maximum value | a 256x256 image needs fewer than 2^18 working cycles |

These guards protect the modules if they are reused with another controller. That the three
conditions cannot occur was proven from `h_inv` and `h_run` with an open-source prover (Yosys and Z3), at every
image size; it was not a VC Formal run. In a separate regression with temporary monitors on these conditions, and on the
bits of the second table, none of them occurred.

---

## 7. Bugs found

**In the RTL: none in Stage B.** The design submitted in Stage A passed every test and no property
was falsified, so `rtl/` is unchanged. The planted bugs (Section 4) show that the environment would
have reported a fault of these kinds.

**In the verification environment:**

| # | Problem | How it was found | Fix |
|---|---|---|---|
| 1 | The time limit of a run used `disable fork`, which also stopped the driver, monitor and scoreboard threads | while building the testbench | the limit is isolated in its own fork block |
| 2 | Starts while busy were always legal, so a wrong `cfg_err` during a run went unnoticed | planted bug `cfg_err_when_busy` was not caught | half of these starts are now illegal |
| 3 | `back_to_back` prepared each run only after the previous one ended, so no start came in the first idle cycle | the functional coverage bin for that gap was empty | all runs are queued in advance |
| 4 | `reset_sweep` used a checkerboard to force a division, but its mean is almost 0.5, so sigma = 8160/8192 = 0.996 is below E ≈ 1 and nothing is divided. A reset during a division happened only by luck | the FSM transition from the division state to idle was not covered | a flat black block: sigma = 1 > E = 0.779 always divides |
| 5 | Some corner cases of the factor unit and of the image size were covered only when the random data happened to hit them | they were covered in one regression and open in the next | the directed test `exact_cases` |
| 6 | An arithmetic error in the divider or in one entry of the e^-q table could pass, because most blocks that use the division are black, where alpha_k has no effect | automatic mutation: single operators and constants of the RTL changed at random | the test `level_sweep` |
| 7 | The PASS line of a test counted scoreboard errors but not failed assertions: a design with a fault that only an assertion sees could print PASS | review with an AI tool; confirmed with a design that broke only the write hold rule (9,340 assertion errors and PASS) | assertion failures are counted and fail the test |
| 8 | Random refused configurations never had an illegal image size, only the directed ones did | review with an AI tool | separate size distribution for refused configurations |
| 9 | p_no_long_quiescence allowed only 32 cycles without a request. That fits our design but is not a rule of the spec, so a slower correct design failed every test | the second correct design described in Section 4 | the limit is 1024, and p_run_ends checks that a run ends |
| 10 | Reset changed at the clock edge; Section 6.4 says that it changes away from it | comparison with the spec | reset changes 3 ns after the edge |

Problems 2 to 8 have the same lesson: all tests passed while they existed. Only the planted bugs, the mutations, a review and
the coverage report showed that a situation was not being tested.
