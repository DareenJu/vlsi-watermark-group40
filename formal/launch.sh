#!/bin/bash
# launch.sh - submit formal runs to the cluster in one short command.
#
# Usage (on micron, after `verif`, from anywhere):
#   bash formal/launch.sh live        unbounded liveness + bounded liveness (K = 2)
#   bash formal/launch.sh full        all properties, full size (6 h)
#   bash formal/launch.sh small       all properties, one 8 x 8 block (2 h)
#
# Each run gets its own copy of the repo next to it (../wm_fv_<tag>), so runs can go at the
# same time without fighting over vcst_rtdb. The jobs run on the cluster: closing the
# terminal or losing the VPN does not stop them. Check with `qstat`.

set -e
repo="$(cd "$(dirname "$0")/.." && pwd)"
ws="$(dirname "$repo")"

submit() {   # submit <tag> <env assignments...>
	local tag="$1"; shift
	local dir="$ws/wm_fv_$tag"
	rm -rf "$dir"
	cp -r "$repo" "$dir"
	rm -rf "$dir/vcst_rtdb" "$dir"/formal/results/report_* "$dir"/formal/results/vcf_*.log
	(cd "$dir" && env "$@" qsub -V -cwd -q normal -b y -j y \
		-o "formal/results/vcf_$tag.log" vcf -f formal/run_fpv.tcl)
	echo "  results: $dir/formal/results/report_$tag.txt"
}

case "${1:-}" in
	live)  submit live_fair WM_FV_LIVE=fair
	       submit live_k2   WM_FV_LIVE=2 ;;
	full)  submit full      WM_FV_TIME=6H ;;
	small) submit small     WM_FV_SMALL=1 ;;
	*)     echo "usage: bash formal/launch.sh live|full|small"; exit 1 ;;
esac
qstat
