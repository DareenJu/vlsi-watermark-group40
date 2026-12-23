# Stage B report - Dareen's sections (draft)

Draft text for the shared Google Doc. Numbers marked **[final run]** are filled in from the
reports of the final formal runs. The verification plan tables are in
`docs/verification_plan.md` and go into the document as they are.

---

## 1. Verification plan

The plan has two tables (B.2): the functional coverage plan (rows C1-C27) and the checker plan
(rows K1-K22, K19b, K20b). Every row says where it lives in the environment: a covergroup of `wm_cov`, a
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

---

## 2. Protocol assertions (SVA)

`tb/wm_sva.sv` is a checker module with every port of `wm_top` as an input and nothing else
(B.1, B.3). The same file is used in simulation (instantiated next to the DUT in `tb_top`) and
in formal (attached with `bind`). Each rule of Section 4.2 has at least one property.

| Property | Spec rule | Checks | Sim | Formal |
|---|---|---|---|---|
| p_reset_outputs_zero | 1 | every output is 0 while rst_n = 0 | yes | - (1) |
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
| p_no_long_quiescence | 6 | a busy chip with no request asks again or finishes within 32 cycles (no internal deadlock) | yes | yes |
| p_no_x_outputs | 1-5 | no X/Z on the outputs after reset | yes | - (2) |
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

Safety and liveness are separate tasks. The safety task (`tb/wm_sva.sv`, 20 properties in
formal) has no fairness assumption, so its results hold for any grant behaviour. The liveness
task (`formal/wm_live.sv`) adds the fairness it needs. Further runs restrict the accepted image
size or the algorithm to study proof convergence; illegal starts stay unrestricted in all runs.

**Results.** "Yes" under Formal in the table of Section 2 means the property was checked in
formal; the result of each run is below.

| Task | Scope | Properties | Proven | Inconclusive (depth) | Falsified |
|---|---|---|---|---|---|
| Safety | all legal sizes | 20 | 14 | 6 (80–22148) | 0 |
| Address properties, with helper lemma | all legal sizes | 2 (+ lemma) | 2 + lemma | 0 | 0 |
| Safety | one 8×8 block | 20 | 19 | 1: p_no_long_quiescence (215) | 0 |
| Safety | 2×2 blocks, alg 1 | 20 | 16 | 4 | 0 |
| Safety | 2×2 alg 2; 32×1 and 1×32, each alg | 20 | 14 each | 6 each (77–471) | 0 |
| Liveness, unbounded | one block, fair grants | 2 | 0 | 2 | 0 |
| Liveness, bounded | one block, grants within 2 cycles | 1 | 0 | 1 (550) | 0 |

No property was falsified in any run.

**Proof convergence.** The properties that depend on address progression, on counting the
writes, or on the end of a run did not converge at full size within the time given. A
maximum-size image has 65,536 pixels, so a run is far longer than the depth the tool reaches.
On one block they are proven.

**Address properties proven at full size with a helper lemma.** Run alone, the two address
properties reached depth 174 (read) and 126 (write) without a violation, which is shorter than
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
failed at once, so the check is live. With this, 16 of the 20 properties are proven at full
size and 4 remain inconclusive, with no violation. The size sweep reaches deeper on larger images (the address counters at
maximum width and height with 32×1 and 1×32 blocks) without violations, but does not prove them.
In simulation, the same properties were checked on the 50 Stage A tests, which include the
maximum sizes 256×256, 256×8 and 8×256, both algorithms, and tests with grant stalls; no
assertion violation was observed. This adds confidence but is not an exhaustive proof.
Covers and vacuity checks show that the properties are really triggered (all non-vacuous) and
that a complete run is reachable in each algorithm.

**Liveness.** "Every accepted start ends with done" is checked as an unbounded property
(`s_eventually done`) under request fairness. The fairness is sound because the design holds
each request until it is granted (p_rd_hold, p_wr_hold, proven). A bounded version checks that
one block completes within N = 550 cycles when every request is granted within K = 2 cycles.
The deadline is chosen from the design: about 155 cycles without stalls (longest path: the
factor unit with a division) plus (128 reads + 64 writes) × 2 cycles of grant wait = 539,
rounded up to 550. Both stayed inconclusive with no violation; the bounded one was explored to
the full 550-cycle depth. The bounded form would not replace the unbounded requirement: it
says nothing about longer stalls. Separately, p_no_long_quiescence checks bounded progress
when the chip has no request pending (a run cannot stop silently for more than 32 cycles); it
is a check of internal progress, not a proof of liveness on its own.

---

## 4. Planted bugs

[from docs/planted_bugs.md] Formal: 13/13 protocol bugs caught. Simulation (old Stage A tests
+ SVA): 11/13; the 2 misses are untested illegal starts, now in the test plan (C12, value 33).
