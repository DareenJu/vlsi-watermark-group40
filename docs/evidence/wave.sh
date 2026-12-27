#!/bin/bash
# wave.sh - run one short test with waveform dumping, for a Verdi picture in the report.
#   bash docs/evidence/wave.sh [test]          default: back_to_back
# Works in a copy (../wm_wave), so simv, simv.vdb, logs/ and cov_report/ of the regression are not touched.
# Flags as in the course Makefile (-kdb +vcs+fsdbon). When qstat no longer shows tb_wave:
#   cd ../wm_wave ; tail -5 wave.log ; verdi -ssf novas.fsdb &        (inside the VNC desktop)
set -e
if [ "$1" = "__inner" ]; then
	vcs -full64 -sverilog -timescale=1ns/1ps -assert svaext +incdir+. -kdb +vcs+fsdbon \
		-f rtl/rtl.f -f tb/tb.f -top tb_top -o simv -l compile.log
	./simv +TEST="$2" +SEED=1 -l wave.log
	ls -l novas.fsdb
	exit
fi
cd "$(dirname "$0")/../.."
test="${1:-back_to_back}"
if qstat -j tb_wave >/dev/null 2>&1; then echo "tb_wave is already queued or running"; exit 1; fi
w="$(cd .. && pwd)/wm_wave"
rm -rf "$w"; mkdir -p "$w"
cp -r rtl tb "$w"; cp docs/evidence/wave.sh "$w"
cd "$w"
qsub -N tb_wave -V -cwd -q normal -b y -j y -o job.log bash wave.sh __inner "$test"
echo "submitted: $test. When qstat no longer shows tb_wave:  tail -5 $w/wave.log"
