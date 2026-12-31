#!/bin/bash
# Every check by touch, three side by side: touch_all.sh | touch_all.sh out=/some/dir, which also takes their pictures, into a folder for each, and takes three times as long.
# It prints one line for each as soon as it is through, and at the end how many have failed. With SIDE=2 it runs two side by side.
# "rest" comes last and by itself, because it looks at how fast time goes by. Whether a check has passed is not only whether it came to its end, but also that nothing in it failed.
export LIMIT=${LIMIT:-900} OUT=""; if [ -n "${1:-}" ]; then OUT="$(realpath -m "${1#out=}")"; fi; cd "$(dirname "$0")"
one() { local began=$SECONDS out=""; if [ -n "$OUT" ]; then out="out=$OUT/${1%% *}"; mkdir -p "$OUT/${1%% *}"; fi; local said; said=$(./touch.sh $1 $out 2>&1 | grep -v "^\[\|^$"); echo "$((SECONDS - began)) s  $said"; }; export -f one
all=(on_plants digger colony_view plants trees build "touch_tuning values" "touch_tuning touch" tip winter hud eating dirt rain flight cutting aphids waste climb roof choose night year start alone garden leaf_cutters hands end foods heap kin worm brood
	soldier thieves book coming_out touch_nest strokes touch_through thumb_buttons camera "touch_dig case=floor" rivals visits plugging leading raiding walls worms_tunnel)
said=$(printf "%s\n" "${all[@]}" | xargs -P "${SIDE:-3}" -d '\n' -I{} bash -c 'one "{}"' | while IFS= read -r line; do echo "$line" >&2; echo "$line"; done)
last=$(one rest); echo "$last" >&2; said+=$'\n'"$last"; all+=(rest); passed=$(echo "$said" | grep ': exit 0 ' | grep -vcE ' [1-9][0-9]* failed')
echo "$passed of ${#all[@]} passed, $(echo "$said" | grep -o '[0-9]* checks,' | awk '{n += $1} END {print n}') things looked at, in $SECONDS s"
[ "$passed" = "${#all[@]}" ]
