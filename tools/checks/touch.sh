#!/bin/bash
# One touch check on a screen that nobody sees: touch.sh hud | touch.sh touch_dig case=wall | R=2376x1080 touch.sh final_pics out=/some/dir name=x what=surface
source "$(dirname "$0")/env.sh"; n=$1; shift; cd "$PROJECT"; mkdir -p "$KIT/out"; tag="$n$(echo "$*" | tr -c 'a-z0-9' '_' | cut -c1-20)"; log="$KIT/out/touch_$tag.log"
# Drawing takes nine tenths of the time. So nothing is drawn unless pictures are asked for (out=), or the check looks at what is drawn, or sees to that itself.
draws=""; if [[ "$*" != *out=* && $n != draw_calls && $n != night ]] && ! grep -q "render_loop_enabled\|frame_post_draw" "$KIT/touch/$n.gd" && [ "$(grep -o 'get_image()' "$KIT/touch/$n.gd" | wc -l)" -le 1 ]; then draws="--disable-render-loop"; fi
LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME="$(own h_$tag)" timeout ${LIMIT:-110} xvfb-run -a -s "-screen 0 2376x1080x24" "$GODOT" $draws --path . --resolution ${R:-1188x540} --fixed-fps 60 -s "$KIT/touch/$n.gd" -- "$@" > "$log" 2>&1
code=$?; sum="$(grep -E 'checks' "$log" | tail -1)"; wrong="$(grep -E 'FAIL|SCRIPT ERROR|SHADER ERROR' "$log" | head -8 | cut -c1-240)"
# One that breaks off in the middle has 0 failed as well, so it is told apart here.
if [ $code = 0 ] && [[ "$sum" == "0 checks"* || "$wrong" == *"SCRIPT ERROR"* ]]; then code="0, but BROKEN"; fi
echo "$n $*: exit $code $sum $wrong"; [ "$code" = 0 ]
