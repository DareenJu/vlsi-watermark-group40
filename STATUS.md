# STATUS - whole project, group 40 (updated 23 Dec 2026, 12:30)

**Read this first.** Noor, Dareen, and any AI assistant either of us uses (Claude or other): read
this file before doing anything in the repo, and update it when something here changes.
Technical details and server notes: `STATE.md`. Rules and working agreements: `CLAUDE.md`, `README.md`.

## Overview

| Stage | Due | Status |
|---|---|---|
| A - RTL design | 2 Dec 2026 | **Done**, submitted 2 Dec |
| B - Verification | 28 Dec 2026, we submit **27 Dec** | **Nearly done**: one formal run, the PDF and the archive are left |
| C - Synthesis | 11 Jan 2027 | **Not started** |

## What was done

| Stage | Part | Result | Where |
|---|---|---|---|
| A | RTL design, variant 7 | 12 modules, frozen (changes only if we both agree) | `rtl/` |
| A | Report | submitted 2 Dec | `stageA/stageA.pdf` |
| B | Verification plan | coverage plan C1-C28, checker plan K1-K22 | `docs/verification_plan.md` |
| B | Assertions (SVA) | 22 safety properties | `tb/wm_sva.sv` |
| B | Functional coverage | all groups 100% | `tb/wm_cov.sv` |
| B | Formal | 16 of 20 properties proven at full size, 4 inconclusive, 0 falsified | `formal/`, `formal/results/` |
| B | Testbench | class-based, SV reference model, scoreboard, 13 tests | `tb/` |
| B | Planted bugs | formal 13/13 protocol bugs, VCS simulation 16/16 | `docs/planted_bugs.md`, `logs/planted_bugs.txt` |
| B | VCS regression | 13/13 PASS, 0 errors, largest pixel difference 1 | `logs/test.log` |
| B | Code coverage (same run) | total 99.12: line, branch, FSM, assertions 100; condition 98.40; toggle 95.44 | `cov_report/` |
| B | Report text, sections 1-7 | drafted; the formal result of the second lemma is missing | `docs/stageB_report_draft.md` |
| B | Submission script | ready, waits for `stageB.pdf` | `make_submission.sh` |

### Design modules (`rtl/`, Stage A)

| Module | What it does |
|---|---|
| `wm_top` | top level: connects all the modules, holds the chip's ports |
| `wm_controller` | the main state machine: starts, reads, writes, `busy`, `done`, `cfg_err` |
| `wm_cfg_regs` | checks that a configuration is legal and latches it at the start |
| `wm_rd_addr_gen` | read addresses, block by block; can repeat a block (algorithm 2 reads it twice) |
| `wm_wr_addr_gen` | write addresses, same order |
| `wm_alg1_f` | algorithm 1: table of f(I), 256 entries |
| `wm_stats` | algorithm 2: sums S, D and G of each 8x8 block |
| `wm_factor` | algorithm 2: alpha_k and beta_k of each block, with one shared multiplier |
| `wm_exp` | e^-q for `wm_factor`: 17-entry table with linear correction |
| `wm_divider` | sequential divider for `wm_factor`, one bit per cycle |
| `wm_pixel_datapath` | computes the output pixel, 3 pipeline stages, both algorithms |
| `wm_result_buffer` | 8-pixel FIFO before the write port |

### Verification modules and classes (`tb/`, `formal/`, Stage B)

| Item | What it does |
|---|---|
| `tb_top` | top of the testbench: clock, DUT, checker, coverage |
| `wm_if` | interface with clocking blocks |
| `wm_tb_pkg` | the classes: `wm_cfg`, `wm_generator`, `wm_driver`, `wm_mem`, `wm_monitor`, `wm_ref`, `wm_scoreboard`, `wm_env`, `wm_test` |
| `wm_sva` | protocol assertions, used in simulation and in formal |
| `wm_cov` | functional coverage |
| `wm_live` | formal only: liveness (every start ends with `done`) |
| `wm_helpers` | formal only: lemma that proves the address properties |
| `wm_helpers_run` | formal only: lemma for the write-count and timing properties |

## The agreed split, and where each part stands (Stage B, agreed 11 Dec)

"Agreed" is the split from 11 Dec, not who wrote it. The testbench now in `tb/` is Dareen's version.

| Part | Agreed | Status |
|---|---|---|
| Verification plan | Dareen | done |
| Assertions (SVA) | Dareen | done |
| Formal | Dareen | done; second lemma to run on micron |
| Functional coverage, coverage report | Dareen | done |
| Interface, clocking blocks, `tb_top`, `tb/tb.f` | Noor | done |
| Transaction, generator, driver, monitor | Noor | done |
| Reference model | Noor | done |
| Scoreboard | Noor | done |
| Regression, `logs/test.log` | Noor | done |
| Planted bugs | together | done |
| Bugs found (report section 7) | together | drafted |
| `stageB.pdf` | together | text drafted; Google Doc, review and export **to do** |
| Stage C | not agreed yet | **to do** |

## What is not done

### Stage B

| # | Task | Who |
|---|---|---|
| 1 | Formal, second lemma: `bash formal/launch.sh run`, copy the two reports to `formal/results/` | Dareen |
| 2 | Fill the last **[final run]** mark in the report (section 3) | Dareen |
| 3 | Read the testbench (`tb/`) and the report draft; send corrections by 26 Dec | Noor |
| 4 | Put the report in the shared Google Doc, both approve it, export `stageB.pdf` to the repo root | both |
| 5 | `bash make_submission.sh`, check the archive name on Moodle, test the unpacked copy on micron | Dareen |
| 6 | Submit on Moodle, 27 Dec | Dareen |
| 7 | Rerun the VCS regression and coverage (`bash tb/run.sh`): `tb_top.sv` and `wm_if.sv` got a layout and naming cleanup from Noor on 23 Dec, after the final run. Verilator 13/13, same results; not yet run in VCS. Do this before task 5 | Noor / Dareen, to agree |

### Stage C - not started
- [ ] Read the Stage C instructions on Moodle and list the deliverables here
- [ ] Agree who does what (no split yet)
- [ ] Everything else

## Rules until Stage B is submitted
- Do not change `rtl/`, `tb/` or `formal/` without asking Dareen: any change there means a new
  regression and new coverage numbers.
- `git pull` before you start, `git push` when you stop.
