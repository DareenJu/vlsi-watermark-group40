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

## Stage A - done
- [x] RTL in `rtl/` (12 modules, variant 7). Frozen: changes only if we both agree.
- [x] Report `stageA/stageA.pdf`, submitted

## Stage B

Done:
- [x] Verification plan: `docs/verification_plan.md`
- [x] Assertions: `tb/wm_sva.sv` (22 safety properties); functional coverage: `tb/wm_cov.sv`
- [x] Formal: 16 of 20 properties proven at full size, 4 inconclusive, 0 falsified (`formal/results/`)
- [x] Testbench in `tb/`: class-based, reference model, scoreboard, 13 tests
- [x] Planted bugs: formal 13/13 protocol bugs, VCS simulation 16/16 (`logs/planted_bugs.txt`)
- [x] VCS regression with the first 12 tests: 12/12 PASS, coverage 99.02
- [x] Report text, sections 1-7: `docs/stageB_report_draft.md` (two numbers missing)
- [x] Submission script: `make_submission.sh`

Not done:

| # | Task | Who |
|---|---|---|
| 1 | Final VCS regression with all 13 tests (`bash tb/run.sh`), push `logs/` and `cov_report/` | Dareen |
| 2 | Check the remaining coverage holes, fill the two **[final run]** marks in the report | Dareen |
| 3 | Read the testbench (`tb/`) and the report draft; send corrections by 26 Dec | Noor |
| 4 | Put the report in the shared Google Doc, both approve it, export `stageB.pdf` to the repo root | both |
| 5 | `bash make_submission.sh`, check the archive name on Moodle, test the unpacked copy on micron | Dareen |
| 6 | Submit on Moodle, 27 Dec | Dareen |

## Stage C - not started
- [ ] Read the Stage C instructions on Moodle and list the deliverables here
- [ ] Agree who does what (no split yet)
- [ ] Everything else

## Rules until Stage B is submitted
- Do not change `rtl/`, `tb/` or `formal/` without asking Dareen: any change there means a new
  regression and new coverage numbers.
- `git pull` before you start, `git push` when you stop.
