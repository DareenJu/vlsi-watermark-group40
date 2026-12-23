# VLSI 2026 – Visible Watermarking Processor – Group 40

Team: Noor Mahameed (213534613), Dareen Jubran (207110891). Variant 7.

**Start with [`STATUS.md`](STATUS.md): what is done and what is still open.**

## Layout

| Path | What |
|---|---|
| `team.txt` | Group number and both IDs (goes at the top of every archive) |
| `rtl/` | The RTL as submitted in Stage A; `rtl/rtl.f` lists every RTL file |
| `stageA/` | The submitted Stage A report and Euclide screenshot |
| `tb/` | Stage B class-based testbench; `tb/tb.f` lists every testbench file, top module `tb_top` |
| `formal/` | VC Formal properties, scripts and results |
| `logs/` | `logs/test.log` from the full regression |
| `cov_report/` | Coverage report |
| `docs/` | Notes for the reports (the Stage B report itself is a shared Google Doc) |

## Rules we agreed on

- The RTL is frozen as submitted in Stage A. Any RTL change needs both of us to agree, in its own commit with a clear message.
- Work on your own part, commit often, `git pull` before you start and `git push` when you stop.
- Stage B split: Dareen – SVA assertions (used in simulation and in VC Formal), formal, coverage, verification plan. Noor – interface and clocking blocks, transaction, generator, driver, monitor, SystemVerilog reference model, scoreboard, regression. Together – planted bugs, bugs found, stageB.pdf.
- Stage B is due 28 Dec 2026; we submit on 27 Dec.

## Running on the course server

Jobs run on the cluster (VCS will not get a licence on the login machine), after `verif`:

    bash tb/run.sh                      # full regression (qsub): logs/test.log, cov_report/
    bash formal/mutants/run_sim.sh      # planted bugs in simulation: logs/planted_bugs.txt
    bash make_submission.sh             # Stage B archive, after stageB.pdf is committed

Dareen's server clone: /project/verif/users/dareenjubran/ws/vlsi-watermark-group40
