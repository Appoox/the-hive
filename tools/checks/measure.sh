#!/bin/bash
# One measurement without a screen: measure.sh player player=1 dig=20 seed=1 minutes=30 | measure.sh cost ants=80
source "$(dirname "$0")/env.sh"; n=$1; shift; cd "$PROJECT"; tag="$n$(echo "$*" | md5sum | cut -c1-8)"
XDG_DATA_HOME="$(own m_$tag)" timeout ${LIMIT:-600} "$GODOT" --headless --path . -s "$KIT/measure/$n.gd" -- "$@" 2>&1 | grep -v '^Godot\|^$'
