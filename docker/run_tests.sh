#!/bin/bash
# Run every voxblox core gtest binary built by catkin (devel/lib/voxblox/test_*).
source /catkin_ws/devel/setup.bash
BIN=/catkin_ws/devel/lib/voxblox
WORK=$(mktemp -d); cd "$WORK"
pass=0; fail=0; failed=()
for t in "$BIN"/test_*; do
  name=$(basename "$t")
  [ "$name" = "test_load_esdf" ] && continue   # CLI tool, not a gtest
  echo "===== $name"
  if "$t" --gtest_color=no 2>&1 | tee "$WORK/$name.log" | grep -E '^\[( +OK|  FAILED|  PASSED|==========)' ; [ "${PIPESTATUS[0]}" -eq 0 ]; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); failed+=("$name"); tail -n 20 "$WORK/$name.log"
  fi
done
ncases=$(cat "$WORK"/*.log | grep -c '^\[       OK \]')
nfail=$(cat "$WORK"/*.log | grep -c '^\[  FAILED  \].*(')
echo "[tests] gtest binaries: $pass passed, $fail failed ${failed[*]}; test cases OK: $ncases, failed: $nfail"
[ "$fail" -eq 0 ]
