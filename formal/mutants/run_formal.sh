#!/bin/bash
# run_formal.sh - run VC Formal on every planted protocol bug (formal/mutants/make_mutant.py).
#
# Usage (on micron, after `verif`):
#   bash formal/mutants/run_formal.sh            submit one formal job per mutant (30 min each)
#   bash formal/mutants/run_formal.sh summary    which property caught each mutant
#
# Each mutant runs in its own copy of the repo next to it (../wm_mut_<name>), with the RTL
# patched; the real rtl/ is never touched. Full-size images, all safety properties of
# tb/wm_sva.sv. A mutant counts as caught when at least one property is falsified.

repo="$(cd "$(dirname "$0")/../.." && pwd)"
ws="$(dirname "$repo")"
mk="$repo/formal/mutants/make_mutant.py"

if [ "${1:-}" = "summary" ]; then
	printf '%-24s %-8s %s\n' MUTANT CAUGHT "FALSIFIED PROPERTIES"
	printf '%s\n' "------------------------------------------------------------------------"
	for name in $(python3 -I "$mk" --list | awk '$2 == "formal" {print $1}'); do
		rep="$ws/wm_mut_$name/formal/results/report_full.txt"
		if [ ! -f "$rep" ]; then
			printf '%-24s %-8s %s\n' "$name" "-" "(no report yet: still running, or failed - see vcf_mut.log)"
			continue
		fi
		props=$(grep -i "falsified" "$rep" | grep -o 'wm_top\.u_sva\.[a-z_0-9]*' | sed 's/wm_top\.u_sva\.//' | sort -u | tr '\n' ' ')
		if [ -n "$props" ]; then caught=YES; else caught=no; fi
		printf '%-24s %-8s %s\n' "$name" "$caught" "$props"
	done
	exit 0
fi

for name in $(python3 -I "$mk" --list | awk '$2 == "formal" {print $1}'); do
	dir="$ws/wm_mut_$name"
	rm -rf "$dir"
	cp -r "$repo" "$dir"
	rm -rf "$dir/vcst_rtdb" "$dir"/formal/results/report_* "$dir"/formal/results/vcf_*.log
	python3 -I "$mk" "$name" "$dir" || { echo "skipping $name"; continue; }
	(cd "$dir" && env WM_FV_TIME=30M WM_FV_QUIET=64 qsub -V -cwd -q normal -b y -j y \
		-o formal/results/vcf_mut.log vcf -f formal/run_fpv.tcl)
done
qstat
