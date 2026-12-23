#!/bin/bash
# run.sh - compile and run the Stage B testbench with VCS on the course cluster.
#
# On micron, after `verif`, from the repo root:
#   bash tb/fallback/run.sh                 full regression as a cluster job (qsub):
#                                           logs/test.log, logs/compile.log, cov_report/
#   bash tb/fallback/run.sh <test> [seed]   one test, e.g. `bash tb/fallback/run.sh illegal 3`
#                                           -> logs/test_<test>.log
# Check a running job with `qstat`; the job is named tb_reg.
#
# Tests: default_cfg real_images random sizes illegal start_while_busy back_to_back reset_sweep
#        reset_mid_run corners stalls random_big   (all = every test)

set -e
cd "$(dirname "$0")/../.."
TBF=tb/fallback/tb.f
COV="line+cond+fsm+tgl+branch+assert"

inner() {        # runs on the cluster node
	local test="$1" seed="$2" log="$3"
	mkdir -p logs
	vcs -full64 -sverilog -timescale=1ns/1ps -assert svaext +incdir+. \
		-f rtl/rtl.f -f $TBF -top tb_top \
		-cm $COV -cm_hier tb/fallback/cm_hier.cfg -cm_dir simv.vdb \
		-o simv -l logs/compile.log
	./simv +TEST="$test" +SEED="$seed" -cm $COV -cm_dir simv.vdb -cm_name "${test}_s${seed}" \
		-l "$log"
	if [ "$test" = "all" ]; then
		rm -rf cov_report
		urg -dir simv.vdb -report cov_report -format both -log logs/urg.log
	fi
	echo "=== summary ($log)"
	grep -E '^TEST |^TOTAL' "$log" | sort -u
	echo "SVA errors: $(grep -cE 'SVA rule' "$log" || true)"
	# every [SB]/[MEM] line except the scoreboard's final "[SB] <test>: N runs ..." report
	echo "Scoreboard / memory errors: $(grep -E '\[SB\]|\[MEM\]' "$log" | grep -vcE '\[SB\] [A-Za-z_]+: [0-9]+ runs' || true)"
}

case "${1:-}" in
	__inner) shift; inner "$@"; exit ;;
	"")      test=all;  seed=1;          log=logs/test.log ;;
	*)       test="$1"; seed="${2:-1}";  log="logs/test_$1.log" ;;
esac

if qstat -j tb_reg >/dev/null 2>&1; then
	echo "tb_reg is already queued or running: not started again (qdel it first)"
	exit 1
fi
mkdir -p logs
qsub -N tb_reg -V -cwd -q normal -b y -j y -o logs/run_job.log \
	bash tb/fallback/run.sh __inner "$test" "$seed" "$log"
echo "submitted: $test (seed $seed). When qstat no longer shows tb_reg:"
echo "  tail -20 logs/run_job.log"
