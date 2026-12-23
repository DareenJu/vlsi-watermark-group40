#!/usr/bin/env python3
"""golden_check.py - our reference model and the chip against the course's golden model.

  python3 docs/evidence/golden_check.py <path to wm_golden.py> [seed ...]

Runs the full regression (Verilator) on a temporary copy of rtl/ and tb/ in which the scoreboard also
writes every completed run to a file: configuration, both images, the expected image of wm_ref and
the image the chip wrote. Then wm_golden.py computes the same images and every pixel is compared.
The files in the repo are not changed.
"""
import importlib.util, os, re, shutil, subprocess, sys, tempfile

repo = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
spec = importlib.util.spec_from_file_location("wm_golden", sys.argv[1])
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
var = g.variant_bits(g.team_card(40)["variant"])
seeds = sys.argv[2:] or ["1"]

tmp = tempfile.mkdtemp(prefix="wm_golden_")
for d in ("rtl", "tb"):
    shutil.copytree(os.path.join(repo, d), os.path.join(tmp, d))

p = os.path.join(tmp, "tb/wm_tb_pkg.sv")
t = open(p).read()


def patch(old, new):
    global t
    assert t.count(old) == 1, old
    t = t.replace(old, new)


patch("		bit              written[];\n", "		bit              written[];\n		int              got[]; wm_ev st; int fd = 0;\n		byte unsigned    h0[], w0[]; int nrun = 0, nswap = 0;\n")
patch("			written     = new[npix];\n", "			written     = new[npix];\n			got = new[npix]; st = e; h0 = mem.host; w0 = mem.wm;\n")
patch("			written[e.addr] = 1;\n", "			written[e.addr] = 1;\n			got[e.addr] = int'(e.data);\n")
patch("			active = 0;\n			n_finished++;\n		endfunction\n\n		function void on_cfg_err",
      """			active = 0;
			n_finished++;
			// The next run can already be loaded when done is handled, so the images are the ones
			// copied at the start (the same moment at which wm_ref computes the expected image).
			if (h0 != mem.host || w0 != mem.wm) nswap++;
			if (fd == 0) fd = $fopen("runs.txt", "w");
			$fwrite(fd, "%0d %0d %0d %0d %0d %0d %0d %0d %0d\\n", st.mode, st.bw, st.bh, st.ai, st.amin,
			        st.amax, st.bmin, st.bmax, st.thr);
			for (int i = 0; i < npix; i++)
				$fwrite(fd, "%02x%02x%02x%02x", h0[i], w0[i], exp[i][7:0], got[i][7:0]);
			$fwrite(fd, "\\n");
			$display("DUMP swapped before done: %0d", nswap);
		endfunction

		function void on_cfg_err""")
open(p, "w").write(t)

cmd = ["verilator", "--binary", "--timing", "--assert", "--timescale", "1ns/1ps", "-Wno-fatal", "-Wno-lint",
       "-Wno-style", "+incdir+.", "-f", "rtl/rtl.f", "-f", "tb/tb.f", "--top-module", "tb_top", "--Mdir",
       "obj", "-o", "simv", "-CFLAGS", "-O1 -std=c++20 -fcoroutines"]
r = subprocess.run(cmd, cwd=tmp, capture_output=True, text=True)
if r.returncode:
    sys.exit(r.stderr[-2000:])

bad = 0
for seed in seeds:
    o = subprocess.run([tmp + "/obj/simv", "+TEST=all", "+SEED=" + seed], cwd=tmp, capture_output=True, text=True).stdout
    total = re.search(r"^TOTAL.*$", o, re.M)
    print("seed %s: regression %s" % (seed, total.group(0) if total else "did not finish"))
    swapped = re.findall(r"DUMP swapped before done: (\d+)", o)[-1]
    print("  runs whose image memory was already reloaded when done was handled: " + swapped)
    for mode in (0, 1):
        runs = pix = 0
        ref, dut = {}, {}
        with open(tmp + "/runs.txt") as f:
            while True:
                head = f.readline()
                if not head:
                    break
                b = bytes.fromhex(f.readline().strip())
                cfg = dict(zip(g.CFG_FIELDS, map(int, head.split())))
                if cfg["mode"] != mode:
                    continue
                w, h = cfg["blk_w"] * 8, cfg["blk_h"] * 8
                assert len(b) == 4 * w * h
                out = g.watermark(w, h, b[0::4], b[1::4], cfg, var)
                runs += 1
                pix += w * h
                for e, m, c in zip(out, b[2::4], b[3::4]):
                    ref[abs(e - m)] = ref.get(abs(e - m), 0) + 1
                    dut[abs(e - c)] = dut.get(abs(e - c), 0) + 1
        bad += any(k > 0 for k in ref) or any(k > g.TOL for k in dut)
        print("  algorithm %d: %d runs, %d pixels" % (mode + 1, runs, pix))
        print("    golden - wm_ref : " + ", ".join("diff %d: %d" % x for x in sorted(ref.items())))
        print("    golden - chip   : " + ", ".join("diff %d: %d" % x for x in sorted(dut.items())))
print("RESULT:", "MISMATCH" if bad else "wm_ref identical to the golden model; chip within +-%d" % g.TOL)
shutil.rmtree(tmp)
sys.exit(bad != 0)
