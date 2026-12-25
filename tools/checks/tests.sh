#!/bin/bash
# Unit tests, file by file and side by side: tests.sh digging movement   (sim_tests/test_digging.gd ...)
source "$(dirname "$0")/env.sh"; cd "$PROJECT"
one() { n=$1; log="$KIT/out/test_$n.log"; XDG_DATA_HOME="$(own t_$n)" timeout 110 "$GODOT" --headless --path . -s res://addons/gut/gut_cmdln.gd -gconfig= -gdir=res://sim_tests -gprefix=test_$n -gsuffix=.gd -gexit > "$log" 2>&1
  sed -i 's/\x1b\[[0-9;]*m//g' "$log"; echo "$n: $(grep -E '^(Passing|Failing) Tests' "$log" | tr -s ' ' | tr '\n' ' ') script errors: $(grep -c 'SCRIPT ERROR' "$log")"; grep -E "^\* test|\[Failed\]|at line|SCRIPT ERROR" "$log" | grep -B1 -A1 -E "Failed|SCRIPT" | head -${LINES_MAX:-20}; }
mkdir -p "$KIT/out"; for n in "$@"; do one "$n" & done; wait
