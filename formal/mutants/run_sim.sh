#!/bin/bash
# run_sim.sh - run the class-based testbench (tb/) on every planted bug (make_mutant.py).
#
# Usage (on micron, after `verif`, from the repo root):
#   bash formal/mutants/run_sim.sh            one cluster job (qsub, name tb_mut) for all bugs
#   bash formal/mutants/run_sim.sh summary    print the result table
#
# Each bug runs in its own copy of rtl/ and tb/ in sim_mut/<name>/ (git-ignored); the real rtl/
# is never touched. The unchanged design ("correct_rtl") runs first and must pass.
# A bug is CAUGHT when the scoreboard, the memory model or an assertion reports an error.
# Output is cut after MAX_LINES lines: a broken design can print an error every cycle.
# Result table: logs/planted_bugs.txt
# SIM_BUILD=<script> and SIM_ARGS replace the VCS compile / add run options (used to test this
# script without VCS).

repo="$(cd "$(dirname "$0")/../.." && pwd)"
mk="$repo/formal/mutants/make_mutant.py"
work="$repo/sim_mut"
out="$repo/logs/planted_bugs.txt"
MAX_LINES=3000
TIME_LIMIT=1200          # seconds per bug

row() { printf '%-24s %-10s %8s %8s  %s\n' "$@"; }

one() {
	local name="$1" dir="$work/$1" log sb sva props verdict
	rm -rf "$dir"; mkdir -p "$dir"
	cp -r "$repo/rtl" "$repo/tb" "$dir/"
	if [ "$name" != correct_rtl ]; then
		python3 -I "$mk" "$name" "$dir" >/dev/null || { row "$name" NO_PATCH - - ""; return; }
	fi
	cd "$dir" || return
	if [ -n "${SIM_BUILD:-}" ]; then
		bash "$SIM_BUILD" "$dir" "$dir/obj" >compile.log 2>&1 && ln -sf obj/simv simv
	else
		vcs -full64 -sverilog -timescale=1ns/1ps -assert svaext +incdir+. \
			-f rtl/rtl.f -f tb/tb.f -top tb_top -o simv >compile.log 2>&1
	fi
	if [ ! -x simv ]; then row "$name" NO_COMPILE - - "see sim_mut/$name/compile.log"; return; fi
	log=sim.txt
	timeout "$TIME_LIMIT" ./simv +TEST=all +SEED=1 ${SIM_ARGS:-} 2>&1 | head -n "$MAX_LINES" >"$log"
	# error lines only, not the scoreboard's final "[SB] all: N runs ..." report
	sb=$(grep -E '\[SB\]|\[MEM\]' "$log" | grep -vcE '\[SB\] [A-Za-z_]+: [0-9]+ runs')
	sva=$(grep -c 'SVA rule' "$log")
	props=$(grep -oE '\bp_[a-z_0-9]+' "$log" | awk '!seen[$0]++' | head -4 | tr '\n' ' ')
	if [ "$sb" -gt 0 ] || [ "$sva" -gt 0 ]; then verdict=CAUGHT
	elif grep -q '^TOTAL.*-> PASS' "$log"; then verdict=passed
	else verdict=NO_RESULT; fi
	row "$name" "$verdict" "$sb" "$sva" "$props"
}

all() {
	mkdir -p "$repo/logs"
	{
		echo "Planted bugs in simulation: +TEST=all +SEED=1, $(date '+%d %b %Y %H:%M')"
		echo "Messages are counted in the first $MAX_LINES output lines of each run."
		row DESIGN RESULT SB_MSGS SVA_MSGS "FIRST ASSERTIONS THAT FIRED"
		for name in correct_rtl $(python3 -I "$mk" --list | awk '{print $1}'); do
			(one "$name")
		done
	} >"$out.tmp"
	{
		cat "$out.tmp"
		echo "CAUGHT: $(grep -c ' CAUGHT ' "$out.tmp") of $(python3 -I "$mk" --list | wc -l) planted bugs;" \
		     "correct RTL: $(awk '$1 == "correct_rtl" {print $2}' "$out.tmp")"
	} >"$out"
	rm -f "$out.tmp"
	cat "$out"
}

case "${1:-}" in
	__inner) all; exit ;;
	summary) if [ -f "$out" ]; then cat "$out"; else echo "no result yet (see qstat, $out.tmp)"; fi; exit ;;
esac

if qstat -j tb_mut >/dev/null 2>&1; then
	echo "tb_mut is already queued or running: not started again (qdel it first)"
	exit 1
fi
mkdir -p "$repo/logs"
rm -f "$out" "$out.tmp"          # no old table can be mistaken for the new one
cd "$repo" || exit 1
qsub -N tb_mut -V -cwd -q normal -b y -j y -o logs/mut_job.log \
	bash "$repo/formal/mutants/run_sim.sh" __inner
echo "submitted. When qstat no longer shows tb_mut:  bash formal/mutants/run_sim.sh summary"
