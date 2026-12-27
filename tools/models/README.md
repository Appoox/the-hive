# Models for the new look

Later the game may look like this, from v0.12 on (`DESIGN.md` §15.11). These are the two samples that were made to
see what is possible, on 26 December 2026. They are Python for Blender, which runs without a window. The game uses none of
it yet, and Godot does not see this folder (`.gdignore`).

| File | What is in it |
|---|---|
| `parts.py` | An ant with jaws, joints and hairs, a broken stone, a sunflower, berries, and what they are made of |
| `outside.py` | A place outside: an ant with a berry, grass, the hill with its hole, a sunflower, a stone |
| `nest.py` | A nest from the side: a store, the brood, the queen, clay on a wall, resin |

To make the pictures anew, in a folder outside the repository:

```sh
python3 -m venv env && env/bin/pip install bpy==5.3.1 numpy
env/bin/python /path/to/the-hive/tools/models/outside.py outside.png 2 72 above
env/bin/python /path/to/the-hive/tools/models/nest.py nest.png 2 64
```

`2` is the size, 1 being 1188 × 540, and the next number says how fine it is. For a quick look `0.75 20` is enough:
that takes about a minute and a half, and the large ones a few minutes.
