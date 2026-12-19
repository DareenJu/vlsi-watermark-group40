#!/bin/bash
# status.sh - how far the formal runs are, and the most time each can still take.
#
# Usage (on micron, from anywhere):  bash formal/status.sh
#
# For every vcf job of yours in qstat: its run folder, running time, its time limit
# (from the log), the most it can still take, and the properties decided so far.
# A run usually ends before its limit: the limit is an upper bound, not a forecast.

now=$(date +%s)
printf '%-8s %-22s %-5s %8s %6s %10s  %s\n' JOB RUN STATE RUNNING LIMIT "MAX LEFT" "SO FAR"
printf '%s\n' "------------------------------------------------------------------------------------------"

qstat | awk 'NR > 2 && $3 == "vcf" {print $1, $5, $6, $7}' | while read -r job state day clock; do
	dir=$(qstat -j "$job" 2>/dev/null </dev/null | awk '/^sge_o_workdir:/ {print $2}')
	run=$(basename "$dir")
	tag=${run#wm_fv_}
	[ "$run" = "vlsi-watermark-group40" ] && tag=""
	# This run's own log (older logs copied along with the repo may sit next to it)
	log="$dir/formal/results/vcf_$tag.log"
	[ -f "$log" ] || log=$(ls -t "$dir"/formal/results/vcf_*.log 2>/dev/null | head -1)

	# Time limit from the line run_fpv.tcl prints at the start, e.g. "limit=2H"
	limit=""
	[ -f "$log" ] && limit=$(grep -o 'limit=[0-9]*[HM]' "$log" 2>/dev/null </dev/null | head -1 | cut -d= -f2)
	case "$limit" in
		*H) limit_s=$(( ${limit%H} * 3600 )) ;;
		*M) limit_s=$(( ${limit%M} * 60 )) ;;
		*)  limit_s=0 ;;
	esac

	if [ "$state" = "r" ]; then
		start=$(date -d "$day $clock" +%s 2>/dev/null || echo "$now")
		el=$(( now - start ))
		running=$(printf '%d:%02d' $(( el / 3600 )) $(( el % 3600 / 60 )))
		if [ "$limit_s" -gt 0 ]; then
			left=$(( limit_s - el )); [ $left -lt 0 ] && left=0
			maxleft=$(printf '%d:%02d' $(( left / 3600 )) $(( left % 3600 / 60 )))
		else
			maxleft="?"
		fi
	else
		running="waiting"; maxleft="-"
	fi

	# Last result of each property in the log so far (none yet if the log does not exist;
	# awk must never read stdin here, it would eat the rest of the job list)
	sofar="no log yet"
	[ -f "$log" ] && sofar=$(awk '/PROP_I_RESULT/ {
			p = ""; r = ""
			for (i = 1; i <= NF; i++) {
				if ($i ~ /^wm_top\./) p = $i
				else if (p != "" && r == "" && $i ~ /^(proven|covered|falsified|checking|inconclusive|vacuous|non_vacuous)/) r = $i
			}
			if ($0 ~ /vacuity/) next          # vacuity lines are not the property result
			if (p != "" && r != "") last[p] = r }
		END {
			for (p in last) {
				r = last[p]; sub(/[:(].*/, "", r)
				if (r == "proven" || r == "covered" || r == "falsified" || r == "checking" || r == "inconclusive") n[r]++
			}
			printf "%d proven, %d falsified, %d checking", n["proven"], n["falsified"], n["checking"]
		}' "$log" 2>/dev/null </dev/null)

	printf '%-8s %-22s %-5s %8s %6s %10s  %s\n' "$job" "${tag:-main}" "$state" "$running" "${limit:-?}" "$maxleft" "$sofar"
done
