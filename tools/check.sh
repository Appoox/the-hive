#!/usr/bin/env bash
# tools/check.sh — the local check (DESIGN.md §2.3, §13, §15 item 3).
#
# Three checks, in order:
#   1. The sim/ boundary grep. sim/ must never reach into presentation
#      (DESIGN.md §2.1, CLAUDE.md hard rule 1).
#   2. Nothing that the game loads is left out of the app
#      (DESIGN.md §2.7).
#   3. The GUT suite in sim_tests/, run headless on the pinned Godot: every file by
#      itself, and as many at the same time as there are cores.
#
# Runs before every commit through tools/git-hooks/pre-commit, and can be
# run by hand from anywhere in the repo. Exits non-zero if any check
# fails. It assumes nothing about the machine beyond bash, awk, find, xargs and a
# Godot binary, so it can move onto a self-hosted runner unchanged.
#
# Godot is found through $GODOT, falling back to `godot` on PATH.

set -euo pipefail

# The one Godot version this project is built with (CLAUDE.md, Environment).
# Standard build only: the .NET ("mono") build reports the same number, so it
# is rejected separately below.
readonly PINNED_GODOT_VERSION="4.8.stable"

readonly ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly SIM_DIR="sim"
readonly TEST_DIR="sim_tests"

cd "$ROOT"

fail() {
	echo "check.sh: FAIL — $*" >&2
	exit 1
}

# ---------------------------------------------------------------------------
# 1. sim/ boundary grep
# ---------------------------------------------------------------------------
#
# Each entry is "label|regex". Regexes are POSIX ERE so they behave the same
# under gawk, mawk and BSD awk — none of those agree on \b, so identifier
# boundaries are spelled out as [^A-Za-z0-9_]. Matching is case-sensitive:
# prose that says "node" in lower case is fine.
readonly NOT_IDENT='[^A-Za-z0-9_]'
readonly FORBIDDEN=(
	# Any identifier starting with Node: Node, Node2D, Node3D, NodePath.
	"Node|(^|${NOT_IDENT})Node"
	# Prefix match on purpose, so get_node_or_null is caught too.
	"get_node|(^|${NOT_IDENT})get_node"
	# The $Child shorthand for get_node. Matched anywhere.
	"\$|[\$]"
	# Whole words only, so a sim function like _process_brood() is allowed.
	"_process|(^|${NOT_IDENT})_process(${NOT_IDENT}|\$)"
	"_physics_process|(^|${NOT_IDENT})_physics_process(${NOT_IDENT}|\$)"
	# Paths into presentation. These always live inside string literals,
	# which is why strings are never stripped before matching.
	"res://game|res://game"
	# The "a scene" clause of CLAUDE.md hard rule 1.
	"PackedScene|(^|${NOT_IDENT})PackedScene"
	"SceneTree|(^|${NOT_IDENT})SceneTree"
	"get_tree|(^|${NOT_IDENT})get_tree"
	".tscn|[.]tscn"
)
# Not covered, because text matching cannot see them: signals connected to
# nodes, the %UniqueName shorthand (% is also modulo and string formatting),
# and untyped variables that happen to hold a Node.

check_sim_boundary() {
	if [ ! -d "$SIM_DIR" ]; then
		fail "$SIM_DIR/ does not exist; the skeleton from DESIGN.md §2.5 is missing."
	fi

	# Patterns reach awk through the environment rather than -v, because -v
	# would interpret backslash escapes in them.
	local patterns
	patterns="$(printf '%s\n' "${FORBIDDEN[@]}")"

	# Only .gd files are scanned: sim/ is GDScript by rule, and the comment
	# stripping below understands GDScript syntax only.
	local hits
	hits="$(
		find "$SIM_DIR" -type f -name '*.gd' -print0 | sort -z |
			CHECK_PATTERNS="$patterns" xargs -0 -r awk -v sq="'" '
			BEGIN {
				count = split(ENVIRON["CHECK_PATTERNS"], entries, "\n")
				for (p = 1; p <= count; p++) {
					bar = index(entries[p], "|")
					label[p] = substr(entries[p], 1, bar - 1)
					regex[p] = substr(entries[p], bar + 1)
				}
			}

			# A new file must not inherit an unclosed string from the last one.
			FNR == 1 { quote = "" }

			{
				# Remove the # comment from this line so a why-comment such as
				# "stepped by world.gd, not _process" does not fail the check.
				# A # inside a string is not a comment, so string state is
				# tracked, including across lines for triple-quoted strings.
				code = ""
				n = length($0)
				i = 1
				while (i <= n) {
					c = substr($0, i, 1)
					if (quote != "") {
						if (c == "\\") {
							# Keep the escaped character so \" does not close the string.
							code = code substr($0, i, 2)
							i += 2
							continue
						}
						if (substr($0, i, length(quote)) == quote) {
							code = code quote
							i += length(quote)
							quote = ""
							continue
						}
						code = code c
						i++
						continue
					}
					if (c == "#") {
						break
					}
					if (c == "\"" || c == sq) {
						triple = substr($0, i, 3)
						if (triple == "\"\"\"" || triple == sq sq sq) {
							quote = triple
						} else {
							quote = c
						}
						code = code quote
						i += length(quote)
						continue
					}
					code = code c
					i++
				}
				# Single-quoted and double-quoted strings cannot span lines.
				# Resetting here stops one malformed line from hiding the rest
				# of the file from the check.
				if (quote == "\"" || quote == sq) {
					quote = ""
				}

				for (p = 1; p <= count; p++) {
					if (code ~ regex[p]) {
						printf "  %s:%d: forbidden %s%s%s: %s\n", FILENAME, FNR, sq, label[p], sq, $0
					}
				}
			}
		'
	)"

	if [ -n "$hits" ]; then
		echo "$hits" >&2
		fail "$SIM_DIR/ references presentation (DESIGN.md §2.1, CLAUDE.md hard rule 1)."
	fi
	echo "check.sh: sim/ boundary — ok"
}

# ---------------------------------------------------------------------------
# 2. Everything that is loaded is exported
# ---------------------------------------------------------------------------
#
# The export leaves some folders out of the app (exclude_filter). Whatever is
# loaded from there works in the editor and is missing on the phone, and then
# the script that loads it does not even compile.

# Tools that are run by hand, and never by the game.
readonly BY_HAND=("tools/draw_art.gd" "tools/colony_run.gd")

check_exported() {
	local filter
	filter="$(sed -n 's/^exclude_filter="\(.*\)"$/\1/p' export_presets.cfg | head -n 1)"
	local -a left_out
	IFS=',' read -r -a left_out <<<"$filter"

	local hits=""
	local line file path pattern tool
	while IFS= read -r line; do
		file="${line%%:*}"
		path="${line#*\"res://}"
		path="${path%\"}"
		for tool in "${BY_HAND[@]}"; do
			[ "$file" = "$tool" ] && continue 2
		done
		for pattern in "${left_out[@]}"; do
			pattern="${pattern#"${pattern%%[![:space:]]*}"}"
			# shellcheck disable=SC2254 # it is meant to be a pattern
			case "$path" in
				$pattern) hits+="  $file: res://$path is left out by $pattern"$'\n' ;;
			esac
		done
	done < <(grep -oE '"res://[^"%]+"' --include='*.gd' --include='*.tscn' --include='*.gdshader' -r "$SIM_DIR" game tools --exclude-dir=checks | sort -u)

	if [ -n "$hits" ]; then
		printf '%s' "$hits" >&2
		fail "the game loads something that the export leaves out of the app (export_presets.cfg, DESIGN.md §2.7)."
	fi
	echo "check.sh: everything that is loaded is exported — ok"
}

# ---------------------------------------------------------------------------
# 3. Headless GUT run
# ---------------------------------------------------------------------------

find_godot() {
	local godot="${GODOT:-}"
	if [ -z "$godot" ]; then
		godot="$(command -v godot || true)"
	fi
	if [ -z "$godot" ]; then
		fail "Godot not found. Set GODOT=/path/to/Godot_v${PINNED_GODOT_VERSION%.stable}-stable_linux.x86_64 or put \`godot\` on PATH."
	fi
	if [ ! -x "$godot" ]; then
		fail "GODOT=$godot is not an executable file."
	fi

	# A missing Godot or the wrong Godot must fail, never skip: a test run
	# that silently does not happen is the failure DESIGN.md §2.3 warns about.
	local version
	version="$("$godot" --headless --version 2>/dev/null | tail -n 1)"
	case "$version" in
		*.mono.* | *.mono)
			fail "$godot is the .NET build ($version). This project uses the standard build."
			;;
		"$PINNED_GODOT_VERSION" | "$PINNED_GODOT_VERSION".*) ;;
		*)
			fail "$godot is Godot $version; this project is pinned to $PINNED_GODOT_VERSION."
			;;
	esac
	echo "$godot"
}

# How many tests run at the same time: one on each core. CORES=1 tools/check.sh runs them one after the other.
cores() {
	echo "${CORES:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}"
}

# One file of tests, in a Godot of its own with a user folder of its own, so that none gets in the way of
# another. Prints one line, and leaves everything that Godot has said in a log. Returns whether all is well.
run_test_file() {
	local file="$1" name log began status passed asserts wrong
	name="$(basename "$file" .gd)"
	log="$CHECK_OUT/$name.log"
	began="$(date +%s)"
	mkdir -p "$CHECK_OUT/$name"
	status=0
	XDG_DATA_HOME="$CHECK_OUT/$name" "$CHECK_GODOT" --headless --path "$CHECK_ROOT" \
		-s res://addons/gut/gut_cmdln.gd -gconfig= -gtest="res://$file" -gexit >"$log.raw" 2>&1 || status=$?
	sed "s/$(printf '\033')\[[0-9;]*m//g" "$log.raw" >"$log"
	rm -f "$log.raw"
	echo "$(($(date +%s) - began)) $name" >"$CHECK_OUT/$name.time"
	passed="$(sed -n 's/^Passing Tests *\([0-9][0-9]*\).*/\1/p' "$log" | tail -n 1)"
	asserts="$(sed -n 's/^Asserts *\([0-9][0-9]*\).*/\1/p' "$log" | tail -n 1)"

	wrong=""
	[ "$status" -eq 0 ] || wrong="a test failed (GUT exited with status $status)"
	# GUT exits 0 when a test file fails to parse: it skips the file with a
	# warning and carries on. Scan the output so a broken test file cannot
	# pass the check by being ignored.
	#
	# If a test ever deliberately triggers a runtime script error and asserts
	# it with assert_engine_error, the SCRIPT ERROR marker will fail it and
	# needs revisiting. push_error prints "ERROR:", not "SCRIPT ERROR:", so
	# assert_push_error is unaffected.
	if grep -qE 'SCRIPT ERROR|Parse Error|does not extend GutTest' "$log"; then
		wrong="${wrong:+$wrong, }script errors, or a file that was skipped"
	elif [ -z "$wrong$passed" ]; then
		wrong="nothing was run"
	fi
	# Many tests hand in wrong numbers on purpose, and check that they are refused. GUT says of each of those errors that
	# it was expected. One that nobody expects is a fault, even if every test passes.
	local errors expected
	errors="$(grep -c '^ERROR:' "$log" || true)"
	expected="$(grep -c '^\[ExpectedError\]' "$log" || true)"
	if [ "$errors" -gt "$expected" ]; then
		wrong="${wrong:+$wrong, }$((errors - expected)) errors that no test expects"
	fi

	if [ -n "$wrong" ]; then
		echo "$wrong" >"$CHECK_OUT/$name.wrong"
		echo "  $name: WRONG, $wrong"
		return 0  # The others go on, and all of it is told at the end.
	fi
	echo "$passed ${asserts:-0}" >"$CHECK_OUT/$name.sum"
	echo "  $name: $passed passed, $(cut -d' ' -f1 "$CHECK_OUT/$name.time") s"
}

run_gut() {
	local godot
	godot="$(find_godot)"

	local out
	out="$(mktemp -d)"
	# shellcheck disable=SC2064 # expand $out now; it is local to this function
	trap "rm -rf '$out'" EXIT

	# .godot/ is not committed, so a fresh clone has no global class cache and
	# GUT's own classes (GutTest and friends) do not exist yet. Importing first
	# builds that cache and keeps it current when sim/ gains a new class_name.
	# It does not modify any tracked file. Output is only shown on failure;
	# it is progress bars otherwise.
	if ! "$godot" --headless --path "$ROOT" --import >"$out/import.log" 2>&1; then
		cat "$out/import.log" >&2
		fail "headless import failed."
	fi

	# The tests that took longest the last time come first, so that none of them is left over at the end when the
	# other cores have nothing more to do. How long each takes is remembered beside Godot's own cache.
	local times="$ROOT/.godot/check_times" files
	files="$(find "$TEST_DIR" -type f -name 'test_*.gd' | sort)"
	if [ -z "$files" ]; then
		echo "check.sh: GUT — ok, there are no tests"
		return
	fi
	local began
	began="$(date +%s)"
	echo "check.sh: $(echo "$files" | wc -l | tr -d ' ') files of tests, $(cores) at a time"
	export CHECK_OUT="$out" CHECK_GODOT="$godot" CHECK_ROOT="$ROOT"
	export -f run_test_file
	# shellcheck disable=SC2016 # it is for the shell that xargs starts
	echo "$files" |
		awk -v times="$times" '
			BEGIN { while ((getline line < times) > 0) { split(line, parts, " "); took[parts[2]] = parts[1] } }
			{ name = $0; sub(/^.*\//, "", name); sub(/[.]gd$/, "", name); print (name in took ? took[name] : 1000), $0 }' |
		sort -k1,1nr -k2 | cut -d' ' -f2- |
		xargs -P "$(cores)" -I{} bash -c 'run_test_file "$1"' _ {}

	cat "$out"/*.time >"$times" 2>/dev/null || true
	local wrong
	wrong="$(find "$out" -maxdepth 1 -name '*.wrong' | sort)"
	if [ -n "$wrong" ]; then
		local one name
		for one in $wrong; do
			name="$(basename "$one" .wrong)"
			echo "--- $name: $(cat "$one") ---" >&2
			# What went wrong, with the test that it was in, or all of it if that says nothing.
			grep -E '^\* test|\[Failed\]|at line|SCRIPT ERROR|Parse Error|does not extend|^ERROR:' "$out/$name.log" |
				grep -B 1 -A 1 -E 'Failed|SCRIPT ERROR|Parse Error|does not extend|^ERROR:' >&2 || cat "$out/$name.log" >&2
		done
		fail "$(echo "$wrong" | wc -l | tr -d ' ') files of tests have something wrong with them (see above)."
	fi
	local sums
	sums="$(cat "$out"/*.sum | awk '{ passed += $1; asserts += $2 } END { print passed " tests passed, " asserts " asserts" }')"
	echo "check.sh: GUT — ok, $sums, in $(($(date +%s) - began)) s"
}

check_sim_boundary
check_exported
run_gut
echo "check.sh: all checks passed"
