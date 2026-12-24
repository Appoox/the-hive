# The Hive

A game about an ant colony, in which the player inhabits a single worker ant.
Android, landscape, developed desktop-first on Linux.

Read `DESIGN.md` for the specification, `NOT_IN_V1.md` for what is deferred,
and `CLAUDE.md` for the working agreement.

## Pinned environment

| | |
|---|---|
| Engine | **Godot 4.7.2.stable**, standard build (not .NET) |
| Language | GDScript only |
| Renderer | Compatibility, on desktop and the mobile override |
| Tests | GUT 9.7.1, vendored in `addons/gut/` |
| Test device | OnePlus 12, landscape, Godot one-click deploy |

Do not upgrade Godot mid-milestone. `tools/check.sh` refuses any other version.

## Local check

`tools/check.sh` runs before every commit. It fails if:

- anything under `sim/` references presentation: `Node`, `get_node`, `$`,
  `_process`, `_physics_process`, `res://game`, `PackedScene`, `SceneTree`,
  `get_tree` or `.tscn` (`#` comments are ignored); or
- the headless GUT run over `sim_tests/` fails or reports a script error.

It needs the Godot 4.7.2 binary, through `$GODOT` or as `godot` on `PATH`:

```sh
export GODOT=/path/to/Godot_v4.7.2-stable_linux.x86_64
tools/check.sh
```

Turn on the pre-commit hook once per clone:

```sh
git config core.hooksPath tools/git-hooks
```

The check starts a headless Godot import before running the tests, which
rebuilds caches under `.godot/` but changes no tracked file. A cold run takes
about ten seconds. Hosted CI is deferred; the same script will move onto a
runner unchanged.

## Watching a colony

Run the project (F5), or deploy it to the phone, and tap **Colony** in the top
left corner. The nest then shows a whole colony living in it by itself, from its
first minute. It takes 40 minutes to grow up; at 60x that is 40 seconds. **Tune**
has sliders for the colony's numbers, and **One ant** goes back to the game, which
starts afresh too.

The panel in the corner says how the colony is doing, how long the machine takes
for a tick, and how many frames it draws a second. Ants that are outside are only
counted, because the surface is not built yet. Soldiers all stand where they were
born, on one spot, so they look like one ant.

## Playing colonies headless

`tools/colony_run.gd` plays many colonies at once, much faster than real time,
and prints how they went: ants, larvae, food and deaths over time, and which
colonies died out. By default it plays 12 colonies for an hour each, which takes
about a minute on four cores:

```sh
"$GODOT" --headless --path . -s res://tools/colony_run.gd
```

After `--` it takes other numbers for that run only, for anything in
`data/tuning.json`, along with how many colonies to play, for how many minutes,
and from which minute on no food grows back outside:

```sh
"$GODOT" --headless --path . -s res://tools/colony_run.gd -- colonies=8 minutes=120 famine=60 colony.egg_interval=40
```

After pulling changes, run `tools/check.sh` or open the editor once first:
Godot finds new classes only then.

## After deleting or renaming a scene or script

Delete `.godot/` and `android/build/` before the next Android export. A stale
UID cache produces an Android build that runs but draws nothing, with no
error beyond `Unrecognized UID` in the remote debugger.

## License

TBD
