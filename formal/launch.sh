#!/bin/bash
# launch.sh - submit formal runs to the cluster in one short command.
#
# Usage (on micron, after `verif`, from anywhere):
#   bash formal/launch.sh live        unbounded liveness + bounded liveness (K = 2)
#   bash formal/launch.sh full        all properties, full size (6 h)
#   bash formal/launch.sh small       all properties, one 8 x 8 block (2 h)
#   bash formal/launch.sh sizes       the size sweep: 2x2, 32x1, 1x32 blocks, each algorithm
#                                     on its own (6 runs, 2 h each)
#   bash formal/launch.sh addr        p_rd_addr_in_image and p_wr_addr_in_image, full size, each
#                                     alone with all the time (2 runs, 6 h each)
#   bash formal/launch.sh helpers     helper invariant: prove h_inv; and with h_inv assumed,
#                                     the two address properties (2 runs, 6 h each)
#   bash formal/launch.sh run         second lemma: prove h_run; and with it assumed, the four
#                                     counting/time properties, p_run_ends, and the unbounded
#                                     liveness at full size (3 runs, 6 h each)
#   bash formal/launch.sh all         all 21 safety properties at full size in one run, with both
#                                     lemmas assumed (they are proven by `helpers` and `run`)
#   bash formal/launch.sh livechain   unbounded liveness, every size, from the proven properties:
#                                     the 24-step chain, and its last step on the chip (2 runs)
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
	# Never start a run twice: a second launch would delete the folder of the running job.
	if qstat -j "fv_$tag" >/dev/null 2>&1; then
		echo "  fv_$tag is already queued or running: not started again (qdel it first to restart)"
		return
	fi
	rm -rf "$dir"
	cp -r "$repo" "$dir"
	rm -rf "$dir/vcst_rtdb" "$dir"/formal/results/report_* "$dir"/formal/results/vcf_*.log
	(cd "$dir" && env "$@" qsub -N "fv_$tag" -V -cwd -q normal -b y -j y \
		-o "formal/results/vcf_$tag.log" vcf -f formal/run_fpv.tcl)
	echo "  results: $dir/formal/results/report_$tag.txt"
}

case "${1:-}" in
	live)  submit live_fair WM_FV_LIVE=fair
	       submit live_k2   WM_FV_LIVE=2 ;;
	full)  submit full      WM_FV_TIME=6H ;;
	small) submit small     WM_FV_SMALL=1 ;;
	sizes) for sz in 2x2 32x1 1x32; do
	           for m in 0 1; do
	               submit "small_${sz}_m$m" WM_FV_SMALL=$sz WM_FV_MODE=$m
	           done
	       done ;;
	addr)  for p in p_rd_addr_in_image p_wr_addr_in_image; do
	           submit "full_only_$p" WM_FV_TIME=6H WM_FV_ONLY=$p
	       done ;;
	helpers) submit helpers_prove WM_FV_HELPERS=prove
	       submit full_hlp      WM_FV_HELPERS=assume ;;
	run)   submit run_prove     WM_FV_HELPERS=prove_run
	       submit full_run      WM_FV_HELPERS=assume_run
	       submit live_full     WM_FV_HELPERS=live ;;
	all)   submit full_all      WM_FV_HELPERS=assume_all ;;
	livechain) submit live_chain WM_FV_LIVE=chain
	       submit live_last  WM_FV_LIVE=last ;;
	*)     echo "usage: bash formal/launch.sh live|full|small|sizes|addr|helpers|run|all|livechain"; exit 1 ;;
esac
qstat
