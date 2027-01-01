#!/usr/bin/env bash
# tools/apk.sh — makes the app for playing (README.md, "On the phone").
#
#   tools/apk.sh                  writes it where Godot's export writes it: ../Sync/The Hive 0.14.2.apk, or whichever version it is (tools/set_version.sh)
#   tools/apk.sh some/where.apk   writes it there
#   tools/apk.sh --install        also puts it on the phone that is connected by cable, if adb is there
#
# Godot's button for running the game on the phone always makes an app for looking for faults. That one checks itself at every step and
# takes about a fifth longer for each. This makes the other kind. It is signed with the same key, the one that Godot
# has made for you, so the one takes the place of the other on the phone and your colony stays.
#
# Close the Godot editor first, or it may have some of the files open.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

fail() {
	echo "apk.sh: $1" >&2
	exit 1
}

godot="${GODOT:-$(command -v godot || true)}"
[ -n "$godot" ] && [ -x "$godot" ] || fail "Godot not found. Set GODOT=/path/to/Godot_v4.8-stable_linux.x86_64 or put \`godot\` on PATH."

# What Godot's settings say, or else where it puts the key that it makes itself.
settings_dir="${XDG_CONFIG_HOME:-$HOME/.config}/godot"
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/godot"
if [ "$(uname)" = Darwin ]; then
	settings_dir="$HOME/Library/Application Support/Godot"
	data_dir="$settings_dir"
fi
in_settings="$(sed -n 's/^export\/android\/debug_keystore = "\(.*\)"$/\1/p' "$settings_dir/editor_settings-4.8.tres" 2>/dev/null | head -n 1)"
key=""
for one in "${GODOT_ANDROID_KEYSTORE_DEBUG_PATH:-}" "$in_settings" "$data_dir/keystores/debug.keystore" "$HOME/.android/debug.keystore"; do
	if [ -z "$key" ] && [ -n "$one" ] && [ -f "$one" ]; then
		key="$one"
	fi
done
[ -n "$key" ] || fail "There is no key to sign it with yet. Run the game on the phone once from Godot: then it makes one."

preset="$(sed -n 's/^name="\(.*\)"$/\1/p' export_presets.cfg | head -n 1)"
to="$(sed -n 's/^export_path="\(.*\)"$/\1/p' export_presets.cfg | head -n 1)"
install=""
for argument in "$@"; do
	case "$argument" in
		--install) install=yes ;;
		-*) fail "I do not know $argument." ;;
		*) to="$argument" ;;
	esac
done
[ -d "$(dirname "$to")" ] || fail "There is no folder $(dirname "$to")."

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
rm -f "$to"
# Everybody's debug key has this name and this password: it says nothing about who has made the app.
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$key" GODOT_ANDROID_KEYSTORE_RELEASE_USER="${GODOT_ANDROID_KEYSTORE_DEBUG_USER:-androiddebugkey}" \
	GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD:-android}" \
	"$godot" --headless --path . --export-release "$preset" "$to" >"$log" 2>&1 || true
if [ ! -s "$to" ]; then
	grep -iE 'error|unable|invalid|not found|missing' "$log" >&2 || cat "$log" >&2
	fail "Godot has made no app. What it says is above."
fi
echo "apk.sh: $to is version $(sed -n 's/^version\/name="\(.*\)"$/\1/p' export_presets.cfg), $(($(wc -c <"$to") / 1000000)) MB"

if [ -n "$install" ]; then
	adb="$(command -v adb || true)"
	sdk="$(sed -n 's/^export\/android\/android_sdk_path = "\(.*\)"$/\1/p' "$settings_dir/editor_settings-4.8.tres" 2>/dev/null | head -n 1)"
	[ -n "$adb" ] || adb="$sdk/platform-tools/adb"
	[ -x "$adb" ] || fail "adb not found. Copy the app to the phone and open it there instead."
	"$adb" install -r "$to"
fi
