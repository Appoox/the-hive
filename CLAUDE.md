# The Hive — Working Agreement

Read `DESIGN.md` before any task. Read `NOT_IN_V1.md` before adding anything.

---

## Decision protocol

Assume nothing. Ask me and explain. I will decide.

Batch questions at natural checkpoints rather than interrupting mid-task.
State the options and your recommendation for each. Implement nothing until
told which option.

---

## Environment — fixed, do not change

- **Godot 4.8.stable**, standard build (not .NET). Do not suggest upgrading
  mid-milestone.
- **GDScript only.** No C#, no GDExtension in v1.
- **Renderer: Compatibility**, on both the desktop and the mobile override.
- **Test device: OnePlus 12**, landscape, deployed via Godot's one-click deploy.
- Project settings in `DESIGN.md` §2.6 are already set. Do not change them
  without asking.

---

## Hard architectural rules

1. **Nothing under `sim/` may reference a Godot `Node`,** a scene, `get_node`,
   `$`, `_process`, `_physics_process`, a signal connected to a node, or
   anything under `game/`. `sim/` may use `RefCounted`, arrays, dictionaries,
   `Vector2`, `Vector2i`, and other `sim/` classes. Nothing else.

2. **Communication is one-directional.** When `sim/` needs to report something,
   it appends a `SimEvent` to the event list. `game/` drains that list each
   frame. The simulation never calls into presentation, never emits to it, and
   never holds a reference to it.

3. **The simulation is deterministic.** One seeded RNG, owned by `sim/rng.gd`.
   Never global `randi()` or `randf()`. Never RNG in `game/` that can affect
   sim state. Fixed 20 Hz timestep. Iterate arrays, never dictionaries,
   wherever order affects outcome.

4. **The simulation knows nothing about pixels.** All sim positions are in tile
   units where a tile is 1.0 x 1.0. The tile-to-pixel mapping lives in `game/`.

5. **Every value affecting feel or balance lives in `data/tuning.json`** or an
   `@export`. No magic numbers in logic. If you need a new tunable, add it to
   the JSON and the debug overlay in the same change.

6. **Ants are data in a fixed-size array,** moved kinematically over the tile
   grid. No `CharacterBody2D`, no `RigidBody2D`, no physics bodies of any kind.

7. **All neighbour queries go through `sim/spatial_index.gd`.** No caller may
   know which implementation is behind it.

---

## Godot file rules

Scene and resource files are the fragile part of this project. These rules
exist because each of them has already caused a real failure.

1. **Keep `.tscn` files nearly empty.** One root node per scene, with a script
   attached. Every other node is created in code in `_ready()`. Scenes are
   mounting points, not content. Do not hand-write node trees into `.tscn`
   files.

2. **Never hand-edit `.tscn`, `.tres`, or `project.godot`** without asking
   first. The Godot editor may be open, and it rewrites files it has loaded —
   your changes can be silently overwritten, or can corrupt its state.

3. **Commit `.uid` files.** Never delete one on its own. They are how resource
   references survive file moves.

4. **Reference scenes and resources by `res://` path, not `uid://`,** in
   `project.godot` and anywhere else you write a reference by hand.

5. **After deleting or renaming any scene or script, say so explicitly,** so I
   can clear `.godot/` before the next Android export. A stale UID cache
   produces an Android build that runs but draws nothing, with no error beyond
   `Unrecognized UID` in the remote debugger.

6. **Leave `main.gd` and `main.tscn` alone.** They are the deploy sanity check
   — an orange square that follows touch. They are replaced during §15 items
   9–11, not before, and only when I say so.

---

## Vocabulary — use these exact terms

Colony, Chamber, Tunnel, Brood, Larva, Forager, Soldier, Queen, Trail, Scent,
Forage, Alarm, Surface, Nest, Worm, Granary, Nursery, Spoil, Entrance.

**Never:** Unit, Entity, Player, Enemy, Building, Resource, Mob, NPC, Agent,
Character, Actor, Item.

Naming is load-bearing here. Generic names pull generated code toward generic
RTS assumptions — health bars, damage numbers, selection boxes. Domain names
keep it in this game.

---

## Code style

- Comment every non-obvious block. Explain **why**, not what.
- Never delete an existing comment.
- Prefer explicit over clever. This codebase is read far more than written.
- Tests live in `sim_tests/` and target `sim/` only. Never test presentation.
  The one exception is `tools/checks/`: checks by touch and measurements that
  you run by hand (see its README). They are no part of `tools/check.sh`.
- Small commits. "It felt better two commits ago" is a real and frequent
  sentence in game development.

---

## Branches

- The default branch is **`master`**, not `main`. `master` is always runnable.
- Prototypes go on `spike/<question>` branches, named after the question rather
  than the feature — `spike/does-crawling-feel-good`, not `spike/movement-v2`.
- Never merge a spike wholesale. Cherry-pick the answer or delete the branch.
  The point of a spike is that its code is disposable.
- Tag milestones: `v0.1-crawl`, `v0.2-colony`, and so on.
- `v0.0-pipeline` is the known-good deploy baseline. If an Android build
  breaks, check that tag out first to separate code problems from toolchain
  problems.

---

## Delivering changes

- **Never push.** Not to any branch or remote, and not a branch deletion
  either. I push.
- Commit locally, in small commits as usual.
- Hand the changes over as a **downloadable patch file in chat**, made with
  `git format-patch <base>..HEAD --stdout > <name>.patch` so I can apply the
  commits with `git am`. Say what base it applies on.

---

## Scope

Consult `NOT_IN_V1.md` before adding anything. If a request would build
something on that list, say so instead of building it.

Design is mostly subtraction. I am the one who says no; you will not
volunteer it. So when a request implies scope beyond the current milestone,
name the implication before starting.

---

## Current milestone

**v0.5** — The worm: it finds the nest by your trails, and there are larvae to
lose, alarm to raise, soldiers that fight and tunnels to close. With it wind,
and ants that really step.

The question this rung answers: *does the worm make it a real bet how far out
you go?*

Anything that does not serve answering that question is out of scope for now.

**Progress against `DESIGN.md` §15.4:**

- [x] Item 1 — the brood, and the button that takes up and puts down (`sim/brood.gd`, `sim/handling.gd`, `DESIGN.md` §8.2, §6.4)
- [x] Item 2 — alarm, and the share of soldiers that follows from it (`sim/alarm.gd`, `DESIGN.md` §5.2, §7.2)
- [x] Item 3 — the worm, soldiers that fight it, workers that bring the larvae to safety (`sim/raids.gd`, `sim/worm.gd`, `sim/defence.gd`, `DESIGN.md` §9, §7.2)
- [x] Item 4 — closing a tunnel (`sim/closing.gd`, `DESIGN.md` §4.6)
- [x] Item 5 — seeing it, and the buttons (`game/worm_renderer.gd`, `game/hud/`, `DESIGN.md` §11.1). The Colony panel has a button that sends a worm at once
- [x] Item 6 — wind that carries the smell of food (`sim/surface_sim.gd`, `DESIGN.md` §6.3)
- [x] Item 7 — the animations (`game/ant_shape.gd`, `game/queen_renderer.gd`, `DESIGN.md` §11.3), and digging by strokes of the thumb as a switch in Tune, to be tried out (§11.1)
- [x] Item 8 — the numbers: the second worm costs a colony of 11 ants 2.0 larvae if you are far out, 0.6 if you come home and raise the alarm, and 0.1 if you close the shaft as well. After 40 minutes a colony with a player has about 40 ants, and 60 without worms; left alone two of four died. For that a raid had to last longer (`DESIGN.md` §15.4)
- [x] Item 9 — played. The worm makes you think about how far out you go: "yes". What was said after playing is the second round, below

**Second round** (`DESIGN.md` §15.4, "What the first playing changed"):

- [x] Item 10 — digging by strokes only, any worm can kill the queen, a smaller alarm button
- [x] Item 11 — a queen who walks (`sim/queen.gd`, `DESIGN.md` §7.2)
- [x] Item 12 — the worm's scent: carried by the wind, left on the ground, and shied away from by soldiers (`DESIGN.md` §9)
- [x] Item 13 — seeing the worm eat, and crawl like a real snake (`game/worm_renderer.gd`, `game/worm_head.gd`, `DESIGN.md` §11.3)
- [x] Item 14 — the numbers again: the second worm costs a colony of 11 ants 2.1 larvae if you are far out, and 0.3 if you come home and raise the alarm. With a player it has about 36 ants after 40 minutes. Left alone three of four die after 12 minutes, because any worm can kill the queen now (`DESIGN.md` §15.4)
- [ ] Item 15 — play it on the phone

### v0.6 — begun

The build for your friend: a nest of its own for every game, and how a game
begins, ends and is kept. Begun while the second round of v0.5 was still to be
played (`DESIGN.md` §15.5):

- [x] Item 1 — a colony that is kept when you leave the app (`sim/world_state.gd`, `game/colony_file.gd`)
- [x] Item 2 — the start picture, and a new colony with a large or a small nest (`game/start/`)
- [x] Item 3 — a colony that lives on without its queen (`DESIGN.md` §8.5), and how its end is shown (`sim/chronicle.gd`, `game/end/`)
- [x] Item 4 — hands that show the strokes (`game/hud/hands.gd`)
- [x] Item 5 — a nest of its own for every game (`sim/nest_plan.gd`, `DESIGN.md` §4.7)
- [x] Item 6 — the icon and the splash screen (`art/`, drawn by `tools/draw_art.gd`)
- [x] Item 7 — ready for your friend: Tune and Colony hidden until the numbers at the top have been held for three seconds, and an ID of its own for the app
- [ ] Item 8 — play it, and then your friend

### v0.7 — begun

Further digging. Its question: *does it matter where you dig?* (`DESIGN.md` §15.6)

- [x] Item 1 — loose dirt that blocks the way and can be carried, and wide tunnels that can be closed (`sim/hauling.gd`, `sim/outline_graph.gd`, `sim/closing.gd`, `DESIGN.md` §4.3, §4.6)
- [x] Item 2 — larvae in a deeper chamber, a nursery that holds more the wider it is, workers that go on where you began, stores that you found (`sim/brood.gd`, `sim/digging.gd`, `sim/handling.gd`, `DESIGN.md` §4.4, §8.1, §8.2), and climbing over stones and twigs (§10.1)
- [ ] Item 3 — play it

### v0.8 — begun

From the list for v2, by the user's word on 25 December 2026 (`DESIGN.md` §15.7):

- [x] Item 1 — worms that dig, through the ground and through closed tunnels (`sim/raids.gd`, `DESIGN.md` §9), the dead as food (`sim/remains.gd`, §7.5), an ant that fetches you (`sim/messenger.gd`, §7.6)
- [x] Item 2 — eggs, nurses and pupae (`sim/nursing.gd`, `DESIGN.md` §8.2), and ants that grow old (§7.7)
- [x] Item 3 — day and night (`sim/daytime.gd`, `DESIGN.md` §10.4), your ant as a soldier (§7.4), seeds in the ground (§4.7), thief ants (`sim/thieves.gd`, §9.1)
- [x] Item 4 — young queens with wings, and a second nest that one of them founds (`sim/swarming.gd`, `sim/kin.gd`, `DESIGN.md` §8.7)

**Second round** (`DESIGN.md` §15.7):

- [x] Item 5 — crumbs that are laid on the heap and taken from it, instead of just being there (`game/colony_renderer.gd`)
- [x] Item 6 — food that is really eaten: at the heap, from mouth to mouth and outside, by your ant too (`sim/eating.gd`, `DESIGN.md` §8.6)
- [x] Item 7 — a queen that workers feed, who lays for what she eats and can starve (`sim/nursing.gd`, `DESIGN.md` §8.3)
- [x] Item 8 — the alarm button a thumb's width away from the other one
- [x] Item 9 — played. What was said is the third round, below

**Third round** (`DESIGN.md` §15.7):

- [x] Item 10 — stones and twigs with a height, that ants are seen to climb (`game/surface_view/footing.gd`, `DESIGN.md` §10.1, §11.3)
- [x] Item 11 — a worm that gets hungry: it comes back thinner and weaker, and starves (`sim/raids.gd`, `sim/worm.gd`, `DESIGN.md` §9)
- [x] Item 12 — loose dirt that workers really clear away, and larger loads for everybody (`sim/hauling.gd`, `DESIGN.md` §4.3)
- [x] Item 13 — more soldiers from the beginning, and a button of its own to go on as one (`game/hud/caste_button.gd`, `DESIGN.md` §7.4)
- [x] Item 14 — a worm that digs like a real burrowing snake, by thrusts of its head, and earth that cracks and falls around it (`game/moving_earth.gd`, `DESIGN.md` §11.3)
- [x] Item 15 — dirt that is dropped outside lies there, brown and with a height, and makes craters around the entrances (`sim/earth_field.gd`, `DESIGN.md` §4.3)
- [ ] Item 16 — play it

### v0.9 — begun

Three kinds of food, by the user's word on 25 December 2026. Its question: *does it matter what you look for?* (`DESIGN.md` §15.8)

- [x] Item 1 — seeds, sweet drops and insects: ants drink and pass it on from mouth to mouth, larvae grow on meat only, and several ants drag an insect home, you too (`sim/foods.gd`, `sim/insect.gd`, `DESIGN.md` §8.8)
- [x] Item 2 — seeing it: insects, drops and full bellies, a smell in its own colour for each, a second number at the top, signs for the button, and a hand that shows how to drag (`game/finds_renderer.gd`, `game/hud/`, `DESIGN.md` §11)
- [x] Item 3 — the numbers: with a player 38 ants after 30 minutes, where it had 35 with crumbs only, and 28 left alone, where it had 24. Over an hour 55 and 28 (`DESIGN.md` §15.8)
- [ ] Item 4 — play it

### v0.10 — begun

A year outside, by the user's word on 26 December 2026. Its question: *does it matter when you do something?* (`DESIGN.md` §15.9)

- [x] Item 1 — crumbs of six kinds instead of yellow balls, and fresh food that goes bad (`sim/crumb.gd`, `game/food_pictures.gd`, `DESIGN.md` §8.1, §11.3)
- [x] Item 2 — a view that tips over between nest and surface, instead of going dark (`game/nest_view/tipping.gd`, `DESIGN.md` §10.2)
- [x] Item 3 — rain that washes trails away, softens the soil, and runs into entrances without a wall of earth (`sim/weather.gd`, `sim/water.gd`, `DESIGN.md` §10.5)
- [x] Item 4 — seasons: a year of four days, and a winter in which nobody goes out (`sim/seasons.gd`, `DESIGN.md` §10.6)
- [x] Item 5 — ground that changes for good: rain that wears hills down, grass that holds them, puddles, leaves and sticks that ants clear off their paths, you too, and twigs that rot (`sim/earth_field.gd`, `sim/litter.gd`, `DESIGN.md` §10.7)
- [x] Item 6 — winter: frost that comes from above and through open shafts, larvae that freeze, stiff ants that can be carried home, and seeds under the snow (`sim/frost.gd`, `sim/wintering.gd`, `sim/snow.gd`, `DESIGN.md` §10.6)
- [x] Item 7 — husks, bad food, sprouts and the dead, and a heap outside for them (`sim/waste.gd`, `DESIGN.md` §8.9)
- [x] Item 8 — big worms that dig in where the earth is loose, and straight out again, and holes that fall in (`sim/raids.gd`, `DESIGN.md` §9)
- [x] Item 9 — plants of twelve species that grow from lost seeds and on the waste heap, and carry seeds in autumn, flowers that draw insects, and ground that is richer in some places (`sim/plants.gd`, `sim/soil.gd`, `game/plant_shape.gd`, `DESIGN.md` §10.8)
- [x] Item 10 — an oak and a pine at opposite edges of the map, with roots that ants climb over, acorns, mushrooms, leaves and twigs that fall there, and shade (`sim/trunk.gd`, `game/surface_view/trunk_renderer.gd`, `DESIGN.md` §10.9)
- [x] Item 11 — what ants build with: small stones on the hill, which workers lay and which keep rain and worms off, clay from deep ground that they and you press into walls, and resin from wounds of the pine that keeps fresh food good (`sim/paving.gd`, `sim/clay.gd`, `sim/resin.gd`, `DESIGN.md` §4.9)
- [x] Item 12 — climbing plants, all twelve of them, seen from the side: up the stem, along the leaves and below them, for ripe seeds that you and workers carry down or let fall (`sim/climbing.gd`, `sim/limbs.gd`, `game/nest_view/leaning.gd`, `DESIGN.md` §10.10). With it, by what was said while playing: ants that let go of a ceiling and fall (`DESIGN.md` §6.1), and sweet food that others come for (`sim/sharing.gd`, §8.8)
- [x] Item 13 — cutting plants as real ants do: an arc of the thumb takes a half-moon out of a leaf, strokes gnaw through a stem until the plant falls over, with a buzz and sweet sap (`sim/cutting.gd`, `game/cut_shapes.gd`, `game/buzz.gd`, `DESIGN.md` §10.11)
- [x] Item 14 — nectar on leaves and stems (`sim/nectar.gd`, `DESIGN.md` §10.12), and aphids: herds that workers tap for sweet drops and guard, ladybirds and larvae that eat them, one that you carry to another plant, eggs that are kept in the nest over the winter, and plants that suffer from them (`sim/aphids.gd`, `game/surface_view/herd_shape.gd`, §10.13)
- [x] Item 15 — a roof for the hill, of needles, fallen leaves and what is cut, which workers lay: it keeps rain and cold out, is covered at night, and warms the larvae right below, so that it can pay off to move the brood up there (`sim/roof.gd`, `game/surface_view/roof_renderer.gd`, `DESIGN.md` §4.10). With it, worms whose strength is up to chance (`sim/raids.gd`, §9)
- [x] Item 16 — a third way to begin, where you choose what is in the game, on a page of twelve signs (`sim/choice.gd`, `game/start/choice_page.gd`, `DESIGN.md` §15.9)
- [ ] Item 17 — play it

After part 12: worms whose limit goes by how many ants there are (`sim/raids.gd`, `DESIGN.md` §9).

### v0.11 — begun

The young queen's flight, and then a rival colony, by the user's word on 27 December 2026. The question of its first half: *is it worth the risk to found a nest yourself?* (`DESIGN.md` §15.10)

- [x] Item 1 — a young queen that you fly: she comes out after a rain, mates on the hill, and is steered by the thumb over land and stones, with a bird after her (`sim/swarming.gd`, `game/surface_view/bird_renderer.gd`, `DESIGN.md` §8.7)
- [x] Item 2 — founding a nest: strangers on the ground, a hole that you break open, a chamber by strokes, eggs and meals out of her own body, and the first worker (`sim/founding.gd`, `sim/kin.gd`)
- [ ] Item 3 — play it
- [x] Item 4 — a full rival colony, black like yours, that smells wrong (`DESIGN.md` §15.10). Its details were decided by cards on 28 December 2026: far out on your own land, from the beginning, as strong as chance has it. It is built in three parts, items 13 to 16

**After playing 0.10.13** (`DESIGN.md` §15.10, a table of all fourteen points), before the rivals:

- [x] Item 5 — faults: roofs and stones that were gone at the entrance, trails that stayed for a quarter of an hour (`sim/pheromone_field.gd`), frost that stayed far into spring (`sim/frost.gd`)
- [x] Item 6 — workers that dig nearly as fast as you, and tunnels of yours that are as level as theirs (`sim/movement.gd`, `DESIGN.md` §4.2)
- [x] Item 7 — eggs, larvae and pupae painted anew (`game/brood_pictures.gd`, `DESIGN.md` §11.3)
- [x] Item 8 — a small book in the pause, whose pages appear as one meets each thing, and a hand for each new thing (`game/book/`, `data/book.json`, `tools/draw_book.gd`, `DESIGN.md` §11.5)
- [x] Item 9 — chambers as in nature: three crumbs or three larvae of yours draw all the others, seeds like it near the top (`sim/hoarding.gd`, `sim/brood.gd`, `DESIGN.md` §8.1, §8.2), and a queen who follows the brood (`sim/queen.gd`, §7.2)
- [x] Item 10 — rain that ants run from (`sim/shower.gd`), and water that they swim in, with the brood as the bottom of a raft (`sim/swimming.gd`, `DESIGN.md` §10.5)
- [x] Item 11 — winter: a button with a moon that lets it pass when all is well, or says what is the matter (`sim/rest.gd`, `game/hud/moon_button.gd`), and ants that eat themselves fat in autumn (`sim/fat.gd`, `DESIGN.md` §10.6)
- [x] Item 12 — a young queen that you raise yourself, with five pieces of meat for one larva (`sim/rearing.gd`, `DESIGN.md` §8.7)

**The rivals** (`DESIGN.md` §9.2, §15.10), and what was said meanwhile:

- [x] Item 13 — the rivals' first part: a second colony on a land that is half as large again, that you see, smell from close by, meet outside and fight with, and that a sign on the choice page leaves out (`sim/rivals.gd`, `sim/brawl.gd`, `sim/land.gd`). And your ant alone in their nest, to steal larvae (`sim/visits.gd`, `game/nest_view/nest_layer.gd`)
- [x] Item 14 — walls of earth: a tunnel that is too wide is made narrower or filled up, and workers go on where you began (`sim/walling.gd`, `DESIGN.md` §4.6)
- [x] Item 15 — the rivals' second part: ants that you fetch at home and that walk behind you, into their nest too, and killing their queen with them (`sim/leading.gd`, `DESIGN.md` §9.2). Their hole that you fill with earth (`sim/plugging.gd`), a worm that visits both, and others who settle there in the next summer (`sim/rivals.gd`)
- [x] Item 16 — the rivals' third part: their scout and their raids on you, by what she sees, by the right moment and by what they lack, one who fills your hole with earth (`sim/raiding.gd`), an ant that has seen them and fetches you (`sim/messenger.gd`), and a border that moves, seen with the scent button (`sim/border.gd`, `DESIGN.md` §9.2)
- [x] Item 17 — played, on 29 December 2026. The neighbour makes the game more interesting: "yes". What was said besides is below

**After playing 0.11.5** (`DESIGN.md` §15.10):

- [x] Item 18 — a patrol: by day two of your ants walk as far as the hill of the rivals and tell you when those gather for a raid, about a minute ahead (`sim/patrol.gd`, `DESIGN.md` §9.2)
- [x] Item 19 — the ant that fetches you drums, so that the phone buzzes, and an arrow beside your ant points to the danger until you are there or it is over (`sim/messenger.gd`, `game/ant_renderer.gd`, `game/buzz.gd`, `DESIGN.md` §7.6)
- [x] Item 20 — how Tune and Colony come up on the phone: by holding the numbers, as before. "It works", on 30 December 2026 (`DESIGN.md` §12)
- [x] Item 21 — a tunnel that a worm has dug stays closed when you close it, and its hole falls in (`sim/closing.gd`, `DESIGN.md` §4.6). With it, a hole of a worm that no longer blocks your own shaft when it falls in after some rains (`sim/nest_sim.gd`, §9)
- [ ] Item 22 — play it

### v0.13 — begun

A fungus, and a choice of ants, by the user's word on 29 December 2026. Its question: *does it matter which ants you play?* Decided by cards on 31 December 2026, "All in one patch" (`DESIGN.md` §15.12)

- [x] Item 1 — soldiers as in nature: the more there are the fewer are born, and when workers are scarce they do the work (`sim/colony.gd`, `DESIGN.md` §7.2)
- [x] Item 2 — a garden: fungus that grows on chewed leaves and is as good as meat, mould that eats it, and a bit that always stays (`sim/garden.gd`, `game/garden_renderer.gd`, `DESIGN.md` §8.10)
- [x] Item 3 — workers that cut leaves for it, begin where you began, and drink the sap (`sim/harvest.gd`, `DESIGN.md` §8.11)
- [x] Item 4 — your part in the garden: strokes that pull out mould, rubbing that chews leaves, the button for a piece of it, and three pieces that begin another garden (`sim/handling.gd`, `game/input/thumb_input.gd`)
- [x] Item 5 — three kinds of ants: some who do both, harvesters, and leaf-cutters in rust brown with spines, in three sizes with work of their own (`sim/choice.gd`, `game/ant_shape.gd`)
- [x] Item 6 — a game that begins with a queen alone in the air, and the next one at once if she dies (`sim/kin.gd`, `sim/founding.gd`)
- [x] Item 7 — start pictures, one step after the other: the ants, then the nest (`game/start/`), and ten pages more in the small book (`data/book.json`)
- [x] Item 8 — old faults that the long games have shown: loose dirt that shut larvae off for minutes, ants that starved in a long alarm or with dirt in their jaws, and a worm that clay held up for too long (`sim/brood.gd`, `sim/hauling.gd`, `sim/eating.gd`, `sim/clay.gd`, `DESIGN.md` §4.3, §4.9, §8.6)
- [x] Item 9 — played, on 31 December 2026. What was said is v0.14, below

### v0.14 — begun

One beginning without a break, and several nests on your land, by the user's word on 31 December 2026 after playing 0.13.1. Its question: *is it one game from the first flight to the third nest?* "All in one patch" (`DESIGN.md` §15.13, with a table of everything that was said)

- [x] Item 1 — faults: water that really runs (`sim/water.gd`, `DESIGN.md` §10.5), three pieces of meat that choose another place for the larder (`sim/hoarding.gd`, §8.8), the dead and crumbs that fall down from walls, and earth that does not hang in the air (`sim/nest_sim.gd`, `sim/terrain.gd`, §4.3, §7.5)
- [x] Item 2 — speed: leaner GDScript (`sim/distance_field.gd`, `sim/pheromone_field.gd` and others), and a script that builds the faster app for playing (`tools/apk.sh`)
- [x] Item 3 — a queen who founds a nest and stays the queen of it: her dirt as in nature, three loads that close the shaft, about ten first workers on what her own body gives, and nothing that changes or appears when the first of them hatches (`sim/founding.gd`, `DESIGN.md` §8.7). Only ants that live there attack her
- [x] Item 4 — you as the queen, whenever you like: you lead her through the nest and lay eggs where you want the brood to be (`sim/queen.gd`, `sim/handling.gd`, `DESIGN.md` §7.4, §8.7)
- [x] Item 5 — several nests of one colony on your land, as many as fit: founded by a young queen, or on foot with three larvae. Ants carry food, brood and themselves to where they are missing, and golden arrows point there (`sim/kin.gd`, `sim/commuting.gd`, `DESIGN.md` §8.12). A nest that you cannot see takes half as many steps
- [x] Item 6 — the local check runs all tests on every core (`tools/check.sh`, `DESIGN.md` §13)
- [x] Item 7 — old faults that a player who does anything at all has found (`tools/checks/measure/anything_nests.gd`, `TESTS.md`): loose dirt that was forgotten each time the app was opened again, going on as one of the rivals' ants, and a dozen smaller ones
- [ ] Item 8 — play it. Begun on 1 January 2027, and what was said so far is item 9
- [x] Item 9 — the young queen after playing 0.14.2: the same looks outside and in the nest (`game/ant_shape.gd`), dirt that she can always take up again, and being shut in however the shaft was closed (`sim/founding.gd`, `DESIGN.md` §8.7). And she lives on her own body herself, so time alone uses her up before she has workers ("Yes", 1 January 2027)

After that comes **the same game with its simulation in C++, written by hand, as a second app** beside this one ("do 6 as the seperate version of the game", 31 December 2026, `DESIGN.md` §15.14). "GDScript only" goes on holding for this version of the game.

v0.12, a new look, is for later, and only after asking again (§15.11). Several rival colonies on one land are for later too (§17).

Which real ant each behaviour comes from is in `REAL_ANTS.md`. Whoever adds one adds a line there.

What is drawn, by what, and how to replace it, is in `ART.md`. Whoever draws something new adds a line there.

What has been tested, how it came out and what the tests have found is in `TESTS.md`, with screenshots in `docs/tests/`. Asked for on 28 December 2026. Every patch brings it up to date: its last chapter says how.

What is left to do, how a new chat begins and what Claude decided alone is in `NEXT.md`. Asked for on 28 December 2026. Every patch brings it up to date.

### v0.4 — done

One game: digging that pays off on the surface, food that makes the nest grow,
and workers that dig and carry the dirt out. Its question was *is this one game
or two?* The answer: "one game".

**Progress against `DESIGN.md` §15.3:**

- [x] Item 1 — entrances you dig yourself (`sim/entrance.gd`, `DESIGN.md` §10.3)
- [x] Item 2 — spoil that workers carry out, and heaps that grow around the entrances (`sim/hauling.gd`, `DESIGN.md` §4.3)
- [x] Item 3 — room for every ant, a queen who waits, and workers that dig (`sim/digging.gd`, `DESIGN.md` §4.4, §8.3). The nest starts with three chambers and grows
- [x] Item 4 — a surface worth crossing: stones, twigs, and bigger finds further out (`sim/obstacle.gd`, `DESIGN.md` §10.1, §8.1). With them, ants that keep to a trail round a sharp bend (§6.3)
- [x] Item 5 — numbers and pause on the screen (`game/hud/`, `DESIGN.md` §11.1, §11.2)
- [x] Item 6 — the numbers: with a player who scouts and digs about 48 ants after 30 minutes and 78 after an hour; one who does not dig has 34 and 58, and a colony left alone 27 and 49 (`DESIGN.md` §15.3). An entrance you dig does not bring in more food: what would change that is left for v2 (`DESIGN.md` §17). Ways through the nest no longer stop the game when something is dug (`sim/outline_graph.gd`)
- [x] Item 7 — played, together with v0.5

### v0.3 — done

Trails: a colony that finds its food by scent on a surface of its own, with your
ant as one of its workers. Its question was *is indirect control satisfying or
frustrating?* The answer: "The animations need more work, but for this stage,
everything looks good." The animations are on v0.5's list.

**Progress against `DESIGN.md` §15.2:**

- [x] Item 1 — the hand-made nest like a real one, open at the top (`DESIGN.md` §4.8)
- [x] Item 2 — the surface: open ground, food, ants searching it, the entrance (`sim/surface_sim.gd`, `sim/foraging.gd`; `sim/outside.gd` is gone)
- [x] Item 3 — `sim/pheromone_field.gd`: forage scent in both scenes
- [x] Item 4 — scouts and followers (`DESIGN.md` §6.3, §7.3), and food that ants can smell from 4 tiles away
- [x] Item 5 — the surface, its ants and the scent drawn, and a button that shows scent plainly; the smell of food as golden strands
- [x] Item 6 — your ant a worker of the colony, in both scenes (`DESIGN.md` §7.4, §10.2), with a notch beside its outline that points home
- [x] Item 7 — the numbers: one crumb you bring home sends 3 of 5 idle workers out along your trail within a minute. With a player who scouts, about 57 ants after 30 minutes and 75 after an hour; left alone, 32 and 60 (`DESIGN.md` §15.2). For that the queen counts on only 70% of what comes in
- [x] Item 8 — played. The answer to this rung's question: "The animations need more work, but for this stage, everything looks good."

### v0.2 — done

A whole colony living in the hand-made nest, headless: food, larvae, hunger, and
a tool that plays many colonies at once. Its question was *is there an economy
here, or does it always spiral?* There is one, and it does not spiral
(`DESIGN.md` §15.1).

**Progress against `DESIGN.md` §15.1:**

- [x] Item 1 — `sim/surface.gd` keeps the outline until digging changes it
- [x] Item 2 — `sim/distance_field.gd`, and ants that follow it (`Movement.follow`)
- [x] Item 3 — `sim/outside.gd`: workers really crawl the nest part of a trip, and are only gone for the rest
- [x] Item 4 — `sim/colony.gd`: the food pool, shared evenly; each ant lasts its own time without food
- [x] Item 5 — `World.colony_from_dict`, and the three tests of §13 it makes possible
- [x] Item 6 — `tools/colony_run.gd` (README: "Playing colonies headless")
- [x] Item 7 — the numbers: about 80 ants after 40 minutes, dead about 25 minutes after food stops. For that the queen now lays by the food that comes in (`DESIGN.md` §8.3), as real queens do
- [x] Item 8 — watching a colony live in the nest: the Colony button beside Tune (`tools/colony_overlay.gd`, `game/colony_renderer.gd`), with time up to 60x and sliders for the colony's numbers

### v0.1 — done

One ant, hand-made tunnel, crawl and dig, tuning overlay, running on the
OnePlus 12. Its question was *does crawling along a tunnel ceiling with one
thumb feel like being an ant?* The answer: "it felt pretty good".

**Progress against `DESIGN.md` §15:**

- [x] Item 2 — Android export pipeline. Touch reaches the engine on device.
- [x] Item 1 — Project setup (skeleton, README, `.gitignore`, GUT)
- [x] Item 3 — Local check script (`tools/check.sh` + pre-commit hook)
- [x] Item 4 — `sim/terrain.gd` and the hand-made tunnel map
- [x] Item 9 — `game/` tile renderer (pulled forward; `game/nest_view/nest_view.tscn`, run with F6)
- [x] Item 5 — `sim/movement.gd`, crawling the smoothed outline (`sim/surface.gd`)
- [x] Item 6 — `sim/ant.gd`
- [x] Item 7 — `sim/world.gd` (with `scene_sim.gd`, nest only; `rng.gd`; `sim_event.gd`; `tick_input.gd`)
- [x] Item 8 — first real tests; same-seed determinism in `sim_tests/test_world.gd`
- [x] Item 10 — `game/ant_renderer.gd`, ticked by `game/world_driver.gd` (blended between ticks; leg flicker and bob)
- [x] Item 11 — `game/input/thumb_input.gd` (floating stick; hold still to dig); dug ground redrawn around each bite
- [x] Item 12 — `tools/tuning_overlay.gd`, opened by the Tune button in the corner: 15 sliders, remembered on the device. Before it, overlapping bites, and the ant crawling into the hole it has dug
- [x] Item 13 — played, with the first values found on the sliders now in `data/tuning.json`. The answer to this rung's question: "it felt pretty good"
- [x] Follow camera — `game/camera_controller.gd`, its own step after item 11, before item 13 (agreed at item 10); much more zoomed in than the whole-map view (said at item 11): 19 tiles across at first, 13 since the first tuning. With it, aiming a dig and showing one in progress
- [x] Stepping across a gap — `sim/movement.gd`, its own step after item 13, before the `v0.1-crawl` tag: an ant that had dug its way onto the inside of a loop could not get off it. `step_across_reach` is the 16th slider
