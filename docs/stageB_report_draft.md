# Stage B report - Dareen's sections (draft)

Draft text for the shared Google Doc. Numbers marked **[final run]** are filled in from the
reports of the final formal runs. The verification plan tables are in
`docs/verification_plan.md` and go into the document as they are.

---

## 1. Verification plan

The plan has two tables (B.2): the functional coverage plan (rows C1-C27) and the checker plan
(rows K1-K22). Every row says where it lives in the environment: a covergroup of `wm_cov`, a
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

**Setup.** `formal/run_fpv.tcl` reads the RTL with the checker and its bind file, defines the
clock and the active-low reset, simulates out of reset and starts every proof from that state.
The environment is described by assumptions that are rules of the spec, nothing more:

- `rd_valid` comes exactly one cycle after each accepted read (rule 4);
- `start` is a one-cycle pulse;
- for the liveness task only: every request is eventually granted (6.3).

The safety task has no fairness assumption, so its proofs hold even for a memory that never
grants. Liveness is a task of its own (`formal/wm_live.sv`), because it needs fairness and
because it is the hardest property for the tool.

**Runs.**

| Run | Images | Properties | Proven | Inconclusive | Falsified |
|---|---|---|---|---|---|
| Full size | up to 256×256 | safety | 13 | 6 (bounded, depth 54-110) | 0 |
| One block | 8×8 (accepted starts) | safety | **[final run]** | | 0 |
| Size sweep | 2×2, 32×1, 1×32 blocks, each algorithm | safety | **[final run]** | | |
| Liveness | 8×8, requests granted eventually | liveness + progress | **[final run]** | | |
| Bounded liveness | 8×8, grants within K = 2 | done within 550 cycles | **[final run]** | | |

**Why some properties are inconclusive at full size.** The six properties that depend on the
address counters, the write count or the end of a run cannot be closed on 256×256 images: a
run is 65,536 writes long, far beyond the depth the tool can search, and the proof by
induction would need facts about the design's internal counters, which B.3 does not allow
(ports only). Inconclusive is not a failure: the tool found no violation in any input
sequence up to the reported depth. Three things cover the rest:

1. On small images the same properties are **proven** (one block; the size sweep takes the
   address counters to the maximum width and height with 32×1 and 1×32 blocks).
2. The same properties ran in simulation on every image size including 256×256, 256×8 and
   8×256, with and without stalls, and never fired.
3. The cover properties and the vacuity check show that the proofs are not empty: every
   property was really triggered (non-vacuous), and a full run was reached in each algorithm
   (71 cycles in Algorithm 1, 143 in Algorithm 2).

**Liveness.** "Every accepted start ends with done" is checked in two ways. The unbounded form
(`s_eventually done`) under request fairness, which is sound here because the design holds its
requests until they are granted (proven: p_rd_hold, p_wr_hold). And a bounded form: if every
request is granted within K = 2 cycles, done comes within N = 550 cycles. The bound comes from
the design: about 155 cycles for a block without stalls (the longest path is the factor unit
with a division), plus 128 reads and 64 writes that can each wait K cycles. The bounded form is
a supplement, not a replacement: it says nothing about longer stalls. Together with
p_no_long_quiescence (no internal deadlock) and the hold properties, liveness also follows step
by step: the chip never stops by itself, every request is held until granted, and grants come.

---

## 4. Planted bugs

[from docs/planted_bugs.md: the table, plus the formal results when they are in]
