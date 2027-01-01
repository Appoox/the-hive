# Everything that is drawn, and how to replace it

All of it was drawn by Claude, most of it by code, so everything here is yours to change. This page says what there is, where it is, and what to do to put something else in its place. Whoever draws something new adds a line here.

There are three ways, from the quickest to the slowest:

1. **Other colours:** a click in the Godot editor. Works for almost everything (§1).
2. **Another picture:** swap a file. Works for food, plants, the icon and the splash screen (§2).
3. **A picture instead of code:** a few lines have to change first. For everything else (§3).

---

## 1. Other colours

1. Open `game/nest_view/nest_view.tscn` in Godot and click on its only node.
2. The Inspector on the right lists all colours: the soil, the ground outside, stones, twigs, ants, the queen, the worm, larvae, meat, water, the night, and every scent.
3. Change one, save the scene, and start it with F6.

What goes with one of these colours gets it by itself. An ant's edge, for example, or the shade on the worm's belly.

---

## 2. Pictures that can be swapped today

| File | Size | What is in it |
|---|---|---|
| `game/pictures/food.png` | 512 × 1408 | All food, four pictures of each kind, each 128 × 128 |
| `game/pictures/plants.png` | 2048 × 2048 | All leaves, blossoms, blades and ears |
| `game/pictures/bark_oak.png`, `bark_pine.png` | 1024 × 1024 each | The bark of both trees |
| `game/pictures/needles.png` | 1024 × 1024 | Needles that lie under the pine |
| `game/pictures/wounds.png` | 512 × 512 | What has hurt the bark of the pine, each 256 × 256: a broken branch above, beetle holes below. Those on the left are for a pine in the north, where resin runs down, and those on the right for one in the south |
| `game/pictures/pebbles.png` | 512 × 512 | Sixteen small stones, each 128 × 128, for the hills around the entrances |
| `game/pictures/thatch.png` | 1024 × 1024 | What roofs are made of, each 256 × 256, with the lower end of the hill to the right. First row: a few needles, four times. Second: leaves that have fallen. Third: pieces cut out of leaves, with their round side down. Fourth: needles that lie over the hole, any way round. How large each is drawn is in `game/surface_view/roof_renderer.gd` |
| `game/pictures/aphids.png` | 1024 × 1024 | Aphids and those who eat them, each 256 × 256, looking to the right. First row: a green aphid from the side, the same with its hind part up, and twice from above. Second: a ladybird from the side, from above, and flying. Third: its larva from the side and from above, and aphids' eggs, twice. Fourth: the same as the first with a black aphid. Whoever is seen from the side stands with its feet 26 above the lower edge of its cell. How large each is drawn is in `game/aphid_pictures.gd` |
| `game/pictures/brood.png` | 1024 × 1024 | Eggs, larvae and pupae, each 256 × 256, with their heads to the right. First row: four eggs. Second: a young larva and a grown one, both lying straight, and what a larva that has eaten has in its belly, which is laid over it. The game bends them. Third: a pupa as it gets older, four times. The fourth row is empty. How large each is drawn, and how far it is bent, is in `game/brood_pictures.gd` |
| `game/pictures/garden.png` | 1024 × 1024 | The garden, each 256 × 256. First row: four tufts of fungus. Second: four clumps of chewed leaves, which lie under it. Both stand on a line at nine tenths of the height of their cell. Third: four patches of mould. Fourth: a piece of fungus as an ant carries it, a lump of mould that has been pulled out, clear beads that stand on the fungus, and the thin threads that it begins with |
| `art/icon.png` | 512 × 512 | The icon in Godot, and on old phones |
| `art/icon_foreground.png`, `icon_background.png`, `icon_monochrome.png` | 432 × 432 | The icon on Android, in layers. Only a circle of 264 in the middle is certain to be seen |
| `art/splash.png` | 2400 × 1080 | What one sees while the game starts. On some screens the sides are cut off |

**How to swap one:**

1. Paint yours over a copy of the old file. **Keep its name, its size and its transparent ground,** and keep everything in the cell that it is in.
2. Put it in the place of the old one, and open Godot once, so that it takes the new one up.
3. Commit the `.png` together with its `.import`.
4. Never run `tools/draw_art.gd` with `food`, `plants`, `bark`, `pebbles`, `wounds`, `aphids`, `brood`, `thatch` or `garden` after that. It would draw over yours. Without a word after it, it draws the icon and the splash screen anew.

**The pictures in the small book** (`game/pictures/book/`, and all of them once more, small, in `game/pictures/book_small.webp`) are photographs of the game. After you have changed how something looks, take them again, and let the editor import them:

`"$GODOT" --path . --resolution 1120x630 --fixed-fps 60 -s res://tools/draw_book.gd -- all`

Instead of `all`, the names of some pages do, as they are in `data/book.json`. That needs a screen and takes about a second for each. You can also put pictures of your own there, 1120 × 630, under the same names. Then run it once with `-- none`, which only puts the small ones together.

**Two folders, and why:** what the game draws with lies in `game/pictures/`. The app has no `art/` in it, but for the icon and the splash screen. A picture that the game needs and that lies there works in the editor, and is missing on the phone. `tools/check.sh` looks for that.

### What is where in `food.png`

![The food, with names](art/guide_food.jpg)

- Each kind has a row, and four pictures, so that a heap does not look stamped.
- Light comes from the upper left. The pictures are never turned much, so paint it in.
- How large a kind is drawn is in `LARGER` in `game/food_pictures.gd`. Raise its number if yours looks too small.
- Food that has gone bad, husks and sprouts are made out of these by code.

### What is where in `plants.png`

![The plants, with names](art/guide_plants.jpg)

- **Leaves have their stalk at the left edge and their tip at the right,** in the middle of the cell. Blossoms are seen from above. The free space at the bottom is for more.
- **Our leaves are stored in a way that nobody can paint.** Red says how light a place is, and green and blue which way it faces. So code can light every leaf from the same side, however it lies, and give it its colour. In the picture above that has been done already.
- **To paint leaves in normal colours,** paint all of them, about as green as they are in summer, and set `LEAVES_ARE_PAINTED` in `game/plant_pictures.gd` to `true`. They still turn yellow in autumn and dry in winter, but no light falls on them any more. So paint a soft one, or none at all.
- Which leaves a plant has, how many and how large, is in `game/plant_shape.gd`.

`tools/draw_art.gd -- guides` makes both labelled pictures anew.

### Bark and needles

- They are laid beside themselves again and again, so the left edge has to go on at the right one, and the top at the bottom. Painting programs call that a seamless or tileable picture.
- **Bark runs from left to right,** from the ground up the tree. One picture is six tiles wide, about eight ants.
- **How see-through a place is says how high it is.** Cracks are nearly clear, and ridges solid. By that code lights them. A picture without any clear places works too: then the bark looks flat, and you paint light and cracks yourself.
- Needles have a clear ground, and their shadows are painted in.

---

## 3. What code draws

"Colours" says what they are called in the Inspector (§1).

### Animals

| What | Where | Colours | What moves |
|---|---|---|---|
| Workers, soldiers, gardeners, young queens and males with wings, strange ants, thief ants. Leaf-cutters have a shape of their own, with spines. A young queen has the body that `game/queen_renderer.gd` gives her in the nest | Shape: `game/ant_shape.gd`. What each does: `game/ant_renderer.gd` | `ant_colour`, `cutter_colour`, `young_colour`, `possessed_colour`, `kin_colour`, `stranger_colour`, `thief_colour`, `wing_colour` | Every leg, feeler and jaw by itself. They are seen from the side, from above, from the front while they turn, and from everywhere between while the view tips over |
| The queen | `game/queen_renderer.gd` | `queen_colour`, `queen_stripe_colour` | She steps, breathes, looks round, cleans her feelers, lays. Since v0.14 also a young one who founds her nest: slender and dark at first, with a lump of earth in her jaws, and with a bright edge while you are her |
| The bird's shadow, and the mark at the edge of the screen | `game/surface_view/bird_renderer.gd` | `shadow_colour`, `alarm_colour` | It beats its wings now and then, and folds them when it goes for you |
| The worm | `game/worm_renderer.gd`, `game/worm.gdshader` (its skin), `game/worm_head.gd` (its head from the side) | `worm_colour` and three more | Its whole body bends along tunnels. It eats, strikes, digs, bleeds |
| Eggs, larvae, pupae | `brood.png`. How they are bent: `game/brood_pictures.gd` | In the picture. On signs `larva_colour` | They grow, lift their heads, breathe and nibble. One that you raise to be a queen swells with every piece of meat, a ring goes out from it when that is enough, and her pupa has wing buds (`game/brood_renderer.gd`). One that starves gets thin and grey, one in the frost blue |
| Beetle, caterpillar, fly | `game/finds.gdshader` | In the file | They get smaller as they are cut up |

### Food and what goes with it

| What | Where | Colours |
|---|---|---|
| Pieces of meat | `game/morsel_texture.gd` | `meat_colour` |
| Sweet drops, each on a leaf | `game/finds.gdshader` | `drop_colour` |
| What food outside lies on: an ear, a sunflower's head, hazel leaves, a blueberry twig, a cushion of moss, a slice of bread, a split acorn | `game/surface_view/food_source.gdshader` | In the file |
| Husks, mould, shoots | `game/waste_renderer.gd`, out of `food.png` | In the file |
| The garden: how high it stands, how it grows, and the leaves that lie on it | `game/garden_renderer.gd`, out of `garden.png` and `plants.png` | In the pictures |

### The world outside

| What | Where | Colours |
|---|---|---|
| The ground: grass, dry and rich places, hills of earth, puddles, snow, leaves that lie about, and the entrances | `game/surface_view/ground.gdshader` | `ground_colour`, `ground_dark_colour`, `ground_dry_colour`, `heap_colour`, `hole_colour`, `fallen_leaf_colour` |
| The foot of both trees: roots, the wall of bark, shade with spots of light | `game/surface_view/trunk_renderer.gd`, `trunk.gdshader`, out of the pictures of bark and needles. How the roots run: `sim/trunk.gd` | In the pictures |
| Stones and twigs | `game/surface_view/obstacle.gdshader` | `stone_colour`, `lichen_colour`, `twig_colour` |
| Small sticks | `game/surface_view/litter_renderer.gd` | `stick_colour` |
| Mist where the other land begins, while a young queen flies. Only in a colony from before v0.14, whose second nest lies beyond the edge | `game/surface_view/mist_renderer.gd` | `mist_colour` |
| Her wings on the ground, and the earth that she breaks open | `game/ant_renderer.gd` | `heap_colour`. The wings: `WING_COLOUR` in `game/hud/signs.gd` |
| Small stones that lie about or cover a hill | `game/surface_view/pebble_renderer.gd`, out of `pebbles.png` | In the picture |
| Resin: a broken branch or beetle holes in the bark, how it runs down from there, a drop of it in the jaws, and above a store | `game/resin_shape.gd`, and `wounds.png` for what has hurt the bark. Where they are: `game/resin_renderer.gd` | In the file |
| Stems, and the shadows of plants | `game/surface_view/plant_renderer.gd` | In `game/plant_shape.gd` |
| Plants from the side, while your ant is up on one | The same pictures out of `plants.png`. Where each leaf is, and how high: `sim/limbs.gd`. How the view leans over: `game/nest_view/leaning.gd` | The sky: `sky_colour`, paler toward the horizon |
| Seeds that fall | `game/surface_view/fall_renderer.gd`, out of `food.png` | In the picture |
| Drops of nectar, and those of aphids | `game/drop_texture.gd` | In the file |
| The roof over a hill, from above and in the cut of the nest | `thatch.png`. How the pieces lie over each other: `game/surface_view/roof_renderer.gd` | In the picture |
| Aphids, ladybirds, their larvae, and aphids' eggs | `aphids.png`. How they sit on a stem: `game/surface_view/herd_shape.gd` | In the picture |
| What is left of plants that have been cut, notches, half-moons, and stumps | `game/cut_shapes.gd` cuts it out of `plants.png`. **It goes by how wide each leaf is painted:** if yours have another shape, change `LEAF_EDGES` in `sim/limbs.gd` too | The fresh edges: `FRESH_EDGE` in `game/surface_view/plant_renderer.gd` |
| Pieces that have been cut off: on the ground, in the air, and over an ant like a sail | `game/surface_view/snippet_renderer.gd` and `game/ant_renderer.gd`, out of `plants.png` | The same |
| The stem of a plant that has fallen | `game/surface_view/obstacle.gdshader`, like a twig | `stem_colour`, in the file |
| Sap | `game/finds_renderer.gd` | `crop_colour` |
| The violet haze around an ant of the rivals that your ant can smell | `game/haze_texture.gd` makes the soft spot, and `game/ant_renderer.gd` lays three of them that drift | `rival_colour`, also for their trails |
| The border to the rivals, and the veil over their ground, with the scent button | `game/surface_view/border.gdshader`, and `game/surface_view/border_renderer.gd` | `border_line_colour`, `border_veil_colour` |
| A hole that is being filled with earth | `game/surface_view/ground.gdshader`, the part with `filled_up` | `soil_colour` of the heap |
| Waves round the head of an ant that fetches you | `game/ant_renderer.gd`, `_draw_calls` | `alarm_colour`, and `rival_colour` if it is about strangers |
| Arrowheads beside your ant that point to danger | `game/ant_renderer.gd`, `_draw_danger` | The same two. Their size is in the file (`DANGER_…`) |
| Bellies that are round for the winter | `game/ant_renderer.gd`, drawn over the hind part | `fat_colour`, also for the bar at the top |
| Rain, night, wind, tracks in the snow | `rain.gdshader`, `night.gdshader`, `wind_renderer.gd`, `snow_renderer.gd`, all in `game/surface_view/` | `night_colour`, `wind_colour` |
| Smells and trails | `game/surface_view/food_smell.gdshader`, `game/scent.gdshader` | All that end in `smell_colour` or `scent_…_colour`, and `alarm_colour` |

### The nest

| What | Where | Colours |
|---|---|---|
| Soil, the dark edge around tunnels, stones, daylight in a shaft | `game/terrain.gdshader` | `soil_colour`, `soil_deep_colour`, `open_colour`, `open_deep_colour`, `rim_colour`, `rock_colour`, `rock_edge_colour` |
| Clay: in the ground, dug up, on a wall, in the jaws. Dug up it colours the hill outside too | `game/terrain.gdshader` | `clay_colour`, `loose_clay_colour`, `clay_coat_colour`, `clay_load_colour` |
| Loose dirt, and earth that flies when a worm digs | `game/terrain.gdshader`, `game/moving_earth.gd` | `spoil_colour`, `spoil_load_colour` |
| Water, and how it runs down | `game/water.gdshader`, `game/rill.gd` | `water_colour`, `water_light_colour` |
| The sky | `game/nest_view/nest_view.gd` | `sky_colour`, `night_sky_colour`, `cloudy_sky_colour` |

### On the screen

| What | Where | Colours |
|---|---|---|
| The signs before the numbers, and those for weather and seasons | `game/hud/signs.gd` | In the file |
| What the large button shows | `game/hud/deed_button.gd` | From the things themselves |
| Pause, scent, alarm, going on as a soldier or as the young queen, the moon in winter, another colony | `game/hud/`, a file for each button | In the files. The moon: `moon_colour`, and how dark it gets while they rest: `rest_colour` |
| What is behind every button | `game/input/touch_control.gd` | `FILL_COLOUR` and others, in the file |
| The hands that show strokes | `game/hud/hands.gd` | In the file |
| The small book: its paper, its signs, and the little one that flies | `game/book/book_view.gd`, `game/book/book_button.gd` | In the files |
| The signs on the start picture, and the picture at the end | `game/start/start_sign.gd`, `game/end/end_picture.gd` | In the files |
| The three pictures of ants that one chooses from | `game/start/ants_sign.gd`, out of `food.png`, `garden.png` and the ants themselves | `ant_colour`, `cutter_colour`. The words are there too |
| The thirteen signs on the page where one chooses what is in the game | `game/start/choice_sign.gd`. The sunflower, the aphids and the leaves are from `plants.png`, `aphids.png` and `thatch.png` | In the file. The words are there too, in `WORDS` |

### Putting a picture in the place of code

Say what you have painted, and Claude builds it in. For whoever does it by hand:

1. Save it as a `.png` with a transparent ground in `game/pictures/`.
2. Click it in Godot, go to the Import tab, switch on Mipmaps → Generate, and press Reimport. Without that it flickers when it is drawn small.
3. In the script from the table, load it and draw it where the shape was drawn before:

```gdscript
const PICTURE := preload("res://game/pictures/beetle.png")

func _draw() -> void:
	draw_texture_rect(PICTURE, Rect2(middle - half, half * 2.0), false, colour)
```

**How to paint it:**

- **Size:** on the OnePlus 12 a tile is about 180 pixels wide, and an ant is three quarters of that long. 256 pixels for a tile are enough for everything.
- **Animals face to the right.** From the side their feet are at the bottom.
- **Light comes from the upper left.** Whatever gets turned in the game, such as ants or leaves, should have hardly any light painted on it, or it will come from the wrong side.
- **No shadow on the ground.** The game draws that.

**An ant out of pictures** would need a head, the middle of the body, the abdomen, one leg in two parts, one feeler in two parts and a pair of jaws, each as its own small picture. All of that twice, from the side and from above. Code goes on moving them. While an ant turns round, or the view tips over, one would see that the parts are flat.

---

## 4. Code or pictures?

You asked on 26 December 2026 which is better. Neither is for everything:

| | Drawn by code | Pictures |
|---|---|---|
| **Looks** | Clean, but a little like a computer made it | Whatever you can paint. The only way to a style of your own |
| **Movement** | Every leg by itself, and a body that bends any way | Only what has been painted, or parts that code moves |
| **The world changes all the time** | Digging, water, snow and hills just work | Hard: a picture does not know where somebody will dig |
| **Zoom** | Always sharp | Blurred when it is shown larger than it is |
| **Changing it** | Colours at once, shapes only by code | By you, in any painting program |
| **Cost for the phone** | Large areas are dear, small things cheap | Cheap, but it takes up memory |
| **Size of the app** | Nearly nothing | A few megabytes |

**What I would do:**

- **Pictures** for what only lies there or gets turned: food, plants, insects, stones, leaves, signs and buttons.
- **Code** for what bends or changes: walls, soil, water, snow, hills, smells, and the worm's body.
- **Both** for ants and the queen: you paint the parts, and code moves them.

---

## 5. Still to decide

**Which things do you want to paint first?** I would then turn exactly those into picture files, so that you only have to swap them. From the easiest to the hardest: signs and buttons, insects, stones and twigs, the queen, ants.

---

## 6. Pictures from elsewhere

So far there are none. If one comes in that neither you nor Claude has drawn, write down here who made it, where it is from, and under what licence. This repository is public, and so is the app once it is in a store.
