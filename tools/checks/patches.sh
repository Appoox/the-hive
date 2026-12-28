#!/bin/bash
# The patch files of a handover, each tried on a copy: patches.sh <folder> <version> <commit that the last patch ended with> [commit of ours that GitHub's master is equal to]
#   patches.sh /tmp/deliver 0.11.6 1889f1a          one file, for whoever has the last patch
#   patches.sh /tmp/deliver 0.11.6 1889f1a 21808b1  and a second one with everything that GitHub's master lacks, for whoever has not applied the last ones
# Run `git fetch origin` before, and look at `git log origin/master`: the user applies patches with `git am`, so the commits there have other names than here, and only the content can be compared.
source "$(dirname "$0")/env.sh"; to="$(realpath -m "$1")"; version=$2; last=$3; same=${4:-}; cd "$PROJECT"; mkdir -p "$to"; try="$KIT/out/try"; wrong=0
git diff --quiet "${same:-$last}" origin/master && echo "GitHub's master is equal to ${same:-$last}" || { echo "GitHub's master is NOT equal to ${same:-$last}: find the commit that it is equal to"; wrong=1; }
rm -rf "$try"; git clone -q "$PROJECT" "$try"; git -C "$try" config user.name T; git -C "$try" config user.email t@example.com; git -C "$try" checkout -q -f --detach
git -C "$try" fetch -q "$PROJECT" "+refs/remotes/origin/master:refs/heads/theirs" "+$(git rev-parse HEAD):refs/heads/new" "+$(git rev-parse "$last"):refs/heads/last"
make() { # <file> <from> <where it is tried>
  git format-patch --stdout "$2"..HEAD > "$to/$1"; echo "$1: $(grep -c '^From [0-9a-f]\{40\}' "$to/$1") commits"
  for way in "" "-3"; do git -C "$try" checkout -q -f --detach "$3"; git -C "$try" clean -qfd; git -C "$try" am -q $way "$to/$1" > /dev/null 2>&1 || { echo "  git am $way FAILED on $3"; git -C "$try" am --abort 2> /dev/null; wrong=1; continue; }
    lines=$(git -C "$try" diff new | wc -l); echo "  git am $way on $3: $lines lines differ from what was built"; [ "$lines" = 0 ] || wrong=1; done; }
of() { git show "$1:export_presets.cfg" | sed -n 's/^version\/name="\(.*\)"$/\1/p' | head -n 1; }   # which version a commit is
make "v$version-after-$(of "$last").patch" "$last" last; [ -n "$same" ] && make "v$version-everything-since-$(of "$same").patch" "$same" theirs
echo "files that were deleted or renamed: $(git diff --name-status "$last"..HEAD | grep -vc '^[AM]')"; git diff "$last"..HEAD -- export_presets.cfg project.godot | grep '^[+-][^+-]'; rm -rf "$try"; exit $wrong
