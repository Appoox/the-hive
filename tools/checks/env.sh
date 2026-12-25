# Sourced by the others. GODOT is the Godot 4.8 program, PROJECT the repository: this one,
# unless another copy of it is to be tried.
KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export KIT
export PROJECT="${PROJECT:-$(cd "$KIT/../.." && pwd)}"
[ -x "${GODOT:-}" ] || { echo "Set GODOT to the Godot 4.8 program first." >&2; exit 1; }
own() { mkdir -p "$KIT/out/ud/$1"; echo "$KIT/out/ud/$1"; }   # each run its own user folder
