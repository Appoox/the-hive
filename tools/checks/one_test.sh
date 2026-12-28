#!/bin/bash
# Single unit tests by a part of their names, side by side: one_test.sh raiding many_more_they_come drives_her_off   (in sim_tests/test_raiding.gd)
source "$(dirname "$0")/env.sh"; cd "$PROJECT"; mkdir -p "$KIT/out"; f=$1; shift
for n in "$@"; do ( log="$KIT/out/one_$n.log"; XDG_DATA_HOME="$(own "o_$n")" timeout ${LIMIT:-200} "$GODOT" --headless --path . -s res://addons/gut/gut_cmdln.gd -gconfig= -gdir=res://sim_tests -gprefix=test_$f -gsuffix=.gd -gunit_test_name=$n -gexit 2>&1 | sed 's/\x1b\[[0-9;]*m//g' > "$log"
  echo "$n: $(grep -aE '^(Passing|Failing) Tests' "$log" | tr -s ' ' | tr '\n' ' ') script errors: $(grep -ac 'SCRIPT ERROR' "$log")"; grep -aE "\[Failed\]|at line|SCRIPT ERROR" "$log" | head -8 | cut -c1-240 ) & done; wait
