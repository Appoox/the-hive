# The Hive — Requirements & Design

**Status:** v1 specification, derived from four rounds of design questionnaires.
**Target:** Android (landscape), developed desktop-first on Linux. Test device: OnePlus 12.
**Engine:** Godot 4.8.stable (4.7.2 until 24 December 2026), GDScript only, Compatibility renderer.

Every numeric value in this document is a **starting point**, not a commitment. All of them live in `data/tuning.json` and are adjustable at runtime via the debug overlay. The v0.2 milestone exists specifically to find out which of them are wrong.

---

## 1. What this is

A game about an ant colony, in which the player inhabits a single worker ant.

The player is never a commander. There is no unit selection, no order queue, no click-to-move-army. The player is one small body in a large system, and the colony's behaviour is shaped indirectly — through scent, through where you dig, through which crumb you chose to chase.

### 1.1 Core verb — range management

The player's continuous decision is **how far from the nest they dare to be.**

Foraging happens on the surface. The nest is a separate scene. While above ground the player cannot act on the nest at all — soldiers respond to alarm autonomously, workers evacuate brood autonomously. The only signal is alarm scent leaking out of the entrance.

So every crumb further out is a bet against a threat that hasn't appeared yet. That tension is the game.

### 1.2 Emotional target — anticipation and accepted loss

The player will sometimes return to find larvae gone and nothing they could have done differently. This is intended. The game is not about heroic saves; it is about running a system you only partly control and living with the results.

Tuning must protect this. Losses should feel like consequences of range decisions, not like arbitrary punishment.

### 1.3 The player never fights

The player possesses workers only. Workers cannot win a fight. Available verbs under threat: flee, carry brood away, seal a tunnel, lay alarm scent.

Soldiers do the killing, autonomously, in response to alarm. The player's contribution to a defence is *the alarm scent they laid before running*.

This is the most distinctive decision in the design and must not be quietly eroded.

### 1.4 Session and lifespan

- Target session: ~20 minutes
- A badly-played colony dies in 20–30 minutes
- A well-played colony persists indefinitely in principle, bounded in practice by map size and food yield — a natural ceiling near 80 ants
- Hard fail: zero ants. When the queen dies the colony lives on for a while, but there are no more larvae (§8.5)

---

## 2. Architecture

### 2.1 The boundary

The single most important structural rule. `sim/` is pure logic; `game/` is presentation. The boundary is one-directional and enforced by a check that runs before every commit (§2.3).

**`sim/` may not reference:** `Node`, any scene type, `get_node`, `$`, `_process`, `_physics_process`, signals connected to nodes, or anything under `game/`.

**`sim/` may use:** `RefCounted`, `Resource` (data only), arrays, dictionaries, `Vector2i`, `Vector2`, and other `sim/` classes.

**Communication is one-directional.** When the simulation needs to report something, it appends to an event list. The presentation layer drains that list each frame. The simulation never calls into presentation, never emits to it, never holds a reference to it.

```gdscript
# sim/sim_event.gd
# Events are plain data. The simulation appends; presentation drains and clears.
# This is the ONLY channel from sim to game. Nothing else crosses the boundary.
class_name SimEvent
extends RefCounted

enum Type {
    ANT_BORN,
    ANT_DIED,
    LARVA_MATURED,
    LARVA_DIED,
    FOOD_DEPOSITED,
    TILE_DUG,
    TILE_COLLAPSED,
    SPOIL_TAKEN,
    SPOIL_DROPPED,
    WORM_SPAWNED,
    WORM_DIED,
    POSSESSED_ANT_DIED,
    LARVA_LAID,
    WORM_LEFT,
    QUEEN_DIED,
    QUEEN_FED,
}

var type: Type
var scene_id: int      # which scene this happened in — NEST or SURFACE
var position: Vector2  # tile-space position, for presentation to place effects
var subject_id: int    # ant / larva / worm id, where applicable
```

### 2.2 Why this matters

- The colony simulation becomes unit-testable without a running game.
- The sim can be run headless at high speed to find death spirals overnight.
- The entire visual layer can be rewritten without touching game logic. This will happen — the first art will be placeholder shapes.
- Determinism becomes achievable, so bugs reproduce.

### 2.3 Enforcement

A check script greps `sim/` for forbidden tokens and fails on any hit. It runs before every commit, with all tests on all cores of the computer at once (§13). The rule is silent damage otherwise — the day it breaks is the day headless testing stops working, and by then it's expensive.

### 2.4 Units

**The simulation knows nothing about pixels.** All sim positions are in *tile units*. A tile is 1.0 × 1.0. An ant at `Vector2(12.5, 30.0)` is halfway across tile column 12, on row 30.

**Terrain is finer than a tile.** Each tile is `cells_per_tile` × `cells_per_tile` terrain cells (8 to start: 4 left visible facets on curves). Cells are the resolution of digging and of the outline ants crawl on, so tunnels can curve and slope instead of stepping in tile-sized blocks. Everything else — speeds, map sizes, and later the scent grid and distance field — stays in tiles, which keeps those grids small enough for GDScript on the phone.

The presentation layer owns the tile→pixel mapping via `TILE_RENDER_SIZE` in presentation config. The confirmed 16px tile size is a **presentation default**, not a simulation constant.

Design resolution is 1920×1080 with `canvas_items` stretch. At default gameplay zoom (`default_zoom`, 5.8) about 13 tiles are visible across the OnePlus 12's screen in landscape and 6 down it, and an ant is about 9.2mm long — well above the 2mm readability floor established in Q80. If on-device testing says that's wrong, the fix is zoom, not a re-authoring of assets. This is the main reason for vector art.

### 2.5 Directory layout

```
res://
  sim/                      # Pure logic. No Godot nodes. Unit tested.
    queen.gd                #   Where the queen is in her chamber, and what she is doing
    colony.gd               #   Brood, food pool, when the queen is due to lay, caste ratio
    brood.gd                #   Where the larvae lie, and who carries them
    nursing.gd              #   Workers that feed the larvae and the queen (§8.2, §8.3)
    eating.gd               #   How ants eat: at the heap, from mouth to mouth, outside (§8.6)
    crumb.gd                #   The kinds that crumbs are of (§8.1, §10.8)
    foods.gd                #   Sweet drops, seeds and meat: how each comes home (§8.8)
    insect.gd               #   A dead insect outside, and where ants take hold of it
    waste.gd                #   Husks, bad food, sprouts and the dead, and the heap for them (§8.9)
    garden.gd               #   The fungus that ants grow in the nest, and mould that eats it (§8.10)
    harvest.gd              #   Workers that cut leaves for it (§8.11)
    choice.gd               #   Which ants one plays, and what is in the game (§15.9, §15.12)
    remains.gd              #   What is left of the dead, and buried seeds: food (§7.5, §4.7)
    handling.gd             #   What the player's ant can take up, put down or close
    foraging.gd             #   How workers look for food and find their way
    hauling.gd              #   How they carry spoil out
    digging.gd              #   How much room there is, and how they make more
    closing.gd              #   Closing a tunnel, and opening it again
    walling.gd              #   Making one narrower, and filling one of any width (§4.6)
    alarm.gd                #   Who raises the alarm, and how it gets about
    defence.gd              #   What ants do when there is a worm, or alarm
    messenger.gd            #   The ant that fetches you (§7.6)
    raids.gd                #   When a worm comes, and what it does
    thieves.gd              #   Thief ants and their gallery (§9.1)
    rivals.gd               #   The other colony on the land, and what happens between the two (§9.2)
    land.gd                 #   What both share outside: ground, plants, food, stones
    brawl.gd                #   Fights between ants of the two
    border.gd               #   Whose ground it is outside
    visits.gd               #   Ants of one in the nest of the other
    leading.gd              #   Ants that walk behind another one, there and back
    raiding.gd              #   Their scout, and how they raid you
    patrol.gd               #   Ants of yours that keep an eye on them (§9.2)
    plugging.gd             #   A hole that is filled with earth from outside
    swarming.gd             #   Young queens with wings: the hill, the flight and the bird (§8.7)
    founding.gd             #   A queen alone who founds a nest: digging, closing it, her first brood (§8.7)
    commuting.gd            #   Ants that go from one nest of the colony to another, with food and brood (§8.12)
    ant.gd                  #   Ant data + per-tick behaviour
    worm.gd                 #   Worm data: where its body is, how strong it is
    terrain.gd              #   Tile grid, dig_progress, solidity queries
    map_shapes.gd           #   Turns a map's shapes into terrain cells
    nest_plan.gd            #   Draws up such a map for every new colony (§4.7)
    surface.gd              #   The smoothed outline ants crawl on
    pheromone_field.gd      #   One channel's scent grid: lay, diffuse, decay, sample
    distance_field.gd       #   The way to one place from everywhere, rebuilt on terrain change
    outline_graph.gd        #   The outline as a net, which all those ways are found on
    spatial_index.gd        #   Neighbour queries behind a swappable implementation
    movement.gd             #   Surface adhesion in the nest, walking on the surface
    scene_sim.gd            #   What the two simulated spaces have in common
    nest_sim.gd             #   The nest: terrain, granary, nursery, the ways there
    surface_sim.gd          #   The surface: open ground with food on it
    obstacle.gd             #   A stone or a twig that lies there
    entrance.gd             #   One opening between the two
    seasons.gd              #   The year, and what each season does (§10.6)
    frost.gd                #   How cold it gets in the nest in winter (§10.6)
    wintering.gd            #   What the workers do about that
    snow.gd                 #   Ants out in the snow, and what lies under it
    earth_field.gd          #   How high the ground is outside: hills of earth, and grass on them (§4.3, §10.7)
    litter.gd               #   Leaves and sticks that lie about, and the paths through them (§10.7)
    plants.gd               #   What becomes of the plants: roots, light, seeds, winter (§10.8)
    plant.gd                #   One plant: its species, and how large it is
    soil.gd                 #   How rich the ground is, tile by tile (§10.8)
    trunk.gd                #   The foot of a tree at the edge of the map, with its roots (§10.9)
    paving.gd               #   Small stones on the hills outside (§4.9)
    clay.gd                 #   Clay from deep ground, and walls that are coated with it
    resin.gd                #   Resin from the pine, for the stores
    weather.gd              #   Clouds and rain, and what they do (§10.5)
    water.gd                #   Water that has run into the nest, cell by cell (§10.5)
    daytime.gd              #   Day and night (§10.4)
    world.gd                #   Owns both scene_sims, the tick loop
    kin.gd                  #   All the nests of your colony, each a World, and who has a turn when (§8.12)
    sim_event.gd            #   Event data types
    tick_input.gd           #   What the player tells the possessed ant on one tick
    rng.gd                  #   The single seeded RNG
    world_state.gd          #   A whole World as bytes, and a World of them again
    chronicle.gd            #   What is remembered of a colony's life, for its end
    tuning_check.gd         #   Finds missing and impossible numbers in tuning.json
  sim_tests/                # GUT tests. Target sim/ ONLY.
  game/                     # Presentation. Nodes, scenes, rendering, input.
    nest_view/              #   The game's root, and the main scene since item 11. tipping.gd: how the
                            #   view tips over from the nest to the surface (§10.2)
    surface_view/           #   The ground, food, stones, twigs, plants and wind, seen from above, and how ants stand on them
    start/                  #   The start picture and its signs (§15.5), the page where one chooses (§15.9), and the three pictures of ants (§15.12)
    end/                    #   How a colony's life is shown when it is over (§15.5)
    colony_file.gd          #   Keeps the colony in a file on the device
    pictures/               #   The pictures that it draws with: food, leaves and blossoms, bark and needles, small stones, wounds in the bark (§11.3)
    world_driver.gd         #   Ticks the World and hands on its events
    terrain_renderer.gd     #   Draws terrain, with terrain.gdshader
    terrain.gdshader
    ant_renderer.gd
    ant_shape.gd            #   What an ant looks like, from every side: legs, feelers, jaws
    ant_pose.gd             #   How an ant is drawn, blended between ticks
    colony_renderer.gd      #   Draws the food in the granary, and the meat in the larder
    finds_renderer.gd       #   Draws insects and sweet drops, with finds.gdshader (§8.8)
    finds.gdshader
    brood_renderer.gd       #   Draws eggs, larvae and pupae, seeds, and crumbs that lie about
    brood_pictures.gd       #   The pictures of eggs, larvae and pupae, and how larvae are bent
    thief_renderer.gd       #   Draws thief ants and their gallery
    waste_renderer.gd       #   Draws husks, bad food and sprouts (§8.9)
    garden_renderer.gd      #   Draws the gardens, and how high ants stand on them (§8.10)
    garden_pictures.gd      #   Where every tuft, every clump and every patch of mould is in pictures/garden.png
    food_pictures.gd        #   Where every crumb is in pictures/food.png
    plant_pictures.gd       #   Where every leaf and blossom is in pictures/plants.png
    pebble_pictures.gd      #   Where every small stone is in pictures/pebbles.png
    resin_shape.gd          #   What a drop of resin looks like, and resin_renderer.gd where they are (§4.9)
    plant_shape.gd          #   Which leaves, blossoms and fruit a plant has, by its species and the time of the year (§10.8)
    cut_shapes.gd           #   Which part of a leaf or a stem is left after a cut (§10.11)
    snippet_shape.gd        #   What a piece looks like that has been cut off
    buzz.gd                 #   The phone buzzes while your ant cuts (§10.11)
    worm_renderer.gd        #   How the worm crawls, with worm.gdshader for its skin
    worm.gdshader
    worm_head.gd            #   Its head from the side, and how it eats
    queen_renderer.gd
    scent_overlay.gd        #   Shows one kind of scent in a scene, with scent.gdshader
    scent.gdshader
    camera_controller.gd    #   Follows the possessed ant, or shows a whole scene
    input/
      thumb_input.gd        #   One thumb → tick_input.gd
      touch_control.gd      #   What every button and slider is built on
    hud/
      colony_numbers.gd     #   Seeds, meat, ants, larvae and what your ant carries (§11.2)
      signs.gd              #   What stands before a number instead of a word
      hands.gd              #   Small moving hands that show the strokes (§15.5)
      pause_button.gd
      deed_button.gd        #   The button for taking up, putting down and closing (§11.1)
      alarm_button.gd
      again_button.gd       #   For another colony, once the queen or the last ant is dead
      scent_button.gd       #   Shows scent plainly (§5.5)
      moon_button.gd        #   Rest until spring, or what is the matter (§10.6)
    book/                   #   The small book in the pause (§11.5)
  data/                     # JSON tuning config. Hot-reloadable.
    tuning.json
    book.json               #   The pages of the small book
    maps/                   #   Hand-made maps
  art/                      # The icon and the splash screen, drawn by tools/draw_art.gd (§15.5)
  tools/                    # Debug overlay, spawner, time controls, scenario loader
    checks/                 #   Claude's own checks by touch, and measurements (§13). Godot ignores it
    models/                 #   Models made in Blender, as Python, to try out another look (§15.11). Godot ignores them too
    tuning_overlay.gd       #   Sliders to move while the game runs (§12)
    colony_overlay.gd       #   Watching a whole colony, and speeding up its time (§12)
    touch_button.gd
    touch_slider.gd
    colony_run.gd           #   Plays many colonies headless and sums them up (§12)
    check.sh                #   The local check (§2.3)
  assets/
```

### 2.6 Project settings

Set once, during pipeline setup. Changing any of these later is expensive, so they are fixed:

| Setting | Value | Why |
|---|---|---|
| Display → Window → Size | 1920 × 1080 | Design resolution for vector art |
| Display → Window → Stretch → Mode | `canvas_items` | Scales with the screen rather than rendering at native 3168×1440 |
| Display → Window → Stretch → Aspect | `expand` | Height locked to 1080, width grows to fit the phone's wider aspect (~2376 on the OnePlus 12) |
| Display → Window → Handheld → Orientation | `landscape` | |
| Rendering → Renderer → Rendering Method | `gl_compatibility`, **including the mobile override** | Widest Android support, lighter on battery, and all a 2D vector game needs |
| Physics → Common → Physics Ticks per Second | 20 | Drives the fixed sim tick (§3.1) |
| Application → Run → Main Scene | `res://game/nest_view/nest_view.tscn` as a **path**, not a `uid://` | Path references survive cache rebuilds. `res://main.tscn` until item 11 |
| Android export → Architectures | `arm64-v8a` | The OnePlus 12's ABI |
| Application → Boot Splash → Image, Stretch Mode | `res://art/splash.png`, Cover | Fills every screen; what does not fit is cut off at the sides (§15.5) |
| Application → Boot Splash → Minimum Display Time | 1000 | Or it could be gone before anybody has seen it |
| Application → Config → Icon | `res://art/icon.png` | The phone's icon has layers of its own, in the Android export |
| Android export → Package → Unique Name | `com.appoox.thehive` | A phone knows an app by it. With another one the game would be another app, and the colony in the old one lost |

### 2.7 Godot file conventions

- **Scenes are mounting points.** One root node plus a script; every other node is created in code. `.tscn` files merge badly, are easy to corrupt, and cannot be meaningfully authored by Claude Code.
- **Commit `.uid` files.** Ignore `.godot/` and `android/`.
- **Pictures that the game draws with lie in `game/pictures/`, never in `art/`.** The export leaves `art/` out of the app, but for the icon and the splash screen. Until 26 December 2026 the picture of the food lay there. In the editor all was well, and in the app not even the main script loaded. `tools/check.sh` looks for that now, and `tools/checks/exported.sh` runs what the phone would get.
- **The app has a version,** which every patch raises with `tools/set_version.sh` (README, "Version numbers"). Decided on 26 December 2026, first with 0.10.7. Since 0.14.2 it is in the name of the file as well, `The Hive 0.14.2.apk` ("Version in name", 1 January 2027): the script writes it into the export settings, and Godot's export window suggests what is there.
- **Stale UID caches break Android silently.** After deleting or renaming a scene or script, delete `.godot/` (and `android/build/`) before the next Android export. Desktop runs from source with a live cache and never notices; the exported build carries the stale ID and draws nothing.

---

## 3. Simulation core

### 3.1 Tick

- **Fixed 20 Hz**, decoupled from render framerate.
- Rendering interpolates between the previous and current tick state.
- Framerate affects visual smoothness only, never simulation outcome. Target 60 fps, verify playable at 30.
- **Both scenes tick every tick**, regardless of which one the player is looking at. The colony is fully autonomous and does not pause when unobserved.
- **Several nests, and the rivals** (since v0.14, `Kin.begin_tick`): the nest that you are in has its turn first, and the others in the frames that follow. One of which you see nothing takes a step for two ticks at once (§8.12). At 20 times the speed and above all of them do.
- **Driver:** a node in `game/` calls `world.tick()` from `_physics_process`, with Physics Ticks per Second set to 20 (§2.6). Godot handles the fixed-timestep accumulator, and the driver sits on the presentation side of the boundary, so `sim/` still knows nothing about Godot.

### 3.2 Determinism

Given the same seed and the same input sequence, the simulation produces an identical result. Non-negotiable, and near-free if built in from the start.

Requirements:

- **One seeded RNG**, owned by `sim/rng.gd`. Never global `randi()` / `randf()`. Never any RNG in `game/` that can affect sim state.
- **Fixed timestep.** The simulation advances in whole ticks and never by a variable delta.
- **Stable iteration order.** Iterate arrays, never dictionaries or sets, anywhere order affects outcome.
- **Seed is displayed on screen** in debug builds and settable via the debug overlay.

A bug report becomes `seed 8471, tick 3300` rather than an anecdote. A full run replay is a seed plus an input log — a few kilobytes. A run in which a slider of the tuning overlay (§12) was moved is the exception: it is no longer its seed and inputs alone.

### 3.3 Tick order

Fixed, and documented because changing it changes behaviour:

0. Take what the player does: the thumb, and the buttons. Closing a tunnel fills it in here
1. Decay and diffuse both pheromone fields, in both scenes
2. Transfer alarm across entrance links, and look where in the nest it comes from
3. Update terrain. Nothing is left to do here: tunnels are closed in step 0, and digging is in step 6
4. Rebuild the distance fields if terrain has changed since the last time, one per tick (§6.3), and open the entrances that this has made
5. Update the worm, or how long it is until the next one
6. Update ants (arrays iterated in stable id order): first those that alarm or the worm concerns, then those that carry larvae, those that feed them or the queen, those that are hungry, and those that drag an insect or bring meat, and then all others, those in the nest first, each digging as part of its own step; between the two scenes, let food grow back on the surface
7. Update colony (where the queen goes, her laying and her hunger, how hungry everybody is, larva maturation and starvation)
8. Check fail conditions
9. Emit accumulated events

Digging is in step 6 rather than step 3 because the digging ant starts down into its own hole on the tick the hole opens (§4.2). Looked at again in v0.4, now that workers dig too: it stays there, and whoever comes later in the same step finds the ground as it is by then.

---

## 4. Terrain

### 4.1 Structure

- Terrain grid of cells, `cells_per_tile` to a tile edge: 150 × 80 tiles for the nest scene is 1200 × 640 cells at 8. Configurable.
- Each cell: `material` enum, `dig_progress` float 0.0–1.0.
- Materials: `SOIL` (diggable), `ROCK` (undiggable), `OPEN` (air), `SPOIL_PILE` (open, but contains hauled dirt awaiting removal).
- Outside the grid counts as `ROCK`: the map edge is a wall an ant can crawl along but never dig through or leave by. All but the top edge, which is where the ground ends: above it is open air, and a tunnel that gets there is open to the outside.
- Hand-made maps are authored as shapes, in tiles — chambers (flat floor, slightly domed ceiling), tunnels (a smooth curve through points, with a width), pillars and rocks (ellipses) — and turned into cells on load (`sim/map_shapes.gd`). At several cells per tile a cell-by-cell map is too big to draw by hand.

### 4.2 Digging

Digging is gradual, not instantaneous. A digging ant takes a **round bite under its feet**: every `SOIL` cell within `dig_bite_radius` tiles of a point just below the surface accumulates `dig_progress`, all in parallel. `dig_time_base` is therefore the seconds for a bite to dig through at depth 0. Standing on a floor digs down; standing on a wall digs sideways.

**A bite opens whole.** Its cells are not all done at once, since deeper ones take longer, so each waits at 1.0 until the last is done. Then all of them become spoil piles (`SPOIL_PILE`, open) on the same tick. If each opened by itself, the ant would sink into a half-open bite and come out facing the wrong way.

**Bites overlap.** `dig_bite_overlap` of a bite's width lies behind the ant's feet, over the hole the last bite left. Without that, a tunnel is pinched in wherever two bites meet. The cost is that each bite gets that much less far.

**Then the ant crawls into the hole**, at `crawl_speed`: across to the hole's wall behind it, because going on the way it faces takes it down that one head first, and along the wall to the far side of the bite. It digs on from there, so held digging makes a shaft rather than a crater. It goes all the way in even if the thumb lifts meanwhile, because from half way down the wall the next dig would go into the wall. A drag takes it elsewhere.

**A held dig goes straight on.** Unless it is aimed, each bite goes the same way as the last, not straight into the piece of outline the ant came out on. That can face a little off, and a tunnel that went by it would wander.

**A dig stops when it breaks through,** into a chamber, a tunnel or the outside: when there is no ground left straight ahead. To dig on, the thumb has to pause first. An ant that went on by itself would dig into whatever it had landed on, and that is the roof or the end wall of the chamber: sideways, or back up again.

**A dig can break through to the outside,** but only on its way up. A bite that would come out through the top of the ground in any other direction is not taken, or a new dig from the rim of the opening would go sideways and scrape a trench along the top.

**A dig can be aimed** (§11.1). An aimed bite goes toward the aim, but leans at most `dig_aim_limit_deg` from straight into the ground. The ant comes out of it facing further round, so over a few bites a tunnel bends to any aim. The limit starts at 35°: from 39° a tunnel dug along under a flat floor has holes in its roof.

**What you dig looks as good as what the workers dig** (v0.11, `Movement._dig`). "Currently workers can build good looking chambers while ours look like worm bites." Each bite was a disc that lay wherever the feet happened to be, so a tunnel to the side sagged, and its walls ran in scallops. Now:

- **To the side a dig keeps the level of the floor.** As long as there is a floor at the ant's feet, and the stroke goes no more than 25° up or down, each bite is as high and as flat as those that the workers make chambers with (§4.4). High up on a wall there is none, so there it goes where it is aimed.
- **Up, down and aslant it goes on in line with the bite before,** and turns only a third of the way to where the stroke points, because no thumb is quite steady. The wall between two bites is smoothed along with it.

**Dig time scales with depth.** Deeper soil is denser:

```
dig_time = dig_time_base * (1.0 + depth * dig_depth_multiplier)   # depth in tiles below the top of the map
```

This is the bedrock mechanism. There is no hard floor — digging simply becomes uneconomic. Soft boundary, no new systems, and it reads as bedrock without being a wall.

### 4.3 Spoil

Every dug tile produces spoil. Spoil must physically leave the nest.

**Workers haul the spoil,** autonomously, in the background. Until v0.7 the player never did; now they can (below). The player digs; a spoil pile appears; workers carry it to the surface over time. This gives the full visual — dirt piles by the entrance, ants carrying grains — with none of the labour, and it gives idle workers something visibly useful to do.

**Loose dirt blocks the way** (v0.7, decided on 25 December 2026; until then it was a work queue with a visual). Nobody gets into a fresh tunnel until the dirt in it has been carried out, neither ants nor the worm, and until then it is no room for anybody. Whoever is in there gets out. Only two go into it: the ant that digs there, and the player's, which wades through at `loose_dirt_speed` times its speed. Workers clear it from the outside in, so that the way gets free. The player can carry it too, `player_load` square tiles at a time: out onto the heap, or into somebody's way.

**Built in v0.4** (`sim/hauling.gd`). Each bite leaves its spoil where it was dug, seen as loose, lighter soil. An idle worker that has rested takes it up with a chance of `haul_chance`, unless there are ants enough on their way to it, or it is hungry: food comes first. It gathers a load for a moment, carries it out by the nearest entrance at a carrying ant's pace, drops it on the heap there and goes back for more until there is none, where the dirt begins first. Around every entrance the heap grows with each load, by as much ground as there was in it, on the surface as in the nest. The first has all that was dug before the game begins. In real nests spoil goes up [in stages, handed on from ant to ant](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC3574050/). Here one ant carries it all the way.

**Whoever is cut off clears the way first** (third round of v0.8, `NestSim.is_cut_off`). When there is loose dirt between a worker and the stores, or between it and every way out, it takes up clearing at once, however hungry it is, and lets go of the crumb in its jaws for that. It can also get at dirt across from where it stands. Until then such ants waited for ever, and whoever was hungry left the dirt lying: the player saw that "the other worker ants are not moving the loose dirt". And **everybody carries more at a time:** a worker half a square tile (`spoil_load`), two and a half times as much as before, and the player's ant 1.6 (`player_load`), three times as much. An idle worker takes it up twice as readily (`haul_chance`). In eight nests in which a thumb had dug here and there for three minutes, none was clean five minutes later before that, and in five there was more than half of the dirt left. Now seven of them are, or nearly.

**Dirt between the store and the brood is as urgent** (v0.14). Whoever had the food was not cut off, and so nobody on that side minded. In winter, when dirt is not carried out at all, it lay there until spring, and a queen starved a few tiles from a full store. Now it is cleared at once, in winter too. Then nobody goes out into the cold with a load, but presses it into the wall.

**Whoever is shut in with a load presses it into the walls** (v0.13). In one test game a worker dug at the foot of the shaft, and there was more loose dirt in it than all who were shut in could take into their jaws. So thirteen workers stood there with a load each, nobody could clear the rest, and the colony starved beside a full store. Now an ant that finds no way out at all waits for three seconds, presses her load into the walls, and goes on clearing, as a young queen does who has shut herself in (§8.7). And whoever has come home with a load, because of a worm, of strangers or of the rain, goes out again with it as soon as all is quiet. Until then she kept it in her jaws for good, could not eat with it, and starved.

**What lies among the brood goes first** (v0.13): dirt on the floor of the nursery, and where a garden grows. Before, whatever was nearest was carried out, and in a nest with a lot of dirt some larvae were shut off by it for many minutes. Nurses stood in front of it with food in their jaws. Now whoever does not get any further for a second and a half leaves off (`Brood.is_held_up`). A worker takes a load of it away at once, and nobody tries to get to that larva for the next quarter of a minute.

**All of it belongs to some heap** (v0.14, `NestSim.put_dirt_in_order`). Workers carry dirt off heap by heap. Since v0.6 each time that the app was opened again all heaps but one had lost theirs, and that dirt lay there for good and blocked the way, however many workers there were. A random player who is kept and taken up again has shown it. A colony in which that has happened gets its dirt back into heaps when it is opened.

**Earth that hangs free comes down** (v0.14, `Terrain.take_loose_pieces`). When somebody had dug all the way round a small piece of ground it stayed up there in the air. Now it breaks to loose dirt in the same moment, and workers carry that out. A piece of more than a square tile stays as a pillar, between two tunnels for instance.

**What is dropped outside stays where it was dropped** (third round of v0.8, `sim/earth_field.gd`), and the ground is higher there. The surface has a height at every place, on a grid of quarter tiles. A load lies as a small cone, and never steeper than loose earth can, `earth_steepness`. So one that falls on a heap runs down its sides, and the heap gets wider as well as higher. Outside there are `heap_share` cubic tiles of earth for every square tile that was dug. Ants drop their loads all around the hole, and so they make a crater by themselves, as real ones do. The player's ant can drop its load anywhere, and ten of them are a hill as high as an ant is long. Everybody climbs over it as over a stone (§10.1). None of it lies in a hole: that is kept clear.

### 4.4 Who digs where

- **The player pioneers.** Possessed workers dig wherever they stand.
- **Workers dig when it gets crowded** (v0.4, `sim/digging.gd`): when the nest has no room for another ant (§8.3), an idle worker takes it up after a rest, with a chance of `dig_chance`, unless it is hungry. One at a time: more do not fit at the end of a tunnel, and in real ants too [few do most of the digging](https://qbios.gatech.edu/node/351). It digs `worker_dig_speed` times as fast as the player's ant: eight tenths. Until v0.11 it was a tenth, so that the player's own digging counted for a lot, and that was not good to play with: "the worker should be able to dig at our speed, or close to it, not this slow".
- **What they dig keeps the shape of a real nest** (§4.8). They widen a chamber, or dig a new one across the shaft from another, or take the shaft further down for the next. Which of all that the ground has room for is left to chance, so no two nests grow alike. They leave walls standing, keep clear of rock, and only the shaft may cross what the player has dug.
- **They go on where the player has begun** (v0.7). When it is crowded, and the player has dug a tunnel of at least three bites that leads nowhere yet, workers make a chamber at its end before they dig anything else, to the side that the tunnel was going. So the player plans the nest and they finish it. Carpenter ants [dig here and there at first, and then together at one spot](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC9894586/).

This is self-regulating and needs no marking UI. The nest shape ends up recording the colony's growth history, which is free storytelling.

There is **no designation system in v1.** Tap-to-mark digging is deferred to v2 — it is a second control paradigm that would partly replace possession as the way the player directs the colony, and it needs its own milestone.

### 4.5 Chambers

(As written here it is not built. The nest has a plan of its chambers, which workers dig by. But since v0.7 the brood and the food can move into other chambers than those they began in: the brood by itself, §8.2, and the food when the player founds a store, §8.1.) A chamber is an open region of at least `chamber_min_tiles` contiguous open tiles. Chambers are detected, not authored — the sim tags open regions by size each time terrain changes.

Chamber types are assigned by contents and proximity, not by player designation:
- **Nursery** — contains larvae
- **Granary** — contains deposited food
- **Queen chamber** — contains the queen

### 4.6 Collapse

The player may deliberately collapse a tunnel. This is the worker's only defensive verb with teeth: seal a passage behind you and the worm must take another route.

Collapse is player-triggered only in v1. No environmental or spontaneous collapse.

**Built in v0.5** (`sim/closing.gd`). Where there is a tunnel behind the player's ant, anything no wider than `tunnel_width_max`, the button closes it: hold it for `close_time`, a second, and the earth comes down behind the ant, wherever it has got to by then. If it has run out of the tunnel meanwhile, the end of the tunnel comes down. The second is the confirmation. Nothing gets past any more, neither the worm nor an ant, and whoever is on the wrong side waits there. When the alarm has faded a worker digs it open again, from either side, a tenth as fast as the player could. If there are several, it takes the first that it can get to. It cannot be done close to the top, so an entrance itself never closes, nor at the end of a chamber or where the worm is. **A wider tunnel,** of up to `tunnel_width_most`, three tiles, can be closed since v0.7, but not a chamber. That takes more earth. Loose dirt from up to `dirt_reach` tiles away goes in first, and what is lacking the ant scrapes off the walls, which takes longer: up to about three seconds more. Some real ants [carry and kick sand and soil into the hole](https://phys.org/news/2008-09-puzzle-ants-suicide-mission.html) to close their nest. Some real ants [plug their nest with a pebble when army ants come](https://ants.biology.utah.edu/genera/stenamma/species/alas/alas.html), and shut some of their own out.

**One that a worm has dug stays closed** (0.11.7). "Once a tunnel has been dug by a worm, other workers don't allow me to close it" (29 December 2026). The workers had it open again after 3 to 19 seconds, like any other. By card: "It stays closed".

- **You close it with the button as any other,** and once all is quiet at home it is plain earth again. Nobody digs there. The nest notes where worms bite through whole ground (`worms_bites`), so it knows its own tunnels from theirs, and one's own is opened again as before: "Keep it that way".
- **Unless they need what is behind it:** the brood, the queen, food, the last way out, or an ant that is shut in. Then they open it like any other.
- **Its hole outside falls in** (§9), so no ant, no rain and no worm gets in there. Whoever is still in the shaft comes out first, with a larva in the jaws too, and goes home by another entrance. Yours may stay in there for as long as you like.
- **It can be closed right below its hole,** where the shaft of an entrance cannot. A worm often digs at a slant, and in three of twelve nests its tunnel ran into the shaft before there was room for a plug.
- **As long as there is a worm in the nest** it only holds that one up, like any closed tunnel.
- **Closing comes first in a tunnel,** even if an ant with nothing to do stands beside yours. Since 0.11.5 the button took that one along instead (§9.2). A tap still does.
- **Around a bend** the earth comes down a little further behind the ant. Until then the button offered to close the tunnel there, and nothing happened however long one held it.
- That real ants close the hole of a snake I found nowhere. Leaf-cutting ants [begin to build where dry air streams into their nest](https://opus.bibliothek.uni-wuerzburg.de/files/2361/Bollazzi.pdf).

**Making a tunnel narrower, and closing one of any width** (`sim/walling.gd`, since v0.11). Until then a tunnel that was wider than three tiles could never be closed again, and nothing made one narrower. "Once a tunnel is wide enough, it's impossible to close or make narrower. How will we fix that?" (28 December 2026). By card both ways were chosen, and both are what real ants do:

- **Earth sticks to a wall.** With earth in its jaws the player's ant runs along a wall while the button is held, and lays a layer behind it, a quarter of a tile thick (`wall_layer`). One load is enough for about six tiles. At least a tile always stays open (`wall_leaves`), so nobody walls themselves in by mistake. A tap still puts the load down.
- **Workers go on** wherever a tunnel is wider than 2.2 tiles (`too_wide`): they bring their loads there instead of carrying them out, until it is as narrow as others (`wall_until`), and the button closes it as before. Black garden ants build like that: [an ant adds its earth where others have put some, because that smells of them](https://doi.org/10.1073/pnas.1509829113).
- **Three loads in one place** (`loads_to_fill`) say that it is to be filled up. As with crumbs and larvae (§8.1, §8.2) the others begin with the third, and the sign on the button counts along. Until then nobody carries away what lies there, for two and a half minutes. They fill it up from the wall where it was begun to the other one, up to eight tiles (`widest_fill`). A fungus-growing ant does that: [it fills old chambers with the earth from new ones](https://doi.org/10.1371/journal.pone.0158920).
- **Nobody is walled in.** A way out stays open along the far wall until everybody behind it has come out, and that goes for your ant as well.
- **It stays closed,** unlike a tunnel of your own that the button has closed. If there is a hole above it that leads nowhere now, that falls in (since 0.11.7: until then ants went on going in there, and stood in it for minutes). But if the brood, the queen, a store or the way out were cut off by it, the workers dig it open again when all is quiet.
- **A hole that leads nowhere** falls in even if it is new (v0.14): somebody fills up the tunnel behind them and then digs up to the top from there. Ants went home by such a hole and stood at its bottom for ever. It stays if something is kept down there. And if the earth of a filled shaft reaches right to the top, the hole goes on where it is still open.
- **If no loose dirt lies about** they dig some, where they would make room next. In winter too: then there is something to do below.
- Whoever digs there again gives it up. Nothing is built right below the top, or over larvae, the queen or a store.

### 4.7 Generation

Every new colony has a nest of its own, drawn up from its seed (`sim/nest_plan.gd`). It is described in the same shapes as the hand-made one, and is built like it (§4.8): a steep, winding shaft that is open at the top, and low, flat chambers off it, with the food above the brood. The same seed always gives the same nest.

- **A large one** has three chambers, the queen, 3 larvae, a small food store and 10 ants, 4 of them soldiers. **A small one** has a single chamber for everything (§15.5).
- **What differs:** how deep the chambers lie, to which side, how wide they are, how the shaft winds, and where the stones are.
- **The plan differs too.** There may be a second shaft from the surface, a fork below the first chamber, which leads to the food on one side and to the brood on the other, and a loop that joins two chambers at their far ends. How likely each is, is in `nest_plan` in `data/tuning.json`. Workers dig on along the shaft that leads to the brood.

Dirt contains `ROCK` formations and natural air pockets. Nothing else in v1 — no roots, no clay layers, no buried food.

**An air pocket** is a hollow that no ant has dug, like an old burrow. Nobody can get in, and it is no room for anybody. Once somebody has dug into it, it is part of the nest, with all its room.

Note: air pockets create open regions disconnected from the nest. The distance field must treat unreachable open tiles as having no gradient rather than infinite distance.

**Seeds in the ground** (since 25 December 2026): two to five handfuls in every new nest, away from its chambers. You see them in the soil, and the deeper they lie, the more there are, from about 6 to 20 crumbs. Whoever digs as far as one has found food, for everybody. So it can be worth digging where nobody needs room.

### 4.8 The shape of the hand-made nest

`data/maps/handmade_colony.json` is the model for the nests that new colonies get (§4.7), and the tests and most measurements still use it. It is shaped like real nests, as casts and digs of them show:

- **Chambers are low and flat,** and all about as high as each other, however wide they are. Those of harvester ants have [level floors, flat or slightly domed ceilings and a height of about a centimetre](https://www.bio.fsu.edu/~tschink/publications/2004-2.pdf), whatever their area.
- **They lie one below another along a steep shaft,** to its left and right by turns, and further apart the deeper they are. The shaft is hardly wider than the ants need. A nest of an ant with up to 200 workers is [just that: flat chambers on one shaft](https://www.bio.fsu.edu/~tschink/publications/2003-3.pdf).
- **The widest chambers are near the top.** In the harvester ants' nests the top quarter has about half of all the chamber space.
- **One opening,** at the top of the shaft, with the soil that was dug heaped around it.
- **Food lies above the brood.** In harvester ant nests [seeds are stored in the middle depths and nearly all brood is in the deepest chambers](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0188630). So the granary is the second chamber and the nursery the lowest.

Until v0.4 ours had five chambers. Now it is the nest of a young colony, with the upper three, and the brood in the third. The workers dig the rest as the colony grows (§4.4): by about 40 ants it has five to seven.

### 4.9 What they build with

Since v0.10 ants use three more things than the earth that they dig out. None of them is counted anywhere: one sees them where they are. What was decided is in §15.9, and which real ants do it is in `REAL_ANTS.md`.

**Small stones on the hill** (`sim/paving.gd`). They lie about outside, and every rain washes about ten more of them free (`washed_free`). Every minute and a half (`goes_every`) a worker goes out by itself and lays up to four on the hill around an entrance, the bare places nearest to the hole first. Since ants build roofs (§4.10) those begin at its foot. Without one a hill is covered after 15 to 20 minutes, for a fifth of one worker's time. That is what the western harvester ant does, [probably against wind and heavy rain](https://antwiki.org/wiki/Pogonomyrmex_occidentalis).

- **Rain takes hardly anything off** where they lie (`holds`), so the wall around the entrance stays whole.
- **No worm digs in there** (§9), wet or dry. It has to find another place, or come through the entrance.
- **Fresh earth buries them** (`buried_by`), and rain washes that off again. So a hill that still grows is never quite covered. A worm that breaks through tears them away for good.
- Your ant can take up a stone and lay it with the button, anywhere.

**Clay on the walls** (`sim/clay.gd`). The lowest third of the ground is clay (`share_of_ground`), about six tiles below the chambers that a colony begins with. Whoever digs there gets clay instead of loose dirt. Ants do not look for it. In a study the Florida harvester ant reached red clay at 1.5 metres, and [some of what it brought up ended in the walls further up](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0139922).

- **A worker presses two fifths of its load into the walls beside its way up** (`pressed`), and drops the rest on the hill. That turns red there, so one sees outside how deep a nest goes.
- **You press yours against any wall** for as long as the button is held, and your ant can run along it meanwhile. Where all walls near it are coated the button puts the clay down.
- **A coated wall holds up a worm that digs** for up to 15 seconds (`worm_takes`), and the less of it is coated the shorter. With that you can guard the brood. Each further wall holds it up half as long as the one before (`next_takes`, since v0.13). Until then a worm whose way lay along a coated shaft was held up again and again, once for over two minutes, with the whole nest in alarm.
- **Where the top of a shaft is coated less water runs in,** down to three tenths (`holds_water`).

**Resin in the store** (`sim/resin.gd`). It only comes out where the bark of the pine (§10.9) is hurt: where a branch has broken off, or beetles have bored holes. A real pine keeps it under pressure in thin ducts in its wood, and [these carry it to a wound](https://research.fs.usda.gov/treesearch/50793), which it washes out and closes. There are six wounds at a time (`wounds`). Each bleeds for about a season (`bleeds_for`), and then a new one opens somewhere else, so one has to look for them again. In winter nothing flows. A drop that has been taken comes again after a minute and a half (`oozes_in`). Brought to a store it hangs from the ceiling there for eight minutes (`lasts`), and meanwhile berries, mushrooms and bread get old only a quarter as fast (`ages_by`). A wood ant brings such drops into its nest, and they [keep bacteria and fungus down](https://pmc.ncbi.nlm.nih.gov/articles/PMC2275180).

- **You bring the first,** and lay a trail with it as with food. Whoever follows that to the pine brings one as well, for as long as there is fresh food at home and fewer than two drops (`wanted`). After that the trail fades. Nobody goes there without one.

### 4.10 A roof over the hill

Since part 12 of v0.10 (`sim/roof.gd`), decided by cards on 26 and 27 December 2026: "Workers by themselves", as wood ants do.

**What it is made of.** Of whatever lies nearest to the entrance: needles from under the pine (§10.9), leaves that have fallen in autumn, or leaves and half-moons that somebody has cut off (§10.11). A worker brings one piece at a time, two of them are at it at most (`builders`), and one sets out every 25 seconds (`roofs_every`). Only workers to spare do that: the idle one that is furthest from any trail, and only if two others are idle for each that is at it. At first it was whoever sat nearest to the entrance, and that cost a colony 8 of 41 ants after an hour, because just that one would have followed the next trail. Now eight colonies with a roof had 41 ants after an hour, and eight without one 36, which may be chance. A roof is finished after about 25 minutes, and one of leaves has to be laid anew every year. They begin right around the hole. A roof has 42 pieces, in three rings. **Needles last a year, and leaves only a season** (`needles_last`, `leaves_last`), so it is worth it to bring needles yourself from far away, and no roof is ever done for good. Your ant takes needles up under the pine with the button, and lays whatever it has where a piece is missing.

**It covers the top of the hill,** up to 2.6 tiles from the hole (`roof_reach`), and grows with the hill. **The small stones lie at its foot** (§4.9): "Both on one hill". Red wood ants, too, [mix needles, twigs, soil and small stones](https://pmc.ncbi.nlm.nih.gov/articles/PMC3962001). Workers drop what they dig out around it, and no longer beside the hole.

**What it is good for:**

- **Rain runs off it.** A finished roof keeps three quarters of the water out while the hole is open (`sheds`), and all of it when that is covered. Below it rain washes nothing off the hill, and no worm digs in there.
- **Cold stays out:** four fifths of it, when the hole is covered (`insulates`).
- **Larvae right below grow a quarter faster** (`warms`) in spring and summer, down to about six tiles, and half as much faster at night. A chamber up there is sooner reached by a worm, though. "You have to choose." So **you can move the brood:** lay a larva down in a chamber that is warm because of a roof, and that is the nursery from then on. Workers bring the others there, and no longer take them deeper by themselves. Do the same in a deeper chamber to take them down again. If water or frost gets in they leave it for as long as that lasts.

**The hole.** In the evening, when it begins to rain, and for the winter a worker pulls needles over it, and in the morning, or when it is dry, away again. That takes four seconds (`covered_in`), and needs more than half of the innermost ring. Whoever comes home meanwhile pushes through, which takes a second (`pushes_through`), yours as well. Nobody has to push on the way out. Real wood ants [open and close the holes in their hill to keep it warm and dry](https://cairngorms.co.uk/uploads/documents/CNPA2021-Guide-to-Wood-Ants-of-UK.pdf).

**The worm does not mind any of it.** Where it crawls through the hole it tears off what lies over that, and some pieces around it.

---

## 5. Pheromone system

The signature system. Everything about the colony's behaviour flows through it.

### 5.1 Structure

- **Two channels that ants lay: `FORAGE` and `ALARM`.** No others in v1. Since the second round of v0.5 there is a third that they do not lay: the scent that the **worm** leaves where it has been (§9).
- One cell per terrain tile, per channel, per scene.
- Float value per cell.

### 5.2 Laying

| Source | Strength | When |
|---|---|---|
| Possessed ant, forage | `player_trail_strength` | Continuously while carrying food toward the nest |
| AI worker, forage | `ai_trail_strength` | On a successful return trip with food |
| Possessed ant, alarm | `player_alarm_strength` | One tap on the button, and then for `alarm_lay_time`, 5 seconds, wherever it goes, less and less of it |
| Any other ant, alarm | `ant_alarm_strength`, a fifth of that | In the same way, whenever it sees the worm. One that only smells alarm passes it on, once |
| Any ant, alarm | `death_alarm_burst` | Where the worm has killed it |

**Alarm is passed on** (v0.5, `sim/alarm.gd`). By itself it never got from the top of the shaft down to the brood. So every ant that smells it lays a little of its own as it runs, but only once, and only while there is an **uproar**: while more alarm has just been raised than a single worker makes (`uproar_from`). The player makes an uproar alone, and within two seconds. Others only do once several of them have met the worm, and by then it is deep in the nest. That is what the player's alarm is worth. With 12 ants in the nest 84% are roused six seconds after the player has tapped at the top of the shaft and run down to the brood, and 18% if it stays at the top. All is quiet again after about half a minute.

The ratio matters: `player_trail_strength` is roughly 4–5× `ai_trail_strength`. **The player is the scout who establishes a road; the colony reinforces and maintains it.** Without AI trail-laying the player becomes a manual logistics operator; without the strength gap possession becomes decorative.

### 5.3 Diffusion and decay

Trail pheromone is a volatile chemical. It evaporates into the air and forms a scent cloud wider than the ant's actual path — ants find trails by walking into that cloud.

Diffusion is therefore **mechanically required**, not a flourish. Gradient-following cannot work without it: an ant one cell off a zero-width trail reads zero in every direction and has no gradient at all.

- **Diffusion:** each second, each cell distributes `diffusion_rate` of its value to its four neighbours. Effective spread ~1–2 cells by the time half of it has faded. Scent does not spread into solid ground: what would go there stays.
- **Decay:** exponential, per channel. Half of a trail to food is gone after 100 seconds outside (`forage_half_life`) and after 40 in the nest (`forage_half_life_in_nest`), and half of an alarm after about 10 (25 until there was a worm to try it on).
- **A trail can be full** (`trail_full`, since v0.11). The stronger it is already the less scent every ant adds, and at that strength nothing. In a study of black garden ants [they laid less on trails that were marked already](https://epub.uni-regensburg.de/59034/1/s00040-024-00995-y.pdf). Until then trails had a half-life of three minutes everywhere and no limit. So after 14 minutes the strongest in the nest had got to 11 and 34 in two colonies, and could be seen for another 15 to 19 minutes when nobody came by any more: "food pheromone stays forever, especially inside the hive". Now it is gone after 2 to 3 minutes there, and after 5 to 7 outside. For that workers go out at a weaker scent (`join_scent`): three of five idle ones still follow within a minute when you bring a crumb home.
- **Alarm spreads much faster in the nest than outside,** where the air stands still and tunnels are narrow. Outside it stays more or less where it was laid, so that it leads somewhere.

Both are slow, so a field is not worked out as a whole on every tick but row by row, all of it once a second. That way the surface's 24,000 cells take 0.2 ms a tick on the 2.1 GHz server core v0.2 was measured on, against 0.6 ms for everything else a colony of 83 does.

The differing decay rates are where the interesting behaviour lives. Forage trails become infrastructure. Alarm stays an emergency.

### 5.4 Cross-scene propagation

The nest and surface are separate scenes with separate coordinate spaces and separate fields. They are linked at **entrances**.

Each entrance is a linked pair of cells — one in each scene's field. Each tick, a fraction (`entrance_transfer_rate`) of each channel's value transfers between the paired cells in both directions.

Only alarm goes through (v0.5). The forage trails of the two scenes are joined by the ants that lay them, and everything that was measured about trails was measured without a link.

This is cheap, and it earns the off-screen awareness signal for free: **the entrance glow is alarm scent physically leaking out of the hole**, not a UI indicator. Glow intensity is simply the alarm value at the surface-side entrance cell.

### 5.5 Visualisation

- **Faint in-world wisps at all times**, in both scenes: strands of vapour that curl where the scent lies (`game/scent.gdshader`).
- **A full heatmap on a toggle button**, available in both scenes: scent shown plainly, by how strong it is. The button is in the top right corner and has a sign, no words.
- **The smell of food** (§6.3) as faint golden strands that the wind carries off every source, and that end where ants cannot smell it any more (`game/surface_view/food_smell.gdshader`). They all lead to the food, so the player finds it before it comes into view. Since v0.9 (§8.8) they have the colour of what is there: gold for seeds, light green for something sweet, and a warm red like that of flesh for insects. The wind itself is to be seen by the dust that drifts over the ground (`game/surface_view/wind_renderer.gd`).
- **Alarm** in the same two ways, in red. Nothing else in the game is that red.
- **The worm's scent** in violet (§9): what lies on the ground in the same two ways, and what the wind carries off it as strands, like the smell of food.

### 5.6 Cost

Laying scent is free. No resource, no cooldown, nothing to explain to the player.

---

## 6. Movement

### 6.1 Surface adhesion

Ants hold on to whatever they are on. An ant walks on floors, walls, and ceilings identically, and never slips. It falls only when it lets go itself (below).

This removes an entire class of physics bugs and touch-input problems, and it is biologically correct.

**The surface is a smoothed outline.** Each cell's density is the solid fraction of the 3 × 3 block of cells around it; the surface is where density crosses one half, traced with marching squares (`sim/surface.gd`). Smoothing turns stair-steps into slopes at any angle, and flat floors and ceilings still land exactly on cell boundaries. The cost: a feature thinner than two cells disappears from the outline. Each piece of outline points so that solid ground is on its right, so following it goes round a shape the same way everywhere.

An ant's state is:
- `position: Vector2` — continuous, in tile units, constrained to lie on the outline, except on its way across a gap (below) or into a hole it has dug (§4.2)
- `normal: Vector2` — the outward normal of the surface it is standing on
- `facing: float` — direction along the surface tangent: ±1 when settled, passing through 0 while turning round

**Control.** The player's drag is a direction (its length scales speed up to `crawl_speed`). The ant crawls whichever way along the surface agrees with it. A drag within `perpendicular_deadzone_deg` of perpendicular to the surface agrees with neither, so the ant **keeps going the way it was going**: drag into a wall and it climbs; drag up a wall and it carries on across the ceiling. Reversing is a turn on the spot at `turn_rate` (radians per second) before it crawls.

**At an opening to the outside the outline ends,** at the rim on either side. The top of the ground is not part of it: out there is the surface, a scene of its own (§10.1).

Movement steps along the outline. At a **convex** corner the ant wraps around the outside; at a **concave** corner it turns into the join. It never stops at a corner: the normal changes at once, and the drawn body's normal swings after it at 90° per `corner_ease` seconds so it reads as a curve rather than a snap.

**Stepping across a gap.** An ant leaves its surface only to reach another one close by, in a straight line and at crawl speed. `step_across_reach` is the widest gap it can reach across. It is a little more than a tunnel's width, because a dug tunnel or a slanting opening is wider than the nest's own tunnels. At 0, ants keep to their surface. There are two cases:

- **The thumb turns straight away from the surface**, to within `perpendicular_deadzone_deg` of perpendicular. The ant goes over to the surface that faces it, floor to ceiling or wall to wall. It rolls over on the way and carries on in the direction it was going. First it faces the gap for as long as a quarter turn takes at `turn_rate`, so a thumb that only sweeps past does not send it across.
- **A hole or a side tunnel lies in its way.** The ant steps over it, nose first, if the surface goes on along the drag on the far side and going round by the surface would be at least half as far again.

A held drag still takes the ant round a bend. What counts is the thumb turning away from the surface, not the surface turning away from the thumb. The exception is where the surface would turn the ant back against the drag: there it steps across instead.

**Letting go.** Until v0.10 there was no gravity at all. Then came the rule that "dropping from the ceiling should always be possible thanks to gravity". An ant that hangs from a ceiling lets go when the thumb pulls it straight away from that, within the same `perpendicular_deadzone_deg`, for `lets_go_in` seconds. It holds still meanwhile, falls straight down onto whatever is there, however deep that is, ever faster (`gravity`), and turns over on the way. Where a floor is within `step_across_reach` it steps over to it as before. Here it does not matter whether the thumb has turned or the surface: whoever climbs down a wall that ends above a chamber falls into that. A fall hurts nobody. From a wall one does not fall. The colony's ants let go only when they run because of an alarm and are sooner there like that: "Workers fall too". The same goes for an ant that hangs below a leaf (§10.10).

Without stepping across, digging could shut an ant in. The inner side of a loop is an outline of its own, so an ant that dug its way out onto it could only go round and round.

If a terrain change removes the surface an ant is standing on, it re-attaches to the nearest point on the outline. (Its own digging is the exception, §4.2.)

### 6.2 No physics bodies

Ants are data in a fixed-size array, moved kinematically over the tile grid. No `CharacterBody2D`, no `RigidBody2D`.

Collision is an array lookup ("is the target tile solid?"). Adhesion is an array lookup ("which neighbouring tile is solid, and what is its normal?"). Rendering reads from the array.

Godot's physics assumes gravity and a floor; absolute adhesion would mean fighting it on its own turf. Custom is not only faster here, it is simpler.

### 6.3 Navigation

**No pathfinding for foraging.** Ants read the pheromone field in their neighbourhood. O(1) per ant, no path state to invalidate, and nothing to work out anew when a trail fades.

**The stronger scent is likelier, never certain.** Once every stride an ant on the surface sniffs ahead and to both sides, and takes each way in proportion to `(scent_floor + scent) ^ trail_loyalty`. That is how the paths of real ants at a fork are described ([Deneubourg's choice function](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC3400603/)). With the numbers in `tuning.json` a trail twice as strong as another gets about three ants out of four, one five times as strong nearly all of them, and a few always go astray and may find something new. An ant that has just come out of the nest chooses among all directions in the same way. Where it smells nothing it wanders.

**A trail may bend sharply** (v0.4), as one does that ants with food have laid close round the end of a twig. Turning a little to one side each time is not enough there: the ant runs past the bend and loses the trail. So where it smells less ahead than `bend_share` of what it does right where it is, it sniffs straight to its left and right as well, and turns all the way at once. **And it hardly ever follows a trail back home**: a way within 60° of straight home draws it only `homeward_pull` times as much. Real ants notice, too, when they follow a trail the wrong way: [they tell it from the angles of its forks, and turn round](https://pubmed.ncbi.nlm.nih.gov/15602563/). Without these two, a twig right across a trail let only 22% of the ants that followed it get to the food in time; with them it is 84%.

**Food smells, and that comes before any trail.** The wind carries the smell of every source off in a strip, as far as `food_smell_reach`, 12 tiles, wider and weaker on the way (v0.5). All round it can only be smelled from within `food_smell_near`, 2.5 tiles. (With 1.2 a third of the ants that came along a trail from upwind walked past the food at its end.) Each time an ant that looks for food chooses its way, a scout too, it may turn toward food that it smells, the likelier the stronger the smell is there. Real ants smell food from afar as well: the further away a dead insect lay, the fewer [desert ants noticed it](https://www.sussex.ac.uk/lifesci/insectnavigation/documents/buehlmann-et-al-2014-currbiol.pdf), half of them at 3.3 m and none beyond 5.9 m. And they notice it only downwind, and on the other side pass it within centimetres. The reach is not to scale: at the size of a real ant the whole surface is about 60 cm across, and every ant would smell everything. (In v0.3 and v0.4 there was no wind. Food smelled 4 tiles all round, which is about as large an area.)

**The wind turns** about every `wind_turn_interval`, 3 minutes, by up to 120° to either side, and takes half a minute over it. So food that nobody could smell comes into reach, and other food drops out of it. **Scouts walk across it,** as those desert ants do: the smell lies in long strips, and that is how to come across most of them. The wind only carries the smell of food. Trails and alarm stay where they are.

It finds home, the entrance it came out of (§10.3), without a trail, in a straight line: real ants [keep track of where their nest lies](https://en.wikipedia.org/wiki/Path_integration).

**It goes round stones and twigs** (v0.4, §10.1), along their edge, as real ants [follow walls](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC1602045/). It turns to the side that it leans to anyway, and keeps to that side until its way is clear. The shapes have no hollows and there is always room between two of them, so this needs no pathfinding either, and nobody gets stuck.

**In the nest ants go by distance fields.** A single flood-fill outward from an entrance gives every ant "downhill is out" for free, with no per-ant pathfinding. Every entrance has one, and so has the granary, and in v0.4 the next spoil and the next bite. Recomputed when terrain changes.

**One field is recomputed on a tick, and they take turns** (v0.4). All of them spread along the same net of outline pieces (`sim/outline_graph.gd`), which is kept and only worked out anew around what was dug. Before that each field explored the whole outline by itself. In a nest with twelve chambers and three entrances every bite that opened then took 577 ms, which on a phone is a freeze. Now the longest tick is about 20 ms. For the few ticks until a field has had its turn, an ant that stands right where something was dug waits.

The flood runs along the outline, and across every gap an ant could step over (§6.1), because that is where ants go. Open air is not a way through: a chamber's ceiling can be close to its floor and still a long crawl away. So at every point of the outline an ant knows whether to go one way, the other way, or across. Reaching the granary is a second field of the same kind.

A\* is not implemented in v1. If a case appears that genuinely needs it, that is a decision to bring back, not to solve inline.

### 6.4 Carrying

- One item at a time. Food, or a larva. Corpses deferred.
- `carry_speed_mult` ≈ 0.55, plus a turn-rate penalty.
- Items may be dropped anywhere. Dropping a larva in a tunnel to deal with something and coming back for it is intended texture.
- **The player's ant takes things up and puts them down at the touch of a button** (v0.5, `sim/handling.gd`, §11.1): a crumb from a source or out of the store, a crumb or a larva that lies about, always one at a time. In v0.3 and v0.4 it picked up a crumb by itself when it walked onto food, and put it down by itself in the granary. (From v0.4 workers carry spoil too, but never the player's ant.)
- A crumb that is put down on the way lies there until a worker comes across it and takes it to the store.

### 6.5 Spatial queries

All neighbour queries go through one interface. Implementation starts as a uniform grid reusing the tile grid, and is swappable.

```gdscript
# sim/spatial_index.gd
# Everything needing neighbour queries goes through this and nothing else.
# Implementation is swappable — uniform grid now, quadtree later if profiling
# ever justifies it. No caller should know or care which is behind it.
func get_ants_near(pos: Vector2, radius: float) -> Array
```

---

## 7. Ants

### 7.1 Data

Every ant has an id, age, caste, current behaviour state, carried item, position, normal, and facing. Identity is cheap — 80 ants with full records is a few kilobytes.

There is **no per-ant inspector UI, no visible names, no stats screen** in v1. The data exists; the interface does not.

Ants do not die of old age in v1.

### 7.2 Castes

Assigned at birth from the current ratio. Not switchable at runtime.

**Worker**
- Digs, widens, hauls spoil
- Carries food and larvae
- Lays weak forage trail on successful return
- Cannot fight. Ever.
- **Forage scent:** follows it uphill
- **Alarm scent:** leaves whatever it is doing in the nest, grabs the nearest larva that nobody has and carries it *away* from the worm: out by an entrance that the worm is not using, and if there is none, to the far end of the chamber that is furthest from it. It never carries one past the worm. When the alarm has faded it brings the larva back to bed. In some species raided ants [pour out of the nest, each bearing a larva, and return slowly when the raid has passed](https://ants.biology.utah.edu/genera/stenamma/species/alas/alas.html)
- **The worm in sight:** runs from it, and raises the alarm

**Soldier**
- Fights
- Cannot carry brood
- **Forage scent:** ignores it
- **Alarm scent:** moves toward the source and attacks what is there. [Real ones are fetched by a scent trail too](https://pubmed.ncbi.nlm.nih.gov/1198097/). If the alarm comes from outside, soldiers wait for the worm inside the entrance and are all at it as soon as it puts its head in. When they went out to it they met it one by one, and an early alarm did more harm than good. The largest soldiers of a real ant do the same when army ants come: they [retreat into the nest and block the entrance with their heads](https://pmc.ncbi.nlm.nih.gov/articles/PMC3014660/) They only dare to bite where there is enough alarm, because the worm's scent keeps them off (§9).
- **The worm in sight:** goes for it at once and, if it dares, bites whatever part of it is nearest. Soldiers that hang on to it also hold it back: enough of them hold it fast, and fewer only slow it down

**Queen**
- Not an ant like the others. Until the second round of v0.5 she never moved. Now she **walks** (`sim/queen.gd`), on the floor of her chamber.
  - **She follows the brood** (v0.11). When more than half of the larvae lie in another chamber she goes there, along the walls like everybody else, at `moves_speed`, with three workers around her: one ahead and two behind. She is heavy, so she goes round by the wall rather than step across a gap. Where she arrives is her chamber from then on. So you move her by moving the brood.
  - She **strolls**, slowly: to the brood, to her own place, or anywhere. In between she stands for about `rest_time`. She stops for an ant that she meets.
  - She **lays wherever she is,** and stands still for it. Nobody lays while they eat or run.
  - She **gets away from the worm** when it is near, and from alarm when she smells it, to the end of her chamber that is furthest from it. She is slower than the worm, so it still catches her. But soldiers that hold it back give her time. While it has its teeth in her she cannot go on.
  - She **comes to your ant** when that is close by with a crumb, and waits in front of it. She does not take the crumb by herself: the button gives it to her. At the store she leaves the ant alone. If both the store and she are in reach the button is for the nearer one.
- Lays for what she eats. Workers bring it to her, and the more food comes in, the more often (§8.3). If nobody feeds her she starves.
- **You can go on as her** (since v0.14; until then "Cannot be possessed"). You lead her through the nest and lay eggs where you want them (§7.4).
- **A young one is slender** (v0.14), six tenths as long as an old one, and fills out within five minutes once she is fed (§8.7). Until then a young queen turned into an old one from one moment to the next.
- When she dies nobody takes her place, and there will be no more larvae (§8.5).
- She must not be mistaken for one of the others (`game/queen_renderer.gd`): she is two and a half times as long as a worker, reddish brown where they are near-black, and has a heavy thorax and a swollen abdomen with pale stripes across it, which slowly breathes. Black garden ants are the model: their queens are [up to 9 mm long, with brown stripes on the abdomen](https://en.wikipedia.org/wiki/Black_garden_ant), and their workers 3 to 5 mm.
- In the hand-made nest her own place is beside the brood in the lowest chamber.

**Gardener**, only among leaf-cutters (v0.13, §8.10)
- The tiny ones, six tenths as long as a worker. They chew leaves, lick the garden clean, pull mould out, and feed the larvae and the queen, day and night
- Leave the nest only when your thumb steers them, and carry nothing but fungus, leaves that lie in the garden, and larvae
- In real leaf-cutters [the smallest workers tend the garden and the brood, and larger ones cut and carry](https://link.springer.com/article/10.1007/s00265-023-03344-4), while [the largest defend the nest](https://en.wikipedia.org/wiki/Leafcutter_ant)

**Nobody sets the share of soldiers** (decided on 24 December 2026; the first plan was a slider). It is `soldier_ratio_default` of all new ants, one in five, while all is quiet, and rises to `soldier_ratio_most`, one in two, the more alarm there has been in the last ten minutes or so, false alarms included. So the player steers it by the alarm they lay. Real colonies [raise more soldiers once they have noticed foreign ones nearby](https://agris.fao.org/search/en/records/65de2f320f3e94b9e5cb80bc).

**But soldiers keep each other in check, and help out** (v0.13, `sim/colony.gd`). After many alarms a colony could have 15 soldiers and three workers. Soldiers brought in nothing, so it starved. "How does it work in nature?" was the question, and then: "Both, as in nature".
- **The more soldiers there are, the fewer are born.** From one soldier for four workers on the share falls, and there are never more than one for two (`soldiers_per_worker_most`). In real big-headed ants [grown soldiers keep larvae from becoming soldiers](https://scholars.duke.edu/individual/pub901318).
- **When workers are scarce soldiers do their work.** With fewer workers than soldiers (`soldiers_help_below`) those fetch food, feed the larvae and the queen, clear dirt away and look after the garden, as long as there is no alarm. When there are enough workers again they go back to guarding. Wilson took the small workers out of colonies of big-headed ants, and [within an hour the big ones cared for the brood, at more than a hundred times their usual rate](https://www.doi.org/10.1007/BF00293108).

### 7.3 Behaviour states

Minimal set for v1:

`IDLE` · `FORAGING` · `RETURNING` · `DIGGING` · `HAULING_SPOIL` · `CARRYING_BROOD` · `FLEEING` · `ATTACKING`

And since 25 December 2026 `CLEARING` (§7.5), `CALLING` (§7.6), `NURSING` (§8.2), `SWARMING` (§8.7), and `PULLING` and `BRINGING_MEAT` (§8.8). More came with nearly every version, such as `COMMUTING` with v0.14, for whoever goes over to another nest of the colony (§8.12). All of them are in `sim/ant.gd`.

Idle ants wander the nest and drift toward the strongest scent, resting in between. This is not filler — it is what makes the colony look alive and what makes trail formation visible.

**Few workers scout, the others follow** (v0.3, `sim/foraging.gd`):

- After a rest an idle worker may go out by itself, with a small chance (`scout_chance`). A **scout** pays no heed to trails until it has found food, so there is always somebody looking for more.
- Any other worker goes out when it comes across a trail in the nest. The stronger the trail, the likelier (`join_scent`).
- One that has brought food goes straight back for more, by the trail it has just laid.
- One that has found nothing stays at home for some minutes (`discouraged_time`). Otherwise the trail to a source that is used up would keep sending the whole colony there. Real foragers that keep failing [go out less, too](https://pubmed.ncbi.nlm.nih.gov/17629482/).
- Once the store is empty, workers go out by themselves the hungrier they are, whatever they found last time. Real ants go out [the more often the hungrier their colony is](https://elifesciences.org/articles/77659).

**When it does not go out, an idle worker may work in the nest** (v0.4): it digs if it is crowded (§4.4), or it hauls spoil (§4.3), or it fetches a larva that lies about (§8.2). A tunnel that has been closed comes before all of that (§4.6).

Soldiers are idle as long as there is no alarm.

### 7.4 Possession

- The player possesses **workers only** in v1. Soldier possession is deferred. (Since then soldiers, gardeners and the queen have come, see below.)
- **No voluntary switching.** The player cannot body-hop to another ant at will. (But for the button that goes on as another caste, see below.)
- On death: **instant swap to the nearest ant**, no delay. If the worm did it, to the nearest that does not see the worm (v0.5), or the player would be eaten again and again. There is a burst of alarm where the ant died.
- The possessed ant **reverts to normal AI** while the player is away. The view goes along with the ant, so so far that is only while the whole colony is watched (§12). Taken back, it stops and waits for the thumb.
- **Nobody ever is one of the rivals** (v0.14). Their first worker used to count as the one who is steered over there, and when she came into your nest on a raid you went on as her. And as long as anybody of your colony lives you are somebody.
- Possession is **retained across scene transitions**. The ant walks through the entrance and appears on the other side, still possessed.
- It is **one of the colony's workers**, the first, and starts in the top chamber. It eats by itself, and starves as the others do (§8.6).
- Visual marker: a reserved hue used by nothing else in the game, plus a subtle outline. The rule is that the player must find themselves on a busy screen in under half a second. The hue is cyan: an outline up close, and a ring as well from far away. The marked ant is drawn over all others.
- **On the surface a notch beside the outline points home,** to the nearest entrance, while that is off the screen. The view shows only 13 × 6 tiles of it, and real ants [keep track of where their nest lies](https://en.wikipedia.org/wiki/Path_integration) (§6.3). It is part of the ant and not of the screen, and it says nothing about how the nest is doing: that is what the entrance glow is for (§10.4). In the nest there is none.

---

**As a soldier** (since 25 December 2026). When there is a soldier within `go_on_reach`, three tiles, and your ant has nothing in its jaws, there is a round button with a soldier on it beside the other one (`game/hud/caste_button.gd`). A tap makes you go on as the nearest of them. While you are a soldier it shows a worker, and makes you one again. The ant that you leave lives on by itself. (At first the button for everything else did that, when there was nothing else to do beside a soldier. But soldiers are mostly with the larvae, and there it is for taking up a larva. So nobody found it.)

- A soldier bites the worm, wherever its body is within reach, for as long as the button is held. It never shies away, as the others do.
- The worm hurts the one that is nearest to its head. So it pays to bite its tail. There is no bar for a soldier's health either: the edge that marks your ant gets redder the more it is hurt.
- A soldier carries nothing, closes no tunnels and does not dig.
- When your soldier dies you go on as the nearest worker, as ever. Only if there are none left is it another soldier.

**As a gardener** (v0.13). Among leaf-cutters the same button goes on to the next of the three sizes: from a worker to a soldier, on to a tiny gardener, and back to a worker, as far as there is one near. A gardener is small and fits everywhere, but outside she can only drink and carry a larva.

**As the queen** (v0.14, "Queen whenever you like"). She is the last in the round of that button: worker, soldier, gardener, queen, and a worker again, and whoever is not there is left out. Soldiers and gardeners have to be near, but to the queen it leads from wherever you are in her nest. What you can do as her is "Walk and lay" (§8.7). From her you go back to the ant that you were before, or if that was a soldier or a gardener, to the worker nearest to it.

### 7.5 The dead

Since 25 December 2026 what has died is food (`sim/remains.gd`). Wood ants [eat their dead when food is short](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC7578781/), and here all of them do. (Since v0.10 dead ants are eaten only when there is hardly any meat, and carried to the waste heap otherwise, §8.9.) An ant lies where it fell, on its back, with one crumb on it (`crumbs_per_dead_ant`), and a worm with up to `crumbs_most`, 30, less for a small one. Outside foragers smell it as they smell any food. In the nest idle workers carry it to a store, and since v0.9 to the larder, because it is meat (§8.8). A worm gets thinner as they do. After `remains_last`, four minutes, what is left has withered. Of a worker that the worm has swallowed nothing is left.

**Nothing stays on a wall** (v0.14, `NestSim.tumble`). Ants that had died in the shaft lay there in the air, where they had clung to its wall, and a piece of meat stayed wherever it was let go of. Now whatever is let go of in the nest falls, faster and faster, and tumbles down slopes and over ledges until it lies on a floor: the dead, crumbs, meat, husks and insects.

So a worm that you kill is worth a lot: the first one eight crumbs, more than a colony starts with.

### 7.6 The ant that fetches you

Since 25 December 2026, when there is alarm in the nest and your ant is outside, more than nine tiles from any entrance, one worker runs out to it (`sim/messenger.gd`), with waves of alarm round its head. When it has found you it runs home ahead of you, and waits if you fall behind. Real ants lead each other in a similar way, in tandem: the one in front [does not go on until the other has caught up](https://www.scientificamerican.com/article/teacher-ants-show-student/). The next one comes no sooner than `messenger_rest`, 45 seconds, later.

Since v0.11 one that has seen the scout of the rivals on your hill, or a raid of theirs, comes too, by itself (§9.2). Its waves are violet. It finds you in the nest as well, and then runs ahead of you to where the strangers are, if that is near your hill.

**It drums, and an arrow shows where the danger is** (0.11.6). Decided by a card after playing (§15.10): "Buzz and arrow". Until then the waves were the only sign, and easy to miss.

- **From 3.5 tiles (`messenger_felt_from`) your ant feels it drumming,** and the phone buzzes: once for a scout of the rivals, and three times for anything worse. Carpenter ants [drum when there is danger, and others feel it from 10 to 30 cm away, and at most from 90](https://link.springer.com/article/10.1007/BF00299196).
- **From then on arrowheads beside your ant point there,** beyond the notch that points home: red for alarm at home, and violet for the rivals, one for their scout and three for a troop. They move along with the strangers. If the danger is in the nest and you are outside, or the other way round, they point to the nearest hole. They are gone as soon as you can see it yourself, or when it is over.
- **Worse news take the place of others.** One that comes because of a troop is not kept waiting by one that has only seen the scout. With the same news the next one comes `messenger_rest` seconds later, and not at all as long as you know.

- **From one nest to another** (v0.14, §8.12). If you live in another nest of your colony the ant runs all the way over to you, and drums at the hole if you are inside. So you hear of it as late as it takes her to get there.

### 7.7 Age

Since 25 December 2026 ants grow old. Each lives for `life_min` to `life_max`, 40 to 70 minutes. One that has just come out of its pupa is pale brown and gets darker within about a minute, and one that is old gets greyer. So a colony has to go on raising ants to stay as large as it is. The player's ant grows old too, but does not die of it for as long as the player steers it.

## 8. Colony economy

### 8.1 Food

- **Discrete on the map** — visible crumbs that can be picked up and counted.
- **Aggregated into a pool once deposited** in the granary chamber.
- **There can be up to four stores** (v0.7). A crumb that the player puts down on the floor of a chamber with room for a heap, away from any other store and from the brood, is the first of a new one. Until v0.11 the others brought their food to whichever store was nearest. The colony's food is still one pool, but whoever takes a crumb takes it from the store that it is at, and so does the worm. Ants that want one go to the nearest store in which there is any.
- **Like comes to like** (v0.11, `sim/hoarding.gd`). "How do the player set up a new foodstore?" Everybody brings food to one store now, wherever they come in: to the largest heap, and that one lies near the top of the nest counts for `likes_top` crumbs, 15 at the very top. Rain gets into the lowest chambers first, and the granary of a real nest lies in the middle depths as well. **You tip the balance with three crumbs** (`tips_from`): from the third that you lay in another chamber on, everybody brings theirs there. The button shows how many are still to come. Then three workers at a time (`movers`) carry the old heap over, crumb by crumb, which takes some minutes. Those crumbs leave no trail, because they say nothing about food outside. While the store that you have chosen is under water they go to another, and come back afterward. If there is no dry one left they begin one in the highest chamber that is.
- The granary is a real location with real contents. The worm can raid it. A location worth defending is worth more than a number.
- On the surface it lies in **sources**, crumbs close together. There are always as many sources, but some of them are empty. Food smells, so that ants find it from a few tiles away (§6.3).
- **The further from the first entrance, the more of it** (v0.4): `food_per_source` crumbs, 12 (20 until v0.9), at the least distance, and evenly more beyond it, up to `food_per_source_far`, 48 (80 until v0.9), in the corners. So the way out there pays.
- Since v0.9 this is about what is stored in crumbs. Two more kinds of food come home in ways of their own (§8.8).
- **Crumbs are of six kinds** (v0.10, `sim/crumb.gd`), and each source has one of them: seeds of grass and of sunflowers, nuts, berries, mushrooms, and crumbs of bread. A crumb keeps its kind in the jaws, on the ground and in the store until it is eaten. Small seeds and berries lie near the nest rather, and nuts and bread far out.
- **Fresh food goes bad** (v0.10). Berries, mushrooms and bread are worth one and a half crumbs of seeds or nuts to whoever eats them (`fresh_fills`), but go bad after five minutes in a store (`fresh_lasts`). So whoever takes a crumb from a store takes the oldest fresh one first. Seeds and nuts keep: they are what a colony has when nothing comes in. Real harvester ants [store seeds of many kinds for later](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC5331987/), though not every kind of them lives on those when it cannot go out (§10.6). (I found no study of how fast fresh food goes bad in a real nest, so that number is made up.)
- Surface food respawns over time: one empty source grows back every `food_respawn_interval` seconds, however many are empty, and **somewhere else**, so there is always a new one to find. So that one number caps what the surface can yield, and with it the size of the colony: the 28 crumbs that one has on average, every 270 seconds, feed 52 ants, and every 135 seconds twice as many.

### 8.2 Brood

- **Egg, larva, pupa, adult** (since 25 December 2026; until then a larva became an ant at once). Of the five minutes that it takes, a quarter is for the egg (`egg_share`) and a third for the pupa (`pupa_share`). The words "larva" and "larvae" stand for all of the brood wherever the difference does not matter: in the numbers at the top, for carrying it, and for the worm, which eats any of it.
- **Larvae are fed by nurses** (`sim/nursing.gd`). Eggs and pupae need nothing, but a larva cannot get at the stores by itself. A worker fetches a crumb and gives it to up to four of them that lie close together. That lasts each `fed_lasts`, 45 seconds. After that it begs, does not grow and goes hungry. (Since v0.9 it only grows on meat, §8.8. On seeds, and on what a nurse has drunk, it stays alive.) In real colonies it is mostly the young workers that nurse and [the old ones that go out](https://pmc.ncbi.nlm.nih.gov/articles/PMC8388608/), so the older ones only do it here when a larva has gone without already. The player can feed them too, by the button.
- Larvae are immobile, fragile, and the entire point of the colony.
- Maturation: `larva_maturation_time` = 5 minutes since v0.5. It was 90 seconds, so there were never more than three larvae at once and often none, and a worm would have found nothing to eat (§15.4). The first three are of different ages, so the first of them is an ant after 75 seconds.
- **There are only so many beds** (v0.7), one for every 0.8 tiles of the nursery's floor that is free. When all are taken the queen waits, the number of larvae turns amber, and workers widen the nursery. So the wider it is, the faster a colony can grow. If a stone or another tunnel is in the way they dig another chamber further down for the brood (since v0.11: until then nobody dug anything in that case, and such a colony stopped growing).
- **The nursery moves down** (v0.7). When there is a chamber at least two tiles deeper with enough beds, that one is the nursery, and workers carry the larvae there. Enough is one for each of them and four more for those that are still to come, or as many as the present nursery has (since v0.11: until then they moved from a wide chamber into a narrow one). Until then the queen stayed where she was as well. In the nests of harvester ants [the brood is mostly in the bottom third](https://pmc.ncbi.nlm.nih.gov/articles/PMC528881/). For the worm it is a longer way.
- **Three larvae make a nursery** (v0.11). The same rule: when you have laid three larvae in a chamber with at least four beds, all the others are carried there, however high up it is. For two and a half minutes nobody carries them back while you fetch the next, unless there is alarm, water or frost. That one stays the nursery until you choose another. Before, one larva was enough, but only right below a roof (§4.10), where it is warm.
- **They lie in beds** on the nursery's floor (v0.5, `sim/brood.gd`), and never on the ramp of a tunnel that leads away from it at a slant, nor stacked up through the ceiling (v0.14). The queen lays behind herself, and an idle worker takes the young one to a bed. One that lies anywhere else is fetched too. A larva that is carried, or lies outside, does not eat or grow. If there is a hole in the middle of that floor, as the worm digs them (§9), the brood lies beside it, on the side with more room.
- Starvation: larvae die after roughly 2× maturation time without food.

### 8.3 Birth

**The queen lays for what she eats** (since the second round of v0.8, §15.7). A crumb is good for two eggs (`eggs_per_crumb`), and nobody lays without eating. She cannot go to the stores herself, so a worker brings her a crumb (`sim/nursing.gd`), and she turns to it and eats. Nurses go to her before they go to the larvae.

**With three kinds of food she lays for meat** (since v0.9, §8.8): one egg for a piece. A seed only keeps her alive. She is due the next piece while the ants are well fed, at most every `egg_interval`, more slowly the hungrier they are on average, and not at all once they go hungry or once the stores and their crops would not last them another two minutes. The larvae come first: she only gets a piece if there is enough for those that want one. What follows was the rule until then, and still is when there are only crumbs.

**How often she is fed goes by the food that comes in, not by what is in the store.** What comes in beyond what the ants eat is what there is to raise larvae on. She is due another crumb as soon as that has paid for two more ants, with all that they eat until they are grown and what she eats for them, and at most every two `egg_interval`. What comes in is averaged over about the last `intake_time` (10 minutes).

**And she gets hungry.** When four tenths of the time are over that she can live without food (`queen_due_from`; `queen_starve_time`, 10 minutes), somebody brings her a crumb in any case. If food is short she comes first: the last crumb in the stores is hers, and a worker that comes home with one takes it straight on to her. If nobody feeds her she starves, and then the colony has no queen (§8.5). While there is alarm nobody feeds her. The hungrier she is, the thinner her abdomen.

**She counts on only part of it** (`intake_trusted`, since v0.3). Food comes in bursts now: a lot while a source lasts, and little until the next is found. A queen who counted on the bursts raised more ants than the lean times fed. After two hours the store ran dry, and half an hour later 40 of 90 ants had starved. What she does not count on fills the store, and that is what the lean times are lived on.

So a colony grows to what its food can feed for good, and stays there. When less comes in she is only fed so that she lives, and the colony lives on its store. **The player can feed her too** (v0.5). A crumb that they bring her instead of taking it to the store makes her lay two eggs at once, whatever comes in. So the player chooses between a fuller store and faster growth, and can overdo it: nothing says that there will be food for the ant that comes of it. Only a lack of room keeps her waiting. In real nests workers [feed the queen all the time and take away the eggs she lays](https://www.eurekalert.org/multimedia/917367).

Real queens go by incoming food as well: ants fed only a quarter as often [lay fewer eggs](https://zenodo.org/records/12671226), and harvester ants that cannot forage [leave their seed store alone while their larvae starve](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0166907).

Two other rules were tried in v0.2 and dropped. A queen who lays on a timer, as long as there is food for one larva, overshoots, and then half the colony starves. One who waits until the store would last another 15 minutes does the same when there is twice the food.

**The queen waits while the nest is crowded** (v0.4). Every ant and every larva needs `room_per_ant` square tiles of open ground, 3 to start with. If there is no room for one more she lays when there is, and a worker starts digging (§4.4) — room is a **lag** on growth, not a ceiling. Whatever the player digs is room too, so digging ahead spares the colony the wait. The first plan was that only larvae need room, but there are never more than three of those at once. In real nests it goes by the ants as well: [the more workers, the more they dig](https://pubmed.ncbi.nlm.nih.gov/15517133/).

### 8.4 Population ceiling

Not enforced by a hard number. The ceiling emerges from food yield and map size, landing near 80 ants.

**About 80 is there to keep the simulation light.** It is not a goal in itself. Measured in v0.3, on one 2.1 GHz server core and not on the phone, a tick takes 0.9 ms with 83 ants and 2 ms with 163, and a frame has 16 ms. So there may be room for more, once the phone has been measured too. The number to change then is `food_respawn_interval` (§8.1).

No cap displayed in the UI, no artificial wall. The colony simply cannot feed more than the map supports.

### 8.5 Fail conditions

- Zero ants remain, in any of its nests (§8.12). Then its life is shown once more (§15.5), that of the nest that has been there for the longest.
- The queen dies when the worm kills her, or when nobody feeds her for ten minutes (§8.3).
- When the queen dies nobody takes her place, and there will be no more larvae. Until v0.6 that was the end. Now the colony lives on until its last ant is gone, and as soon as she is dead a button in the top right corner leads to the start picture. The number of larvae turns amber. (Since v0.14 that button only comes when there is no queen left in any nest, and you can also raise a young one in time.)

### 8.6 Hunger

**Food is really eaten** (since the second round of v0.8, `sim/eating.gd`). Until then every ant lived off the stores from wherever it was, and the heap just shrank. Now somebody takes every crumb that goes:

- **At the heap.** An ant that has used up nearly half of what it can live on (`eats_from`) goes to the nearest store and eats a crumb there. That is about three times as much as it needs. The rest stays in its crop, for others.
- **From mouth to mouth.** A hungry ant (`begs_from`) that meets one with something in its crop gets it from her. They stand head to head for a moment. So two or three ants that come to the heap feed all the others. Real ants do the same: foragers carry food home in the crop, their "social stomach", and [what each of them brings reaches almost every ant of the colony](https://pmc.ncbi.nlm.nih.gov/articles/PMC6681937/).
- **Outside** ants eat where they find food, before they take a crumb home. They come home with a full crop as well. One that is too hungry gives up looking, and goes home to eat.
- **Larvae and the queen** cannot come to the heap. Nurses bring them their food (§8.2, §8.3). What the larvae leave of a crumb the nurse keeps in her crop, and as long as there is enough in there she feeds the next ones from mouth to mouth.
- **When the stores are empty ants share evenly.** If two meet of whom one has clearly more in it than the other, it gives as much as makes them even. And an ant that is about to starve eats the crumb that it was carrying home.
- **While there is alarm nobody eats,** but for those who would starve before long: from three quarters of the way there on they do, unless they see the worm (v0.13). A worm that got on very slowly had kept a whole nest in alarm for over two minutes, and five ants starved beside a full store.
- **Each ant can go its own time without food,** from `ant_starve_time_min` to `ant_starve_time_max` (2.5 to 7.5 minutes to start with). It is drawn at birth and stays with the ant for life. In a shortage the leanest die first, which leaves more for the others, so a colony shrinks to what its food supports. If all ants were alike they would all starve in the same minute.
- **Your ant eats by itself,** whenever it stands at a heap or at food outside, without stopping, and others feed it as it passes. It lasts `yours_lasts`, a little over eight minutes, longer than any other. So you only notice hunger when you stay far out: after five minutes its outline begins to fade, and it gets slower, down to half its speed (`faint_from`, `faint_speed`). In the end it starves like any other.

### 8.7 Young queens, and founding a nest

Since 25 December 2026 (`sim/swarming.gd`, `sim/kin.gd`), and since v0.11 you fly the young queen yourself (`sim/founding.gd`). Raising young queens is what a colony is for, and most new colonies [begin with one that has flown off](https://ipm.ucanr.edu/TOOLS/ANTKEY/biolcol.html). Since v0.14 she founds on your own land, where she could only go over the edge to other land before, and her nest and yours are one colony (§8.12). A game that begins with a queen alone goes by the same rules, step by step.

- **You raise the young queen** (since v0.11, `sim/rearing.gd`): "You raise her", by a card on 28 December 2026. Give one larva five whole pieces of meat (`pieces`) and it becomes a queen. The button shows a larva, what becomes of it, and how many of the five it has had, and with each it gets larger. A larva that has had some gets the next one, too, whichever lies nearer. After each piece it stays a larva for a minute at least (`piece_lasts`), so that there is time to fetch more. When it has had enough a ring of light goes out from it, and its pupa has buds where the wings will be. You choose when, but the meat is missing elsewhere: another larva needs three pieces until it is grown. In real Florida harvester ants, larvae that are ["fed more insects than seeds are more likely to become larger individuals (queen>large worker>small worker)"](https://www.sciencedaily.com/releases/2008/10/081021093944.htm). **If you stop too early** she becomes an ant like the others, but larger by 5% for each piece (`larger_by`), and lives longer by as much.
- Until then a colony raised one by itself from 30 ants on, by an egg that was laid as a queen, who ate three times as much. In half of the colonies that was too late for the first hour. With `queens_from` above 0 it still does. In each nest there can be one young queen at a time, and none as long as one that you have not flown is looking for a place.

**You fly as the young queen** (decided by cards on 27 December 2026): "I fly as the queen", instead of a nest that is founded without you. Queens of the Florida harvester ant do all of it: they [fly after heavy rain, mate on the nest that they come from, fly off or walk away, and raise their first young shut in, on their own fat and wing muscles](https://en.wikipedia.org/wiki/Pogonomyrmex_badius).

1. **When a rain has just stopped** ("don't they come out right after a rain?") she walks out on the hill, by day and in the warm half of the year (`after_rain`). In a game without rain any quiet warm day will do. Winged males from other nests fly in (`males`).
2. **A button with wings** comes up wherever your ant is, with a ring that shows how long she waits, two minutes (`waits_for`). One tap, and you go on as her. If you do not take her she flies off alone, and three minutes later (`founding_time`) there is a nest with four workers somewhere on your land, if there is room for one (`settlers_start`).
3. **She stays among the males** for a few seconds (`mates_in`), and the ring on the button fills. Then the button takes her into the air.
4. **You steer her with the thumb,** as when an ant walks, only faster and over everything. She turns in a curve, and never stops. The view goes back, so that one sees almost three times as far to each side, and her shadow shows where she is. The ring on the button is the strength that her wings have left, enough for a minute (`flies_for`). Then she comes down by herself, and with the button sooner.
5. **A bird hunts her.** One only sees its shadow, a swallow's, which glides over the land, and before that a red mark at the edge of the screen where it comes from. It cannot turn as sharply as she can, so whoever turns aside when it is close gets away, and whoever flies straight on is caught about half the time. Swallows and swifts [do eat flying ants](https://bioone.org/journals/Acta-Ornithologica/volume-35/issue-2/068.035.0201/Diet-of-Swifts-Apodidae-and-Swallows-Hirundinidae-During-the-Breeding/10.3161/068.035.0201.full): in a study at the airport of Barcelona [31 of 72 swifts had some in their mouths](https://pmc.ncbi.nlm.nih.gov/articles/PMC13234191). And in Florida [many hunters went after young fire ant queens in the air, and others on the ground](https://scilit.com/publications/9b1b33a8d9d39020ee98eff38e878db8).
6. **You look for a good place yourself.** A nest needs some room: 26 tiles to the next hole of your colony and 28 to one of the rivals, and no stone, tree, puddle or edge right beside it (`Founding.has_room_for_nest`). A golden arrow beside her points to the nearest place where there is, and over such a place she has a golden edge herself. Whether it is a good one is up to you: dark ground is rich, and also softer (`rich_softer`), and food, plants and puddles are there to be seen.
7. **On the ground there are only those who live there.** Near the hill of the rivals their workers attack her if they come across her, and far away from it nobody does. Until v0.14 four strangers came wherever she landed. "4 random ants appear from the edge of the screen to kill her, why?" They were Claude's own idea. (In a study in Florida [others attacked most of 613 queens that had landed](https://jes.kglmeridian.com/downloadpdf/view/journals/ents/41/4/article-p394.pdf).) She throws off her wings with one press, and breaks the ground open while the button is held, for five seconds on poor dry ground and less on rich or wet (`breaks_in`). Her outline turns red the more she is hurt. She can also run.
8. **You dig the first chamber by strokes, and what you dig out lies there as loose dirt** (since v0.14). The button takes a load of it. As long as the shaft is open she can carry that outside, where it is a hill. What comes out of the chamber she puts into the shaft from below, load by load, each with a tap, and three loads close it (`loads_to_close`). Lumps drawn in the shaft show where the earth belongs: right above the ceiling of her chamber, from when that has two tiles of floor, and faintly also while she has nothing in her jaws. Small handfuls add up. **But it does not matter how the shaft gets closed** (since v0.14.3). She is shut in as soon as nobody can get to her any more: behind those three loads, behind a place that has been filled up (§4.6), or behind three tiles of loose dirt, wherever that lies and however it got there. Then the button offers the fungus and the eggs wherever the floor is clear. Until then only three full loads in one certain place counted, which could be far up and out of sight. "Even when the hive was closed, there was no button to lay the fungus or eggs." Dirt that she has put down somewhere she can take up again, and she feeds her larvae also if she has opened the shaft meanwhile. Real leaf-cutter queens [carry the soil of the shaft out and pile it around the hole, and close the shaft from inside with what they dig out of the chamber](https://cob.silverchair.com/jeb/article/215/10/1642/10736/The-determination-of-nest-depth-in-founding-queens).
9. **You decide how many eggs she lays, and where.** All that there is to eat is her own body, which is good for 50 meals (`queen_body`): each egg takes one, and each larva wants three until it is grown (`first_meals`). **And she lives on it herself** (since v0.14.4): one meal goes every 20 seconds (`keeps_her_for`), from when she has landed until her first worker is there. "the queen doesnt seems to starve either", and asked whether time alone should use her up: "Yes". Real founding queens [lose about half their weight while they are shut in, and only about half of that goes into their brood](https://pmc.ncbi.nlm.nih.gov/articles/PMC355912). So whoever is quick has enough for about ten eggs, and whoever takes four minutes longer for two fewer. One who does nothing at all starves after 17 minutes. She gets thinner the less is left, and the number at the top changes colour while there is still time for one worker. Until then she began with 40 and lived on nothing. The next one is ripe seven seconds after the last (`eggs_ripen_in`). With more eggs than she can feed the number at the top changes colour, because some will starve. Those that go hungry grow into small workers, who are slower and die sooner. Real first workers [are small as well, because the queen can only give them so much](https://antwiki.org/wiki/Colony_Foundation). In [a study of fire ants](https://www.bio.fsu.edu/~tschink/publications/1993-4.pdf) there were up to 30 of them.
10. **When the first worker comes out of its pupa, a little more than two minutes after she has shut herself in, nothing changes** (since v0.14). The nest is what you have dug, the brood lies where you have laid it, and nothing is there that you have not put there. You are still the queen. The others hatch one after another, and she feeds them on what she has left, by herself if you are somebody else by then. A small button shows the new worker: tap it, and the view glides over to her. Until v0.14 the screen went dark at that moment, and her nest was swapped for a ready one with food and brood in it. "Total disregard to what I built as the alate queen when normal game starts."

**As the queen, whenever you like** (since v0.14, `sim/queen.gd`): the button that goes on as a soldier leads to the queen of the nest that you are in, from anywhere in it, and from her back to a worker. **She walks and lays:** you lead her through the nest at half the pace of a worker (`led_pace`), away from a worm for instance, and lay an egg with the button wherever you want the brood to be, one for each piece of meat or fungus that workers have fed her. She does not go out, and carries nothing. In nature she then does nothing else either. As soon as you go on as somebody else she lives on by herself (§8.3). A young queen is slender, six tenths as long as an old one, and fills out within five minutes once she is fed (`fills_out_in`). She looks the same from above, outside, as from the side in her nest: until v0.14.3 she was a large worker with wings out there ("The new queen inside and outside the hive looks differet"). A real fire ant queen who has thrown off her wings [gains weight, and swells as her ovaries grow](https://pmc.ncbi.nlm.nih.gov/articles/PMC12333097). When that happens in one who founds a nest I did not find, so the five minutes are made up.

If she dies on the way you are back at home, and you can raise another one. In nature [up to 99 of 100 young queens of harvester ants die](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC2803755/). The first nest lives on without you all the while.

**The numbers.** A scripted player who does it well has the first worker a little more than two minutes after she has shut herself in, and eight or nine in the end. Half an hour after that first worker a colony that has begun with a queen alone, without rivals, has 22 ants in the default game, 20 with harvesters and 16 with leaf-cutters, in five nests each. None of them died out, but worms killed three of the 15 queens, all of them leaf-cutters. That is about half as many ants as in v0.13, when her nest was swapped for a ready one (38 to 40, 28, and 25 to 30), and was to be expected: "isnt A closer to nature?" In the first numbers of 0.11 she came late: a colony has 30 ants in autumn at the earliest, and she flies in the warm half of the year, so she waited on the hill from minute 40 on, in half of the colonies. Since you raise her yourself you choose when. The larder lies beside the larvae, so five pieces take about a quarter of a minute, and a large nest begins with sixteen. One that comes out of her pupa in autumn or winter waits in the nest until spring. (The harvester ant of Spain, *Messor barbarus*, flies [only after rain too](https://pmc.ncbi.nlm.nih.gov/articles/PMC13234191), and is said to do so in September and October.)

In the tuning file these are the sections `flight`, `founding` and `queen`. Without the first two she flies off by herself on any quiet day. The Colony panel has a button that sends a young queen at once.

**Decided without asking, and still to be asked:** that breaking the ground open is done by holding and not by strokes (outside a stroke cannot be told from steering), that she cannot take off again once her wings are gone, the numbers for the bird, and one young queen a year for each nest.

### 8.8 Three kinds of food

Since v0.9 (`sim/foods.gd`, `sim/insect.gd`). Until then there were only crumbs, and a colony lived on whatever it found. Real ants need two things: [sugars are what the workers live on, and protein is for the larvae](https://pubmed.ncbi.nlm.nih.gov/19345104/), and colonies with larvae [go for food with protein first](https://www.eurekalert.org/news-releases/498156). So it matters what you look for, and not only how far you go. Each kind also comes home in a way of its own:

- **Sweet drops** are for the ants themselves. A drop lies on a fallen leaf, and 14 ants can drink their fill there (`drop_drinks`). An ant [carries that home in her crop](https://pubmed.ncbi.nlm.nih.gov/29506650/), two crumbs' worth, and gives it to the others from mouth to mouth. It cannot be stored. One sees who has drunk: her hind part is full, and shines amber between its dark plates, as real ones do. When a drop is used up its leaf lies there empty, until the wind carries it off and there is a new one somewhere else.
- **Seeds** are the crumbs that there have been all along (§8.1). They are carried home one by one, and keep. Ants live on them when there is nothing sweet. Since v0.10 these crumbs are of six kinds, and three of them do not keep (§8.1).
- **Dead insects** are meat. **Larvae grow on nothing else,** and the queen lays for nothing else (§8.3). A larva eats three pieces until it is grown (`meat_per_larva`), and an egg costs one. A beetle, a caterpillar or a fly has 16 pieces near the nest and up to 40 in the corners, and is up to four times as long as an ant.

**Several ants carry an insect home.** Whoever finds one takes hold and pulls. Alone she cannot move a large one, so after a while she bites off a piece and takes that home, and on the way she lays three times as much scent as with a crumb (`calls_for_help`). Others follow it and take hold as well, all round, and once there are enough of them they set off: at full speed with an ant for every six pieces (`pieces_per_ant`, `drag_speed`), more slowly with fewer, and not at all with less than six tenths of that. They go round stones. Real ants do both, [carry large pieces together and cut them up](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6397150/).

**At the entrance it depends on how wide that is.** Through a wide one the insect falls in, tumbles down the shaft to a floor, and is taken apart there. In front of a narrow one they all cut it up, and carry it in piece by piece. So an entrance that you dig wide (§10.3) gets meat in faster.

**The larder** is a heap beside the brood, at the end of the nursery's floor, so the nurses have it near. When the nursery moves (§8.2) there is a new one, and the old one is used up first. **You can choose another place for it** (since v0.14): "Can't change the location of meat storage". It is as with seeds and larvae: a piece of meat that you lay down in another chamber, where there is room for a heap, is the first of a new larder, the button shows how many are still to come, and from the third on everybody brings theirs there and carries the old heap over (`sim/hoarding.gd`). If you want it beside the brood again you choose that place in the same way. But whoever brings meat gives it to a larva that is waiting for some, or to the queen, on the way there. Whatever has died is meat as well: ants, and above all worms (§7.5). With 30 pieces (`enough_meat`) the others leave insects alone and look for the rest. And if the stores are empty a hungry ant eats of the meat, before she starves.

**You can do all of it,** and the button's sign says what: drink, bite off a piece, take hold, let go (§11.1). Your ant pulls like two (`your_pull`), and not toward home but wherever the thumb points. One that lies near the nest you can drag alone, slowly. For a larger one it takes others: bite off a piece and carry it home, and they come along your trail.

**Sweet food gets about the nest** (since v0.10, `sim/sharing.gd`). At first only hungry ants took it, and mostly nobody nearby was: "liquid food, once drunk, stays on the stomach and nothing else happens". Now whoever comes home with a full crop has four sips for others (`sips`), and ants who have nothing to do come for them, hungry or not, from six tiles away (`comes_from`), three at a time (`guests`). Each takes one, and her own hind part turns a little amber. Real ants pass such food on in small amounts, [the more the emptier the others are](https://pubmed.ncbi.nlm.nih.gov/29506650/), until all of them have some. A third number at the top, beside a drop, is what all of them have in their crops together, in crumbs: that is the colony's store of it.

To the player's ant they come when it stands still for a moment. While it runs it keeps what it has, so that it can take that to whom it likes: "They come and drink", and "I give it with a button". One press is one sip, for the queen if she is there, otherwise for larvae, otherwise for an ant beside it, and the sign says who gets it. A hungry queen comes to it by herself. A sip is worth half a crumb to her or to larvae: it stills their hunger, but they need meat to grow, and she for her eggs.

**Three numbers at the top** instead of one (§11.2), and three colours on the wind (§5.5): what you smell tells you what is there.

A colony begins with some meat, 16 pieces, or 8 in a small nest, and with two drops and two insects outside. In the tuning file all of this is one section, `foods`. Without it there are only crumbs, and everything is as it was.

### 8.9 What is left over

Since v0.10 (`sim/waste.gd`), decided by cards on 26 December 2026. Until then food that had gone bad and the dead were simply gone sooner or later.

- **A husk is left of every seed and nut** that is eaten at a store. It lies there, cracked open, until somebody carries it out.
- **Fresh food that has gone bad** (§8.1) lies beside the heap, with mould on it.
- **In spring seeds and nuts sprout in the stores** (`sprouts_in`). For a minute and a half (`sprout_keeps`) the larvae can eat them instead of meat, and nurses fetch those first. Real Florida harvester ants [cannot open large seeds, wait until they sprout, and give them to the larvae](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0166907). What nobody has fetched by then is waste.
- **Dead ants are carried out,** as [many real ants do](https://ijbs.com/v09p0313.htm). Only when there are fewer than five pieces of meat in the larder (`meat_is_short`) are they eaten (§7.5), as wood ants [do when food is short](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC7578781/). A dead worm is always food, because it is not one of them.

**Two workers at a time carry it out** (`tidiers`), a piece at a time, to a **waste heap**. They begin that seven tiles from the entrance (`heap_from`). Your ant can take a piece up with the button as well, and wherever it drops one outside, there the heap is from then on. Real harvester ants throw [the husks on heaps around their nest](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0166907), and [good seeds get spread that way too](https://doi.org/10.1007/s11258-005-9083-2). Outside it bleaches, and is gone after 25 minutes (`rots_in`). In winter, in the rain and during alarm nobody carries anything out, so husks pile up in the nest until spring.

A colony makes 30 to 60 husks in a year, and that costs it a worker for about a quarter of its time. It has as many ants as without.

### 8.10 The garden

Since v0.13 (`sim/garden.gd`), decided by cards on 31 December 2026 (§15.12). Leaf-cutting ants [grow a fungus on chewed leaves, and their larvae eat nothing else](https://en.wikipedia.org/wiki/Fungus-growing_ants). In the default game the garden is a second leg to stand on. In a game with leaf-cutters everything hangs on it.

- **It lies in a chamber of its own beside the brood,** and grows in tufts, half a tile apart, as many as the floor has room for. A colony that does both begins with five of them (`starting_tufts`), leaf-cutters with nine.
- **It grows on chewed leaves only.** A piece of a leaf that somebody has laid on it has to be chewed to pulp first, and becomes two pieces of fungus (`bits_per_leaf`). On a full tuft one takes fifty seconds (`bit_grows_in`), and longer on one that has hardly anything left. Without leaves it stays as it is.
- **A piece of it is as good as a piece of meat,** for a larva and for the queen. The number beside the white tuft at the top says how many there are to be had. The last bit of every tuft is never taken (`keeps`). Its floor is a step lower than the brood's, and a nurse who comes from there reaches up to the queen.
- **Workers do all of it by themselves.** Where there are no tiny gardeners (§7.2) two at a time see to it (`tenders`): they chew, they lick the tufts clean, and pull mould out. When it is nearly full they begin another one in the next chamber that has room for it. In a nest of the Texas leaf-cutter that was dug up there were [97 gardens](https://bioone.org/journals/Annals-of-the-Entomological-Society-of-America/volume-99/issue-5/0013-8746(2006)99%5b891:CEAMOA%5d2.0.CO;2/Complete-Excavation-and-Mapping-of-a-Texas-Leafcutting-Ant-Nest/10.1603/0013-8746(2006)99%5b891:CEAMOA%5d2.0.CO;2.short).
- **Mould is the only thing that harms it.** In a garden that nobody looks after a grey-green patch begins every two and a half minutes on average (`mould_every`), and only a quarter as often on tufts that have just been licked (`care_lasts`). It grows, spreads to the tufts beside it, and eats what is there. **But a bit always stays:** one healthy tuft of each garden never gets any, and the others grow again from there. In nature it is a mould of its own, *Escovopsis*, that [lives on nothing but these gardens](https://pmc.ncbi.nlm.nih.gov/articles/PMC22176), and ants [lick its spores off and weed out what it has got hold of](https://pmc.ncbi.nlm.nih.gov/articles/PMC3869688).
- **What has been pulled out is waste** (§8.9), and workers carry it out to the heap. In one kind of leaf-cutter that has its heap outside as well [every ninth ant that works out there has to do with waste](https://sro.sussex.ac.uk/id/eprint/27872/).

**All four things that were offered are yours to do,** and quicker than the workers:

1. **Pull mould out** by strokes into it, as when digging. Four of them clear a patch as large as a tuft (`weed_strokes`), where a worker takes six seconds. As long as there is some under your ant strokes do not dig.
2. **Chew leaves** by rubbing the thumb to and fro where one lies: twelve rubs a leaf (`chew_rubs`), a worker takes ten seconds.
3. **Feed with it.** The button takes a piece out of the garden, and gives it to a larva or to the queen. Five pieces make a young queen of a larva, as with meat (§8.7).
4. **Plant another garden.** Lay a piece down in a chamber with room for it, then a second and a third. As with crumbs and larvae (§8.1, §8.2) the others go on with it from the third on, and the sign counts along. One or two alone wither after two minutes.

**In winter** nobody brings leaves, so nothing grows, and the colony lives on what is there. In autumn the ants eat themselves fat on it as others do on seeds (§10.6).

### 8.11 Leaves for the garden

Since v0.13 (`sim/harvest.gd`). They come in "as with food now": now and then a worker begins at a plant by herself, and a piece that you bring home sends many others along your trail to the same plant.

- **A worker climbs up,** walks out on a leaf and cuts a half-moon out of it, with herself as the compass, in nine seconds (`cuts_in`), as real ones do (§10.11). Narrow leaves, such as those of grass and dandelions, she cuts right across. She carries it home upright over her, and lays scent on the way, as with food.
- **She drinks the sap that comes out,** and has her crop two fifths full when she sets off (`sap_share`). In a study of two kinds of leaf-cutters the workers [covered most of what they need by the sap that they drink while they cut](https://cambridge.org/core/journals/bulletin-of-entomological-research/article/direct-ingestion-of-plant-sap-from-cut-leaves-by-the-leafcutting-ants-atta-cephalotes-l-and-acromyrmex-octospinosus-reich-formicidae-attini/AF32CE2FBBD06C93D5FC3DE8287B1777).
- **Whoever follows a trail goes up the plant that has just been cut,** three at a time on each (`per_plant`), six in all (`cutters`). Pieces that have fallen or that somebody has dropped are taken along. And one who only looks for food begins at a plant now and then (`begins`).
- **They leave a weak plant alone** (`leaves_be`): one whose root has less than 45 % of its strength left. So it grows again (§10.11), and nobody eats the land bare.
- **How many go goes by how full the garden is.** With a full one nobody does, and with an empty one leaf-cutters send as many as they can spare. Tufts that have no leaf under them come first.
- **Leaf-cutters are more eager** (the section `leafcutters_start` in `data/tuning.json`): up to fourteen at a time, and they set out by themselves. Ten more plants stand near their nest from the beginning (`close_by`).

**What leaf-cutters live on:** as in nature, larvae and queen on nothing but the fungus, and the workers on sap and other sweet things that they find outside, and on a little fungus at home. Seeds and insects are of no use to them. They only take a seed to plant it.

### 8.12 Several nests

Since v0.14 (`sim/kin.gd`, `sim/commuting.gd`). "New queen doesn't need to go to a new map. I want satelite colonies on the same map." So your colony can have several nests on your land, as many as fit, which is about five with rivals there. [Many real ants live like that](https://antwiki.org/wiki/Polydomy). In those that were looked at closely [workers, brood and food go to and fro between the nests](https://ueaeprints.uea.ac.uk/id/eprint/61797/). Hairy wood ants have trails for that, on which ["workers carry food, nesting material, brood, and queens along these trails in both directions"](https://pmc.ncbi.nlm.nih.gov/articles/PMC4160112), and food goes straight from a nest that has too much to one that lacks it (same source).

**A new one begins in either of two ways** ("Both ways"):

- **By a young queen,** whom you fly, or who flies off by herself (§8.7). Such a nest has a queen of its own, and can live alone.
- **On foot.** With nothing in its jaws, and far enough from every other hole, the button lets a worker break the ground open: hold it for five seconds, less on rich or wet ground. Then it stands in a shaft. **Lay three larvae down in there** and it is a nest, and workers move in. With one or two they wait for two minutes. A hole in which there is no brood, and where you are no longer yourself, falls in after a minute, and whoever is left there goes home. Such a nest has no queen, so all its brood comes from the others. Carpenter ants do that: their [satellite nests have workers, older larvae and pupae, but no queen, eggs or young larvae](https://extension.psu.edu/carpenter-ants).

**All of them are one colony** ("All of it by themselves"). They know each other and use the same trails. Every few seconds it is worked out who has more than its share of something (`looks_every`), and then a worker takes that along to where it is missing, **and lives there from then on.**

- **Workers** go by how much room there is, but a small nest gets more than its share: with nine times as much room there are three times as many of them. So if you want more ants in a nest you dig there.
- **Brood** goes by how many workers there are to look after it, the oldest first.
- **Food and meat** go by how much there is for each ant, and for each larva. A nest keeps some for itself. It is the only thing that goes even from where there is hardly anybody left, and then somebody else goes back.
- **A piece of fungus** goes to a nest that has room for a garden and none in it.
- There is never more than one on the way for ten ants (`ants_per_mover`), and nobody goes while there is alarm, in the rain, at night or in winter.

**You go from one to the other on foot** ("Only on foot"). Whatever hole of your colony you walk into, that is where you live from then on, with what you have in your jaws and those who walk behind you. Golden arrows beside your ant point to the other nests, smaller ones the further away they are. The numbers at the top are those of the nest that you live in. If the ants of a nest die out you go on in another one, and the colony is at its end only when nobody lives anywhere any more.

**What happens to one nest is news in the others.** If there is alarm in one, or somebody has seen the rivals, an ant runs over to you, wherever you are, and drums at the hole if you are inside. So it takes as long as an ant takes for the way. Then the arrow points there (§7.6). The worm goes to the nest that it smells most, one of the rivals' too, and outside everybody of your colony deals with it: workers run from it and soldiers bite it, whichever nest they come from. The rivals watch and raid the nest of yours that is nearest to them, and your patrol comes from that one. On the ground between, all of your ants fight side by side (§9.2). An insect that some have hold of, others of your ants help to drag.

**How it is built.** Each nest is a `World` of its own on the `Land` of the first one, just as that of the rivals is, but it shares the scents outside. An ant keeps its id wherever it goes. Where you cannot see anything of a nest, neither from inside nor by an ant of it that is within 17 tiles of yours, **a step stands for two** (`World.stride`): it takes half as many of them, each twice as long. Eight colonies that lived for 25 minutes with double steps did as well as with single ones. And the steps of the nests are spread over the frames between two ticks, yours first.

**A family from before v0.14** whose second nest lies beyond the edge goes on as it was: one still walks over there, and new nests are founded on the first one's land.

**The numbers.** Six colonies with rivals, which nobody steered, had 24 ants after 40 minutes with a single nest. With another one that a young queen had founded after 15 minutes they had 33, and with one begun on foot then 26, which can be chance: a queen brings eggs of her own, and the other way the same brood is only shared out. Begun too early, after five minutes, a nest on foot holds a colony back for long: 17 ants after half an hour, where it had been 34. Five nests with rivals had 44 to 58 ants after half an hour, and 106 with leaf-cutters. A step then takes 4 to 6.4 ms on average, on the computer that it was measured on (`TESTS.md`).

---

## 9. The worm

One enemy type in v1. One.

- **Arrival:** burrows in from a map edge, visible on approach so the player gets warning.
- **Targeting:** eats anything — larvae, ants, stored food — but target scoring is **weighted toward brood and the granary.** Without that weighting it mostly eats whichever worker wandered closest, which is the least alarming possible outcome.
- **Kills a possessed ant instantly.** Auto-swap to the nearest ant.
- Uses existing tunnels and entrances. Worms do not dig their own in v1. (They do now: below.)

**Built in v0.5** (`sim/raids.gd`, `sim/worm.gd`), after a real animal: the wormsnake, a small blind snake that [follows the scent trails of ants to their nest and gorges itself on the brood](https://digimorph.geo.utexas.edu/specimens/Leptotyphlops_dulcis/).

- **It comes by your trails.** It makes for the nearest entrance until it crosses a trail. Then it goes to the entrance that the trails there lead to, more or less along them. The nearer that is and the more is carried in there, the likelier.
- **What it eats, in this order:** larvae that lie in the nest, then those that workers have in their jaws: it follows them to where they are taken, and takes a larva from whoever is cornered. Then crumbs from the store, and if there is nothing else, the queen. It takes about ten seconds to kill her, she flinches at every bite, and each leaves a wound that can be seen, and after that there will be no more larvae (§8.5). A worker that comes too close to its head is eaten in passing, but fills it only a quarter as much as a larva.
- **If the way to what it is after gets closed** (§4.6), it digs through if the brood is behind there (since 25 December 2026). That holds it up for `through_time`, 20 seconds, longer if soldiers hang on to it, and then the tunnel is open again. If the brood is not there, it goes for the next thing on that list that it can still get at. If there is nothing to eat at all, it noses about along the walls for a quarter of a minute and then leaves.
- **Big ones dig** (since 25 December 2026). From the fourth on (`digs_from`) one in two means to come in through the ground (`digs_chance`), at `dig_speed`, 0.6 tiles a second and past rocks if need be. The ground cracks and crumbles ahead of it (§11.3). Nobody in the nest sees it in there, but ants feel the ground tremble from `worm_felt`, 5 tiles away, and raise the alarm. That is about eight seconds before it breaks through. Real wormsnakes [are burrowers](https://en.wikipedia.org/wiki/Scolecophidia).
  - **In where the earth is loose** (since v0.10; until then it came from the side of the nest's map). It follows a trail to the nest like any other, and then noses about above the nest for 9 to 30 seconds (`searches_for`), until it has found loose earth: a hill that neither grass nor small stones hold (§4.9), or any ground after rain. A real blind snake [can only push through loose earth](https://animaldiversity.org/accounts/Leptotyphlops_dulcis/). There it breaks in, which tears the hill open, and digs down to the larvae. So the deeper these lie the longer it takes, and whoever is outside sees and smells it in time. If it finds no loose earth it goes in by the entrance.
  - **And out again, straight up.** Any big one that gets away does not go back through the tunnels but digs its way out from where it is, one and a half times as fast. Soldiers can hang on to its tail meanwhile.
  - **Each leaves a hole,** and that is an entrance without a wall: rain runs in, frost too, and the next worm can use it as well as the ants. It can be closed like any shaft, and stays closed then (§4.6).
  - **Old holes fall in.** Every rain washes earth into those that hardly any ant has gone through since the last one, and after two and a half rains (`falls_in`) nobody gets through any more. Ants that use one keep it clear, and with a wall of earth around it it is an entrance for good. One that has fallen in can be dug open again. **The earth fills only the tunnel of the worm** (since 0.11.7). Until then it filled whatever lay as deep beside it as well. In three of sixteen nests the tunnel ran into the only shaft right below the top, and after the rain nobody got in or out any more until you or the next worm dug a way.
- **It goes half as fast in the narrow tunnels** as outside. The nest is small and ants are quick, and otherwise a raid would be over before anybody could come home for it.
- **It leaves when it has had its fill,** three larvae, the way it came. Or when it has less than a fifth of its health left, or finds nothing that it can get at. Then it goes back into the ground at the edge of the map. A larva that it still has in its mouth it drops, and that one lives.
- **It gets hungry** (third round of v0.8). A worm lives `starve_time`, five minutes, without a bite.
  - One that has found next to nothing, less than one larva, goes as before, but **the same worm comes back** `comes_back_after`, 75 seconds, later, with the wounds and the hunger that it had. One that soldiers have driven off does not.
  - The hungrier it is the thinner and paler it gets, and the slower and weaker, down to `hungry_vigour`, 0.6 times its strength. That shows from its second visit on.
  - The third time it usually dies on the way to the nest, and one that the player has shut in dies in there. Then it is food, though less than one that has eaten.
  - So hiding the larvae pays off, but one has to do it again. Any bite, an ant's too, and the five minutes begin anew.
  - Real blind snakes eat rarely, but then a lot and fast, [often 20 or more at once](https://snakesarelong.blogspot.com/2015/07/snakes-that-decapitate-their-food.html). It is thought that they do that to be in the ants' nest for as short as possible, so one does not wait there where it finds nothing. How long they can live without food nobody seems to have written down.
- **Nobody knows how strong the next one is** (since 27 December 2026): "Make worm strength random with the first few being weaker in general". Real snakes come in all sizes as well. The first three (`first_few`) have between 60 and 100 health (`weakest`, `health_first`). After that it is anything from 100 up to a limit that goes by how many ants live in the nest, 14 health for each (`health_per_ant`): "Grow with my colony". So a small colony gets weak ones and can recover, and a large one is always in danger. A stronger one is longer and thicker, and bites harder, so one sees it coming. Until then each was stronger than the last by the same share: 1.2 times from 25 December 2026, and 1.3 times from the 26th. With that all eight colonies of a test got smaller after an hour, from 39 ants to 15 after 100 minutes, because in the end one worm killed all their soldiers. Now the same eight have 37 after an hour and 30 after 100 minutes, 14 of them soldiers.
- **A fight takes a while,** ten seconds or more. Ten soldiers hold a worm of 100 health fast, and with three it goes on at two thirds of its speed. It hurts one soldier at a time, a small one in ten seconds as much as a soldier can take, the biggest in under three.
- **Its body follows its head** through every bend, and any part of it can be bitten. It shows its wounds. There is no bar for its health.
- **It has a scent of its own** (second round of v0.5), drawn in violet, which nothing else in the game is.
  - **On the wind:** outside its smell drifts as that of food does, in a strip of up to `smell_reach`, 14 tiles. A forager that gets into it raises the alarm and runs home. Upwind nobody notices the worm until they see it. So whoever comes across violet strands knows that there is a worm where the wind comes from.
  - **On the ground:** it leaves its scent wherever it is, which fades in about a minute. Outside that is a narrow track. In the nest it spreads a few tiles through the tunnels. An ant that comes across it raises the alarm, once for each worm, and goes on with what it was doing.
  - **Soldiers shy away from it.** They do not dare to bite while there is only weak alarm where they are (`dares_from`), but stand around the worm and give way to it. Once they dare they go on. Real blind snakes give off [something that keeps ants away, so that they get around in ant colonies unharmed](https://animaldiversity.org/accounts/Leptotyphlops_dulcis/). Ants that see the worm raise alarm too, so sooner or later the soldiers dare without you. But that takes a while, and the worm eats meanwhile. If you raise the alarm in time they bite at once.
- **A plant can fall on it** (§10.11), if somebody has gnawed that through. That hurts it and holds it down for a while.

### 9.1 Thief ants

A second danger, since 25 December 2026 (`sim/thieves.gd`), and a quiet one. They are modelled on *Solenopsis molesta*, whose tiny workers rob the brood of larger ants through [galleries that are too small for the others](https://biokids.umich.edu/critters/Solenopsis_molesta/).

- **They dig their own gallery** from the side of the map to the wall of the nursery, where you can see it coming. Nobody else fits in. The first comes after 25 minutes, and later ones `interval`, ten minutes, after they have left.
- **They come two at a time** (`party`, `party_every`), and each carries a larva, an egg or a pupa off. After `takes_most`, two, or two and a half minutes they leave.
- **They do not fight,** but [run from others](https://animaldiversity.org/accounts/Solenopsis_molesta). A soldier that gets at one kills it. Your ant only has to run at one, and it drops what it has and goes home. So whoever stands between their hole and the brood guards it.
- **The button closes the hole** where the gallery comes out. Then they are gone until the next time.
- **Nobody raises the alarm.** Real thief ants give off [something that keeps workers from tending and guarding their brood](https://biokids.umich.edu/critters/Solenopsis_molesta/). So it is worth having a look at the larvae now and then. They stay away while there is alarm.

### 9.2 The rival colony

Since v0.11 another colony lives on your land (`sim/rivals.gd`). What was decided about it, and why, is in §15.10.

- **It is a whole colony.** It has a nest of its own, a queen, brood, stores, trails, a hill with a roof and a waste heap, begins on the same day as yours with as many ants, and grows as it gets on. No thief ants come to it.
- **The land is half as wide again** (`rivals.land_wider`), with as much on every piece of it as otherwise, and food comes back twice as fast, because two colonies live on it. Your nest is as far from one edge as before, (until v0.14 the land of a daughter began on that side). Theirs is about 78 tiles away (`distance`), which your ant walks in 15 seconds.
- **How strong it is is up to chance** in every game: what its ants bring home is worth 0.6 to 1.7 times as much to it as to yours, mostly somewhere in between. So one stays small and another outgrows you.
- **Its ants are black like yours.** From two body lengths away (`smelled_from`) a violet haze shows that one is a stranger. While you show scent plainly you see its trails as well, in the same violet.
- **When two meet they bite at once** and call those who are within six tiles (`sim/brawl.gd`). A soldier counts for two and a half workers, and near home everybody is bolder. Whoever has too few friends there runs, and so does everybody who has its jaws full or is badly hurt and outnumbered.
- **There is a border, and it moves** (`sim/border.gd`). The ground around each nest belongs to that nest, and halfway between them the two meet. Workers that look for food turn round where it smells of the others, and one that follows a trail dares to go further. So what lies on their ground is left to them, and what lies on yours to you. Real black garden ants [keep away from the footprints of strange colonies of their own kind](https://doi.org/10.1111/oik.03332).
  - **Where somebody gives way in a fight the ground around becomes the others'**, up to 14 tiles away (`won_reach`). One that only runs loses about a third as much as one that falls or has been bitten. Whoever walks about somewhere all the time makes that ground its own as well, little by little (`footprints`). If nobody does anything about it, it goes back in some minutes to whoever lives nearer (`goes_back_in`). Real fire ants that lose workers [lose ground to their neighbours](https://doi.org/10.1093/beheco/14.1.48).
  - **On its own ground everybody is bolder,** and on the ground of the others that much shyer.
  - **One sees it with the scent button:** a violet line where the two meet, and a veil over the ground of the others.
- **Whoever bites has hold of the other,** by a leg. That one can hardly walk any more, and drags the biter along. It has to tear itself loose, tug by tug. For your ant that is **rubbing the thumb to and fro**, anywhere on the screen, about six times. Then the other one stands there for a second and a half and does nothing. A hand shows that the first time, and the phone buzzes with every tug.
- **With the button your ant bites** whoever is in reach, a worker too, for as long as it is held. The more it is hurt, the redder its edge gets. It gets over all of it in two minutes. If it dies you go on as another one.
- **An insect belongs to whoever has hold of it.** Ants of the other colony have to drive those away first.
- **You can walk into its nest** (`sim/visits.gd`), through any of its holes, and the view tips over into it as into your own. In there your ant can do what it can do at home: dig, close a tunnel behind it, take up a larva, or a crumb or meat from their store. **Whatever you bring outside is yours.** A larva grows up with you and is one of your ants. Your ant lives on what your colony has given it meanwhile, and the numbers at the top are still those of your colony. The alarm button is gone in there, because nobody would come.
- **They notice you as late as you notice them:** from two body lengths away, and only if there is no earth in between. So it pays to wait until nobody is near a larva. Whoever has noticed you comes after you along the walls, calls those who are within six tiles, and takes hold of you. They give up when you are nine tiles ahead. One that has a larva or a crumb in its jaws lets you be.
- **Their queen can be bitten too,** by whoever gets close to her. It takes a soldier 67 seconds and seven of them ten (`queen_lasts`), nobody of hers looks on for that long, and she gets over it in two minutes. So one has to come with others. The same goes for yours when they raid you. (In 0.11.4 a single soldier needed 15 seconds. Their soldiers would have killed your queen in every raid like that.) Without her that colony dies out, as yours would (§8.5).
- **If your ant dies in there** it lies there as food for them, and you go on as another one at home, or as one of those that have come along.
- **You can take others along** (`sim/leading.gd`), as many as you like. At home the button offers that beside an ant that has nothing to do, and as long as it is held every other one that yours comes past joins as well. In a tunnel, where holding it closes that (§4.6), a tap takes one along. They walk behind it in a row, as [the raiders of *Megaponera* walk behind their scout](https://en.wikipedia.org/wiki/Megaponera): through the nest, out by the same hole, over the land, and into the nest of the others. Whoever comes along is missing at home. In there they know by themselves what to do. A worker takes the nearest larva and carries it home, and does not come back. A soldier bites whoever attacks, and goes for their queen if she is close by. Those that are attacked on the way fight, and come after you again. If your ant dies you go on as the closest worker of them, and the others walk behind that one. They go back to their own business when all of you are home from there, or when you hold the button where there is nothing else to do.
- **From three strangers on they raise the alarm in there,** and bring their brood to safety as yours do. A single thief is only chased.
- **Their hole can be filled with earth** (`sim/plugging.gd`), as [some desert ants do to their neighbours early in the morning, who then get out one to three hours later](https://doi.org/10.1007/bf00378823). At its edge the button offers that. For as long as it is held the ant scrapes the earth that lies around the hole down into it, and after 8 seconds (`fill_time`) the shaft is closed. Two loads of loose earth that you bring along do it too. Then nobody gets out for food, or home, until the workers have dug it open again, and that takes them about 40 seconds. Those who are in the shaft get no earth on their heads: it only comes down when nobody is there. And what does not close the hole is trodden flat again after 40 seconds. **They do the same to you:** on some mornings one of them comes to your hole (`fills_chance`), if they are 1.2 times as many as you or more (`fills_from`).
- **Their scout comes first,** once a day from the second day on (`sim/raiding.gd`). She walks about on your hill for 20 seconds and counts the ants that she meets there. For each of them she reckons with five of yours (`counts_as`), and a soldier counts for two. That is all that they know of you. So **you can bluff**: ten ants that you lead up there while she is about keep them at home, however few you are, and if everybody is far out they come. Honey ants [show each other at the border how many they are, and only a much weaker colony is raided](https://doi.org/10.1126/science.192.4242.912). She keeps out of the way of your ants. When one of them chases her she runs, comes back and goes on, until that has happened three times (`scared_after`) or she has been bitten. So your workers do not get rid of her just by being there. Whoever really drives her off, or kills her, has peace for that day.
- **Whether they come** goes by more than numbers. They come if they are 1.3 times as many as they reckon with (`raids_from`), and that changes with
  - **what they lack.** Those that have all they need are careful and have to be twice as many (`if_nothing_lacks`). Hungry ones go for your stores first, and those with few larvae for yours. If you have robbed them of two larvae or crumbs or more they want them back, and dare more (`for_revenge`). They forget one of them in two and a half minutes.
  - **the right moment.** While the worm is in your nest, when you have lost three of ten ants within minutes, or when four of yours or more are in their nest, a scout sets out at once, and they dare more (`at_moment`).
- **You can know of it.** One of yours that meets the scout on your hill, or sees the others gather, comes and fetches you, as one does when there is alarm at home (§7.6). The waves round its head are violet then, and a violet arrow points to them from then on. And you can look yourself: before a raid half of them gather on their hill, soldiers and workers by turns, and walk round and round their hole behind the scout for more than a minute (`gathers_for`). Scouts of [*Megaponera*](https://en.wikipedia.org/wiki/Megaponera) need between one and five minutes for that.
- **Two of yours are on patrol** (`sim/patrol.gd`, 0.11.6), or nobody would ever see them gather: that is at their own hill. By day, from the day on which their scouts begin to come, one ant after the other goes on a round of about 45 seconds: around your hill, out to the border and along it, on to 14 tiles from each hole of the others (`lookout`), and back on the other side. The next one sets out 40 seconds after the last (`apart`), the other way round. On her way home, once she is on your ground again, she takes food along that she smells, and others follow her trail, because a small colony feels it when two workers are missing at the food. There are two of them, each a worker as long as there are six workers for every one that is out (`workers_each`) and something in the stores, and otherwise a soldier, if there are three of those (`soldiers_each`). Soldiers bring home no food anyway, and it is the poor colonies that need the warning most. They notice strangers from 13 tiles (`sees_from`) where others do from 3 or 6, and whoever has seen a troop, or their scout on your hill, runs to you. So you know of a raid about a minute before it is there. Patrollers keep clear of strangers and do not fight. In the rain, at night and in winter nobody goes. It is the oldest one with nothing to do that goes. Their scout does not count them, or raids would get rarer because of them. Red harvester ants have such patrollers, about 50 in a large colony: they are [the first to come out in the morning, walk around the foraging area and return to the nest](https://pmc.ncbi.nlm.nih.gov/articles/PMC3071749), and meeting them as they come back is what sends the others out for food.
- **The raid.** They walk over in a row, wait before your hole until all of them are there, as *Megaponera* does, and go in together. Workers carry off larvae, meat and crumbs, soldiers bite whoever attacks and go for your queen. They let everybody be that does not attack them. When three of ten have fallen, or after 75 seconds, they go home, each with what it has. What they bring outside is theirs: a larva grows up with them. You can go after them and bite, and then they drop it. If the first of them falls the next one goes in front.
- **What a raid costs** goes by how many of yours are at home. In single raids by eleven of them, played eight times each: with 16 of yours at home it cost one or two larvae and hardly any food, and them four or five ants. With 11 at home it was two or three larvae and as many crumbs, and in two of eight your queen as well. So it matters how many of yours are far out.
- **If your colony has several nests** (§8.12) they have to do with the one that is nearest to them: that is where their scout goes, where they raid, and where your patrol comes from. The ground around each of your nests is yours. Whoever drops a larva when it is bitten leaves it to the nearest nest of the others.
- **One worm visits all nests.** Whenever it is due it comes out of the ground anywhere on the edge of the land, and goes to the nest that it smells more from there: the one with more ants and more trails, but also the nearer one. As it has two to go to it is due after 0.6 of the usual time (`worms_sooner`), so that you get about as many as without rivals. Their soldiers fight it as yours do, and it eats their brood. You see it and smell it outside as if it had come to you, and it snaps at any worker who comes too close, whoever that belongs to. While their soldiers are after it they do not mind you, so that is a good moment to go in. One that has found nothing there may come to you next.
- **When their queen is dead others settle there in the next summer.** The last ants of the old colony are gone by then. A young queen lands near their hill, shuts herself in, and three minutes later (`settles_in`) she comes out with four workers: a nest of her own, with a single chamber and a new chance of how strong it gets. Nobody sees her come: as long as you are there she waits. In a game without seasons she comes 25 minutes after the old queen has died.
- **It can be left out** on the page where one chooses what is in the game (§15.9). Then the land is as wide as it always was. Colonies from before v0.11.4 have no rivals.

Both colonies live by the same rules, and nothing in them knows which one is steered by a thumb (§17). Each is a `World`. What is on the ground outside is in a class of its own, `Land`, that both share, and only yours lets things grow and wither there. A tick of one colony after the other is spread over several frames, so that two or three of them do not take longer in any one frame than a single one.

---

## 10. Scenes

### 10.1 Structure

Two scenes with separate coordinate spaces:

- **Nest** — side-view cross-section. Tile grid, digging, chambers, brood, queen, granary.
- **Surface** — top-down. Foraging, food sources, worm arrival. An ant walks in any direction there and swings round in a curve, rather than turning on the spot. In v0.3 it was open ground with nothing on it but food and the entrance, in its middle.
  - **Stones and twigs lie in the way** (v0.4, `sim/obstacle.gd`). Since v0.7 everybody climbs over them, the worm too; until then they had to walk round (§6.3). **They have a height** (third round of v0.8): a stone is a flattened dome, not quite half as high as it is wide to one side, and a twig is nearly round. An ant is slow where it goes up steeply, down to `climb_speed` times its speed if it went straight up, at its full speed on top, and faster down than up. Real desert ants [run slowest on steep ways up and keep their speed downhill](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC2430559/). The heaps of earth have one too (§4.3). There are 26 stones, from the size of an ant to nine tiles across, with many small ones for every large one, and 12 twigs, 8 to 20 tiles long. They lie anew in every colony, and stay where they are as long as it lives. On an average way to food there is about one.
  - They keep clear of the entrance and of the line on which others may open (§10.3), of the map's edge, and of each other, so that there is always a way through. No food lies underneath.
  - They do not stop scent from spreading.

Both are simulated every tick regardless of which is displayed.

### 10.2 Transition

The player walks their ant into an entrance. No button, no menu — the entrance is a real place.

Possession is retained. The same ant emerges on the other side, and the view with it.

**The view tips over** (v0.10, `game/nest_view/tipping.gd`), in 1.1 seconds. Until then it went dark for a third of a second. The nest is a slice through the ground, along the line on the surface that its entrances lie on, so the two are parts of one space. Going out, the ground behind the slice comes up from its edge as if one rose from the side to above it: first the horizon climbs, with haze over what is far away, and then the ground in front grows and pushes the slice down out of the picture. Going in is the same backward. Hills, stones, twigs and ants are seen at their real height on the way, and your ant is told in space, so one sees it from the side, then aslant, then from above, without a jump. It can turn round halfway, and the view turns round with it.

- One still does not see what happens at home while one is out. That was the reason not to have a zoom between the two (§15.9).
- The other cases still fade in from the dark: when you go on as another ant that is somewhere else, and in a family from before v0.14 on the way to the other land. When you go on as the queen, or from her as somebody else, the view glides over (v0.14).

**It comes out on the side the thumb points to,** so that the drag that led up the shaft leads on across the ground.

**Going in, a held drag means "go on in".** On the surface the thumb points toward the entrance, and that can be any way at all, straight up included. In the nest the same drag might lead straight out again, and the view would flicker between the two. So until the thumb turns by more than 45° or lifts, the ant goes on down the shaft.

### 10.3 Entrances

- One at start. The player can dig upward and break the surface to create more (v0.4, `sim/entrance.gd`): wherever the top of the ground is open there is a way out, and a hole on the surface.
- **The nest is a slice through the ground from left to right,** and its first entrance is in the middle of the surface. So any other comes out as far left or right of that one as it is in the nest.
- **That does not bring food in faster yet.** Digging 20 tiles to the right makes the way outside 20 tiles shorter, but the way through the nest to the granary as much longer. What it saves is stones, twigs and trails that are hard to follow. Measured with a find 45 tiles away and an entrance dug 30 tiles that way, ants bring in as much as before (§15.3). Decided on 24 December 2026: what would change that is left for v2 (§17).
- **Ants go home through the entrance they came out of,** as real foragers [keep to their own](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC7290572/). A worker that follows a trail goes out by the entrance that the trail runs through: where there are several, the stronger one is likelier, as at any fork (§6.3). One that goes out to scout takes the nearest. So the colony takes to a new entrance once somebody has carried food in through it, and that is the player.
- Food grows back anywhere but near the first entrance (§8.1). Near one that was dug it may lie.
- More entrances mean more foraging throughput and more ways in for the worm. That trade is the point. Until §17 changes how food comes in only the second half of it holds, so it has to be looked at again when v0.5 brings the worm.
- Each entrance links a pheromone cell pair between the two fields (§5.4).

### 10.4 Off-screen awareness

While on the surface the player cannot see the nest. The signal is **entrance glow** — alarm scent leaking out of the hole, intensity proportional to the alarm value at the surface-side entrance cell.

Built in v0.5 (`game/surface_view/glow_renderer.gd`).

That is the whole mechanism. No status bar, no popup, no edge indicator in v1. A messenger ant that physically runs out to find you is the planned v2 upgrade.

### 10.4 Day and night

Since 25 December 2026 (`sim/daytime.gd`). A day lasts `length`, ten minutes, three of them dark (`night_share`), and a new colony begins in the morning.

- **At night fewer ants go out,** half as many as by day (`outings_at_night`), unless they are hungry. Those that come home with food stay in.
- **It is more dangerous.** Real blind snakes come [up to the surface at night, and by day only when it is cool or rainy](https://animaldiversity.org/accounts/Leptotyphlops_dulcis). So the next worm is twice as likely to come then (`worms_at_night`), though not more often over a whole day. The very first keeps to its time. And ants notice it only from 0.6 times as far (`sight_at_night`).
- **Outside you see only a few tiles around your ant.** But scent is not seen: trails, the smell of food, alarm and the worm's scent shine through the dark. So at night you find your way by them.
- The sky over the nest gets dark too, and the sun or the moon among the numbers at the top says how late it is.

### 10.5 Rain

Since v0.10 (`sim/weather.gd`, `sim/water.gd`). It rains for about 45 seconds, for the first time after seven minutes and then every five minutes or so (`first_rain`, `rain_every`, `rain_lasts`). **The sky clouds over 25 seconds before** (`clouds_before`), and the sign for the sun at the top shows that wherever you are, so there is time to get ready.

**Outside** it washes scent away: while it pours, half of every trail is gone after 12 seconds (`scent_in_rain`). I found no study that measured that, so the number is made up. And only one tenth as many ants go out (`outings_in_rain`): rain [stops leaf-cutting ants from foraging](https://link.springer.com/article/10.1007/s00040-018-0605-z), among other things because it makes their loads heavier. So after a rain the trails have to be laid anew.

**Soaked soil is easier to dig** (`softens`): at the top it takes half as long, and that wears off down to 12 tiles (`soaks_down`). It dries within two minutes. Leaf-cutting ants [dig faster the moister the clay is](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC3991694/), unless it is dripping wet.

**Water runs into every entrance that has no wall of earth around it.** In each of 16 directions the highest earth counts that lies within two tiles of the hole, and 0.15 tiles of it keep the water out there (`wall`). So a gap lets in as much as it is wide, and one sees rills run to the hole through it. A colony begins with a whole wall around its first entrance. One that you dig yourself has none, until enough earth has been carried out through it. Real ants of five kinds [wall their entrances with earth after heavy rain](https://pmc.ncbi.nlm.nih.gov/articles/PMC3059759), and these walls work as levees. Here workers who carry earth out drop it into the gaps, once water has run in there. So can you.

**Whoever is outside runs home** (v0.11, `sim/shower.gd`), a third faster than usual (`hurries`), and a quarter of those that carry food let go of it (`drops_load`), so that it lies there for whoever comes by afterward. [Leaf-cutting ants hurry just as much](https://www.sciencenews.org/article/leaf-cutter-ants-pick-pace-when-they-sense-rain) when they hear the first drops on the leaves, and often drop loads that have got wet. Only a very hungry ant goes on looking, and whoever is up on a plant stays there, below its leaves. After the rain they go out again as if nothing had been: that they came home with nothing says nothing about the food.

**Your ant gets wet.** Nobody sends it home, but after eight seconds in hard rain it is soaked (`wet_in`), with drops on its back, and walks six tenths as fast (`wet_pace`). Under the leaves of a plant or the crown of a tree no rain falls. There and in the nest it is dry again after ten seconds (`dry_in`).

**In the nest it is real water** (`Water`). It fills the ground's own cells: each runs down the shaft and along the floors to the lowest place that it can get to. So it collects in the deepest chamber on its way, which is the nursery as a rule, fills it from the bottom up, and flows over into the next. **Since v0.14 one sees it run.** "fluid dinamics is broken": until then each cell was put at once where it would come to rest, and when a closed shaft was opened the water above it hung in the air for a moment and was gone. Now it falls faster and faster, and all that stands above comes down with it. Where it lands it runs out at the foot, along the floor and over the next edge, and it stands equally high in two shafts that meet below. Without any wall that is about four tenths of a square tile a second (`runs_in`). Afterward it seeps away, at one and a half tiles a minute (`seeps`).

**Ants swim** (v0.11, `sim/swimming.gd`). "Submerged ants have no effect": until then they walked along the ground below the water. Now whoever has more than a third of a tile of water above its feet (`deep`) loses its hold and comes up. It floats, paddles slowly the way that it was going (`paddles`), and climbs out at the wall. Your ant does so where the thumb points, or up to the ceiling if that is close. In shallow water they wade as before, half as fast. Nobody dies of it, the queen neither, who floats too.

**And they make a raft** when there are larvae in the same water. The larvae float half in the water, side by side, and the ants stand on their backs and hold them together. Each can hold three (`raft_holds`), and those do not drown. The raft drifts to the wall from where it is nearer to the way out, and there others take the larvae off it and bring them to a dry chamber. So one worker that comes in time saves four: one in its jaws and three below its feet. Larvae that are left over drown as before (`drowns_in`). In a study of *Formica selysi* [all of the brood lay at the bottom of the raft](https://pmc.ncbi.nlm.nih.gov/articles/PMC3929613/), because it floats well, and lived through that as well as the ants did. So ours lies there as well, decided on 28 December 2026: the first card had said that it lies on top, and that was wrong.

- **A closed tunnel holds it up** (§4.6), and one that you dig below it lets it out: a pit beside the shaft catches it before it gets to the larvae. The nests of one real ant (*Harpegnathos saltator*) have [a chamber of their own that rainwater runs off to](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC4562246/), away from the brood.
- **Larvae drown** after 25 seconds under water (`drowns_in`). So the ants carry all of the brood to the deepest chamber that is dry, those in the water first, and back again afterward. Another real ant [leaves a flooded nest and moves to a higher place](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC4562246/). As long as any bed in the nursery is dry they use that one. If no chamber has any, they lay the larvae down beside a store that is dry, where nurses find them. Until 27 December 2026 the workers stood there with the larvae in their jaws until the water was gone, and up to ten of them starved, because whoever carries something cannot eat.
- **Stores under water rot,** a crumb every four seconds (`rots`). Ants are half as fast in it (`in_water`), and the queen does not lay there.

**The numbers.** With rain a colony has 39 ants after 30 minutes with the scripted player and 29 when left alone, four colonies each, and 29 without rain. So as long as the wall around the first entrance is whole, rain costs nothing but trails. It is what you dig yourself that you have to look after.

All nests have the same sky (§8.12). The Colony panel has a button that makes it rain at once.

### 10.6 The year

Since v0.10 (`sim/seasons.gd`). **A season is one day with its night,** ten minutes, and the next begins at sunrise. So a year takes 40 minutes. A new colony begins in spring. The sign beside the sun at the top says what season it is: a sprout, a flower, a red leaf or a snowflake.

| | Outside | What it is for |
|---|---|---|
| **Spring** | It rains often, and food grows back twice as fast (`spring_growth`) | Dig: the soil is soft. Look after your walls: melting snow runs in like a light rain |
| **Summer** | Dry, and 1.6 times as many insects and sweet drops (`summer_insects`) | Meat for the larvae. Young queens fly now or in spring |
| **Autumn** | Food grows back 1.8 times as fast (`autumn_growth`), and more of it is seeds and nuts. It rains often | Fill the stores with what keeps |
| **Winter** | Snow. Nothing grows. Berries, mushrooms and bread rot under it, and seeds and nuts lie buried. No worm and no thieves come | Keep the frost out, dig in peace, live on what you have, and fetch what lies under the snow |

**In winter nobody goes out.** Whoever is still outside comes home, even hungry ants stay in, and loose dirt lies in the nest until spring. So workers do not dig either. The queen does not lay. At home ants need seven tenths as much food as usual (`winter_hunger`). They all sit close together around the brood, on the nursery's floor, and if there are many on the walls and under the ceiling too. In real Florida harvester ants there are [no larvae in winter, and the ants sit in the lowest chambers and do little](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0166907). That ours live on their seeds then is less real than I first wrote here: when those ants cannot go out for up to two months they leave their stores alone. But a population of another kind, *Veromessor pergandei*, is thought to have lived through a drought of twelve years on its seeds (same source).

**Frost gets into the nest** (`sim/frost.gd`), and the player's work in winter is to keep it out. Decided by cards on 26 December 2026, as is everything about winter that follows.

- **From above, slowly:** the frost in the ground gets one and a half tiles deeper every minute (`creeps_down`), 15 in a winter. So the deep chambers stay warm the longest, and a deep nursery that was dug in summer pays off now. Of one real ant [88 percent live through the winter five centimetres down, and 48 percent at the top](https://www.eje.cz/pdfs/eje/2013/01/26.pdf).
- **Through every open shaft, fast:** cold air takes three seconds for each tile of its way (`draught_takes`), and gets a little warmer (`draught_loses`). A nursery 20 tiles down is frozen after a minute and a half. It goes from cell to cell, so a tunnel that has been closed (§4.6) really keeps it out. Then it is warm again behind there within a minute.
- **Ants warm each other** (`ant_warms`), each a little, those within two tiles. So a large colony is safer.
- **In spring it is over soon** (v0.11): as soon as it is getting warmer outside no more cold air comes in, and half a minute later there is no frost left in the ground either, however deep it was (`gone_in`). It used to go away only three times as fast as it had come, so "hive still frozen though winter has passed": four of the ten minutes of spring were over before the last chamber was warm.
- **Larvae neither grow nor eat in the frost, and die after a minute** (`larva_dies_in`). One that is brought away in time gets over it as fast. The workers carry the brood to a warmer chamber if there is one, as they do from water (§10.5).
- **Ants only get stiff,** down to a fifth of their speed (`stiff_speed`), and are quick again when it is warm. Real ones too are [stiff in the cold, and quickly awake again](https://antwiki.org/wiki/Pogonomyrmex_occidentalis). Everything takes such an ant as much longer, so it also has as much more time before it gives up. Until 27 December 2026 it did not have that: where the way from the store was long, one nurse after the other turned back before she got to the queen, who starved beside a full store.
- **The workers close the shafts by themselves, but late** (`sim/wintering.gd`): only when it has been frozen inside for a minute (`closes_after`), and slowly (`closes_in`), one shaft after the other. So every entrance that was dug makes the winter harder. Of four colonies of 26 to 29 ants that were left alone three lost half of their larvae, and one none. Whoever wants to save them all closes the shafts with the button in time. In spring the workers open them again, as they open any closed tunnel. Never between the brood and a store: where a nest has a second way in, the cold may still get to one of them then, but nobody is cut off from the food. Until 27 December 2026 that did happen in some nests, and the ants starved beside a full store.
- One sees it: hoarfrost grows on the walls, longer the colder it is, the ground around them turns pale and glitters, and stiff ants are pale too.

**Out in the snow** (`sim/snow.gd`) your ant can go, but not for long.

- In the snow everybody walks three quarters as fast (`winter_speed`), and gets hungry one and a half times as fast (`cold_drains`; five times until there was the cold itself to look out for).
- **It gets cold,** slower and paler, and after a minute it is stiff (`lasts_out`). In the sun it lasts one and a half times as long (`sun_helps`), and at night half as long (`dark_share`). Then you go on as another ant.
- **A stiff ant is not dead yet.** You can carry it home with the button, at three quarters of the usual pace (`burden_speed`), and put it down in the warm, where it wakes up within seconds. Left out there it is dead after two minutes of darkness (`dies_after`), so after a night. If it lives to see the snow melt it wakes up by itself.
- **You have to remember where it lies.** Nothing points to it. There are only the tracks that ants leave in the snow, and new snow covers them (`covers_in`).
- **Seeds and nuts that nobody fetched in autumn are still there,** under the snow. One smells them only from two tiles away (`smells_from`), so it pays to remember where they were. Three strokes of the thumb toward them dig them out (`strokes`). New snow covers that too. Nobody else goes out for them. I found no real ant that does: that part is made up.
- While you go in and out your shaft is open, and lets the cold in.

So the stores decide. Berries, mushrooms and bread go bad after five minutes (§8.1), and what gets a colony through the winter is the seeds and nuts of autumn.

**In autumn they eat themselves fat** (v0.11, `sim/fat.gd`, by a card on 28 December 2026). Each ant eats one crumb more than it needs (`fat_crumbs`), one after the other over most of the autumn, and its belly gets round, with pale stripes between the plates. In winter it lives on that, and one crumb is enough for all of it. Real ants do so too: ["Just like bears, ants build their fat stores before winter"](https://askdruniverse.wsu.edu/2023/03/24/do-ants-hibernate-in-the-winter/). A fifth of a crumb for each ant stays in the stores for whoever is hungry (`stay_in_store`). One that is still thin when winter comes goes to the stores as always, and dies if there is nothing left. The bar below the number of ants at the top says how much of it all of them have on them together, so autumn has a goal. Your own ant eats like that whenever it stands at food.

**The brood waits for spring** (`winter_growth` 0): it neither grows nor eats, as real larvae ["don't eat or move"](https://askdruniverse.wsu.edu/2023/03/24/do-ants-hibernate-in-the-winter/) in winter. It can still freeze. And ants grow old only three tenths as fast (`winter_ages`), which is made up, so that a colony does not shrink meanwhile.

**Rest until spring** (`sim/rest.gd`, `game/hud/moon_button.gd`): "There is nothing to do in winter". From the first day of winter on there is a button with a moon, and a ring that says how much of the winter is over. **When all is well the moon is bright, and one tap lets the winter go by** twenty times as fast (`rest_speed`), in half a minute from its beginning. It gets darker, your ant sits down with the others, and no other button is there. Another tap wakes the colony up, and it wakes up by itself when spring comes, or at once if something happens. **While something is the matter the moon is pale, and a small sign says what:** somebody is out in the snow, a shaft is open through which the cold gets to the brood, the queen or a store, the brood lies where it is too cold, somebody starves and there is nothing left, or there is danger. A tap on the pale moon shows where: a notch beside your ant points there for a few seconds. So this is what there is to do in winter: bring everybody home, close the shafts, carry the brood to where it is warm, and then sleep.

The Colony panel has a button that goes on to the next season at once, for all nests (§8.12).

**The numbers.** After 30 minutes, when winter begins, a colony has about 40 ants with the scripted player, at its end about 43, and hardly a crumb left in the stores. Left alone it has 27 at the beginning and 19 ten minutes into the next spring, because it has stored too little. (Three colonies with a player and one alone.)

**What it looks like** (`game/surface_view/ground.gdshader`). In spring the ground is a fresh green, in summer yellow and dry. All through autumn leaves fall, until they lie everywhere. In winter snow covers the ground in patches first and then all of it, lies on stones, twigs and hills, and along the top of the ground in the nest. Instead of rain flakes fall, and melting it comes off in patches again. When the view tips over (§10.2) all of that is there as well.

### 10.7 The ground changes for good

Since v0.10. What happens outside leaves something behind, and most of it goes by the year (§10.6).

**Hills of earth wear down** (`sim/earth_field.gd`). A rain washes about an eighth off every hill (`washes_off`). Most of that comes to lie right beside, so hills get flatter and wider. After about ten rains, 50 minutes, the wall around an entrance has gaps, and water runs in. Then the workers mend it, and you can at any time. That it lasts about an hour, and that the workers only begin when water has run in once, is decided.

**Grass grows over them** where nobody has dropped anything for twenty minutes (`overgrown_in`), and holds the earth: rain takes nothing off there any more. But not within three and a half tiles of an entrance that is in use (`keeps_bare`): there ants bite it off. Real harvester ants [keep the ground around their nest bare](https://extension.arizona.edu/sites/extension.arizona.edu/files/attachment/HarvesterAnts.pdf), in circles of one to ten metres. Until v0.11 it came up right at the hole, and "graphics around the entrance disappear randomly" was partly that. Nor can a worm dig in there. In winter it does not grow. Small stones that ants lay on a hill do the same (§4.9), and between them no grass comes up.

**Water stands in hollows** for two and a half minutes after a rain, up to twelve of them (`puddles`). There one walks less than half as fast (`in_puddle`). In winter they are frozen, and one walks across.

**Leaves fall in autumn** (`sim/litter.gd`), until they lie everywhere after seven minutes, and in them everybody walks two thirds as fast (`leaves_pace`). In spring and summer they rot. A few small sticks lie about as well, and it takes a moment to climb over one.

**Where many ants go there are paths.** A tile that ants have walked four tiles on lately (`busy`) is part of one, and there workers drag leaves and sticks aside, one by one, as they come by (`tidies`). Real leaf-cutting ants do that, and [walk 2.6 times as fast on a path that is clear](https://repositorio.unesp.br/entities/publication/a04691c1-be00-47c5-99e6-1de346c6e53a/full). Your ant can do it anywhere, with the button: it takes some leaves or a stick in its jaws, and drops them where you press again.

**Twigs rot** within about two years (`twigs_last`). They get thinner first. Every autumn new ones fall somewhere else, so there are always about as many.

**Worms leave holes** (§9), and most of those fall in after some rains.

**Plants grow** from seeds that lie outside (§10.8).

### 10.8 Plants

Since v0.10 (`sim/plants.gd`, `sim/plant.gd`), decided by cards on 26 December 2026.

**A seed takes root** when it has lain on open ground for half a minute (`roots_in`) in spring or summer, whoever has dropped it. So you can plant one anywhere, and what you have put down yourself workers leave alone until then. Ants lose every tenth seed on their way home (`loses`), and most of those the next one picks up. Real harvester ants [drop up to 30 percent](https://doi.org/10.1007/s001140050744). Seeds that have sprouted in a store take root on the waste heap (§8.9), and in spring some of what still lay outside in autumn comes up.

**It grows as fast as its light lets it,** in fifteen minutes with all of it (`grows_in`), and gets up to four tiles wide (`widest`). Where plants stand close together they take each other's light, the large ones most of it, so each stays smaller. One that gets less than a third of it (`dies_below`) for two minutes dies. So a thick patch thins out by itself, as [a real forest does](https://pmc.ncbi.nlm.nih.gov/articles/PMC4594911/), and there is no limit to how many plants there can be. If you want a few large ones, plant them well apart.

**Once a year it carries,** at the end of summer, and everything falls down in the course of autumn, seed by seed. There are about fifteen (`carries`), but how many is up to chance: from less than half of that to more than half as many again (`seeds_differ`). On the richest ground there are twice as many (`rich_ground`). Workers fetch them, and the smell of a full place leads them there.

**The ground is not equally rich everywhere** (`sim/soil.gd`). One sees it by the grass, which is greener there. Whatever is dropped on the waste heap makes the ground around it richer (`enriches`), so after a while that is the best place for a garden, and you choose where it is. Plants on the refuse of real harvester ants carry [6 and 16 times as many seeds as others](https://doi.org/10.1007/bf00384792), for two species that were counted.

**In winter** some species die and stand there dry until spring, when they fall over, and the tall ones leave a stick behind. The others lose their leaves and come back. What nobody has fetched lies under the snow, and can be dug out (§10.6). A quarter of what is still there in spring comes up (`survives_winter`), or there would be three times as many plants every year.

**Their leaves lie over the ants,** and turn see-through around yours. Thick stems are in the way, and one has to walk around them. Small plants have none.

| Species | Carries | In winter |
|---|---|---|
| Grass, wheat, sunflower | Seeds | Dies |
| Hazel | Nuts | Stays |
| Blueberry, raspberry, strawberry | Berries, which go bad (§8.1) | Stays |
| Violet | Seeds with a sweet piece on them | Stays |
| Daisy, clover, dandelion | Nothing to eat | Stays, for three winters |
| Poppy | Nothing to eat | Dies |

**No two are alike.** Each is a little larger or smaller than others of its species, with more or fewer leaves, longer or rounder ones, and a green of its own. One in three sunflowers has several small blossoms instead of a large one, and some have dark red petals. The sim only knows how large each is. The rest is made up from its number (`game/plant_shape.gd`), so it always looks the same.

**Ants plant violets.** They only eat the sweet piece that sits on the seed, which is worth half a crumb (`violet_fills`), and throw the seed on the waste heap, where a new violet grows. That is [what real ants do](https://pmc.ncbi.nlm.nih.gov/articles/PMC4587374/), and [at least 11,000 species of plants](https://pmc.ncbi.nlm.nih.gov/articles/PMC2674952/) have seeds that ants carry like that.

**Flowers draw insects.** With eight of them in bloom insects come a quarter more often, and up to a half with many (`draws_insects`), and some lie right beside the flowers. So one finds meat there. Their own seeds are of no use to ants and fly with the wind: half of the flowers have a young one in spring (`young_ones`), and dandelions far away. Berry bushes have as many, close by, from runners, because berries rot before spring. Real strawberries and raspberries spread like that too.

**When a game begins** there are seven plants far out that carry something, one of each species, and six patches of flowers (`wild`, `wild_flowers`). The more plants of a kind there are, the less of that kind appears from nowhere (§8.1): with three hazels half as many nuts. In a colony left alone there are about 45 plants after three years, two hours.

Ants climb them (§10.10), and cut them (§10.11).

### 10.9 Trees

Since v0.10 (`sim/trunk.gd`, `game/surface_view/trunk_renderer.gd`), decided by cards on 26 December 2026.

**An oak stands at one edge of the map and a pine at the opposite one,** in the north and in the south, and which is where differs from game to game. To an ant a trunk is as wide as a house, so its middle lies far outside the map. What there is of it is a wall of bark, about 35 tiles long, that comes six tiles onto the map (`sticks_out`), and five to ten roots that reach up to 19 tiles further. No root comes near the line on which entrances open.

**Ants climb over the roots** as they do over stones: slowly up, and as fast as usual on top. Up the bark nobody gets, and whoever comes up against it goes along it.

**What falls lies under them** (`crown`, 26 tiles around the bark). Nuts that come from nowhere are acorns now, and lie under the oak, more of them in autumn (§10.6). An acorn is far too large for an ant. It lies there split, and ants fetch it piece by piece. A piece keeps, but it neither sprouts nor leaves a husk. Most mushrooms stand under a tree (`falls_near`), and most new twigs lie there. Leaves fall thickest under the oak, a little less thickly elsewhere (`leaves_far`), and hardly at all under the pine.

**It is darker there** (`shade`), so plants stay smaller.

A colony from before there were trees gets them, and whatever stood there makes room.

**How they look** (`game/surface_view/trunk.gdshader`). The bark of the oak has long ridges that run into each other, with moss and lichen on them, and that of the pine thick plates that flake off. Both are pictures that go on without a seam (`game/pictures/`), and code lights them by how deep the cracks are. Up the trunk one looks into the dark. Under the leaves the light falls through in spots that move with the wind, and under the oak there are fewer of them in winter. Needles lie under the pine, the thicker the closer to it. Snow lies on the roots, but not on the wall.

### 10.10 Up on plants

Since v0.10 (`sim/climbing.gd`, `sim/limbs.gd`), decided by cards on 26 December 2026: you can climb them, "all twelve", seen from the side as in the nest, and seeds are fetched by "Both and workers can drop as well".

**You climb a plant by walking against it.** Pull your ant against the stem, or, where there is none, right to the middle, and it goes up. There is no button for it. Whoever walks past stays on the ground, and so does one who only touches the stem from the side. A plant carries ants from a third of its full size on.

**The view leans over** (`game/nest_view/leaning.gd`), in the same time as it tips over between nest and surface (§10.2), but it stops at a quarter of the way up: one looks at the plant from the side and a little from above, with the ground around it, the horizon behind, and the sky. When the ant is down again it rises.

**Every plant is made of limbs:** stems, twigs, stalks, leaves, blossoms and ears, each a line in space with a thickness. An ant is always on one of them, so far along it and on one side of it. The drag goes along the limb that it points along in the picture. So you pull up to go up, to the side to go out onto a leaf, and back to get to the stem again. Where several meet the one that fits the drag best wins, by a little, so that nobody slips onto a leaf by accident.

**A leaf has two sides.** Pushed against what it is on for a fifth of a second (`goes_round_in`) the ant goes round to the other side, and hangs below the leaf. On a stem it gets to the other side the same way.

**Pulling down always gets one to the ground.** On a stem the ant climbs down, and at the foot it steps off. Below a leaf, and at the tip of one, it lets go after a moment, as from a ceiling in the nest (§6.1), and falls. So from the top of a leaf it takes half a second: round to the lower side, and down. Otherwise it is half as fast up there as on the ground (`pace`).

**Whoever falls is not hurt.** An ant falls as well when the leaf comes down that it is on, or when it has something more urgent to do: a worker that hears the alarm lets go. Ants are so light that [a fall is unlikely to kill them](https://louisville.edu/biology/faculty/yanoviak/publication-archive/2011%20Int%20Comp%20Biol%202.pdf).

**What there is to find:** seeds, nuts and berries that are ripe and still hang there, from the end of summer on. Within three quarters of a tile (`fruit_reach`) the button offers to take one. Carry it down, or press again and it falls, and lies below for anybody. That way one does not have to wait until it falls by itself, which goes on all through autumn.

**Workers climb by themselves.** Two at a time (`fetchers`) of those who are looking for food go up a plant with something ripe on it when they come within three tiles (`sees_seeds_from`). Each fetches one seed, and every second one lets up to three others fall before that (`lets_fall`). The red harvester ant, a close relative of the one that ours are modelled on, [climbs a giant cactus for its seeds](https://doi.org/10.1016/j.jaridenv.2018.05.002). That some let things fall for others is known from [leaf-cutting ants in trees](https://www.nature.com/articles/s41598-022-26324-6).

**Nobody else gets up there.** The worm does not reach an ant on a plant, and it cannot be bitten from there either. Whoever steers the ant up can wait until the worm has passed, but the larvae are alone meanwhile.

### 10.11 Cutting plants

Since part 10 of v0.10 (`sim/cutting.gd`), decided by cards on 26 December 2026: "Like 1, but make it have different feeling than digging the ground", and then "As in nature". What you cut is up to you: the colony cuts nothing by itself so far, but goes on where you have begun.

**On a leaf you draw an arc with your thumb.** A leaf-cutting ant [turns around its hind legs while one of its jaws slices through the leaf like a knife](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC10577030/), and so does yours: it turns the same way round as the thumb, and a dark slit grows behind its jaws. However fast the thumb is, the ant takes more than a second for it (`arc_speed`). Meanwhile **the view comes closer and looks down on the leaf**, until the piece is off and nothing more is cut. When it is round a **half-moon** comes off, up to 0.4 tiles from its middle to its edge (`half_moon`). If the thumb stops for half a second before that, the leaf holds together again. Half-moons come off along both edges, one beside the other, until only the rib in the middle is left. Another arc cuts that too. A narrow leaf, such as a blade of grass, is cut right across, and so is the stalk of a leaf.

**The ant carries the piece in its jaws,** upright over its head like a sail, as leaf-cutting ants do, or lets it fall with the button. If it is already carrying something the piece flutters down by itself. A piece that lies about can be taken up again, wilts in four minutes (`wilts_in`), and is gone after eight, or under the snow. A roof for the hill will be made of them (§15.9).

**At a stem you stroke with your thumb,** against it, as if you were digging, and each stroke is a bite. A sunflower takes thirty (`stem_strokes`), a stalk three, and wood takes more. The notch is where the ant has its jaws. The deeper it gets the more the plant trembles and the further it leans over to that side, with everybody who is on it. Then it breaks and falls: seeds, nuts and berries roll out, leaves and blossoms lie around it, and a thick stem stays there for ants to climb over, until it has dried and rotted after a season. Twigs and the stalks of blossoms go the same way, with whatever grows on them. Whoever was up there lets go and falls.

A single stroke may have been a mistake, when somebody only wanted to get round the stem. So a slight notch closes again within a few seconds. And a thumb that stays out there instead of coming back goes round the stem, as before (§10.10).

**Workers go on where you have begun,** two at a time (`helpers`), if they come by looking for food and the notch is a fifth of the way through, until the plant falls.

**A stem that comes down on the worm hurts it,** because it is heavy: as much as ten seconds with a soldier would (`crushes`), and it holds the worm down for eight seconds (`pins_for`), so that soldiers can bite and it cannot get away. That is for a sunflower. Thinner stems do less, and stalks nothing. No real ant fells a plant onto a snake, so nobody helps you to do it on purpose. In part 10 workers left the last bites to you, and the wind came after a while, so that a plant could stand ready as a trap. That was taken out again: "Worm traps are not in nature right?"

**Sweet sap runs out of a cut stem,** three drinks from a sunflower and one from a twig (`sap`), and anybody can drink it at the foot of the plant.

**What becomes of the plant is as in nature.** Leaves come again after four minutes (`leaves_back_in`): half-moons fill up, and a blade gets longer. Plants that live for several years begin anew from the root in the next spring, the smaller the more of them is gone. Those that live for one year only do not get a stem back: a stalk of wheat or a poppy that has been cut stays away, and a sunflower dies with its one stem. And [each cut uses up what the root has stored](https://www.butbn.cas.cz/klimes/2002c.pdf): one that has been cut down three times within about two years dies (`root_costs`, `root_recovers`). Leaves alone hardly cost it anything.

**One feels it in the hand** (`game/buzz.gd`). The jaw of a leaf-cutting ant [trembles about 1000 times a second](https://doi.org/10.1126/science.267.5194.84) while it cuts, so the phone buzzes softly with every bit that it gets through, more when a piece comes off or a stem breaks, and most when a plant hits the ground within nine tiles. `buzz` turns that down, and off at 0. Android asks for a permission for it, which is in `export_presets.cfg`.

### 10.12 Nectar on leaves and stems

Since part 11 of v0.10 (`sim/nectar.gd`), decided by cards on 26 December 2026: "Drops on leaves and stems".

[Plants of more than a hundred families](https://pmc.ncbi.nlm.nih.gov/articles/PMC3662527) put out sweet drops outside their blossoms, for ants that keep other insects off them. The [world list of them](https://www.extrafloralnectaries.org/the-list.html) has three of our twelve: **sunflowers** have them at the bracts right below the blossom, **blueberries** where their leaves begin, and **strawberries**. So those three have some here, five, three and two of them. The sunflower's upper leaves have some too, which [an article about the plant](https://www.wildflower.org/magazine/native-plants/sunflower-squad-goals) counts among its places.

**They are there in spring and in summer,** on plants that are a third grown. Each fills one ant's crop, and is there again three minutes later (`back_in`).

**You drink one with the button,** up on the plant. Workers climb for them too, among the two at a time who fetch seeds later in the year (§10.10). Where there are ripe seeds as well some go for the one and some for the other. At home they share it from mouth to mouth (§8.8).

One sees them as small golden drops. Those of a sunflower are hidden from above, under the blossom.

### 10.13 Aphids

Since part 11 of v0.10 (`sim/aphids.gd`), decided by cards on 26 and 27 December 2026. Small insects that sit together on the stems of plants and drink from them. What they do not need themselves comes out of them again as sweet drops, and ants live on those: "Workers by themselves".

**Where they come from.** From the middle of spring on a few herds come with the wind (`wild`), five aphids each, onto plants with stems that stand far from the nest. There are twice as many in a herd after two minutes (`doubles_in`). When a plant is nearly full some of them get wings and fly to another one. On sunflowers and flowers they are black, and elsewhere green.

**What ants get.** Each aphid has a drop ready every minute and a half (`drop_in`), and four drops fill a crop. A worker who comes past a herd climbs up, taps one after the other until she is full, and takes it home, and the trail that she lays brings others. Aphids' drops smell as other sweet drops do, once there are a few.

**Up there you tap one with the button,** and it lifts its hind part and gives you its drop. When your crop is full, or none has a drop left, the button **takes one of them up.** You set it down on another plant, right where your ant is, and it has young ones there: a herd of your own, close to the nest. On the ground it crawls to the nearest plant. In the nest it is meat.

**Guards.** Two workers stay with a herd of eight or more (`guards`), one with a smaller one, each for about two minutes, but never more than a fifth of all workers.

**Ladybirds and their larvae** come to herds of six or more, one every 45 seconds or so (`hunters_every`), by day and when it does not rain, whether there are ants or not. A ladybird eats an aphid every eight seconds and stays for 45, and a larva one every five for longer. So a herd without ants has six aphids or so on average, and one beside the nest, with guards, has 14. Any ant up there runs at them. **A ladybird flies off** as soon as an ant gets to it, yours as well. **A larva** cannot fly: a worker takes hold of it and throws it off the plant, and so do you, with the button. Nobody eats them. They taste bitter, and the ant wipes its mouth on the stem afterwards.

**Some are eaten.** If the larvae of the colony lack meat, a worker who has come to drink takes an aphid home instead, about every third time (`eaten`), as long as six are left. If there are too many for the plant she always does.

**What it costs the plant.** With twelve aphids or more it has 42% fewer seeds (`costs_seeds`), and with fewer it loses less. A large plant bears 20 of them (`bears`), and a small one down to six. With more than that it gets limp and yellow, and after four minutes (`overrun_in`) it dies. With fewer it gets over that. So one chooses for each plant: sweet drops all summer, or a full harvest in autumn.

**In winter there are only eggs.** In autumn they lay some, black and shiny, and die in the cold. Workers bring up to 24 of them into the nest, four at a time, pile them up beside the larvae and lick them clean every 45 seconds. Without that they would get mouldy. At the beginning of spring they hatch, and workers carry the young ones to the nearest plant with room for them, one by one. Of the eggs that are left outside every tenth comes through. So whoever keeps eggs has a herd beside the nest weeks before others come with the wind.

If the stem that they sit on is cut (§10.11) a few of them crawl to another plant, and the rest are lost.

---

## 11. Input and presentation

### 11.1 Orientation and controls

- **Landscape**, one thumb.
- Movement: **drag toward a direction.** Absolute adhesion handles all vertical traversal, so there is no jump and no precision-timing input.
- Dig: **by strokes of the thumb.** A drag that sets off into the ground under the ant, at most 45° from straight in, does not steer but is a stroke, and each stroke is a bite of the jaws that way (§4.2). Two or three open a hole. The thumb can lift in between or rub to and fro, and you dig as fast as you stroke. When it breaks through, more strokes do nothing until the thumb has paused for a moment. (Until v0.5 the thumb was held still to dig. The player tried both on 25 December 2026: strokes feel better.)
- Cut plants (§10.11), up on them: **an arc of the thumb on a leaf, and strokes against a stem.** It is an arc if the thumb sets off in one: if its way has turned by 35° within the first 11 mm, without a corner. From then on it no longer steers, until it lifts. A stroke against a stem that is held out there for longer than a sixth of a second steers after all, round the stem.
- View: the camera follows the possessed ant, which stays in the middle, and never rotates, so a drag means the same on every surface. It stops at the map's edges, and in the nest shows sky above ground.
- Pick up / drop: one button that is only there while there is something to do, and whose sign says what (v0.5, `game/hud/deed_button.gd`): take up a crumb or a larva, put it down, store the crumb, feed the queen with it, or close the tunnel. Since v0.9 also: drink, bite a piece off an insect, take hold of it, and let go. It is in the bottom corner on the side of the thumb that is not steering, and changes over when the other one does.
- Alarm: a dedicated button. Manual, because laying alarm should be a decision the player can get wrong. It is above the one for taking things up, by the thumb that is not steering (v0.5, `game/hud/alarm_button.gd`), and a thumb's width away from that, about 10 mm, so that nobody hits it who only slides up a little (`alarm_button_gap`, an export of the nest view).
- Going on as another ant: a small button beside the one for taking things up, toward the middle of the screen (third round of v0.8, `game/hud/caste_button.gd`). It is only there while there is a soldier near, or a worker if you are a soldier (§7.4), and as far from the other one as the alarm button is. Since v0.14 it is there nearly all the time in the nest, because it leads to the queen as well.
- Collapse tunnel: the same button as for taking things up, held for a second (§4.6).
- Scent heatmap: toggle.
- Pause: shipped (v0.4), a button beside the one for scent, in the top right corner. Everything stops just where it is drawn, and goes on from there. Fast-forward is debug-only in v1.
- Caste ratio: nothing. The colony sees to it (§7.2).

**This is already a lot of buttons for one thumb.** v0.1 ships movement and dig only. The full set is a design problem to be solved at v0.4 with a real device in hand, not specified in advance. It was solved in v0.5: there are two, for the other thumb, and one of them is only there when it is of use. Since the third round of v0.8 there is a third one now and then.

### 11.2 HUD

Permanently visible: food count, ant count, larva count, carried-item icon. Nothing else.

**Numbers only, no words.** No text anywhere in v1, but for the game's name on the splash screen (§15.5). `NOT_IN_V1.md` (25) lists what has come since.

Food running low is communicated by the food number plus larvae visibly weakening.

Built in v0.4 (`game/hud/colony_numbers.gd`), in the middle at the top of the screen. Each number has a sign that looks like the thing in the nest: a heap of crumbs, an ant, a larva. The food is counted in crumbs, as many as lie in the granary. Since v0.9 that is two numbers, seeds and pieces of meat, and since v0.10 a third beside a drop, for what all ants have in their crops together (§8.8). Since v0.13 there is one more where a garden grows, for the pieces of fungus that there are to be had (§8.10). Leaf-cutters have no seeds and no meat, so there that is the only store. What the ant carries has a frame of its own, empty or with a crumb in it. While you are the queen of a colony there is one more (v0.14): a drop with what her own body still has to give, as long as she raises her first brood, and after that some eggs with how many she could lay at once. **A number turns amber if that is what holds the colony back:** food or meat when there is none left, and ants when the nest has no room for another (§8.3). Then digging helps. Hungry larvae get paler and thinner (`game/brood_renderer.gd`). With several nests the numbers are those of the one that you live in (§8.12).

### 11.3 Art

Everything that is drawn, and how to put something else in its place, is listed in `ART.md`.

- **Vector**, 1920×1080 design resolution, `canvas_items` stretch.
- **Silhouette and atmosphere.** Ants as near-black shapes. This hides limited animation skill, is thematically correct underground, and is far cheaper than readable detail.
- Palette: 12–16 colours in two families. Underground — warm dark browns, near-black, one amber for food and light. Surface — desaturated greens, pale sky, harsher light. One hue reserved exclusively for the possessed ant, one for alarm.
- **No walk cycles until v0.5.** Rigid sprite rotated to the surface normal, plus a two-frame leg flicker and a body bob scaled to movement speed. A digging ant plays both on the spot. The reason was that at 12 pixels long nobody can see a walk cycle anyway. At the zoom chosen since, an ant is about 140 pixels long. So, decided on 24 December 2026, in v0.5 its legs really step.
- **How ants move, since v0.5** (`game/ant_shape.gd`, `game/ant_renderer.gd`):
  - Legs step [three at a time](https://pubmed.ncbi.nlm.nih.gov/9317406/), as those of real ants do, while the other three stand still. A foot on the ground stays where it is while the body goes over it, however fast that is.
  - An ant is told in space, so it can be seen from any side. One that turns round shows its face on the way, instead of flipping over like a sheet of paper, and one that crosses to the ceiling rolls over.
  - Resting ants move their feelers, each in a rhythm of its own.
  - A digging ant turns to where the thumb aims, leans into the ground, bites, and rakes the loose earth back under its body with its front feet. Real ants [dig with their jaws and push the soil back with their front feet](https://pubmed.ncbi.nlm.nih.gov/17165078/).
  - A soldier is a little longer than a worker, and has a much larger head and larger jaws.
  - The queen bends the end of her abdomen to the ground, the larva comes out, and a worker [takes it from her](https://www.eurekalert.org/multimedia/917367) and carries it to the others. A crumb that she is brought she nibbles up first.
  - **Crumbs are laid down and taken up** (second round of v0.8, `game/colony_renderer.gd`). Each has a place of its own on the heap, always as low as it can lie, and stays there. An ant bows, and the crumb goes in an arc from its jaws to its place, or back. One that is let go of on the way falls to the floor.
  - **Insects, drops and meat** (v0.9, `game/finds_renderer.gd`, `game/finds.gdshader`). A beetle has shiny wing cases, a caterpillar lies curled up, and one sees through a fly's wings. An insect gets smaller from the outside in as it is cut up, and one sees its flesh where it has been. Ants stand round it, look at it, and step backward or forward as it goes. In the nest it lies on its back, with its legs drawn up, as dead insects do.
  - **Six kinds of food instead of yellow balls** (v0.10, `game/food_pictures.gd`). Every crumb is drawn as what it is, wherever it is: outside, in the jaws, on the heap, and on the button. There are four pictures of each kind, all in one file, `game/pictures/food.png`, that `tools/draw_art.gd` draws, so that a whole heap is one draw call. Outside they lie on what they come from (`game/surface_view/food_source.gdshader`): an ear of grass, the head of a sunflower with an empty cell for each seed, hazel leaves, a twig of a bush, moss, and a slice of bread that gets smaller. Fresh food on the heap turns brown before it goes bad.
  - **Eating is seen.** The crumb in an ant's jaws gets smaller with every bite. Two ants that share food step up to each other, stroke each other with their feelers, and a golden drop goes from mouth to mouth. A larva nibbles at its piece. One that is hungry holds its head up and sways (v0.11). The queen fills out when she has eaten.
  - **The worm** (second round of v0.5, `game/worm_renderer.gd`, `game/worm.gdshader`) is a round body with [smooth, shiny scales](https://encyclopedia.com/science/encyclopedias-almanacs-transcripts-and-maps/blindsnakes), as real blind snakes have them, and a forked tongue that flicks out now and then. Outside it winds from side to side, and its body slides along windings that lie still on the ground. In a tunnel it goes as snakes do there: it [presses bends of its body against the walls and straightens them to push its front ahead](https://en.wikipedia.org/wiki/Concertina_movement), and then pulls the rest after it. When soldiers bite it, it writhes.
  - **Earth that has been carried out is brown,** and lit from one side like the stones, so that one sees how high it lies (third round of v0.8, `game/surface_view/ground.gdshader`). A load tumbles apart as it is dropped. The nest is a slice through the ground, and so whatever lies along that line is seen from the side there, on top of the ground: a hill that you make beside the entrance as well.
  - **Rain** (v0.10, §10.5). From above one sees the drops come down and the rings that they make, the ground gets dark and here and there shiny, and the light is that of a cloudy day (`game/surface_view/rain.gdshader`). In the nest it falls before a grey sky and into the shaft. Water runs down as a few strands that wind round each other (`game/rill.gd`), and stands in the chambers with small waves, over everything that is in it (`game/water.gdshader`). Since v0.14 the nest's own water is seen on its way as well: between two ticks each cell of it is shown where it has got to by then (`game/water_renderer.gd`).
  - **It digs by thrusts** (third round of v0.8, `game/worm_renderer.gd`, `game/moving_earth.gd`). A real burrowing snake [thrusts its head into the ground from a body that lies in loose bends and so holds on to the walls, and shovels from side to side](https://zendy.io/title/10.1002/jmor.20743) (only the summary of that paper was read). So it bends against both walls, draws its head back, strikes, and swings its head to and fro. With every thrust the ground cracks, and a piece of it breaks to crumbs, which are pushed aside, slide back along its body and fall. And before it breaks into a tunnel or a chamber, crumbs trickle from the wall there, more and more of them: whoever stands on the other side sees it coming. That is so with a tunnel that you have closed, too.
  - **At a hole** (v0.10) its body sinks into the dark outside, and in the nest one sees it crawl over the rim: what lies on the ground within two tiles of the hole is shown there from the side, and fades further off. When it breaks through the ground earth flies all around.
  - **It eats with its lower jaw** (`game/worm_head.gd`), which rakes in and out. With every stroke a larva goes in a little further, or another crumb. Its head darts at the queen as far as it has to, and an ant that it snaps goes into its mouth. What it has swallowed travels down its body as a lump, and its belly gets thicker.
  - **Eggs, larvae and pupae are pictures** since v0.11 (`game/brood_pictures.gd`), because the shapes that code drew before looked flat. An egg shines like a pearl. A larva has rings, and fine hairs when it is grown, and through its skin one sees whether it has eaten. It lies on its belly with its head up. A pupa is an ant already, folded up, and turns from white to light brown: first its eyes get dark, then its jaws and legs. Whoever is carried, robbed or eaten looks the same as where it lay.
  - The queen never lies still, since the second round of v0.5 (`game/queen_renderer.gd`). Each of her feet stays where it is until her body has gone on too far, and then steps after it, so she really walks, and turns round on the spot. She breathes, shifts her weight, feels about, and turns her head to an ant or a larva close by. On the run she lays her feelers back. Now and then she cleans one: she bends it down and strokes along it with her front foot.
  - **She is led like any ant** (v0.14, `game/queen_renderer.gd`): with the bright edge of whoever you are, which turns red as she is hurt. A queen who has founded her nest herself is drawn by the same code from when she goes below the ground. At first she is slender and as dark as the young queen outside, and both change so slowly as she fills out that nobody sees when. She digs with her head, carries a lump of earth, and bends down to a larva that she feeds.
  - **Golden arrows** (v0.14, `game/ant_renderer.gd`) beside your ant point to your other nests, smaller ones the further away they are. The one that points home stays as it was. Beside a young queen in the air a single one points to where there is room for her nest, and over such a place her own edge is golden.
- **On the surface ants are seen from above**, with a silhouette of their own (`game/ant_renderer.gd`). The ground is patches of desaturated green (`game/surface_view/ground.gdshader`), and around the entrance, a dark hole, lies the soil the ants have brought up. The stones are grey, with broken faces and lichen on them, the twigs brown, with bark and stubs (`game/surface_view/obstacle.gdshader`). They are lit from the top left and throw shadows.
  - **While the view tips over** (§10.2) every ant is drawn as it is seen from there, point by point, instead of by one of the meshes made for the side and for above (`AntShape.draw_from`). At both ends that is the very same picture.
  - **While one looks at a plant from the side** (§10.10, `game/nest_view/leaning.gd`) every leaf is the same picture as from above, only seen from there: each knows how high both of its ends are, and the shader puts them there. Leaves that are nearer than your ant are drawn over it, and one sees through them around it. Whatever stands beyond the horizon stands on that, and gets paler the further away it is. The tree in the north goes up behind everything as a wall of bark, and the one in the south, which would be in the way, fades. Rain falls instead of being seen from above, and a worm is as thick from there as from above.
  - **A seed that falls is seen to fall** (§10.10, `game/surface_view/fall_renderer.gd`), whether by itself or because an ant let go of it.
  - **Cut plants** (§10.11) are made of the same pictures as whole ones, of which only a part is drawn (`game/cut_shapes.gd`), with a light, fresh edge. So a half-moon in an ant's jaws has the very veins that are missing in the leaf (`game/snippet_shape.gd`). Everything beyond a notch is turned around that in the shader, so a plant trembles, leans and falls without being built anew. Pieces that come off flutter down to and fro.
  - **An ant on a stone or a twig is seen to climb** (third round of v0.8, `game/surface_view/footing.gd`). It tilts with the ground under it: seen from above its body gets shorter on the way up and down, and lies back from its feet. It is a little larger the higher it is. And every ant outside has a shadow, which begins at its feet and falls on the stone, or down beside it. It is the same for the worm.
- Placeholder strategy for the first three months: **coloured shapes.** Art never blocks systems work.
- **The nest reads as a cross-section through a real colony** (`game/terrain.gdshader`): grainy soil darkening with depth, a darker band of packed earth around every cavity, air lighter than the soil so near-black ants stay readable, rounded stones, and a strip of sky above ground level. Daylight falls into every opening, and the soil around the entrance is heaped up into a crater. Low, flat chambers on a steep, winding shaft (§4.8). Soil being dug crumbles to loose dirt before its hole opens. No roots. Since v0.10 the lowest third is red clay with pale patches, a coat of it on a wall is smooth and lumpy, and dug up it is lighter and redder than other dirt (§4.9). Still procedural coloured shapes, not final art.

### 11.4 Audio

None in v1.

### 11.5 A small book

Since v0.11 (`game/book/`, `data/book.json`), decided by cards on 27 and 28 December 2026, after "no information on how to farm aphids", and on three things more. In the pause there is a button with an open book. Each page has a picture and one or two short sentences.

- **"Only what you've met":** a page is there from the moment when the player meets what it is about (`game/book/encounters.gd`): the first aphids nearby, the first rain outside, the first time that the button offers something. So nothing is given away. Then a little book flies from the ant to the pause button, which has a golden disc on it with the number of new pages until they have been looked at. Never more than one page in nine seconds.
- **It opens at the first new page.** Arrows or a swipe turn the pages, small squares lead to an overview of all that there are, as small pictures, and a cross closes it. New ones have a golden frame there. The game stands still meanwhile.
- **The pictures are the game itself.** `tools/draw_book.gd` sets up a scene for each page and photographs it, so they can be taken again when the art changes (`ART.md`).
- **What has been met is remembered on the device** and not with a colony (`user://book.json`), as the hands are.
- **A hand shows each new thing once** (§15.5, `Hands.DEEDS`): the first time that the button can begin a store, raise a queen, take up an aphid and so on, a hand taps on it, until it has been pressed. And one taps on the moon when all is well in winter.

There are 67 pages since v0.14: as the queen, another nest on foot, and room for a nest are new. That is the third exception from "No text anywhere" (`NOT_IN_V1.md`, 25).

---

## 12. Debug tooling

Built **before** content, not after. This is roughly two evenings of work and it pays back for the life of the project.

- **Live tuning overlay** — sliders bound to every feel and balance parameter, adjustable while the game runs. Built in v0.1 (`tools/tuning_overlay.gd`) with the values that crawling and digging by thumb depend on; a new tunable gets its slider in the same change, and by now there are about seventy, in three groups: the ant, trails and the colony. A button in the corner opens it down the left third of the screen, so one thumb can move a slider while the other plays. The device remembers changed values until `tuning.json` itself changes them. Copy puts them on the clipboard in that file's layout, and Reset goes back to the file
- **Colony runs** — `tools/colony_run.gd` plays many colonies headless, on all cores, and prints how they went: ants, larvae, food and deaths over time, and which colonies died out. Any number in `tuning.json` can be changed for one run on its command line. Built in v0.2; the README says how to use it
- **Watching the colony** — a Colony button beside Tune shows the whole nest at once, or, with another button, the whole surface, on the desktop and on the phone (`tools/colony_overlay.gd`, v0.2). It is the same world as in the game, and it goes on meanwhile, with the player's ant living by itself. Left alone from the start it is, tick for tick, what the colony runs play. A panel says how the colony is doing and how long a tick takes, which is how to find out what a phone can carry
- **Time controls** — pause, 0.25×, 4×. So far only for watching: pause, 1×, 4×, 20× and 60×, because a colony takes about an hour to grow up. If the machine cannot keep up, the colony lives more slowly, and the panel says so
- **Spawner** — drop an ant, larva, worm, or food anywhere. So far the Colony panel has a button that sends the next worm at once (v0.5), and since v0.11 one for the scout of the rivals and one for their raid
- **Seed field** — settable, and the current seed always displayed (so far only while watching, where Restart begins another colony from the next seed)
- **Scenario loader** — one-click states such as "brood chamber under attack, 3 workers, 40% food"

Tools live in-build behind a debug flag, on by default until ship: `debug_tools`, on the nest view's root node.

**They are hidden at first** (v0.6). A finger that rests on the numbers at the top of the screen for three seconds shows the two buttons, and the device remembers it. Another three seconds hide them again. So you and your friend have the same app, and only yours has tools. (After playing 0.11.5: "the colony panel has not been accessible since multiple patches ago". In every test the two buttons come up, also at the phone's own resolution. But the strip with the numbers is only 5 mm high and 3 mm from the edge of the screen, a finger may not slip by more than 2.7 mm, and nothing shows that it has been noticed. It may also be that the phone ignores a finger that rests that close to its curved edge. Since 0.11.6 they have a dark ground, because on snow nobody could see them. Asked on 30 December 2026 how they are to come up instead, you wrote: "It works". So it stays as it is.)

Words are fine here: "no text anywhere" (NOT_IN_V1 #25) is about the game, not its tools.

The reason this comes first: game design demands a tuning loop measured in seconds. If every iteration requires a code change, tuning silently stops happening and the game feels like a first draft forever.

---

## 13. Testing

GUT, from day one, targeting `sim/` **only**. Presentation is not tested, with one exception: `tools/checks/` holds the scripts with which Claude tries the game by touch on a screen that nobody sees, and measures the balance. They are run by hand, not by `tools/check.sh`, and are not in the Android build. What has been tested in each version, how it came out and what it has found is in `TESTS.md`, with screenshots.

Representative tests:

- A colony with 10 workers and 100 food survives 5000 ticks
- The pheromone field conserves total mass under diffusion alone
- Forage scent decays to below 1% within the expected window
- A worm reaching the nursery with no soldiers present kills larvae
- Terrain mutation triggers exactly one distance-field rebuild per tick, not one per tile
- The same seed produces byte-identical colony state after 10,000 ticks
- An ant on a surface that is dug away re-attaches rather than falling out of the world

For now, checks run **locally**, not on a hosted CI runner: one script, `tools/check.sh`, runs the `sim/` boundary grep and the headless GUT suite, and is wired into a git pre-commit hook so it can't be forgotten. Since v0.14 it runs every file of tests by itself, as many at the same time as the computer has cores ("Only faster", §15.13), which takes four to seven minutes on four of them, where it was 19 to 26 one after the other. An error of the engine that no test expects fails it now, too. Moving the same script onto a self-hosted runner (tests on push, APK build on tag) is a later step and needs no change to the script itself.

---

## 14. Milestones

| Rung | Contains | Question it answers |
|---|---|---|
| **v0.1** | One ant, hand-made tunnel, crawl + dig, tuning overlay, running on the phone | Does surface-crawling feel good under a thumb? |
| **v0.2** | Headless colony sim: 20 ants, food, larvae, hunger, GUT tests | Is there an economy here, or does it always spiral? |
| **v0.3** | Pheromone field, gradient-following, trails visible; the surface in its plainest form, and going out onto it; your ant a worker of a living colony | Is indirect control satisfying or frustrating? |
| **v0.4** | Entrances you dig yourself, workers that dig and haul spoil, room for every ant, a surface worth crossing, numbers on screen and pause | Is this one game or two? |
| **v0.5** | One worm, larvae at risk, alarm, closing a tunnel, soldiers that fight; two buttons for your ant; wind; ants that really step, and dig more realistically | Does the worm make it a real bet how far out you go? |
| **v0.6** | A nest of its own for every game; how a game begins, ends and is kept when you leave | **The build you show your friend.** |

Each rung is independently abandonable. If the answer to a rung's question is bad, that is a successful outcome — it was cheap to find out.

v0.4 was the heaviest rung because Package B put a second scene, a second camera, and a transition in it. On 24 December 2026 those moved to v0.3, along with possession, because trails need somewhere to lead: what is left for v0.4 is what makes the second scene more than an open plain.

v0.5 was cut in two on 24 December 2026 (§15.4). The worm is what the whole design rests on (§1.1), and nobody has felt it yet. So it comes first, and the build for your friend after it, as v0.6. The surface map that v0.5 was to bring is there already: since v0.4 every colony has stones, twigs and food of its own.

### 14.1 The v0.6 target — first five minutes

| Time | Beat |
|---|---|
| 0:00 | Wake in a small pre-dug nest. Queen, ~10 ants, 3 larvae, a little food. |
| 0:30 | Crawl. Discover surfaces work in every orientation. |
| 1:00 | Find the entrance, transition, see the surface for the first time. |
| 1:30 | Find a crumb. Pick it up. Notice you're slower. |
| 2:30 | Carry it home. Watch the trail you laid start pulling other ants outward. |
| 3:30 | A larva matures. Population ticks up. |
| 4:00 | Food number starts dropping — more mouths. |
| 4:30 | A worm burrows in at the map edge. |
| 5:00 | It reaches the nest before you do. |

---

## 15. v0.1 — immediately actionable

Ordered. Each item should be a separate commit or small series.

1. **Project setup.** `4.7.2.stable` pinned in README. Git repo, `LICENSE: TBD`. Directory skeleton per §2.5. `.gitignore` per §2.7. GUT installed under `addons/`. `CLAUDE.md`, `NOT_IN_V1.md`, `data/tuning.json` already in place.
2. ✅ **Android export pipeline.** Done. JDK 17, command-line SDK, debug keystore, `arm64-v8a` preset, Compatibility renderer, one-click deploy to the OnePlus 12. `main.tscn` + `main.gd` draw an orange square that follows touch — this is the deploy sanity check, the main scene until item 11 replaced it with the nest. Both files stay in the repo, unused. Baseline tagged `v0.0-pipeline`.
3. **Local check script.** `tools/check.sh`: the `sim/` boundary grep, and a headless GUT run that passes with zero tests. Installed as a git pre-commit hook. Hosted CI is deferred.
4. **`sim/terrain.gd`.** Terrain grid in cells (`cells_per_tile` to a tile edge), materials, `dig_progress`, solidity and density queries, round dig bites. Hand-authored map loaded from JSON, described as shapes (§4.1).
5. **`sim/movement.gd`.** Surface adhesion on the smoothed outline (§6.1): position on the outline, normal, facing, the keep-going direction rule, turning on the spot, convex and concave corners with the body swinging over `corner_ease`, digging under the feet.
6. **`sim/ant.gd`.** Minimal: one ant, position, normal, facing, movement intent, dig intent.
7. **`sim/world.gd`.** The 20 Hz fixed tick loop, seeded RNG, event list.
8. **`sim_tests/`.** First real tests: an ant traverses a convex corner without leaving the surface; an ant on a dug-away tile re-attaches; the tick is deterministic across two runs with the same seed.
9. **`game/` terrain renderer.** The cross-section look (§11.3) drawn from terrain state. Placeholder colours.
10. **`game/` ant renderer.** Rigid shape rotated to normal, interpolated between ticks.
11. **`game/input/`.** Drag-toward-direction → movement intent. Contextual dig.
12. **`tools/` tuning overlay.** Sliders bound to `crawl_speed`, `turn_rate`, `perpendicular_deadzone_deg`, `corner_ease`, `dig_time_base`, `dig_bite_radius`, and to what later items added: `dig_bite_overlap`, `dig_aim_limit_deg`, the five `input` values, `default_zoom`, `camera_smoothing` and `step_across_reach`. Live, on device. (`cells_per_tile` needs the map rebuilt, so it is a reload, not a slider.)
13. **Deploy and play.** Spend at least two days doing nothing but moving sliders with your thumb.

**The question v0.1 answers is not "does the code work."** It is *does crawling along a tunnel ceiling with one thumb feel like being an ant.* If the answer is no, that is worth knowing after two weeks rather than after six months.

### 15.1 v0.2 — the colony, headless

Ordered, like the list above. The game goes on running its one ant. The colony runs in the same nest from the command line, and nothing of it is drawn before item 8.

1. **`sim/surface.gd`.** Keep each worked-out piece of outline until digging changes it. Many ants on the same outline need this to run fast.
2. **`sim/distance_field.gd`.** The ways to the entrance and to the granary (§6.3), and `sim/movement.gd` following them, slower when carrying (§6.4).
3. **`sim/outside.gd`.** Stands in for the surface. A worker really crawls the part of its trip that is in the nest. Outside it is only gone, for a time between `time_outside_min` and `time_outside_max`, and comes back with a crumb if there are any left.
4. **`sim/colony.gd`.** The food pool, hunger (§8.6), the brood, the queen's laying and the castes.
5. **`sim/world.gd`.** A colony living in the nest: `World.colony_from_dict`. The hand-made map says where the entrance, the granary and the nursery are. The three tests of §13 that a colony makes possible.
6. **`tools/colony_run.gd`.** Many colonies at once (§12).
7. **Find the numbers.** Run colonies, change numbers in `tuning.json` and run again, until the colony does what §1.4, §8.4 and the note on its numbers in `tuning.json` ask: about 80 ants after 40–60 minutes of good foraging, and dead in 20–30 minutes when played badly. With nobody playing, good foraging means that food keeps growing back, and playing badly that it stops.
8. **`tools/colony_overlay.gd`.** Watching a colony live in the nest, with buttons for its time and sliders for its numbers (§12). It is more than the "headless" of §14, and was added because numbers in a terminal were no way to see v0.2 run. v0.3 builds on it: trails are something to look at.

Left for later rungs, although §7 and §8 describe them: scent (v0.3), and digging by workers, spoil and chamber space (v0.4).

**The question v0.2 answers** is *is there an economy here, or does it always spiral.*

**What came out:** there is an economy, and it does not spiral. All of it was measured with `tools/colony_run.gd` or the same simulation, with the numbers `tuning.json` has now:

- A colony reaches 80 ants after 40 minutes and stays at what its food can feed: 84 after one hour, 86 after three. No ant and no larva starved in any of 16 colonies.
- When food stops growing back, the colony is dead 24 to 25 minutes later, whether that is at the start or after an hour.
- When it stops for only 21 minutes, 25 to 36 of the 84 ants starve. Forty minutes after it is back, the colony is 84 again.
- Eight to ten workers gather everything that grows back, and the rest of a grown colony come home with nothing. As long as that is so, better trails (v0.3) will hardly bring in more food.

### 15.2 v0.3 — trails

Ordered, like the lists above. Decided on 24 December 2026:

- Ants find their food on the surface seen from above (§10.1), brought forward from v0.4 in its plainest form: open ground, an entrance and food.
- The hand-made nest is rebuilt like a real one and opens to the outside.
- Your ant is a worker of the colony. It picks up a crumb by crawling onto it and puts it down in the granary.
- Few workers scout by themselves. The others stay in the nest until they come across a trail, and then follow it.
- At a fork the stronger scent is likelier to be followed, but never certain.
- Food has a smell of its own. Ants turn toward it from about 4 tiles away, the surer the closer, and the player can see it. (Decided after item 7, when it showed that scouts searched all but blindly.)

1. **The nest.** Low, flat chambers one below another on a steep shaft that is open at the top (§4.8).
2. **The surface.** Open ground with food lying on it, ants that search it and find their way home, and the entrance that joins it to the nest. It replaces `sim/outside.gd`.
3. **`sim/pheromone_field.gd`.** Forage scent in both scenes: laid by ants that carry food, spreading and fading (§5).
4. **Scouts and followers.** Workers that wander in the nest until they scout or meet a trail, and ants that choose their way by scent (§6.3).
5. **Seeing it.** The surface and its ants drawn from above, the scent in both scenes, and either scene to be watched.
6. **Your ant.** One world for the game and the colony; your ant steered in both scenes, and the view that goes along with it.
7. **Find the numbers** again, now that food lies at real distances.
8. **Play it** on the phone.

Left for later: alarm scent, and the link between the two scenes' fields that carries it out of the entrance (§5.4). Nothing raises an alarm before there is a worm.

**The question v0.3 answers** is *is indirect control satisfying or frustrating.* The answer, played on 24 December 2026: "The animations need more work, but for this stage, everything looks good."

**What the numbers did in v0.3,** measured headless with `tools/colony_run.gd` or the same simulation. "With a player" is a simple program that steers the possessed ant: it searches by what a phone's screen would show, brings home one crumb from each source it finds, and looks for the next.

- **The colony answers your trail.** With 5 other workers at home, one crumb that you bring home from 30 tiles away sends 3 of them out within a minute, the first usually within 10 seconds, and in two minutes they fetch 9 more. One crumb brought by another ant sends out hardly anybody.
- **A trail five times as strong is followed far better.** Of ants that set out along a fresh trail of 40 tiles, 92% get to the food if it is yours and 34% if a single other ant laid it. After three minutes it is 39% and 7%, and 7% would get there by chance.
- **With a player who scouts, a colony has about 57 ants after 30 minutes and 75 after an hour.** Left alone it has 32 and 60. Before food had a smell and ants noticed it from 2 tiles, that was 25 and 50, and with a player much the same as now. So the smell helps the colony's own scouts, and yours is still worth having. Both end up between about 70 and 85 ants. Of 8 colonies left alone for three hours none lost a single ant to hunger.
- **When food stops growing back after an hour, the colony is dead 40 to 50 minutes later.** In v0.2 it was 25. The queen counts on less now and leaves more in the store. §1.4 wants a badly played colony dead in 20 to 30 minutes, but so far there is nothing a player could do badly enough to kill one. That number is worth another look once there is a worm.
- **It costs more than in v0.2, and is still light.** A tick takes 0.9 ms with 83 ants and 2 ms with 163, on the same 2.1 GHz server core. On screen, 67 ants take 46 draw calls in the nest and 23 on the surface. The phone has not been measured yet.

### 15.3 v0.4 — one game

Ordered, like the lists above. Decided on 24 December 2026:

- What makes the surface worth crossing are stones and twigs that ants have to walk around, and bigger finds further out.
- An entrance you dig comes out on the surface as far left or right of the first one as it is in the nest. Ants go home through the entrance they came out of, so the colony starts using a new one once a trail runs through it.
- Every ant needs room, not only the larvae: there are never more than three of those at once. When it gets crowded the queen waits, and idle workers widen chambers or dig new ones. What the player digs counts too.
- Only the numbers and pause come now. Alarm, collapsing a tunnel and the share of soldiers come with the worm in v0.5: until then there is nothing to use them on.
- The animations get their work in v0.5 (§11.3): legs that step, and more realistic digging.
- Wind that carries the smell of food (§17) comes later still.

1. **Entrances.** A shaft dug up through the top of the ground is a way out, and a hole in the surface (§10.3).
2. **Dirt.** Workers carry out what has been dug, load by load, and heap it up around the entrances (§4.3).
3. **Room.** How many ants the nest has room for, a queen who waits, and workers who dig (§4.4, §8.3). The nest starts smaller, so that it can grow.
4. **The surface.** Stones and twigs in the way, and more food the further out it lies (§8.1, §10.1).
5. **Numbers and pause** on the screen (§11.1, §11.2).
6. **Find the numbers** again.
7. **Play it** on the phone.

**The question v0.4 answers** is *is this one game or two.*

**What the numbers do now,** measured as in v0.3 (§15.2). The program that plays "with a player" brings home one crumb from each source it finds. Where it digs as well, it does so only while the nest is crowded, a bite every three seconds.

- **Digging pays.** With a player who scouts and digs, a colony has about 48 ants after 30 minutes and 78 after an hour. If the player only scouts it has 34 and 58, because the queen waits two thirds of the time. Left alone it has 27 and 49. For that workers dig at a tenth of the player's speed; at a fifth, digging made only half the difference.
- **An entrance that you dig does not bring in more food.** With a find 45 tiles away and an entrance dug 30 tiles that way, 20 ants bring in 209 crumbs in 10 minutes, and 191 by the first entrance. If the player lays the trail with three crumbs instead of one it is 202 and 206. The way outside is shorter, but the way through the nest to the granary is as much longer (§10.3). Two ways out of that were tried: with food put down just inside the entrance it is 350, and if open ground were walked at 0.6 of the speed in tunnels it is 158 against 119. Decided on 24 December 2026: left for v2 (§17).
- **The surface is worth crossing, and costs something to cross.** On bare ground the same colony has 59 ants after 30 minutes instead of 48.
- **Trails are followed better than in v0.3,** old ones above all, because of the two rules on bends and on not turning back (§6.3): a trail of yours that is 40 tiles long brings 93% of the ants that set out along it to the food, and 52% after three minutes. It was 39%. One crumb that you bring home still sends out about 3 of 5 idle workers within a minute, stones or not.
- **Nobody starves.** Of 8 colonies left alone for three hours none lost an ant to hunger, and they ended with 68 to 82. When food stops growing back after an hour, the colony is dead 50 to 60 minutes later.
- **It costs as much as before.** A tick takes 1.1 ms with 83 ants and 1.7 ms with 163, on the same 2.1 GHz server core, and 3 ms on average while somebody digs. The phone has not been measured yet.

### 15.4 v0.5 — the worm

Ordered, like the lists above. Decided on 24 December 2026:

- **v0.5 is the worm and all that belongs to it, wind, and the animations.** A nest of its own for every game, how a game begins and ends, and the build for your friend are v0.6. A colony is then also kept when you leave the app, and goes on the next time.
- A real animal does what our worm does: the wormsnake, a small blind snake that [follows the scent trails of ants to their nest and gorges itself on the brood](https://digimorph.geo.utexas.edu/specimens/Leptotyphlops_dulcis/). So the worm finds the nest by your trails: an entrance without a trail is mostly left alone.
- It eats its fill and leaves, unless soldiers drive it off sooner. The first one is small, and each that comes after it is bigger. The queen is the last thing it goes for, but it can kill her.
- A larva takes about five minutes to grow up instead of 90 seconds. Until now there were never more than three at once, and often none, so there was nothing to lose.
- Workers carry the larvae out by an entrance that the worm is not using, and back when the alarm has faded. That is what an entrance you dig is good for. With only one entrance they take them to the chamber that is furthest from the worm.
- Every ant that meets the worm raises the alarm, weakly, and you about five times as strongly. One tap, and your ant lays alarm for about five seconds wherever it goes.
- There is no slider for the share of soldiers. The more alarm there has been lately, the more of the new ants become soldiers.
- Only you can close a tunnel: hold a button that is only there while your ant is in one, and the earth comes down behind you. The workers dig it open again later. The worm cannot dig: an enemy that tunnels is left for v2.
- Taking something up and putting it down is an interaction, so it has a button, food and larvae alike. It is the same button as for closing a tunnel, and its sign says what it does. It and the alarm button are in the bottom corner on the side of the thumb that is not steering, and change sides when you do.
- The queen can be fed: bring her a crumb, and she lays at once. You see her lay, and a worker takes the young one to the others.
- You see more of the digging. Digging by strokes of the thumb, a bite for every stroke, is a switch in Tune, to be tried.
- Legs that step, an ant that turns round instead of flipping over, and feelers that move.
- Wind comes now, not in v2. It turns slowly, and food smells in a strip downwind of it.
- Playable as soon as possible: what makes the worm playable is built first, and the wind and the animations after that.

1. **The brood.** Larvae that lie somewhere, five minutes to grow up, and workers and you who carry them. With it the button that takes up and puts down, and feeding the queen.
2. **Alarm** in both scenes, the link that carries it through an entrance (§5.4), and the share of soldiers that follows from it.
3. **The worm** (§9), soldiers that fight it, and workers that flee and bring the larvae to safety.
4. **Closing a tunnel** (§4.6), and workers that open it again.
5. **Seeing it**: the worm, alarm and the glow at the entrance, the two buttons, and a button in the Colony panel that sends a worm at once.
6. **Wind** (§6.3).
7. **The animations** (§11.3).
8. **Find the numbers** again.
9. **Play it** on the phone.

**The question v0.5 answers** is *does the worm make it a real bet how far out you go.*

**What the first playing changed (25 December 2026).** The worm does make you think about how far out you go, so that question is answered. And v0.4's is too: digging and the surface are one game. This is the second round, from what was said after playing:

- **You dig by strokes of the thumb.** They feel better than holding still, so holding still is gone, and the switch with it (§11.1).
- **The worm has a scent of its own** (§9). The wind carries it, as it does that of food, and ants that get into it raise the alarm. It stays on the ground for about a minute where the worm has been, and ants that cross it raise the alarm too. And soldiers shy away from it: they do not dare to bite while there is only weak alarm.
- **Any worm can kill the queen,** the first one too. Before, the first three could not.
- **The queen walks** (§7.2). She strolls through her chamber and lays wherever she is, gets away from the worm as far as she can, and comes to your ant if it has a crumb for her. She also breathes, moves her feelers and her head, and cleans herself. There are kinds of ant whose queen walks a lot: that of *Diacamma* [frequently roams the nest](https://pmc.ncbi.nlm.nih.gov/articles/PMC10075462/).
- **You see how the worm eats.** A real one [rakes its prey in with the front half of its lower jaw, which flexes rapidly in and out](https://digimorph.geo.utexas.edu/specimens/Leptotyphlops_dulcis/). And how it crawls is more like a real snake.
- **The alarm button is smaller,** so that nobody presses it by accident.

**Why the worm is not the one that was planned.** Before anything was built, the worm of `tuning.json` was worked out on 80 colonies of half an hour each: 200 health every time, the first at the nest after five minutes, one about every three and a half minutes after that. The nest then has two to four soldiers, and it takes four. Not one of 64 raids was driven off, even with every soldier there at once. With a first worm of 60 health, and 20 more each time, 57 of 64 were. Such a colony had 46 ants after half an hour, against 35 if its soldiers never came, and 50 without worms. So the alarm is worth raising, and a raid that gets through is not the end.

**What was found once it was built (item 8).** Played out, those first numbers made no bet at all. Not one worm ever got a larva, at any size, and raising the alarm did more harm than good. The nest is small and ants are quick: two seconds after a worm had come in, every soldier was at it and every larva in somebody's jaws. What changed it: a worm is slower in the tunnels, and soldiers slow it down instead of stopping it (§9), they wait inside the entrance instead of running out one by one (§7.2), weak alarm is not passed on (§5.2), and the worm follows larvae that are carried away. One raid each, on colonies as they are at that time, ten times over. How many larvae and soldiers it cost:

| Colony | Worm | You are far out | You come home and raise the alarm | And you close the shaft too |
|---|---|---|---|---|
| 8 ants, 2 of them soldiers | the 1st, 100 health | 2.4 larvae, 1.3 soldiers | 0.6 and 1.5 | none and 1.5 |
| 11 ants, 3 soldiers | the 2nd, 130 | 2.1 and 0.7 | 0.3 and 0.6 | none and 1.1 |
| 20 ants, 6 soldiers | the 4th, 220 | 0.4 and 0.8 | none and 0.8 | none and 2.4 |
| 38 ants, 13 soldiers | the 7th, 480 | 0.2 and 1.5 | none and 1.0 | none and 1.5 |

These are the numbers with the worm's scent, that is after the second round. Before, being far out cost the colony of 11 ants 2.0 larvae and being at home 0.6: soldiers that shy away have made the difference larger. An alarm that comes early is worth something too. Raised when the worm is still 36 tiles from the entrance, it costs 1.1 larvae, at 16 tiles 0.3, and raised only once you are in the nest 0.2 to 0.5. What helps nobody is an alarm that comes when the worm is in already.

So it matters most while the colony is small. A large one with enough soldiers looks after itself, unless raids come faster than it can replace them. **Whole colonies** with a scripted player who scouts and digs have about 32 ants after half an hour and 36 after 40 minutes, with a player who had no worms at 60. None of 22 died. It made no difference there whether that player raises the alarm, because it hardly ever notices the worm in time. **Left alone, three of four died** after 11 or 12 minutes: by then there are few larvae and little food, so the second worm goes for the queen. It was two of four, after 23 and 29 minutes, as long as the first three worms could not kill her. (With worms that grow by 1.4 instead of 1.3 each time, colonies stopped growing after half an hour.)

### 15.5 v0.6 — the build for your friend

Decided on 25 December 2026:

- **Every nest is different,** and so are the plans: one shaft or two, forks and loops, besides the depth, the sides, the widths and the stones.
- **Two ways to begin.** With three chambers, 8 ants, 3 larvae and a little food, as now (10 ants since the third round of v0.8, 4 of them soldiers). Or with a single chamber, the queen and 3 ants (6 since then, two of them soldiers: §15.7): then you dig the rest, and it goes more slowly at first. They can become levels of difficulty one day (§17).
- **A start picture,** with a sign to go on and signs for a new colony. All of them are always there. Whoever begins a new colony ends the old one, and there is no other way to give one up.
- **Small hands show what the thumb does,** such as a swipe into the ground, each only until it has been done once. There are still no words.
- **When the queen is dead the colony lives on,** without new larvae, until its last ant is gone. That is closest to nature: in one kind of ant [about half of such colonies were still there in the fourth year](https://pmc.ncbi.nlm.nih.gov/articles/PMC7882922/).
- **Nobody replaces her.** Colonies of many kinds do raise new queens when theirs is gone. But those hardly ever take her place, because they [mate on their flight and do not come back](https://archive.org/download/biostor-174824/biostor-174824.pdf). In Argentine ants they [mate in the nest and begin to lay at once](https://groups.csail.mit.edu/mac/projects/psyche/95/95-059.html); that was offered, and not taken.
- **The end is shown:** the view goes out to the whole nest, it gets dark, and there are numbers: how many minutes it lived, how many ants it had at most, how many larvae it raised. More elaborate than that.
- **Nobody wins.** A strong colony goes on until it is lost.
- **A colony is kept** when you leave the app, and stands still while it is closed.
- **Tune and Colony stay in the build** for now, but hidden (§12).
- **An icon and a splash screen of its own,** instead of Godot's. Claude draws both for now, from the nest and the ants of the game. Both are set in `project.godot`, and the icon in `export_presets.cfg` too. The splash screen has the game's name on it, which is the only text in the game.
- **The app's ID is `com.appoox.thehive`,** for now. It was a placeholder before, and has to be right before anybody else has the app.

**In this order:**

1. **A colony is kept** (`sim/world_state.gd`, `game/colony_file.gd`): once a minute, and whenever the app is left. Since v0.14 it waits up to 15 seconds for a moment without a thumb on the screen, because with several nests it takes long enough to be seen. `WorldState` has no list of what has to be kept. It goes from the World to everything that it has, and notes every variable by its name, so that what is added one day is kept too. What can be worked out again is left out, such as the ways through the nest. That makes 11 KB for 50 ants, and takes 5 ms on the development machine. A colony that is taken up again goes by today's `tuning.json`.
2. **The start picture** (`game/start/`): the whole nest as it was left, and three signs below it: go on, a new colony with a large nest, and one with a small nest. (Since v0.10 there is a fourth, for a game of which one chooses what is in it: §15.9.) As long as a colony lives, the signs for a new one have to be held until their ring is full. If nobody lives there yet, the nest behind the signs is the one that a large new colony gets. The small nest has a single chamber for the queen, the brood and the store. It starts with the queen, 3 workers, 1 larva and 4 crumbs, and its first worm comes after nine minutes instead of four and a half (`small_start` in `data/tuning.json`). It is harder: with the scripted player it had 23 ants on average after half an hour, instead of 28. Left alone five of six died with the first worm.
3. **A colony without its queen** lives on (§8.5). **When its last ant is gone** the view goes out to the whole nest (`game/end/end_picture.gd`), and its life goes by once more in five to eleven seconds: the nest grows as it was dug, bite by bite, and below it a curve shows how many ants there were. Every worm has its mark there, crossed out if it was killed, and so has the queen's death. Then there are five numbers: minutes lived, ants at most, larvae raised, crumbs brought home, and worms killed of those that came. A touch goes straight to these. What it needs is noted from the first tick on in `sim/chronicle.gd`.
4. **Hands that show the strokes** (`game/hud/hands.gd`), moving over the place where the thumb should go. How to walk comes right at the beginning. How to take a crumb and how to put it down come when the button is there for it for the first time, and how to raise the alarm when a worm can be seen or smelled. How to close a tunnel comes after that, when there is a worm and a tunnel to close. How to dig comes when the ant stands in the nest and it is crowded, or after 75 seconds. Up on a plant (§10.11) one hand draws an arc when the ant stands still on a leaf, and another strokes against a stem. Each goes for good once it has been done, on this device, and rests for a while after three rounds.
5. **A nest of its own for every game** (`sim/nest_plan.gd`, §4.7). 240 of them were looked through: every chamber can be reached from every entrance, and the queen and the brood have the room they need. Colonies do as well in them as in the hand-made one, with 28 ants on average after half an hour in both. `tools/colony_run.gd` plays in them too.
6. **The icon and the splash screen** (`art/`). The icon is the player's ant with a crumb in its jaws, at home in a chamber. The splash screen is the game's name, dug into the ground: every letter is a tunnel, the queen is in the H, and ants walk about in the others. `tools/draw_art.gd` draws both with the game's own ground and colours, and can draw them again when those change. The icon comes in three layers for the phone: the chamber behind, the ant in front, and the ant all in white, for phones that colour all icons alike. An Android phone shows the icon by itself for a moment when the app starts, and then comes the splash screen.
7. **Ready for your friend:** the tools are hidden, and the app has an ID of its own.

### 15.6 v0.7 — further digging, and what comes after

Decided on 25 December 2026, after the first playing of v0.6: *does it matter where you dig?*

- **Loose dirt has an effect on movement:** it blocks the way until it has been carried out, and the player can do that too (§4.3).
- **Wide tunnels can be closed,** with dirt from nearby (§4.6).
- **Digging is good for more than room:** larvae in a deeper chamber (§8.2), workers that go on where you began (§4.4), a nursery that holds more the wider it is (§8.2), and a store that your first crumb founds (§8.1). Buried finds were left for v2.
- **Everybody climbs over stones and twigs,** only more slowly (§10.1).
- **A worm that finds its way closed** no longer stands still (§9).

### 15.7 v0.8 — from the list for v2

Decided on the same day: *does it stay alive when you know it?* Most of what §17 had put off for v2, and nearly all of `NOT_IN_V1.md`, in this order:

- **Danger:** worms that dig (§9), the dead as food (§7.5), and an ant that fetches you (§7.6).
- **Life in the colony:** eggs, nurses and pupae (§8.2), and ants that grow old (§7.7).
- **The world:** day and night (§10.4), your ant as a soldier (§7.4), seeds in the ground (§4.7) and thief ants (§9.1).
- **A second nest,** founded by a young queen (§8.7).

**The numbers.** All of it together was too hard at first: with a player who scouts, digs and raises the alarm a colony had 11 ants after 30 minutes, where it had 18 before. Age cost it four of them, thief ants and the night three to four each, and digging worms one. So ants live longer now, thief ants come later and take less, more ants go out at night, and worms get stronger more slowly and come less often. With that it has 24 (21 to 28 in four colonies), and in 30 minutes four worms come, of which not quite three are killed. A small nest begins with five ants instead of three, one of them a soldier. So it has about 11 after 30 minutes, as many as before; with three it had 4.

**Second round** — what was said on 25 December 2026, after v0.8 was handed over:

- **Putting food down is to be seen,** "instead of just teleporting to the pile" (§11.3).
- **Food is to be eaten physically,** by larvae and the queen too (§8.6, §8.3). Until then only larvae were really fed.
- **The alarm button is a thumb's width away from the other one** (§11.1), so that nobody presses it by accident.
- **How a supercolony works,** and what would join the two nests, is to be decided later. Real ones are [many nests of one species that belong together](https://en.wikipedia.org/wiki/Ant_supercolony), and ants go freely between them. Here the player alone goes over so far (§8.7).

**The numbers** are what they were. Six colonies each were played with the old way of eating and with the new one. With a player who scouts, digs and raises the alarm they have 20 and 21 ants after 30 minutes, and 26 and 25 after 40. Left alone they have 15 and 14 after 30. A queen is fed about every two minutes and has laid 36 eggs in 40. Ants use up about a seventh of what they can live on before they eat or are fed again, and with a player nobody starves. An ant costs more than before, because the queen eats 5 of food for each egg, but less is wasted: a nurse keeps what the larvae leave.

A small nest has 12 ants after 30 minutes, one more than before. A second nest that is left alone has about 19 after 30 minutes, where it had 13 to 18 after 40. That comes from a mistake that this brought to light: when the stores were empty and there were larvae, every idle worker went to nurse them, again and again, and nobody went out to look for food.

**Third round** — what was said on 25 December 2026, while playing the second one:

- **Climbing is to be seen:** walking over a stone "slows the ant down, but it feels wrong". So stones and twigs have a height now (§10.1, §11.3).
- **The worm gets hungry,** and dies "if no food for a significant period of time" (§9). The user asked how real ones behave, and did not pick one of the ways that were offered. Real blind snakes eat seldom, but then [often 20 or more larvae or ants at once](https://snakesarelong.blogspot.com/2015/07/snakes-that-decapitate-their-food.html), and leave. So the same worm goes, and comes back hungrier. That is a default I chose; with `comes_back_after` at 0 none comes back, and only one that is shut in starves.
- **Loose dirt is easier to move,** and the other workers really clear it (§4.3).
- **The worm digs like a real snake,** and earth breaks and falls around it (§11.3).
- **Dirt that is dropped outside "should have a physical effect":** it is brown, and the ground is higher there (§4.3, §11.3).
- **More soldiers from the beginning,** and a button of its own to go on as one (§7.4). A large nest begins with 4 soldiers and 6 workers instead of 2 and 6, a small one with 2 and 4 instead of 1 and 4, and a second nest with 3 and 6 instead of 2 and 6.

**The numbers.** One or two soldiers more make a colony a good deal safer, and that makes it grow. The same games were played before and after this round:

| | ants after 30 minutes | worms killed |
|---|---|---|
| a player who scouts, digs and raises the alarm | 27, was 20 | 36 of 36, were 22 of 34 |
| left alone | 27, was 20 | 16 of 16, were 10 of 16 |
| a small nest, with that player | 19, was 10 | 10 of 12, were 4 of 11 |
| a second nest, left alone | 19, as before | 9 of 12, were 10 of 12 |

Six colonies each for the first line, four for the others. One queen was lost before and one after, in a small nest and in a second one. So the worm is less of a danger now. If it is too little of one, `health_first` and `health_growth` make it stronger.

### 15.8 v0.9 — what you look for

Asked for on 25 December 2026 while playing v0.8: "Isnt there multiple food types?" There was one, and more of them had been put off for v2 (§17). The question I would put to this rung: *does it matter what you look for?* Decided:

- **Three kinds of food, as in nature** (§8.8). The other choices were two kinds, crumbs and meat, or three that only look different.
- **Several ants carry an insect home,** instead of each biting off its own piece as with crumbs.
- **At once,** after the third round of v0.8 (§15.7).

What came up while building it:

- **There were too many seeds.** After half an hour with a player 200 of them lay unused, while meat ran out, so nobody would ever have looked for seeds. Now a source has 12 to 48 instead of 20 to 80, and an insect comes every 150 seconds instead of 200.
- **Ants carried meat past larvae that begged for it,** to the larder, from where another one fetched it. Now they give it to them on the way.
- **An insect that is dropped in** first lay in the wall of the shaft. Now it tumbles down to a floor.
- **Whatever the button lets you take hold of has to move.** With a thumb that was only a little way out an insect hardly did. Now your ant pulls with all it has, however far the thumb is out.

**The numbers.** The same games were played with the three kinds, and with crumbs only as in v0.8, by the same scripted player. It goes by the two numbers at the top: for meat as long as there is less of that.

| | ants after 30 minutes | with crumbs only |
|---|---|---|
| a player who scouts, digs and raises the alarm | 38 | 35 |
| left alone | 28 | 24 |
| a small nest, with that player | 31 | 21 |
| a second nest, left alone | 17 | 15 |

Six colonies each for the first line, four for the others. No queen was lost with the three kinds, and two in second nests with crumbs only. Over an hour a colony has about 55 ants with the player and 28 when left alone, so whoever looks for the right thing makes twice as much of it. In half an hour ants drag three or four insects home with a player, who pulls along for two minutes, and two when they are alone. A small nest gains the most, because one insect is a lot for so few.

### 15.9 v0.10 — a year outside

Asked for on 26 December 2026 while playing v0.9, as a list: zoom between nest and surface, weather and seasons, rival colonies, a surface that changes for good, and "lets stop perfectly circular ambigous yellow food and go with veriety of different food with different graphics". The question I would put to this rung: *does it matter when you do something?* Decided:

- **Food of many kinds** (§8.1): seeds, nuts, berries, mushrooms and bread instead of yellow balls, and what is fresh goes bad. The other choice was that they only look different.
- **The view tips over** when your ant goes through an entrance, instead of going dark. The other choice was to zoom out with two fingers, but then you would always see what happens at home, and going far out would be less of a bet.
- **Rain and seasons.** Rain washes trails away, makes digging easier, and runs into entrances that have no hill of dirt around them. A season is one day of the game, so a year is about 40 minutes. In winter nobody goes out, and the colony lives on what it has stored.
- **What changes the ground for good** (§10.7): seeds that sprout, ants that clear their paths, rain that washes hills flat and leaves puddles, things that grow over and rot, and holes that worms leave. Worn paths were offered as well, twice, and left out.
- **Winter in detail** (§10.6): frost comes from above and through open shafts, larvae die of it and ants only get stiff, workers close the shafts late, and in spring they open them. Your ant can fetch what lay outside in autumn, gets stiff if it stays out too long, and can be carried home. Nothing shows where it lies: "You have to remember".
- **Waste** (§8.9): husks, food that has gone bad, and seeds that have sprouted too far go to a heap outside, and you can choose its place. Larvae get the sprouts first. The dead go there too, but are eaten when meat is short.
- **Holes of worms** (§9): "Both", so big ones come in from above and dig out again as well. They look for loose earth. Old holes fall in if nobody uses them.
- **Hills wear down** in about an hour, and workers mend a wall only after water has run in. Leaves in the way are cleared by "both player ants and NPCs".
- **Plants** (§10.8): any seed or nut that lies outside takes root, whoever has dropped it, and so do those on the waste heap. Once a year, in autumn, a plant carries more of its kind: "Make the number of seeds random as in nature, but fertile land should have more". They are large, up to four tiles wide, with leaves above the ants. A few wild ones stand far out from the beginning. Close together they stay smaller, the smallest die, and there is no limit to how many there can be.
- **Variety in the plants:** violets, flowers that carry nothing, more plants with food, no two alike, and "different leafs as well".
- **Trees at the edge of the map** (§10.9). One sees the foot of each: a wall of bark along one side, with roots that reach onto the ground. Nuts, leaves and twigs fall mostly there.
- **Building materials** (§4.9): small stones that are laid on the hill, so that rain washes less of it away, drops of resin from the tree, which keep berries, mushrooms and bread good for longer, and clay on tunnel walls, which slows water and worms.
- **How strong a worm is:** each was to be 1.3 times as strong as the last instead of 1.2. First it was to be 1.4, but longer games showed that no colony would last with that. Since 27 December it is up to chance, "with the first few being weaker in general" (§9).
- **Two trees instead of one:** an oak at one edge of the map and a pine at the opposite one, because resin comes from pines, and leaves and acorns do not. And **no worm digs in** where a hill is covered with small stones.
- **Falling** (§6.1): "dropping from the ceiling should always be possible thanks to gravity". Only from ceilings and leaves, not from walls, but workers and soldiers do it too in an alarm.
- **Sweet food** (§8.8): others come for it, one can give it with the button, and there is a number for it at the top.
- **Climbing plants** (§10.10): "all twelve", seen from the side as in the nest, up the stem and along the leaves, upside down too. It was first asked for while playing, "but discuss further as it might be difficult in the current camera perspective". So the view leans over. Workers climb by themselves for ripe seeds, and carry them down or drop them. So can you.
- **Cutting plants** (§10.11). One cuts them with strokes as one digs, but it has to feel different: "We can adjust the feeling as we go". Whatever has no hold any more falls. What lives for several years grows again from the root in the next spring, and what lives for one year is gone. But "repeatedly cutting should kill the plants", and so it is in nature: [each cut uses up what the root has stored](https://www.butbn.cas.cz/klimes/2002c.pdf). A cut bleeds sweet sap, and leaves and stalks make a roof for the hill, which keeps out rain and cold and rots after a year. The roof is still to be built. It is laid by "workers by themselves", out of needles, fallen leaves and what you cut. They go on where you have begun to cut. **It is to feel as it is in nature:** on a leaf the ant turns around its hind legs while [one jaw slices like a knife](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC10577030/), so the thumb is drawn in an arc and a half-moon comes off. A stem is gnawed at the foot with short strokes, until the plant falls over. The phone buzzes softly meanwhile, because the jaw of a leaf-cutting ant [trembles about 1000 times a second](https://doi.org/10.1126/science.267.5194.84). With the first pictures came two more: while a leaf is cut the view is to "look down and come closer", and that takes "more than a second", and a worm that a plant falls on is "hurt and held", but as in nature: workers do not wait for that.
- **What else there is on plants:** drops of nectar on leaves and stems in spring and summer (§10.12), as [plants of more than a hundred families](https://pmc.ncbi.nlm.nih.gov/articles/PMC3662527) have them for ants. And aphids (§10.13), which "workers by themselves" look after. You can **carry them** to another plant with the button, and have a herd of your own there. Workers **keep their eggs in winter**, beside the larvae, as the [yellow meadow ant](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12308343/) does, and **eat some** when the larvae need meat. They harm the plant twice, "1 and 2": it has fewer seeds, and too many of them kill it. Ladybirds are chased off as in nature, and "the same, and larvae", which ants throw off the leaf.
- **3D: not in this game.** "For now, just curious. Maybe we will push that to a V3 of the game", and "Later, finish v0.10 first". What was laid out is in §17.
- **Stones on the hill** are laid by "workers by themselves", as the western harvester ant does it.
- **Clay comes from deep ground,** as in nature: whoever digs in the lowest third of the nest gets clay instead of loose dirt, workers press some of it into the walls of the shaft on their way up, and you can press yours against any wall.
- **Resin:** "They go on for you". You bring the first drop from the pine, and your trail leads the others there. And it comes "from wounds you can see", which close after about a season, while new ones open somewhere else.
- **Thief ants stay silent** (§9.1), as they are in nature.
- **The engine stays Godot for now.** "Don't take godot engine for granted", and the reason was that "it should look better". What holds the look back is how the pictures are made, not what shows them. A scene outside and a nest were made in Blender to see what is possible. Such a look comes later (§15.11). Parts of the rules in C++: only if a phone needs it. Another engine is a question for a v3 in 3D (§17), because most of the drawing would be new then anyway.
- **After that** come the young queen's flight and the rival colony (v0.11), a new look (v0.12) and the fungus (v0.13), with a choice at the beginning which ants one plays: harvester ants, leaf-cutting ants, or both together.
- **A roof for the hill** (§4.10): "workers by themselves". Stones and roof "both on one hill". It keeps rain and cold out, and "warms the larvae": those right below grow a quarter faster, so a nursery near the top pays off, but a worm gets there sooner. The hole is "closed at night and in rain". Workers take "the nearest, needles last": a year, where leaves last a season.
- **A third way to begin,** where you choose what is in the game (`game/start/choice_page.gd`, `sim/choice.gd`). A fourth sign on the start picture opens a page of twelve large signs that one taps on and off, each "with a word" below it. What is lit is in the game. Below them are the signs for a large and a small nest, which begin it, and an arrow that goes back. One can leave out:
  - **dangers:** the worm, thief ants, and since v0.11.4 the rival colony (§9.2), the thirteenth sign;
  - **the weather and the year:** rain, the night, and the seasons with their winter. Without the night the days still go by, so there are seasons without one. Without seasons it always stays as it is: every plant bears seeds as soon as it is full-grown, and then again;
  - **plants and small animals:** plants, trees, aphids, and leaves that lie in the way. Aphids live on plants, so they go with them, and bring them back. Without trees there is no resin, and roofs are made of leaves;
  - **one's own colony:** that ants grow old, that the queen can starve (she still gets hungry, and lays for what she eats), and a second nest.

  There are no steps for how hard it is: the strength of worms is up to chance instead (§9). What one has chosen holds until the colony is over, for a daughter's nest too: "Only at the beginning". The page remembers what was chosen last. Whoever begins with one of the two usual signs gets everything.
- A rival colony is a version of its own (§15.10).

**The numbers of the new food.** With fresh food that fills more and goes bad a colony has 35 ants after 30 minutes with the scripted player and 28 when left alone, four colonies each. In v0.9 it had 38 and 28, so it makes no difference that could be told from chance. It is meant to make one in winter.

**The numbers of climbing.** With it a colony has 37 ants after an hour with the scripted player, who does not climb itself, and without it 39, eight colonies each, so it costs nothing that could be told from chance. It brings in a little more: 363 crumbs instead of 322.

**The numbers of the building materials.** With them a colony has 37 ants after an hour with the scripted player, who does not use them, and without them 35, twelve colonies each. So laying stones and pressing clay costs nothing that could be told from chance. After 15 to 20 minutes most of the hill is covered.

**After part 12** (cards of 27 December 2026):

- **Worms:** "Grow with my colony". The limit of how strong one can be goes by how many ants live in the nest, and no longer by how many worms have come (§9). So a small colony can recover, a large one is always in danger, and a game lasts for as long as one plays well.
- **Without seasons** it stays summer: "Endless summer".

### 15.10 v0.11 — the queen's flight, and a rival colony

**The flight is built** (§8.7), as decided on 27 December 2026. Its question is: *is it worth the risk to found a nest yourself?* What it costs you is some minutes in which nobody leads your first colony, and what you get is a second nest at a place of your own choice.

**What was said after playing 0.10.13,** on 27 December 2026, while the flight was being built, and what came of it:

| What was said | What came of it |
|---|---|
| 1. "There is nothing to do in winter" | Fat in autumn, and a moon that lets the colony rest until spring, or says what is still to be done (§10.6) |
| 2. "No information on how to farm aphids, they just end up as meat" | The game explained next to nothing. There is a small book now (§11.5) |
| 3. "No information on how to set up the fungus farm" | There is none yet. It comes in v0.13 |
| 4., 5. How to set up a new store, and a brood chamber? | Chambers as in nature: three crumbs, or three larvae (§8.1, §8.2) |
| 6. "Move the queen?" | She follows the brood (§7.2) |
| 7. "Graphics around the entrance disappear randomly" | Two faults, mended. Roof, stones and twigs were gone for up to eight seconds when an ant turned round at the entrance (`NestView._stop_tipping`), and grass grew over the hill right at the hole (§10.7) |
| 8., 9. Ants under water and in the rain do not mind | They hurry home, swim and make rafts (§10.5) |
| 10. "Food pheromone stays forever, especially inside the hive" | Mended (§5.3) |
| 11. "Hive still frozen though winter has passed" | Mended (§10.6) |
| 12. "Improve the graphics of the eggs and larvae" | Painted anew (§11.3) |
| 13. "The worker should be able to dig at our speed, or close to it" | Eight tenths of it (§4.4) |
| 14. "Workers can build good looking chambers while ours look like worm bites" | Level and smooth now (§4.2) |

Decided by cards on that day and the next, and all of it built in 0.11.2:

- **A small book, and hands.** The pause gets a button with a book. Each page has a picture and one or two short sentences, for example how to begin a new store. And a hand shows each new thing once, just when one could use it. It is the first text in the game (`NOT_IN_V1.md`). Its pages: "Only what you've met" (28 December 2026). Built, §11.5.
- **Chambers as in nature: "both together".** Seeds are drawn to dry chambers near the top, and the brood to deep, warm ones. And you can tip the balance: when you have laid three crumbs or three larvae in a chamber others begin to bring theirs there too. The larger heap wins, and the old place empties slowly. Real ants have no plan either: they [lay a thing down where more of the same lies](https://www.santafe.edu/research/results/working-papers/the-phase-ordering-kinetics-of-cemetery-organizati).
- **The queen follows the brood.** When most of the larvae lie in another chamber she goes there, with some workers around her.
- **Winter:** "Rest until spring" and "Fat in autumn", after the question "What happens in nature?" Not chosen were ants that warm themselves in the sun in early spring, and a woodpecker.
- **"You raise her":** the young queen comes when you have given one larva five pieces of meat, and no longer when there are 30 ants (§8.7).
- **Rain and water.** When it begins to rain, whoever is outside runs home a third faster, and some drop what they carry, as [leaf-cutting ants do](https://www.sciencenews.org/article/leaf-cutter-ants-pick-pace-when-they-sense-rain). Your own ant gets slower while it is wet, until it is under a leaf or in the nest. In the nest ants float on the water, paddle slowly and hold on to each other, and nobody dies of it. In deep water they make a raft with the brood at its bottom, so that no larva drowns if there are enough of them. (The card said that the brood lies on top. In nature it is at the bottom, so that was asked again: "At the bottom".)

**The numbers of 0.11.2:** in eight games of an hour with a player who scouts and digs there were 22, 29 and 33 ants after 20, 40 and 60 minutes, and in 0.11.1 it was 23, 32 and 25. No colony died in either. Single games end with anything from 15 to 50 ants (in 0.11.1 from 5 to 37), so eight of them do not show more than that it is about as many as before. That player neither sleeps through the winter nor founds stores. A tick with 50 ants takes as long as before, 2 to 2.5 ms on the machine that it was measured on.

Then come the rivals, decided on 26 December 2026:

- **They look like yours, but smell wrong.** Black too: "enemy colony can have wrong pheromone instead". Real ants tell their own from strangers [by the smell on their skin](https://pmc.ncbi.nlm.nih.gov/articles/PMC6123487), not by colour. How one sees that smell is still to be asked.

- **A full colony,** which lives and grows as yours does, and whose nest you can go into. The other choice was a small one at the edge of the surface, of which you would only see the ants outside.
- **What you can do there:** carry larvae home, which grow up as ants of yours, and kill the queen with your soldiers. Then that colony dies out, and later another one settles there. That is what honey ants do: a much stronger colony [raids a weaker one, kills or drives off its queen, and its brood grows up with the robbers](https://pmc.ncbi.nlm.nih.gov/articles/PMC1691314).
- **What they can do to you:** their scouts look how many you are. If they are many more, they come for your larvae in a group. If you are as strong as they are, they stay at the border. Real honey ants mostly [threaten each other there without a fight](https://www.gwern.net/doc/biology/ant/1981-holldobler.pdf). So a strong colony is your protection.

The details of it, by cards on 28 December 2026:

- **They live far out on your own land,** and not beyond its edge. "Far out on your land" is closest to nature: both colonies meet every day and look for the same food. For that **the land gets half as large again.** Their nest is about 15 seconds' walk away, and each colony has about as much land around it as yours has now.
- **They are there from the beginning,** and that is the default. On the page where one chooses what is in the game (§15.9) they have a sign of their own.
- **How strong they are is up to chance,** "1 but also in the future can we think about multiplayer?" (§17). Some rival colonies are weak, and some grow faster than yours. One finds out by looking, and their scout finds out about you.
- **One sees the wrong smell from close by:** a violet haze around a stranger that is one or two body lengths away. Real ants of the genus *Camponotus* notice it [from 1 cm away, without touching](https://doi.org/10.1007/s00114-008-0360-5). It is the same for them: they notice your ant only from close by.
- **When two of them meet outside they behave like black garden ants,** which ours look like. Those [attack a stranger of their own kind and call nestmates who are close by, and the nest sends nobody](https://difusion.ulb.ac.be/vufind/Record/ULB-DIPOT:oai:dipot.ulb.ac.be:2013/127955/TOC). So it counts who has more friends near, and the weaker one can run. Not chosen were pavement ants, which [hold on to each other in pairs for up to 12 hours, and of which few die](https://pmc.ncbi.nlm.nih.gov/articles/PMC5112987), the threatening of honey ants, and the giant ants of Borneo, whose soldiers [box with their front legs](https://gwern.net/doc/biology/ant/2001-pfeiffer.pdf).
- **You get into their nest alone by being quick and quiet:** away from their ants, for a larva that nobody guards, and out again. *Diacamma* [does it like that, and whoever is caught is held and not killed](https://pmc.ncbi.nlm.nih.gov/articles/PMC5830292/). Not chosen were taking on their smell, as [*Ectatomma* does](https://www.irishtimes.com/news/smart-ants-pierce-the-security-cordon-1.167979), and digging a way in of your own.
- **You fetch the ants that come with you.** At home you touch them with the button, one by one, and each walks behind you in a row, all the way into their nest. Scouts of [*Megaponera*](https://en.wikipedia.org/wiki/Megaponera) walk in front of their raids like that.
- **Before a raid their scout comes** and walks about on your hill. Whoever drives her off or kills her has peace for that day. If she gets home, they are there about two minutes later.
- **Both sides can fill the other's hole with earth.** Some desert ants do that to their neighbours early in the morning, who then [lose one to three hours](https://doi.org/10.1007/bf00378823).
- **In a raid they take all there is:** "Larvae, Queen and food". They carry off larvae, which grow up as theirs, and crumbs and meat, and they bite your queen if nobody guards her. So a raid can cost you the game, as the worm can. You can chase them and take back what they carry.
- **The worm visits both colonies.** It goes to the nest that it smells more, the one with more trails and more ants. While it is at theirs is a good moment to raid them.
- **When their queen is dead others settle there the next summer.** In nature young queens fly once a year. One of them lands there and begins alone, so there is peace for up to 40 minutes, and she is weak at first.

And on the same day, when the question was how many may come along and when the rivals raid you ("1, A 2, A 3, A 4, can it be more strategic?"):

- **As many as you like come along,** and whoever does is missing at home. **In their nest they know by themselves** what to do. **If your ant dies there you go on as one of them.**
- **When they raid you can be thought about.** Three things decide it: **"What their scout sees",** closest to nature, so that you can bluff. **"The right moment":** the worm has just been in your nest, many of yours have died, or half of them are with them. **"What they lack":** food, larvae, or what you have taken from them. Not chosen was "your weak spot", a scout who remembers a hole that nobody guards.
- **How you find out: "Both".** You can look yourself, on their hill, and whoever of yours sees them comes and fetches you.
- **A border that moves,** which one sees with the scent button. The other choices were that workers only keep away from the hill of the others, and to decide about it later.

**The numbers of 0.11.4,** which has the rivals outside and your ant in their nest, but no raids yet: with a player who scouts and digs there were 20 and 24 ants after 20 and 40 minutes in eight games with rivals, and 22 and 29 without them, on a land that is as wide as it always was. The rivals had anything from 13 to 25 then. Nobody died out. Left alone for half an hour your colony had 21 ants beside rivals with 23, and 24 alone. In that time one or two of each colony fell in fights.

**The numbers of 0.11.5,** with followers, raids, a border and one worm for both nests, in the same eight nests: 22 and 26 ants after 20 and 40 minutes, and the rivals had anything from 9 to 29. Their scout came three or four times in a game and nearly always got home, and five raids came of it in all eight games. So most of the time the hill looks strong enough. Two of each colony fell per game, and nobody died out.

**What was said after playing 0.11.5,** on 29 December 2026, in answer to three questions, and what came of it in 0.11.6:

| Asked | Said | What came of it |
|---|---|---|
| Does it get more interesting with a neighbour, or is it only one more thing to look after? | "yes" | It stays |
| Do you notice their scout and the ant that comes to tell you, and is there enough time then? | "Not everytime" | A patrol (§9.2), and an arrow with a buzz (§7.6) |
| What do "ms a tick" and "fps" say in the Colony panel? | "the colony panel has not been accessible since multiple patches ago" | Since then: "It works" (§12). How fast it is on the phone is still to be found out |

**"Not everytime" was kind.** With a scripted player, and scouts and raids sent one after the other by day, an ant told that player of 3 out of 28 raids before they went in, and at most 9 seconds ahead. They gather for more than a minute, but at their own hill, where nobody of yours goes. Of 32 scouts the player heard of 13. Decided by cards on that day:

- **"Two ants on patrol".** The other choices were two guards on your hill, raiders that take longer, and to leave it as it is.
- **"Buzz and arrow".** The other choices were the arrow without the buzz, larger waves round the head of the messenger, and to leave it as it is.
- **"The fungus"** (v0.13) comes next.
- How Tune and Colony are to come up on the phone was asked as well: by five taps on the numbers, by a button in the pause, or by holding them as now, but with more room for the finger and a ring that fills up. The answer came a day later: "It works".

**The numbers of 0.11.6.** Measured in the same way the player was told of all 20 raids, between 2 and 84 seconds ahead, and of half of them 56 seconds or more. Of 28 scouts it was 13: they stay for 20 seconds only, and nobody tells you of one that you are close enough to see yourself. In eight nests in which the rivals came by themselves the player was told of all 7 raids. There were 20 and 21 ants after 20 and 40 minutes, where 0.11.5 had 19 and 15 in the same nests, and one of those died out. Single games end with anything from 13 to 33 ants, so that says no more than that the patrol costs nothing that could be told from chance.

**"Once a tunnel has been dug by a worm, other workers don't allow me to close it"** (29 December 2026). There were four reasons for that, and all are gone with 0.11.7 (§4.6):

1. Workers dug it open again after 3 to 19 seconds, in each of five nests. Decided by card: "It stays closed". The other choices were that workers close such tunnels by themselves some minutes after a raid, and to leave it as it is.
2. If an ant with nothing to do stood close by, the button took that one along instead. With 24 ants that was so at every fifth moment.
3. In three of twelve nests the tunnel ran into the shaft so close to the top that the button did not offer to close it at all.
4. Around a bend it offered to, and nothing happened.

For tunnels that you or your workers have dug the rule of 24 December holds: "Keep it that way". What you close with the button they open again when it is quiet, and what three loads of earth have closed stays closed.

**What came to light with it:** when the hole of a worm fell in after some rains, the earth could fill your own shaft as well. In three of sixteen nests nobody got in or out any more after that, until you or the next worm dug a way (§9). It had been like that since v0.10.

### 15.11 v0.12 — a new look (later)

**Later.** On 27 December 2026 the user wrote: "Wait I didn't say anything about a new look did I?" That was right: the idea was mine, and it had only ever been chosen on question cards. Asked again in so many words, the answer was "later": first the flight of the young queen and the rival colony (§15.10), then the look. What follows is what the cards came to, and before it is built it is to be asked about again.

On 26 December 2026 the same place outside and the same nest were shown twice: as they are drawn now, and made in Blender.

- **Everything gets pictures of real models:** ants, queen, worm, larvae, plants, stones, food, the ground and the nest. Blender takes them from above and from the side, with light from the upper left as everywhere here. The rules, the buttons and the nest as a slice stay as they are.
- **"As real as in the pictures",** with every blade of grass and every grain of earth. The other choices were calmer ground, on which one sees ants more easily, and something like a painting. In the first picture the thin legs of the others got lost in the grass, so that has to be looked at on the phone.
- **Ants stay black.** The Florida harvester ant, which ours are modelled on, is [dark rust red](https://edis.ifas.ufl.edu/publication/IN536/pdf).
- **An ant has about 150 looks** (`AntShape`), with legs that are worked out in three dimensions already. So a picture of each can take the place of today's meshes, and they walk as they do now.
- **Drawn live instead of from pictures** (tried out on 27 December 2026): the game can draw the Blender ant as a real model, in a layer of its own with a camera that looks from above or from the side. That fits the view that tips over and climbing on plants, which show an ant from any angle, and needs no pictures at all. So that is what will be done for whatever moves.
- **"All of it at once":** one patch when everything is done, so that one never sees old and new side by side. The other choices were the ants first, with a switch in Tune, or first the whole nest.

### 15.12 v0.13 — a fungus, and a choice of ants

Its question: *does it matter which ants you play?* Decided by cards on 31 December 2026, after "No information on how to set up the fungus farm" (§15.10) and "Species selection and both together as separate gameplay modes for now":

- **Three kinds of game.** "Both options for harvester ants and leafcutter ants as separate game modes. But also a default game mode where we can use both." So the default is one colony whose ants can do both. Harvester ants live as ours have so far.
- **What makes a larva grow.** In the default game "either will do", insects or fungus. In the game with leaf-cutters only it is as in nature: nothing but the fungus for larvae and queen, and sap for whoever is outside.
- **Leaves come in "as with food now".** Now and then a scout begins at a plant by itself. A piece that you bring home sends many others along your trail to the same plant.
- **Only mould harms the garden.** Plants that the fungus cannot stand, dry and cold air, and a worm or rivals that eat from it were offered as well, and left out. And **"a bit always stays"**: mould can eat most of a garden, but one healthy piece is always left and grows again.
- **What you do in the garden yourself:** all four that were offered. You pull out mould with short strokes, plant new gardens with three pieces of fungus in another chamber, chew leaves by rubbing them, and take a bit of fungus to feed a larva or the queen. Workers do all of it too.
- **What leaf-cutters look like:** "How is it in Nature?" Then: "Like in nature". Rust brown with spines, in three sizes, each with work of its own. You can go on as any of them, a tiny gardener too. With both, and with harvesters, they stay black.
- **How a game begins: "One step after the other".** First to go on, a new colony, or to choose what is in the game. Then the ants: both, harvesters or leaf-cutters. Then a large nest, a small one, or alone as a queen. The two nests have a small garden beside the brood, in the default game too.
- **Alone as a queen** it begins "with her flight", for all three kinds of ants: you fly over the land and choose where to settle. If the bird catches her you begin again at once.
- **Soldiers,** for every game: "How does it work in nature?" Then: "Both, as in nature". The more soldiers there are the fewer are born, and when there are fewer workers than soldiers, those fetch food and look after the brood too. It was asked because a colony could end up with 15 soldiers and three workers, and starve.
- **The rivals** in the game with leaf-cutters are leaf-cutters in one game and black ones in another, by chance. Leaf-cutters have a garden in their nest, and you can carry pieces of it home. "But later, if possible, I want multiple rival colonies" (§17).
- **"All in one patch".**

**What was built, in this order:**

1. **Soldiers as in nature** (§7.2).
2. **The garden** (§8.10) **and the leaves for it** (§8.11).
3. **Three kinds of ants.** `sim/choice.gd` says which ones this colony has, and what the numbers are for them: those in the section `leafcutters_start` of `data/tuning.json` take the place of the others. In Tune a slider stands for the number of the ants that one plays, and the device remembers both.
4. **A queen alone in the air** (`Kin.begin_alone`). She comes in from the edge of the land that is furthest from the rivals, already mated, and everything goes on as with a daughter's nest (§8.7). A leaf-cutter queen has a bit of fungus in her mouth, as [real ones do](https://en.wikipedia.org/wiki/Leafcutter_ant). In the default game she has one as well. She plants it with the button as soon as her chamber is wide enough, and when her first worker is there it has become a small garden. The rivals begin with no more than she will have, nothing happens between the two colonies before she has a nest, and within 28 tiles of theirs she finds no place for one. If she dies, by the bird, by strangers or because she has given all that she had, the next one is in the air over another land two seconds and a half later.
5. **The start pictures** (`game/start/`). On the first one there are three signs: go on, a new colony, and choose. Then come three large pictures of ants with a word below each, and then a large nest, a small one, or a queen alone. The page where one chooses what is in the game (§15.9) leads on to the same two. An arrow goes one page back, and so does the phone's own way back. As long as a colony lives only the very last sign has to be held.
6. **Ten pages more in the small book** (§11.5), signs for the button, hands that show how to climb a plant, how to weed and how to chew, a buzz in the phone for the last two, and a number at the top.

**In the game with leaf-cutters** the rivals are leaf-cutters in half of all games and black ones in the other half (`sim/rivals.gd`). A garden in their nest is as good a goal as their brood: the button takes a piece out of it, and at home that goes onto yours. Nobody else takes anything out of a garden, neither they out of yours nor your followers out of theirs.

**The numbers.** The first ones for leaf-cutters were far too low, because nobody brought leaves. Then their colonies died out, each time for a reason of its own (`TESTS.md`): a hole through the garden, a gardener who never came to feed the brood, nurses who could not reach the queen from down there. In the same eight nests, with worms and rivals, a player now has:

| | After 20 minutes | After 40 |
|---|---|---|
| Both | 23 ants | 26 |
| Harvesters | 20 | 24 |
| Leaf-cutters | 32 | 39 |
| 0.11.7, where all were as harvesters are now | 20 | 21 |

No colony died out, and three of 24 queens were killed. Leaf-cutters are more because two in five of their workers are tiny, and they begin with four of those on top. Real leaf-cutters have by far the largest colonies of all three as well. That harvesters do better than before comes from old faults that came out of these games: starving in an alarm, dirt that stayed in front of the brood or in somebody's jaws (§4.3, §8.6).

Left alone and without worms, leaf-cutters had 33 ants after 40 minutes and 56 after 80. They leave the land as it was: after two years there were more plants around their nest than at the beginning, and their roots had seven to nine tenths of their strength. A nest that a queen alone has founded has 38 to 40 ants half an hour after her first worker in the default game, 28 with harvesters, and 25 to 30 with leaf-cutters.

### 15.13 v0.14 — one beginning without a break, and several nests on your land

Its question: *is it one game from the first flight to the third nest?* It comes from what was said on 31 December 2026 after playing 0.13.1:

| Said | What came of it |
|---|---|
| "When the alate queen digs there is no loose dirt to remove" | "As in nature": it lies there, she carries it out, and three loads of it close the shaft (§8.7) |
| "The move from alate queen to normal queen is a cutseen, better if that's continuous" | Nothing changes when her first worker hatches. "Queen whenever you like": a button leads to that worker, and back to her as often as you want |
| "When a new queen lands, 4 random ants appear from the edge of the screen to kill her, why?" | They were Claude's own idea and had never been asked about. "Only ants that live there": the workers of the rivals, where they come across her |
| "Currently the new queen feels like a seperate game before the main game" | The same |
| "New queen doesn't need to go to a new map. I want satelite colonies on the same map" | Several nests of your own on your land (§8.12) |
| "Total disregard to what I built as the alate queen when normal game starts" | All of it stays as you have dug it, and nothing appears out of nowhere |
| "fluid dinamics is broken" | Water that really runs (§10.5) |
| "Can't change the location of meat storage" | Three pieces of meat in another chamber, as with seeds, larvae and fungus (§8.8) |

**Decided by cards on the same day:**

- **As the queen, once she has workers: "Walk and lay".** You lead her through the nest and lay eggs wherever you want the brood to be. She gets her eggs from what workers feed her. That is closest to nature, where she then does nothing else.
- **She raises her first workers on her own body: "about ten".** Until then it was six, and the nest was swapped for a ready one at that moment: a wide level chamber, six larvae, 15 seeds, 18 pieces of meat and a garden. "isnt A closer to nature?" was asked about nothing being given to her any more. It is: [a real founding queen shuts herself in and raises the first of them from what she has in her](https://antwiki.org/wiki/Colony_Foundation), up to 30 of them in [a study of fire ants](https://www.bio.fsu.edu/~tschink/publications/1993-4.pdf).
- **Her dirt: "As in nature".** Real leaf-cutter queens [dig a shaft, carry the soil out and pile it around the hole, and close the shaft from inside with what they dig out of the chamber](https://cob.silverchair.com/jeb/article/215/10/1642/10736/The-determination-of-nest-depth-in-founding-queens).
- **What ties your nests together: "All of it by themselves".** They are one colony. Workers carry food and brood from nest to nest without you beginning it. In real ants [with several nests](https://ueaeprints.uea.ac.uk/id/eprint/61797/) workers, brood and food go to and fro between them.
- **How a new nest begins: "Both ways".** By a young queen, who lands on your own land now and founds there just as at the beginning of a game. Or on foot, as [carpenter ants](https://extension.psu.edu/carpenter-ants) do it: you dig a hole far from home and lay three larvae down in it, and workers move in. Such a nest has no queen, and its brood comes from the others.
- **You go from one to the other "only on foot".** The button leads to the queen of the nest that you are in, and to no other.
- **As many nests as fit,** which is about five. "Graphic intensive games like Asphalt can run on a smartphone, why can't a calculation intense game?" It can: what slows this one down is GDScript, on one core. Eight ways out of that were measured and listed ("think thoroughly and list the options"), and three of them were taken: a release build for playing, leaner GDScript, and half as many steps for nests that you are not in. The other five are in §15.14.
- **"All in one patch",** and the check before a commit is to become "only faster": all tests every time, but on all cores at once.

**What was said about 0.14.1 and 0.14.2,** on 1 January 2027, with four pictures, and what became of it in 0.14.3:

| What you said | What it was, and what is so now |
|---|---|
| "The new queen inside and outside the hive looks differet" | Outside she was drawn as a large worker. She has the same body, size and stripes now (§8.7, §11.3) |
| "The button to pick up dirt doesnt always appear for the new queen" | She could not take up again what she had put down herself. She can |
| "Even when the hive was closed, there was no button to lay the fungus or eggs" | Only three full loads in one certain place counted as closed. Now it counts however the shaft was closed (§8.7) |
| "the queen doesnt seems to starve either" | Until her first worker is there only eggs and meals cost her anything, and time alone did not. Should it? "Yes". So in 0.14.4 she lives on her own body as well (§8.7) |

**What was built, in this order:**

1. **The faults.** Water that runs (§10.5), three pieces of meat that choose the larder (§8.8), the dead and crumbs that fall down from walls, and earth that does not hang in the air (§4.3, §7.5). The last two came from looking closely at the screenshots.
2. **Speed.** The same calculations in leaner GDScript: four kept colonies, which play on exactly as before, take a quarter to a third less time for a step, and the longest winter steps 13 ms instead of 21. `tools/apk.sh` builds the app without the help for finding faults, which makes a step another fifth faster.
3. **The queen** who founds a nest and stays the queen of it, and who can be led whenever one likes (§7.4, §8.7).
4. **Several nests** (§8.12).
5. **A player who does anything at all,** now in a family of several nests that is kept and taken up again and again (`tools/checks/measure/anything_nests.gd`). In some forty games it has found about twenty faults, and eight of them are older than this version. Two must have spoiled real games: all loose dirt but for one heap was forgotten each time that the app was opened again, and in some raids one went on as one of the rivals' ants. Each is in `TESTS.md`.

**The numbers.** In the same eight nests as before, with worms and rivals and a single nest, a player now has:

| | After 20 minutes | After 40 | 0.13.1 |
|---|---|---|---|
| Both | 23 ants | 27 | 23 and 26 |
| Harvesters | 21 | 25 | 20 and 24 |
| Leaf-cutters | 32 | 36 | 32 and 39 |

No colony died out, and five of 24 queens were killed, where it had been three. Both differences can be chance. What a queen alone and a second nest come to is in §8.7 and §8.12.

### 15.14 The same game with its simulation in C++

"do 6 as the seperate version of the game" (31 December 2026), and for how: "Written by hand", although a tool that translates GDScript was offered as well. It becomes a second app beside this one, with a name and a colony of its own, and begins once v0.14 is there. So the rule "GDScript only" (`CLAUDE.md`) goes on holding for this version of the game, and not for that one.

What had been measured before that, on a server core and in the debug build unless it says otherwise:

| Option | What it brings |
|---|---|
| Release build instead of debug | a fifth less time |
| Leaner GDScript | about half in a late colony (estimate from the profile), and none of the single steps of over 30 ms |
| Half as many steps for nests that you are not in | half of each further nest |
| Several cores in GDScript | up to twice as fast from three nests on, nothing with one |
| C++ for the plain sums only (scent, ways) | 8 to 31% less |
| The whole simulation in C++ | perhaps ten times as fast (estimate). One plain sum took a hundredth of the time |
| The whole simulation in C# | several times as fast (estimate), with another edition of Godot |
| 10 steps a second instead of 20 | half, but your ant reacts later |

Drawing costs the processor about as much as the simulation, so C++ in the simulation leaves about half of the work as it is.

---

## 16. Assumptions I have filled in

Where the questionnaires did not settle something, I have specified a default rather than leaving a hole. Correct any of these and I will revise:

- **Behaviour state list** (§7.3) — never explicitly enumerated. This is the minimal set the specified behaviours require.
- **How the worm and the defence work in detail** (§9, §7.2) — the decisions are in §15.4. That it eats in just that order, that it takes larvae out of the jaws of ants, that soldiers wait inside the entrance and hold it back, that only an uproar is passed on, that a wounded soldier recovers, and that the player goes on out of the worm's sight are defaults I added.
- **How the worm's scent works in detail** (§9) — the decisions were that the wind carries it, that it stays on the ground for about a minute, that ants which come across it raise the alarm, and that soldiers do not bite while alarm is weak. That each ant minds each worm's scent only once in either scene, that a forager runs home only from what the wind carries, and that a soldier which has begun to bite goes on are defaults I added. Without the first the nest would alarm itself again and again for a minute after every raid.
- **What soldiers look like** (§11.3) — a large head and large jaws are a default I added, or nobody could tell who fights.
- **How a game begins in detail** (§15.5) — the decisions were a start picture with a sign to go on and signs for a new colony that are always there, two ways to begin, and that a new colony ends the old one. That such a sign has to be held as long as a colony lives, that the nest is to be seen behind the signs, and with what the small nest starts are defaults I added.
- **How loose dirt blocks in detail** (§4.3) — the decision was that nobody gets through a fresh tunnel until it has been carried out, and that the player can do that. That whoever is in it gets out, that the player's ant and one that digs may wade in, and that dirt is no room are defaults I added. Without them ants would be shut in by their own digging.
- **When a nursery is full, and when it moves** (§8.2) — the decisions were that a wider one holds more, and that larvae are carried into a deeper chamber. One row of beds, and at least two tiles deeper with room for all of them and four more, are what I made of that.
- **How the tools come out of hiding** (§12) — the decision was to hold the numbers at the top for three seconds, and that they stay on that phone. That another three seconds hide them again is a default I added.
- **Which hands there are, and when** (§15.5) — the decision was small hands that show the strokes, each until it has been done once. Which six, and when each has a use, are defaults I added.
- **How the end is shown** (§15.5) — the decisions were the view of the whole nest, the dark, and three numbers, and that it is more elaborate than that. The nest that grows again, the curve with its marks, and the last two numbers are what I made of that. So is the button that is there as soon as the queen is dead: nobody has to wait for the last ant.
- **How the queen walks in detail** (§7.2) — the decision was that she strolls and lays anywhere, gets away from the worm, and comes to your crumb. How often she strolls, that she goes to the brood more often than elsewhere, that alarm makes her run too, that she waits for the button instead of taking the crumb, and that she lets you store it at the store are defaults I added.
- **How a stroke is told from steering** (§11.1) — the decision was that every stroke is a bite. That it is one if it sets off into the ground, that it takes two or three to open a hole, and that strokes do nothing for a moment after breaking through are defaults I added.
- **Where larvae lie** (§8.2) — in beds beside the middle of the nursery. And that a larva grows neither in anybody's jaws nor outside.
- **Chamber detection by contiguous open region** (§4.5) — Round 1 said rooms are functional entities but not how they come to exist. Detection rather than designation follows from having no designation system.
- **Food respawn on the surface** (§8.1) — Round 1 said food respawns; rate and distribution are unspecified and are in the tuning file.
- **Spoil piles do not block movement** (§4.3) — never asked. Blocking would create pathing problems for no gain. (Until v0.7. Since then they do, by the user's word.)
- **How new nests differ** (§4.7, §15.5) — the decision was that plans differ too: one shaft or two, forks and loops. How likely each is, that there may be several of them at once, that a fork leads to the food and to the brood, and which way workers dig on are defaults I added.
- **Air pockets** (§4.7) — what follows from hollows that nobody can get into was open. That they are no room for anybody until somebody has dug into them, and that there are up to four, is a default I added.
- **All numeric starting values** — every number in `data/tuning.json` is a guess calibrated to the constraints given (90s maturation, ~80 ant ceiling, 20-minute sessions). v0.2 exists to find out which are wrong. It found two: food grew back too slowly (`food_respawn_interval` was 45 seconds for 3 crumbs), and the queen could lay too fast (`egg_interval` was 20, now 30). v0.3 found more, once there was scent to try them on: `diffusion_rate` spread a trail over 12 tiles to each side, 3 crumbs were not worth a trail, and 200 × 120 tiles of surface with 12 sources held so much food at the start that the colony grew past what it could keep (§15.2).
- **`corner_ease` and the adhesion feel parameters** — invented, because they cannot be reasoned about, only felt.
- **Terrain smoothing** (§6.1) — a 3 × 3 average before tracing the outline. Simple and deterministic; features thinner than two cells vanish from the outline.
- **A digging ant goes into its own hole** (§4.2) — needed for "dig under the feet" to make tunnels rather than craters.
- **How an ant steps across a gap** (§6.1) — the decision was that it can step to a surface that faces it. Stepping over a hole in its way, facing the gap for a moment first, and stepping across rather than being turned back are defaults I added: without them it still got stuck, or set off when it was not asked to.
- **How the three foods work in detail** (§8.8) — the decisions were three kinds, as in nature, that sweet drops are drunk and passed on from mouth to mouth, that larvae need meat to grow and the queen for her eggs, that several ants carry an insect home, the faster the more there are, that you can pull too and your trail brings helpers, that it is cut up at the entrance if that is too narrow, and two numbers at the top. That an ant which pulls in vain bites off a piece after a while, that ants leave insects alone once there is enough meat, that they eat of it when the stores are empty, that whatever has died is meat too, that the larder is beside the brood, that a wide entrance takes an insect whole, and that each food smells in a colour of its own are defaults I added.
- **How ants eat in detail** (§8.6) — the decisions were that a hungry ant eats at the heap and then feeds others it meets, that ants outside eat where they find food, that workers feed the queen, two eggs for a crumb, and that she starves after about ten minutes. From which hunger on they go, that food goes to the queen first, that ants share evenly when the stores are empty, that nobody eats during alarm, and that your ant is faint before it starves by how much, are defaults I added.
- **The queen lays when she is fed so that she lives, too** (§8.3) — because a crumb is good for two eggs, whoever brings it and why. So a colony with food in its stores raises a few ants even while nothing comes in.
- **The queen counts each larva as the ant it will be** (§8.3) — the decision was that she lays by the food that comes in beyond what the ants eat. Counting the larvae too is a default I added. Otherwise she notices them only once they are ants, and has laid a few too many by then.
- **How a colony starts** (§15.1) — all ants with full reserves, and split between the castes exactly at the ratio, so that chance cannot start a colony without workers. The player's ant starts in the top chamber, the other workers around the granary, where they will come across a trail, and the soldiers with the brood. Later ants are drawn one by one and born in the nursery.
- **Where the entrance, granary, nursery and queen are** (§4.8) — in the hand-made nest: the top of the shaft, the second chamber, and the lowest one for both brood and queen. Detecting chambers (§4.5) replaces the last three.
- **Scouts pay no heed to trails** (§7.3) — the decision was that few workers scout by themselves and the others follow trails. If scouts went by trails too, a strong one would keep them all, and nobody would look for new food.
- **An ant that finds nothing stays at home for a while, and hunger sends out anybody** (§7.3) — both are defaults I added. Without the first nearly the whole colony was out all the time, running after trails to food that was gone. Without the second a colony whose few scouts were out of luck could starve in its first ten minutes.
- **A successful ant goes straight back** (§7.3) — it does not wait to come across its own trail.
- **Food smells as strongly when little is left** (§6.3) — the decision was that ants turn toward food from about 4 tiles away, the surer the closer. That the last crumb smells like a full source is a default I added.
- **Food that is used up grows back somewhere else** (§8.1) — Round 1 said that it respawns, not where. In the same place, one road would serve for ever.
- **The queen counts on only part of what comes in** (§8.3) — a default I added in v0.3, because food now comes in bursts.
- **"Go on in"** (§10.2) — that a held drag cannot lead straight out of the nest again.
- **How much room there is** (§8.3) — the decision was that every ant needs room, that the queen waits when it is crowded, and that idle workers then widen chambers or dig new ones. That all open ground counts alike, shafts too, that one worker digs at a time, that the nest starts with three chambers instead of five, and by what plan it grows are defaults I added.
- **How fast workers dig** (§4.4) — a tenth of the player's speed, so that digging is something the player can do for the colony. With the numbers in v0.4 a colony whose player digs grows almost half as large again in half an hour. Decided differently on 27 December 2026, after playing: nearly as fast as the player.
- **What lies on the surface** (§10.1) — the decision was stones and twigs that ants have to walk around, and bigger finds further out. How many there are, how large, that they lie by chance, and that the furthest finds have four times as much as the nearest are defaults I added. So is how ants find their way round a sharp bend in a trail, and that they hardly ever follow one back home (§6.3).
- **A number that turns amber** (§11.2) — the decision was that food, ants, larvae and what the ant carries are on the screen. That the first two change colour when they are what the colony lacks is a default I added. Without it nobody could tell that the queen is waiting for room, and that digging is what helps.
- **Which entrance ants go out by** (§10.3) — the decision was that they go home by the one they came out of. That followers choose by how strong the trail through each is, that scouts take the nearest, and that the notch beside the player's ant points to the nearest are defaults I added.
- **Tunnels of worms in detail** (§4.6) — the decisions were that one stays closed once you have closed it, that its hole falls in, and that workers only open it for the brood, the queen, food or the last way out. That they also open it for an ant that is shut in, that it can be closed right below its hole, that it counts as the worm's if a worm has dug more than half of the way across, or if it leads to nothing but holes of worms, that it is decided as soon as there is no alarm and no worm in the nest, and that a tap takes an ant along where holding the button closes a tunnel are defaults I added.
- **The patrol in detail** (§9.2) — the decisions were two workers by day, over your hill and along the border to where they see the hill of the others, and that one of them runs to you. That the oldest one goes, that the next sets out 40 seconds after the last, that they bring food along on their way home, that they begin on the day on which their scouts can come, that a soldier goes when there are too few workers or nothing in the stores, how far they see, that they keep clear of strangers and do not fight, that their scout does not count them, and that they go on while there is alarm at home but not in the rain are defaults I added.
- **The arrow and the drumming in detail** (§7.6) — the decisions were a buzz and an arrow that stays until you are there or it is over, violet for the rivals and red for the worm, one point for a scout and three for a raid. That red has three points too and stands for any alarm at home, that the phone buzzes as often as there are points, that you feel it from 3.5 tiles, that the arrow moves along with the strangers, and that worse news take the place of others are defaults I added.
- **Rain and the year in detail** (§10.5, §10.6) — the decisions were that rain washes trails away, softens the soil and runs into entrances without a wall, and that a season is a day. How often it rains, how high a wall has to be, that larvae drown and stores rot, and what each season does to food and insects are defaults I added.
- **Winter in detail** (§10.6) — the decisions are in §15.9. How fast the frost comes, that ants warm each other, that the workers wait for a minute, that it takes three strokes to dig a seed out of the snow, and that stiff ants can be saved until a night has gone by are defaults I added.
- **How the ground changes in detail** (§10.7) — the decisions are in §15.9. How fast hills wear down is decided as well. That grass holds the earth, that puddles and leaves slow everybody and by how much, when a path counts as one, and how long twigs last are defaults I added.
- **Waste in detail** (§8.9) — the decisions are in §15.9. That two workers at a time carry it out, how far from the entrance they begin the heap, and that everything outside has rotted after 25 minutes are defaults I added.
- **How worms dig in and out in detail** (§9) — the decisions are in §15.9. That one searches for at least nine seconds, that grass keeps it out, that it tears the hill open, that it digs out faster than in, that soldiers can hang on to its tail, and that a hole counts as used if six ants have gone through since the last rain are defaults I added.
- **Plants in detail** (§10.8) — the decisions are in §15.9. How long everything takes, that every tenth seed gets lost, that workers leave alone what you have just put down, that a quarter of the seeds under the snow come up, which ground is rich from the beginning, that waste enriches it, which species there are and which die in winter, that dandelions fly furthest, that flowers live for three years, and by how much more insects come are defaults I added.
- **What ants build with, in detail** (§4.9) — the decisions are in §15.9. How many stones a hill takes, that one worker goes for some every minute and a half, that fresh earth buries them and rain brings them back, how much of its clay a worker presses into walls, that water is kept out by the top of the shaft alone and by how much, how long a coated wall holds up a worm, how many wounds the pine has, that resin hangs from the ceiling and dries up, how long that takes, and that nobody goes for it without a trail are defaults I added.
- **Trees in detail** (§10.9) — the decisions were two trees at opposite edges, one sees the foot of each, and nuts, leaves and twigs fall mostly there. How large they are, how many roots they have, that they stand in the north and in the south, that ants climb over the roots and not up the bark, that nuts from nowhere become acorns, that those are fetched piece by piece, that mushrooms stand there, and the shade are defaults I added.
- **Sharing in detail** (§8.8) — the decisions were that ants come and drink by themselves, that you can give a sip with a button as well, and a number at the top. That there are four sips, from how far and how many come, that they come to your ant only while it stands still, that the queen comes before larvae and larvae before ants, and what a sip is worth are defaults I added.
- **Letting go in detail** (§6.1) — the decision was that "dropping from the ceiling should always be possible thanks to gravity". That it is done by pulling straight away from the ceiling for 0.3 seconds, how fast one falls, that a wall is not enough, and that the colony's ants look down four times a second in an alarm and let go if that saves them two tiles are defaults I added.
- **Nectar in detail** (§10.12) — the decision was a few small drops on some plants, in spring and summer, for you and the workers. Which plants have some, how many and where, that each fills one crop, and that it takes three minutes until one is there again are defaults I added.
- **The page where one chooses in detail** (§15.9) — the decisions are there. That a large and a small nest are chosen on the same page, that it remembers what was chosen last, that aphids and plants go together, that the queen still gets hungry when she cannot starve, and what the seasons leave behind when they are out are defaults I added.
- **The roof in detail** (§4.10) — the decisions are in §15.9. That it has 42 pieces and covers the top of the hill and not its foot, that two workers are at it, how much of the rain and the cold it keeps out, how deep it warms, that one moves the brood by laying a larva down in a warm chamber, that one needs more than half of the first ring to cover the hole, that nobody has to push on the way out, and that the worm tears some of it off are defaults I added.
- **How strong worms are** (§9) — the decisions are in §15.9. That the first few are three, that they have 60 to 100 health, and that it is 14 health for each ant are defaults I added.
- **Aphids in detail** (§10.13) — the decisions are in §15.9. How many there are and how fast they get more, how many drops fill a crop, that some fly to other plants, on which plants they are black, that two workers guard a herd and for how long, how often ladybirds come and how much they eat, that every third worker takes one home if meat is short, how many a plant bears, how many eggs are kept, that they are licked every 45 seconds and get mouldy otherwise, that the young ones are carried to the nearest plant, that the button drinks first and takes one up after that, and that the view comes closer to a herd are defaults I added.
- **Cutting in detail** (§10.11) — the decisions are in §15.9: as in nature, by arcs and strokes, with a buzz, sap, workers that go on, and roots that die after too many cuts. How far round the thumb has to go, how large a half-moon is and where it comes off, how many strokes each stem takes, that a slight notch closes again, that a plant falls to the side of the notch, how long it leans before that, that its stem lies there like a twig and rots after a season, how fast leaves come again and pieces wilt, how much sap there is, how much each cut costs the root, that two workers help and how fast, how hard a stem hits the worm and for how long it holds it, how close the view comes, and how strongly the phone buzzes are defaults I added.
- **Climbing in detail** (§10.10) — the decisions are in §15.9. How the thumb means what it means up there, that one gets up without a button, that an ant is half as fast, that it goes round to the other side of a leaf after a fifth of a second, that a seed is taken from three quarters of a tile away, that two workers climb at a time and every second one lets some fall, that a worker lets go when it hears the alarm, that the worm does not reach anybody up there, and how low the view leans are defaults I added.

---

- **Soldiers who help, in detail** (§7.2) — the decision was "both, as in nature". From how many on fewer are born, that it is never more than one for two workers, that they help when there are fewer workers than soldiers, that they do everything but cut plants, dig and fetch you, and that they stop when there is alarm are defaults I added.
- **The garden in detail** (§8.10) — the decisions are in §15.12. How fast it grows, how much a leaf is worth, that nothing grows without leaves, that a colony that does both begins with five tufts and leaf-cutters with nine, that it has a chamber of its own, that the colony begins another one when the first is nearly full, that mould comes seldom where somebody has just licked, that one tuft never gets any, and that three pieces are a garden and fewer wither after two minutes are defaults I added.
- **Leaves in detail** (§8.11) — the decision was "as with food now". How many go at a time, that they leave a weak plant alone, that the emptier the garden is the more of them go, that they drink their crop two fifths full, that narrow leaves are cut right across, and that ten more plants stand near the nest of leaf-cutters are defaults I added.
- **What came out of the tests of v0.13** (§4.3, §4.9, §8.6) — that ants who would starve eat in spite of an alarm, that each further wall of clay holds a worm up half as long, that dirt among the brood is carried away before any other, and that whoever is held up by it leaves off after a second and a half are defaults I added.
- **The three sizes in detail** (§7.2) — the decision was "like in nature". How large each is, that two in five of their workers are gardeners, that a gardener stays at home unless you steer her, and that leaf-cutters begin with as many workers and soldiers as the others and four tiny ones besides are defaults I added. (At first they had only two soldiers. Both fell against the first worm, and in four of eleven games it killed the queen.)
- **A queen alone in detail** (§15.12) — the decisions were that it begins with her flight, for all three kinds of ants, and that one begins again at once if the bird catches her. That this is so whatever kills her, that the next one flies over another land, and that a queen in the default game brings a bit of fungus along as well are defaults I added.
- **Words on the start pictures** (§15.12) — the decision was which pictures there are, and in which order. That there is a word below the ants and below the ways to begin is a default I added.
- **Going on as the queen, in detail** (§7.4, §8.7) — the decisions were "Queen whenever you like" and "Walk and lay". That she is the last in the round of the button that goes on as a soldier, that it leads back to the ant that you were, that she goes half as fast as a worker, lays one egg for each piece that she has eaten, stays in the nest, and is slender for the first five minutes are defaults I added.
- **Founding a nest, in detail** (§8.7) — the decisions were her dirt "as in nature", "about ten" first workers, and "only ants that live there". That three loads close the shaft, that her body is good for 50 meals and one of them goes every 20 seconds (only that time uses her up was asked), that an egg is ripe every seven seconds, how far her nest has to be from others, that a golden arrow points to the nearest place with room, and that a queen whom nobody steers has a nest with four workers after three minutes are defaults I added.
- **Several nests, in detail** (§8.12) — the decisions were "All of it by themselves", "Both ways", "Only on foot" and as many as fit. That a hole takes three larvae to become a nest, or two minutes with fewer, and falls in after one without any, that whoever walks into a nest lives there from then on, by what rules food, brood and workers go over and that one in ten does so at a time, that the worm goes to the nest that it smells most, that the rivals and your patrol keep to the nest that is nearest to them, that the numbers at the top are those of the nest you live in, that a hand shows from 25 ants on how to dig another hole, and that a nest which you cannot see takes steps twice as long are defaults I added.
- **What falls** (§4.3, §7.5) — "Nothing stays on a wall" and that small pieces of ground come down when they hang free are defaults I added, after a dead ant and a crumb of earth in the air had shown up in screenshots from the phone. So is that three pieces of meat choose the larder, as with seeds and larvae.

## 17. Open for v2, deliberately

Recorded so they are not forgotten, and not built. What the user took off this list on 25 December 2026 is in §15.7:

- **3D, perhaps in a v3** (26 December 2026). There are three ways to do it. **A 3D look:** the same rules, buttons and thumb, and the nest still a slice like a glass ant farm, but with depth, light and shadow, and outside one looks down at an angle. Only the drawing would be new, about a third of the code. **That, and climbing anywhere outside,** up stems and leaves on all sides, needs other rules for walking there. **Tunnels in every direction** would be another game: a nest as deep as it is wide has 480 times as much ground to compute, nobody would see all of it at once, and one thumb is not enough to dig in three directions. The proposal was the first, after a small test on a branch of its own (`spike/`). Whoever paints pictures for the game (`ART.md`) would need models instead.

- **Multiplayer** (28 December 2026: "in the future can we think about multiplayer?"). The rival colony (§15.10) is the start for it: a full colony with a nest of its own, that somebody else could lead instead of chance. The simulation is deterministic and is told on each tick only what the thumb does (§3), so two phones would only have to send each other that. What has to be tried first is whether two different phones really calculate the same, down to the last digit. If they do not, one of them has to calculate for both and send the other what it needs to draw. So nothing in `sim/` may take it for granted that only one ant is steered by a thumb.
- Designation-based digging. Since v0.7 workers finish the tunnel that the player has begun (§4.4), which is part of it
- Follower squad. Decided on 28 December 2026: with the rival colony, "You fetch them" (§15.10)
- Weather and seasons. Built in v0.10 (§10.5, §10.6)
- **Three ways of bringing food in, each with a food of its own.** Built in v0.9 (§8.8, §15.8), but for the seeds, which are still carried all the way. Decided on 24 December 2026: for v2. Now a forager carries its crumb all the way to the granary. Real colonies have several ways, and it is the food that decides: liquids are [stored in the crop and passed on from mouth to mouth](https://pubmed.ncbi.nlm.nih.gov/29506650/), seeds are dropped [only in the topmost chambers](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC4624972/), from where other workers carry them down, and large pieces are [carried by many ants together or cut up first](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6397150/). [Sugars feed the workers, and protein the larvae](https://pubmed.ncbi.nlm.nih.gov/19345104/). It takes more than one kind of food, and v1 has only one (NOT_IN_V1 #12).
  - A smaller step would do with the food there is: all the way if the granary is close to the entrance, and otherwise dropped just inside, for idle workers to carry down. Through an entrance dug 30 tiles toward a find that brought in 350 crumbs in 10 minutes instead of 209, not counting the carrying down (§15.3). It is left for v2 as well.
- Levels of difficulty, from the two ways to begin (§15.5)
- Rival colonies. Decided on 26 December 2026: in v0.11 (§15.10)
- **Several rival colonies** on one land. "Later, if possible, I want multiple rival colonies" (31 December 2026)
- Audio
- Spoil as something that is counted
