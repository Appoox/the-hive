#!/bin/bash
# Breaks one rule in a copy of the project and says how many tests notice: break.sh name sim/file.gd tests-prefix < change
# where the change is the old text, a line "=>", and the new text. "0 failing" can also mean that a test ran for ever.
source "$(dirname "$0")/env.sh"; d="$KIT/out/broken_$1"; rm -rf "$d"; mkdir -p "$d"; cat > "$d.txt"; cd "$PROJECT"
git ls-files -z -co --exclude-standard | xargs -0 cp --parents -t "$d"; cp -r .godot "$d/"; cd "$d"
python3 -I - "$2" "$d.txt" <<'PY' || { echo "$1: could not make the change"; rm -rf "$d" "$d.txt"; exit; }
import sys
p, change = sys.argv[1:]
old, new = open(change, encoding="utf-8").read().split("\n=>\n"); new = new.rstrip("\n")
t = open(p, encoding="utf-8").read(); assert t.count(old) == 1, (t.count(old), old); open(p, "w", encoding="utf-8").write(t.replace(old, new))
PY
XDG_DATA_HOME="$(own b_$1)" timeout 60 "$GODOT" --headless --path . -s res://addons/gut/gut_cmdln.gd -gconfig= -gdir=res://sim_tests -gprefix=test_$3 -gsuffix=.gd -gexit > "$KIT/out/broken_$1.log" 2>&1
n=$(sed 's/\x1b\[[0-9;]*m//g' "$KIT/out/broken_$1.log" | grep -E '^Failing Tests' | tr -dc 0-9); echo "$1: ${n:-NOT NOTICED, 0} failing"; rm -rf "$d" "$d.txt"
