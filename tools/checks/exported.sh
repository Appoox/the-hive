#!/bin/bash
# What the phone would get: exports the game as the Android preset has it, only without an app around it, and runs that for some seconds on
# a screen that nobody sees. An app can be built without any error and still not run, because something that it loads has been left out.
# In the editor one never notices, because there everything is. It needs the export templates of Godot 4.8.
source "$(dirname "$0")/env.sh"; mkdir -p "$KIT/out/exported"; pack="$KIT/out/exported/hive.pck"; log="$KIT/out/exported.log"; rm -f "$pack"
preset="$(sed -n 's/^name="\(.*\)"$/\1/p' "$PROJECT/export_presets.cfg" | head -n 1)"
timeout ${LIMIT:-110} "$GODOT" --headless --path "$PROJECT" --export-pack "$preset" "$pack" > "$log" 2>&1
[ -s "$pack" ] || { echo "exported: FAIL, there is no pack, see $log"; exit 1; }
cd "$KIT/out/exported"
LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME="$(own exported)" timeout ${LIMIT:-110} xvfb-run -a -s "-screen 0 2376x1080x24" "$GODOT" --main-pack "$pack" --resolution 1188x540 --quit-after ${FRAMES:-200} > "$log" 2>&1
status=$?; errors="$(grep -E 'SCRIPT ERROR|SHADER ERROR|Parse Error|Failed to load|does not exist' "$log" | head -8 | cut -c1-200)"
[ $status -eq 0 ] && [ -z "$errors" ] && echo "exported: ok, it runs with what is in the pack ($(du -k "$pack" | cut -f1) KB)" || { echo "exported: FAIL, exit $status"; echo "$errors"; exit 1; }
