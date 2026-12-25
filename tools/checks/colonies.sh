#!/bin/bash
# Plays a list of colonies, four at a time: colonies.sh list.txt result.txt, then python3 measure/sum.py result.txt
# Each line of the list: label|arguments of measure/player.gd   e.g.  scouts and digs|player=1 dig=20 seed=1 minutes=30 every=10
source "$(dirname "$0")/env.sh"; one() { echo "${1%%|*} $("$KIT/measure.sh" player ${1#*|})"; }; export -f one
xargs -d '\n' -P 4 -I{} bash -c 'one "$1"' _ {} < "$1" > "$2"; sort "$2" -o "$2"; echo done >> "$2"
