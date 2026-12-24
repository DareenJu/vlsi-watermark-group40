# A second correct design, to check for false alarms

`wm_top.sv` here is a behavioural chip that follows Section 4.2 and the exact rule, but works very
differently from ours: one read at a time, blocks from last to first, pixels in reverse order, some
pixels read more than once, `cfg_err` after 2 cycles, `done` 16 cycles after the last write, and a
long computation for every block (GAP cycles). The testbench must pass it.

Run: compile this file instead of `-f rtl/rtl.f`, with `+define+GAP=300`.

| Testbench | GAP = 300 | GAP = 900 |
|---|---|---|
| before 24 Dec (no more than 32 cycles without a request) | 0 of 14 tests pass | - |
| now | 14 of 14, 0 errors | 14 of 14, 0 errors |

(Verilator 5.054, `+TEST=all +SEED=1`, 24 Dec 2026.)
