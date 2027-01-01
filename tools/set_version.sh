#!/usr/bin/env bash
# tools/set_version.sh — says which version the app is (README.md, "Version numbers").
#
#   tools/set_version.sh 0.10.7
#
# Two lines in export_presets.cfg: the name, which people see, and the number that Android compares. That one is made out of the name, two
# digits for each part, so it always gets larger: 0.10.7 is 1007. And the name of the file (see below). Close the Godot editor first. It keeps the export settings to itself and
# writes them over the file when it changes them.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [[ ! "${1:-}" =~ ^([0-9]+)\.([0-9]{1,2})\.([0-9]{1,2})$ ]]; then
	echo "Say which, for example: tools/set_version.sh 0.10.7" >&2
	exit 1
fi
code=$((10#${BASH_REMATCH[1]} * 10000 + 10#${BASH_REMATCH[2]} * 100 + 10#${BASH_REMATCH[3]}))
before=$(sed -n 's/^version\/code=//p' export_presets.cfg)
if [ "$code" -lt "$before" ]; then
	echo "Android would not put $1 ($code) in the place of $before: it has to get larger." >&2
	exit 1
fi
sed -i.old -e "s/^version\/code=.*/version\/code=$code/" -e "s/^version\/name=.*/version\/name=\"$1\"/" export_presets.cfg
# Godot cannot put the version into the name of the file, but its export window suggests the name that is in here, and tools/apk.sh writes to it. So that gets the
# version as well: "The Hive 0.10.7.apk", in the folder that was chosen last. Whatever somebody has typed there since the last version goes, or it might
# tell of another version than the one that is in the file.
app=$(sed -n 's/^config\/name="\(.*\)"$/\1/p' project.godot)
sed -i.old -E "s|^export_path=\"(.*/)?[^/\"]+\.apk\"$|export_path=\"\1$app $1.apk\"|" export_presets.cfg
rm export_presets.cfg.old
echo "The app is version $1, and $code to Android. Its file is $(sed -n 's/^export_path="\(.*\)"$/\1/p' export_presets.cfg | head -n 1)"
