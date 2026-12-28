#!/bin/bash
# Does a colony that an older version has kept go on living in the present one? old_colony.sh <commit> | old_colony.sh <commit> seed=7 minutes=24 second=1
# The older version is taken out of git into a folder of its own, plays a colony for some minutes (with a second nest too, if second=1) and keeps it as the app does.
# Then the present one takes it up and lets it live on for a quarter of an hour. It takes two to four minutes.
source "$(dirname "$0")/env.sh"; commit=${1:?which commit?}; shift; old="$KIT/out/old_$commit"; data="$(own "old_$commit")"
rm -rf "$old" "$data"; mkdir -p "$old" "$data"; git -C "$PROJECT" archive "$commit" | tar xf - -C "$old" || exit 1
for i in 1 2; do XDG_DATA_HOME="$data" timeout 200 "$GODOT" --headless --path "$old" --import > /dev/null 2>&1; done
XDG_DATA_HOME="$data" timeout 500 "$GODOT" --headless --path "$old" -s "$KIT/measure/keep.gd" -- "$@" 2>&1 | grep -v '^Godot\|^$' | cut -c1-200
said=$(XDG_DATA_HOME="$data" timeout 500 "$GODOT" --headless --path "$PROJECT" -s "$KIT/measure/live_on.gd" 2>&1 | grep -v '^Godot\|^$'); echo "$said" | cut -c1-300; rm -rf "$old"
echo "$said" | grep -q "goes on" && ! echo "$said" | grep -q "ERROR"
