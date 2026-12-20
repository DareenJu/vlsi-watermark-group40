# run_fpv.tcl - VC Formal property verification of wm_top (Stage B, B.3)
#
# Proves the Section 4.2 protocol properties of tb/wm_sva.sv on the RTL, and the liveness
# "every accepted start ends with done". The checkers see only the ports of wm_top.
#
# Run from the repo root on the course server (after `verif`). Use qsub, not qrsh: the job
# keeps running if the connection drops. Delete vcst_rtdb/ first if an earlier run in the
# same folder was interrupted. Two runs at the same time need two folders (one vcst_rtdb each).
#
#   Full size, all properties (1 h):
#     qsub -V -cwd -q normal -b y -j y -o formal/results/vcf_full.log vcf -f formal/run_fpv.tcl
#   One 8 x 8 block, all properties (2 h):
#     setenv WM_FV_SMALL 1   ... qsub ... -o formal/results/vcf_small.log ...
#   Other small sizes in blocks, optional fixed algorithm (2 h), e.g. 32 x 1 blocks, alg 1:
#     setenv WM_FV_SMALL 32x1 ; setenv WM_FV_MODE 0 ... qsub ...
#   Liveness alone, unbounded, request fairness (4 h):
#     setenv WM_FV_LIVE fair ... qsub ... -o formal/results/vcf_live_fair.log ...
#   Bounded liveness, grants within K cycles (4 h), e.g. K = 2:
#     setenv WM_FV_LIVE 2    ... qsub ... -o formal/results/vcf_live_k2.log ...
#   Any run: setenv WM_FV_TIME 6H overrides the time limit.
#   Any run: setenv WM_FV_ONLY "p_rd_addr_in_image" proves only the named assertions (space-
#     separated), covers off, so the solver spends the whole time on them. Tag gets _only_<name>.
#   unsetenv the variables after qsub (qsub -V copies them into the job).
#
# Results go to formal/results/report_<tag>.txt and report_<tag>_verbose.txt.

set files "tb/wm_sva.sv formal/wm_sva_bind.sv"
set extra "+define+WM_FORMAL"

if {[info exists ::env(WM_FV_LIVE)]} {
	set live  $::env(WM_FV_LIVE)
	set files "formal/wm_live.sv formal/wm_live_bind.sv"
	set limit 4H
	if {$live eq "fair"} {
		set tag   live_fair
		set extra ""
	} else {
		set tag   live_k$live
		set extra "+define+WM_LIVE_BOUNDED +define+WM_LIVE_K=$live"
	}
} elseif {[info exists ::env(WM_FV_SMALL)]} {
	# WM_FV_SMALL = 1 (one block) or WxH in blocks, e.g. 2x2, 32x1, 1x32
	set tag   small
	set extra "$extra +define+WM_FORMAL_SMALL"
	if {[regexp {^([0-9]+)x([0-9]+)$} $::env(WM_FV_SMALL) -> mw mh]} {
		set tag   small_${mw}x${mh}
		set extra "$extra +define+WM_FV_MAX_W=$mw +define+WM_FV_MAX_H=$mh"
	}
	# WM_FV_MODE = 0 or 1 fixes the algorithm
	if {[info exists ::env(WM_FV_MODE)]} {
		set tag   ${tag}_m$::env(WM_FV_MODE)
		set extra "$extra +define+WM_FV_MODE=$::env(WM_FV_MODE)"
	}
	set limit 2H
} else {
	set tag   full
	set limit 1H
}
if {[info exists ::env(WM_FV_TIME)]} {
	set limit $::env(WM_FV_TIME)
}
if {[info exists ::env(WM_FV_ONLY)]} {
	set tag "${tag}_only_[join $::env(WM_FV_ONLY) _]"
}
puts "run_fpv: tag=$tag limit=$limit files=$files defines=$extra"

# Formal property verification mode, time limit
set_fml_appmode FPV
set_fml_var fml_max_time $limit
# Higher solver effort where this version supports it (ignored otherwise)
if {[catch {set_fml_var fml_effort high} msg]} {
	puts "run_fpv: fml_effort not set ($msg)"
}

# Read the RTL and the checker with its bind file; -assert svaext allows s_eventually.
read_file -top wm_top -format sverilog -sva \
	-vcs "-assert svaext $extra +incdir+. -f rtl/rtl.f $files"

# One clock, asynchronous active-low reset (spec 6.4)
create_clock clk -period 100
create_reset rst_n -sense low

# Bring the design out of reset and use that state as the start of every proof
sim_run -stable
sim_save_reset

# Optional: only the named assertions (assumptions stay on). Stop if the commands fail, so a
# failed filter never silently becomes an all-property run under the _only tag.
if {[info exists ::env(WM_FV_ONLY)]} {
	if {[catch {
		fvdisable -usage assert {*}
		fvdisable -usage cover  {*}
		foreach p $::env(WM_FV_ONLY) { fvenable "*u_sva.$p" }
	} msg]} {
		puts "run_fpv: ERROR selecting properties: $msg"
		quit
	}
}

# Prove the enabled assertions and try the enabled cover properties
check_fv -block

# Results
file mkdir formal/results
report_fv -list    > formal/results/report_${tag}.txt
report_fv -verbose > formal/results/report_${tag}_verbose.txt

quit
