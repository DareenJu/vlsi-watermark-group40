# Stage B – Verification plan (Group 40, variant 7)

Owner: Dareen. This is the source for the two tables in stageB.pdf (B.2).
The last column of each table is extra: it says where in our environment the item lives,
so the plan, the code and the report stay in step.

Notation: W = 8·blk_w, H = 8·blk_h. "Accepted start" = `start && !busy && legal`.
"Legal" = 1 ≤ blk_w, blk_h ≤ 32, alpha_min ≤ alpha_max, beta_min ≤ beta_max (spec 4.2 rule 2).

---

## 1. Functional coverage plan

### 1.1 Configuration (sampled once per accepted start)

| # | Function | Event | Coverage point | Bins | Scenario | Collected in |
|---|---|---|---|---|---|---|
| C1 | Algorithm select | accepted start | `mode` | alg1 (0), alg2 (1) | every test class runs in both modes | `wm_cov` |
| C2 | Image width | accepted start | `blk_w` | 1, 2–15, 16–31, 32 | smallest (8 px) and largest (256 px) width | `wm_cov` |
| C3 | Image height | accepted start | `blk_h` | 1, 2–15, 16–31, 32 | smallest and largest height | `wm_cov` |
| C4 | Image shape per algorithm | accepted start | cross `mode` × `blk_w`{1,32} × `blk_h`{1,32} | 8 bins | 8×8, 8×256, 256×8, 256×256 in both algorithms | `wm_cov` |
| C5 | Algorithm 1 strength | accepted start, mode 0 | `alpha_i` | 0, 1–5, 6–12 (team range), 13–254, 255 | 0: output = host; 255: strongest mark, saturates | `wm_cov` |
| C6 | Host factor range | accepted start, mode 1 | `alpha_min`, `alpha_max` | each: 0, 1–223, 224–252 (team range), 253–254, 255 | limits of every input | `wm_cov` |
| C7 | Host factor equal | accepted start, mode 1 | `alpha_min == alpha_max` | hit | αk is the same for every block | `wm_cov` |
| C8 | Watermark factor range | accepted start, mode 1 | `beta_min`, `beta_max` | each: 0, 1–3, 4–48 (team range), 49–254, 255 | limits of every input | `wm_cov` |
| C9 | Watermark factor equal | accepted start, mode 1 | `beta_min == beta_max` | hit | βk is the same for every block | `wm_cov` |
| C10 | Edge threshold | accepted start, mode 1 | `edge_thr` | 0, 1–15, 16 (default), 17–254, 255 | 0: almost every block is an edge; 255: none is | `wm_cov` |
| C11 | Team default | accepted start | all six factors = team card (6, 228, 246, 7, 33, 16) | hit, per mode | the configuration of the report images | `wm_cov` |

### 1.2 Refused and ignored starts

| # | Function | Event | Coverage point | Bins | Scenario | Collected in |
|---|---|---|---|---|---|---|
| C12 | Refused start | `start && !busy && !legal` | reason; illegal blk_w / blk_h value | reason: blk_w = 0, blk_w > 32, blk_h = 0, blk_h > 32, α_min > α_max, β_min > β_max, two or more at once; value: 0, 33 (just above the limit), 34–63 | every illegal combination of 4.2 rule 2, and the first illegal value | `wm_cov` |
| C13 | Start while busy | `start && busy` | run phase | while reads are pending, while writes are pending, in the done cycle, while computing (no request) | rule 2.3: start ignored, the run keeps its configuration | `wm_cov` |
| C14 | Back-to-back runs | accepted start after a done | idle gap (cycles) | 1, 2–10, > 10; mode changed: hit | second run without reset, also with a change of algorithm | `wm_cov` |
| C15 | Refused then legal | accepted start | previous start was refused | hit | a cfg_err must leave the chip ready for the next start | `wm_cov` |

### 1.3 Handshakes and back-pressure

| # | Function | Event | Coverage point | Bins | Scenario | Collected in |
|---|---|---|---|---|---|---|
| C16 | Read stall | each accepted read | cycles with `rd_req && !rd_gnt` before the grant | 0, 1, 2–7, 8–63, ≥ 64 | grant always 1, random, and long low bursts ("long stalls") | `wm_cov` |
| C17 | Write stall | each accepted write | cycles with `wr_req && !wr_gnt` before the grant | 0, 1, 2–7, 8–63, ≥ 64 | same grant patterns on the write side | `wm_cov` |
| C18 | Read and write together | every busy cycle | cross `rd_req&&rd_gnt` × `wr_req&&wr_gnt` | read only, write only, both, neither-while-requesting | reads and writes overlap in time | `wm_cov` |
| C19 | Write back-pressure | busy cycle | `wr_req && !wr_gnt && !rd_req` (reading paused) | hit | a write waits while reading is paused, seen at the ports; it includes the case of a full result buffer in algorithm 1. Nothing may be lost | `wm_cov` |

### 1.4 Reset

| # | Function | Event | Coverage point | Bins | Scenario | Collected in |
|---|---|---|---|---|---|---|
| C20 | Reset while busy | falling edge of `rst_n` | phase | idle, reads pending, writes pending, during a stall, while computing (no request) | reset while busy, then a full run that must pass | `wm_cov` |

### 1.5 Data (per pixel or per block; `wm_cov` rebuilds the images and block statistics from the ports)

| # | Function | Event | Coverage point | Bins | Scenario | Collected in |
|---|---|---|---|---|---|---|
| C21 | Host pixel | `rd_valid` | `rd_host` | 0, 1–254, 255 | black and white pixels | `wm_cov` |
| C22 | Watermark pixel | `rd_valid` | `rd_wm` | 0, 1–254, 255 | empty and full logo pixels | `wm_cov` |
| C23 | f(I) branch (alg 1) | each pixel, mode 0 | I ≤ 2 (linear part) / I > 2 (I^(2/3) part) | both | dark images hit the knee at 2.2583 | `wm_cov` |
| C24 | Output saturation | each pixel | exact value ≥ 255 (clamped) | hit, per mode | strong α_i or β on bright pixels | `wm_cov` |
| C25 | Block type (alg 2) | each block | edge / non-edge; ⌊Gμ⌋ = edge_thr (just not edge) and = edge_thr + 1 (just edge) | 4 bins | rule boundary of Eqn. (9) | `wm_cov` |
| C26 | Edge operator (variant 7) | each block | dominant term of max(gh, gv), summed over the block; a block where the max differs from gh + gv | gh > gv, gv > gh, equal; max ≠ sum: hit | catches a design that takes the sum or only one term | `wm_cov` |
| C27 | Ratio branch (alg 2) | each non-edge block | σ = 0; 0 < σ ≤ e^−q (R = 1); σ > e^−q (R < 1) | 3 bins | all-128 block; real images; flat black/white block (σ ≈ 1 > e^−0.25) | `wm_cov` |
| C28 | Accuracy margin (a measurement, not a covergroup) | each write | \|got − exact\| | the largest value of each test is reported; more than 2 is an error | how close the chip comes to the ±2 limit | scoreboard |

---

## 2. Checker plan

| # | Condition | Event | Expected result | Scenario | Checked by |
|---|---|---|---|---|---|
| K1 | Reset | every clock edge with `rst_n = 0` | every output is 0 | reset at time 0 and while busy | SVA `p_reset_outputs_zero` |
| K2 | Legal start | accepted start | `busy` = 1 in the next cycle | every legal configuration | SVA `p_legal_start_busy` |
| K3 | No spontaneous run | `busy` rises | the previous cycle had an accepted start | random start pulses | SVA `p_busy_rise_only_after_start` |
| K4 | Illegal start | `start && !busy && !legal` | `cfg_err` pulses within 2 cycles | C12 bins | SVA `p_illegal_start_err` |
| K5 | Illegal start is harmless | same | `busy` stays 0, no `rd_req`/`wr_req` | C12 bins | SVA `p_illegal_no_busy_no_req` |
| K6 | No false error | `cfg_err` = 1 | it follows a refused start; it lasts one cycle | legal and illegal starts mixed | SVA `p_cfg_err_only_after_bad_start`, `p_cfg_err_pulse` |
| K7 | Start while busy | `start && busy` | ignored: no cfg_err, the run continues with its first configuration | C13 | SVA `p_start_while_busy_ignored` + scoreboard |
| K8 | Configuration is latched | inputs change while busy | output still matches the configuration of the accepted start | driver randomizes every config input on every busy cycle | scoreboard |
| K9 | Read address | `rd_req` = 1 | `rd_addr` < W·H | all image sizes | SVA `p_rd_addr_in_image` |
| K10 | Read held until granted | `rd_req && !rd_gnt` | `rd_req`, `rd_addr` unchanged next cycle | C16 stalls | SVA `p_rd_hold` |
| K11 | Garbage outside rd_valid | `rd_valid` = 0 | DUT ignores `rd_host`/`rd_wm` | driver puts random data on them when rd_valid = 0 | scoreboard |
| K12 | Write held until granted | `wr_req && !wr_gnt` | `wr_req`, `wr_addr`, `wr_data` unchanged next cycle | C17 stalls | SVA `p_wr_hold` |
| K13 | Write address | `wr_req` = 1 | `wr_addr` < W·H | all image sizes | SVA `p_wr_addr_in_image` |
| K14 | Each pixel once | each accepted write | address not written before in this run | all sizes, all stall patterns | scoreboard (W·H bitmap) |
| K15 | No extra writes / all written | done | exactly W·H writes accepted | all sizes | SVA `p_no_extra_write`, `p_write_count_at_done` + scoreboard bitmap full |
| K16 | Pixel value | each accepted write | \|wr_data − exact\| ≤ 2, exact from the SV reference model | every test | scoreboard |
| K17 | Done is a pulse | `done` = 1 | `done` = 0 next cycle | every run | SVA `p_done_pulse` |
| K18 | Busy around done | `done` = 1 | `busy` = 1 in that cycle and 0 in the next; busy falls only after done | every run | SVA `p_busy_at_done`, `p_busy_fall_only_after_done` |
| K19 | Done latency | last write accepted | `done` within 1–16 cycles | every run | SVA `p_done_within_16` |
| K19b | No request at done | `done` = 1 | `rd_req` = `wr_req` = 0 in that cycle | every run | SVA `p_no_req_at_done` |
| K20 | Quiet when idle | `busy` = 0 | no `rd_req`, no `wr_req` (so none after done) | between runs, after cfg_err | SVA `p_no_req_when_idle` |
| K20b | No internal deadlock | busy, not done, no request | never 1024 cycles in a row like this (the spec sets no speed; our design: at most 21) | every run, flat dark/bright blocks for the division | SVA `p_no_long_quiescence` |
| K21 | Liveness | accepted start | `done` eventually (fair grants assumed) | every run | SVA `p_run_ends`: the cycles not spent waiting for a grant are at most 64 per pixel + 4096 (simulation and formal); formal task `formal/wm_live.sv`: `p_liveness_start_done` and `p_busy_progress` (unbounded), `p_done_bounded` (grants within K); in simulation a watchdog timeout |
| K22 | Recovery after reset | reset while busy | the next run passes K1–K21 | C20 | scoreboard drops the aborted run |
| K23 | No unknown outputs | every cycle after reset | control outputs, and the address and data of a request, are never X or Z | every test (simulation only: formal has no X) | SVA `p_no_x_outputs` |

---

## 3. What the plan needs from the testbench

The rows above depend on these points; the testbench in `tb/` has all of them:

1. **Driver:** randomizes all nine config inputs on every cycle while busy (K8), and drives random data on `rd_host`/`rd_wm` when `rd_valid` = 0 (K11).
2. **Grant patterns** for both `rd_gnt` and `wr_gnt`: always 1, random with a set probability, and long low bursts of 64 cycles or more (C16, C17, C19).
3. **Directed tests:** every C12 illegal reason (including blk_w = 33 and blk_h = 33 exactly), start while busy in each phase (C13), back-to-back runs (C14), reset while busy (C20, K22), a flat all-128 block, flat black/white blocks, a checkerboard (C25–C27).
4. **Reference model:** gives the exact pixel value for the scoreboard (K16). The block data for C23–C27 (edge, ⌊Gμ⌋, gh and gv sums, σ, R) is computed by `wm_cov` itself from the ports.
5. **Scoreboard:** checks \|got − exact\| ≤ 2 on every write, reports the largest value (C28), and keeps the W·H written-bitmap (K14, K15).
6. **Watchdog:** fails a test that runs too long without done (K21 in simulation).
