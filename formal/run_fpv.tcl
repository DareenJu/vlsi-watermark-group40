# run_fpv.tcl - VC Formal property verification of wm_top (Stage B, B.3)
#
# Proves the Section 4.2 protocol properties of tb/wm_sva.sv on the RTL, plus the liveness
# "every accepted start ends with done". The checker is attached with formal/wm_sva_bind.sv
# and sees only the ports of wm_top.
#
# Run from the repo root on the course server (after `verif`):
#   qsub -V -cwd -q normal -b y -j y -o formal/results/vcf_full.log vcf -f formal/run_fpv.tcl
# Small-image run (one 8 x 8 block, so the deep properties and liveness can close):
#   setenv WM_FV_SMALL 1
#   qsub -V -cwd -q normal -b y -j y -o formal/results/vcf_small.log vcf -f formal/run_fpv.tcl
#   unsetenv WM_FV_SMALL
# (qsub, not qrsh: the job keeps running if the connection drops. Delete vcst_rtdb/ first
#  if an earlier run was interrupted.)
# Results go to formal/results/.

set small [info exists ::env(WM_FV_SMALL)]
if {$small} {
	set tag   small
	set extra "+define+WM_FORMAL_SMALL"
	set limit 2H
} else {
	set tag   full
	set extra ""
	set limit 1H
}
# Optional longer limit, e.g. setenv WM_FV_TIME 6H before qsub
if {[info exists ::env(WM_FV_TIME)]} {
	set limit $::env(WM_FV_TIME)
}

# Formal property verification mode, time limit per run
set_fml_appmode FPV
set_fml_var fml_max_time $limit

# Read the RTL, the checker and the bind file. WM_FORMAL compiles the assumptions and the
# liveness property; -assert svaext allows s_eventually.
read_file -top wm_top -format sverilog -sva \
	-vcs "-assert svaext +define+WM_FORMAL $extra +incdir+. -f rtl/rtl.f tb/wm_sva.sv formal/wm_sva_bind.sv"

# One clock, asynchronous active-low reset (spec 6.4)
create_clock clk -period 100
create_reset rst_n -sense low

# Bring the design out of reset and use that state as the start of every proof
sim_run -stable
sim_save_reset

# Prove every assertion and try every cover property
check_fv -block

# Results
file mkdir formal/results
report_fv -list    > formal/results/report_${tag}.txt
report_fv -verbose > formal/results/report_${tag}_verbose.txt

quit
