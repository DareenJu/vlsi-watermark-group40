# STATUS - whole project, group 40 (updated 23 Dec 2026, 11:50)

**Read this first.** Noor, Dareen, and any AI assistant either of us uses (Claude or other): read
this file before doing anything in the repo, and update it when something here changes.
Technical details and server notes: `STATE.md`. Rules and working agreements: `CLAUDE.md`, `README.md`.

## Overview

| Stage | Due | Status |
|---|---|---|
| A - RTL design | 2 Dec 2026 | **Done**, submitted 2 Dec |
| B - Verification | 28 Dec 2026, we submit **27 Dec** | **Nearly done**: one regression, the PDF and the archive are left |
| C - Synthesis | 11 Jan 2027 | **Not started** |

## What was done

| Stage | Part | Result | Where | By |
|---|---|---|---|---|
| A | RTL design, variant 7 | 12 modules, frozen (changes only if we both agree) | `rtl/` | joint submission |
| A | Report | submitted 2 Dec | `stageA/stageA.pdf` | joint submission |
| B | Verification plan | coverage plan C1-C28, checker plan K1-K22 | `docs/verification_plan.md` | Dareen |
| B | Assertions (SVA) | 22 safety properties | `tb/wm_sva.sv` | Dareen |
| B | Functional coverage | all groups 100% | `tb/wm_cov.sv` | Dareen |
| B | Formal | 16 of 20 properties proven at full size, 4 inconclusive, 0 falsified | `formal/`, `formal/results/` | Dareen |
| B | Testbench | class-based, SV reference model, scoreboard, 13 tests | `tb/` | Dareen |
| B | Planted bugs | formal 13/13 protocol bugs, VCS simulation 16/16 | `docs/planted_bugs.md`, `logs/planted_bugs.txt` | Dareen |
| B | VCS regression, first 12 tests | 12/12 PASS, 0 errors, largest pixel difference 1 | `logs/test.log` | Dareen |
| B | Code coverage (same run) | total 99.02: line, branch, FSM, assertions 100; condition 97.87; toggle 95.28 | `cov_report/` | Dareen |
| B | Report text, sections 1-7 | drafted, two numbers missing | `docs/stageB_report_draft.md` | Dareen |
| B | Submission script | ready, waits for `stageB.pdf` and the 13-test log | `make_submission.sh` | Dareen |

## What is not done

### Stage B

| # | Task | Who |
|---|---|---|
| 1 | Final VCS regression with all 13 tests (`bash tb/run.sh`), push `logs/` and `cov_report/` | Dareen |
| 2 | Check the remaining coverage holes, fill the two **[final run]** marks in the report | Dareen |
| 3 | Read the testbench (`tb/`) and the report draft; send corrections by 26 Dec | Noor |
| 4 | Put the report in the shared Google Doc, both approve it, export `stageB.pdf` to the repo root | both |
| 5 | `bash make_submission.sh`, check the archive name on Moodle, test the unpacked copy on micron | Dareen |
| 6 | Submit on Moodle, 27 Dec | Dareen |

### Stage C - not started
- [ ] Read the Stage C instructions on Moodle and list the deliverables here
- [ ] Agree who does what (no split yet)
- [ ] Everything else

## Rules until Stage B is submitted
- Do not change `rtl/`, `tb/` or `formal/` without asking Dareen: any change there means a new
  regression and new coverage numbers.
- `git pull` before you start, `git push` when you stop.
