#!/bin/bash
# run.sh - rebuild and run the two arithmetic checks (gcc only). Output: arith_results.txt
cd "$(dirname "$0")" || exit 1
python3 -I - ../../rtl/wm_alg1_f.sv > lut.h <<'PY'
import re, sys
t = open(sys.argv[1]).read()
v = re.findall(r"12'd(\d+)", t[t.index('LUT'):])
assert len(v) == 256
print('static int LUT[256] = {' + ','.join(v) + '};')
PY
gcc -O3 -o arith_check arith_check.c -lm && gcc -O2 -o bounds bounds.c && { ./arith_check; ./bounds; } | tee arith_results.txt
rm -f arith_check bounds lut.h
