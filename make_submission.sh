#!/bin/bash
# make_submission.sh - build the Stage B archive and check it in a clean folder.
#
#   bash make_submission.sh [archive name]        default: group40_stageB.tar
#
# Contents: team.txt, stageB.pdf, rtl/, tb/, logs/test.log, cov_report/, formal/ (only files that
# are committed in git, so no build junk). Put stageB.pdf in the repo root and commit it first.

cd "$(dirname "$0")" || exit 1
tarname="${1:-group40_stageB.tar}"
bad=0
fail() { echo "PROBLEM: $*"; bad=1; }

for f in team.txt stageB.pdf rtl/rtl.f tb/tb.f logs/test.log cov_report/dashboard.txt formal/run_fpv.tcl; do
	git ls-files --error-unmatch "$f" >/dev/null 2>&1 || fail "$f is missing or not committed"
done
[ -z "$(git status --porcelain --untracked-files=no)" ] || fail "uncommitted changes (git status)"
grep -q '^TOTAL: 12 tests, 12 passed, 0 failed -> PASS' logs/test.log || fail "logs/test.log is not a 12/12 PASS"
grep -q 'SVA rule' logs/test.log && fail "logs/test.log has assertion errors"
grep -q 'tb/fallback' logs/test.log && fail "logs/test.log is from before the move to tb/: rerun bash tb/run.sh"
[ "$bad" = 0 ] || { echo "No archive made."; exit 1; }

git ls-files team.txt stageB.pdf rtl tb logs/test.log cov_report formal | grep -v '\.gitkeep$' > .pack_list
tar -cf "$tarname" -T .pack_list || fail "tar failed"
rm -f .pack_list

# clean-folder check: every file named in the two file lists is in the archive
tmp=$(mktemp -d)
tar -xf "$tarname" -C "$tmp"
for f in $(cat rtl/rtl.f tb/tb.f); do [ -f "$tmp/$f" ] || fail "$f is not in the archive"; done
[ "$bad" = 0 ] || exit 1
echo "OK: $(pwd)/$tarname ($(du -h "$tarname" | cut -f1), $(tar -tf "$tarname" | wc -l) files), unpacked in $tmp"
echo "Last check on micron: cd $tmp && bash tb/run.sh     (needs verif; look at logs/run_job.log)"
