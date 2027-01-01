# The Hive

A game about an ant colony, in which the player inhabits a single worker ant.
Android, landscape, developed desktop-first on Linux.

Read `DESIGN.md` for the specification, `REAL_ANTS.md` for which real ant each
behaviour comes from, `NOT_IN_V1.md` for what is deferred, `TESTS.md` for what
has been tested and how it came out, and `CLAUDE.md` for the working agreement.

## Pinned environment

| | |
|---|---|
| Engine | **Godot 4.8.stable**, standard build (not .NET) |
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
- a test in `sim_tests/` fails, a file of them cannot be read or has none in it, or
  the engine reports an error that no test expects.

It needs the Godot 4.8 binary, through `$GODOT` or as `godot` on `PATH`:

```sh
export GODOT=/path/to/Godot_v4.8-stable_linux.x86_64
tools/check.sh
```

Turn on the pre-commit hook once per clone:

```sh
git config core.hooksPath tools/git-hooks
```

The check starts a headless Godot import before running the tests, which
rebuilds caches under `.godot/` but changes no tracked file. Every file of tests
runs in a Godot of its own, and as many at the same time as your computer has
cores. With four cores that takes four to seven minutes, where one after the other
took 26. `CORES=2 tools/check.sh` leaves the rest of them to you. For a few files
there is `tools/checks/tests.sh`. Hosted CI is deferred; the same script will move
onto a runner unchanged.

`tools/checks/` holds Claude's own checks: the game tried by touch on a screen
that nobody sees, colonies with a scripted player, and what things cost. They
are run by hand, and its README says how. The local check does not run them, and
Godot does not see that folder. What came out of all of it, with screenshots, is
in `TESTS.md`.

## The app for the phone

Godot's one-click button makes an app that looks for faults while it runs. For
playing there is a faster one:

```sh
tools/apk.sh
```

It writes `../Sync/The Hive 0.14.2.apk`, as Godot's own export does, or whatever you name after
it, and `--install` also puts it on the phone that is connected by cable. A step of
the colony takes about a fifth less time in it. It is signed with the key that Godot has
made for you, so it takes the place of the other one, and your colony stays. Close the
editor first.

## Playing, and watching the colony

Run the project (F5), or deploy it to the phone. It begins with your nest as you left
it, and three signs: go on, a new colony, or choose what is in the game. For a new
colony you first choose the ants:

- **Both:** black ants that live on seeds, insects and sweet drops, and grow a garden besides.
  Whoever just wants to play takes these.
- **Harvesters:** the same ants without a garden.
- **Leaf-cutters:** rust brown ants in three sizes, whose larvae and queen eat nothing but the
  fungus in their garden.

Then you choose how it begins: with a large nest, with a small one, or alone as a queen in the
air, who has to find a place for her nest first.

A new colony takes the place of the old one, so as long as that lives you have to hold
the last sign until its ring is full. Your colony is kept once a minute and whenever you
leave the app, and stands still until you are back.

You are the ant with the cyan outline, one of the colony's workers. The first time there
is a use for a stroke, a small hand shows it.

- **Drag** to crawl, and up the shaft to go out: the view tips over until you see the ground
  from above. On the surface you walk wherever you drag. Walk onto the dark hole to go back in. While it is off
  the screen, a notch beside your outline points there.
- **Hanging from a ceiling, pull straight down,** and your ant lets go and falls to the floor, however
  deep that is. When there is an alarm the others do that too.
- **Golden, light green and reddish strands** are the smell of food: of seeds, of something
  sweet, and of a dead insect. The wind carries it off, and turns every few minutes. Go
  against the wind along them, and you get to the food. The further from the first entrance,
  the more there is.
- **Stores** hold seeds, nuts, berries, mushrooms and bread. Seeds and nuts keep. The others
  fill more, but turn brown and go bad after five minutes, so the ants eat those first. **You choose
  where everything lies:** put down three seeds, three pieces of meat or three larvae in another
  chamber, one after the other, and the others bring theirs there as well.
- **Violet strands** are the smell of the worm. On the wind they mean that there is one
  where the wind comes from. On the ground it has been there within the last minute.
- **Stones and twigs** you climb over: slowly up, at full speed on top, and faster down again.
- **Plants** you can climb, all of them: pull your ant against the stem, and it goes up. The view leans
  over, so that you see the plant from the side. Pull to the side to go out onto a leaf, and against
  the leaf to get to its lower side. From late summer on there are ripe seeds up there, nuts or berries.
  Take one with the button, and carry it down, or press again and it falls. Workers climb too. At the
  foot pull down to get off. Below a leaf, or at its tip, pull down and your ant lets go and falls. That
  hurts nobody.
- **Cutting plants:** stand on a leaf and draw an arc with your thumb. The ant turns with it and cuts a half-moon
  out of the leaf, and the phone buzzes softly. Strokes against a stem gnaw it through, and in the end the plant
  falls over. A plant whose root has some strength left grows again.
- **Small stones** lie about outside. Workers lay them on the hill around the entrance by
  themselves, and you can help with the button. Rain washes less of a hill away that is covered
  with them, and no worm digs in there.
- **Clay** lies deep in the ground, and you see it by its red colour. Take some up like loose dirt,
  hold the button, and run along a wall: that coats it. A worm that digs takes longer to break
  through a coated wall, and less water runs in where the top of the shaft is coated. Workers coat
  the walls beside their way up as well.
- **Resin** drips from the pine at the edge of the map, where a branch has broken off or beetles have
  bored holes. Take a drop to a store, and berries, mushrooms and bread stay good there four times
  as long. The others go on along your trail. After a season a wound closes, and another opens.
- **Walls and plugs of earth.** With loose dirt in the jaws hold the button and run along a wall: the
  earth sticks there, layer by layer. Where a tunnel is too wide the workers go on until it is as narrow
  as others. To close one of any width, or a chamber, tap three loads down in one place: they fill it up
  from wall to wall. A tap puts a load down as before.
- **Another colony** lives far out on your land, on the side where there is more of it. Its ants are as black
  as yours: only from two body lengths away a violet haze shows that they are strangers. They bite at
  once and call others who are close by, and so do yours. Hold the button to bite. If one has hold of you,
  **rub your thumb to and fro** until you are loose, and run. How strong they are is different in every game.
- **Their nest is open to you.** Walk into any of its holes. They notice you only from close by, so keep away
  from them, take up a larva with the button, and run: outside it is one of yours. You can take crumbs and
  meat from their stores as well.
- **Take others along.** Hold the button at home and run past ants that have nothing to do: they walk behind
  you, out and even into the nest of the others. There workers carry larvae home by themselves, and soldiers
  bite whoever attacks, and their queen. In a tunnel tap it, because there holding the button closes the tunnel.
  To send them home hold the button where there is nothing else to do.
- **Shut them in.** Hold the button at one of their holes: you fill it with the earth that lies around it,
  and nobody gets out for food until they have dug it open again. On some mornings one of them does that to you.
- **They come to you as well.** From the second day on one of them walks about on your hill once a day and counts
  the ants that she meets there. Bite her, or lead many of yours up there, and they stay at home. If they
  think that they are many more, they gather on their hill and come for your larvae, your food and your queen.
- **Two of your ants are on patrol by day,** as far as the hill of the others. One that has seen their scout or a
  raid comes to you, with violet waves round its head, and drums on the ground: the phone buzzes. From then on
  **violet arrows** beside your ant point to them, one for a scout and three for a raid. With a raid you have about a
  minute to get home. **Red arrows** mean alarm at home.
- **A border** runs between the two colonies. The scent button shows it as a violet line. Your workers do not look
  for food beyond it. Where somebody runs from a fight the border moves, so you can push it back, or lose ground.
- **Two buttons** are in the bottom corner on the side of the thumb that is not
  steering. The lower one is only there when there is something to do, and its
  sign says what: take something up, put it down, drink, take hold of an insect, or close the
  tunnel behind you, for which you hold it for a second. The one well above it raises the alarm.
- **Seeds** are for the ants. Take one to the heap in the second chamber. On the way you lay
  a trail that is five times as strong as the others'. The ones that come across
  it follow it.
- **Sweet drops** lie on fallen leaves. Drink your fill, and your hind part turns amber. At
  home stand still, and the others come and take a sip each. Or keep running, and give it with the
  button to whom you like: one press is a sip for the queen, for larvae, or for the ant beside you. The
  number beside the drop at the top is how much all ants have in their bellies.
- **Dead insects** are meat, and that is what a colony grows on: larvae need it to grow, and the
  queen lays an egg for every piece. A small one you can drag home: take hold with the
  button, and it goes where your thumb points. A large one takes several. Bite off a piece and
  carry it home, and the others come along your trail and pull with you. Through an entrance
  that is wide enough it falls into the nest whole. The pieces go to the heap beside the
  larvae, or straight to the **queen**, who comes to meet you, or to a larva.
- **The garden** is the white fungus in the chamber beside the larvae. A piece of it is as good as
  meat: take one with the button, for a larva or for the queen. It only grows on chewed leaves. So climb
  a plant, cut a piece out of a leaf, carry it home and lay it on the garden. The others follow
  your trail to the plant and cut more. They chew the leaves too, but slowly: **rub your thumb to and
  fro** over one, and it is done at once.
- **Mould,** grey and green, eats the garden where nobody looks after it. **Pull it out with short
  strokes** into it, as when you dig, and carry it outside. A little of the garden always stays.
- **Another garden:** lay three pieces of the fungus in a chamber with enough room, one after the
  other. Then the others go on there.
- **Everybody has to eat.** Hungry ants eat a seed at the heap, and feed others from mouth
  to mouth: you see a golden drop between them. Workers bring food to the queen, and
  without it she gets thin, and starves after ten minutes. Your ant eats by
  itself when it is at food. If you stay far out for more than five minutes its outline fades
  and it gets slower: go to the nearest food, or home.
- After four and a half minutes the first **worm** comes. It follows your trails to
  the nest and goes for the larvae. Raise the alarm and run home through the
  nest: soldiers come and fight, and workers carry the larvae away. Where there is
  only a little red, soldiers do not dare to bite. Each worm is bigger than the last. A
  red glow at the entrance is alarm in the nest. If you are far out, one of the others
  comes to fetch you.
- **A closed tunnel** only holds a worm up, for about 20 seconds. The others open it again when it is quiet, but
  not one that a worm has dug: if you close that one it stays closed, and its hole outside falls in. And from the fourth on,
  some come through the ground: they dig in from above where the earth is loose, on a bare hill or
  after rain, and go straight down to the larvae. You see it crack
  open, and the others feel it. Where crumbs trickle from a wall, one is about to come through.
- **A worm gets hungry too.** One that has hardly found anything comes back after a minute or
  two, thinner and weaker. After five minutes without a bite it dies, wherever it is, and is
  food for you. So hide the larvae from it, or shut it in.
- **What has died is meat,** a worm above all. The others carry it home, and you can too.
- **An egg** becomes a **larva** and then a **pupa.** Of these only larvae eat: the others bring
  them food, and so can you, with the button. One that wriggles a lot is begging.
- **When a soldier is near** there is a third button with a soldier on it, beside the lower one:
  tap it, and you go on as that soldier. Then hold the lower button to bite the worm. The
  redder your edge, the more you are hurt. Among leaf-cutters it goes on to the tiny gardeners
  as well.
- **Be the queen whenever you like.** The same button shows her when there is nobody else near, and
  leads to her from anywhere in the nest. Your thumb takes her through the nest, at half the pace
  of a worker, and each press lays an egg where she stands, as long as she has been fed. With three
  eggs in another chamber all of the brood moves there. Lead her away from a worm, too. Another tap,
  and you are the ant that you were before.
- **There are never many more soldiers than you need:** the more there are, the fewer are born. And when
  there are fewer workers than soldiers, those fetch food and look after the larvae too.
- **At night** you see only a few tiles, but the scents shine. Fewer of the others go out,
  and the worm is more likely to come. The sun or the moon at the top says how late it is.
- **Thief ants** come after 25 minutes: tiny, golden, through a narrow gallery to
  the larvae. Run at them and they drop what they carry. The button closes their hole.
- **Raise a young queen:** give one larva five pieces of meat or fungus, one after the other. The button
  shows how many it has had. After a rain in spring or summer, or on any quiet warm day if there
  is no rain in your game, she comes out on the hill, and a button with wings appears. Tap it within two minutes and you go on as her. If you don't, she flies off
  alone, and a few minutes later there is a nest with four workers somewhere on your land.
- **As the young queen:** stay among the winged males until the ring on the button is full, then
  press it and fly. The thumb steers. The ring is your strength now, enough for about a minute.
  A red mark at the edge of the screen says where the bird comes from: turn aside when its shadow
  is close. The golden arrow points to where there is room for a nest, and over such a place your
  own edge is golden. Look for dark ground with food close by, and press the button to land.
- **On the ground** press once to throw off your wings, and then hold the button until the ground
  breaks open. Only near the hill of the other colony somebody will attack you. Dig down by strokes.
  What you dig lies there as loose dirt: take it up with the button and carry it out, as long as
  the shaft is open. Then dig a chamber, and put what comes out of it into the shaft, where pale
  lumps show the place. Three loads close it, or as much loose dirt anywhere on the way in. Now each press lays an egg, where you stand and the floor is clear. The larvae
  need three meals each, out of your own body, and the number at the top says how much of that is
  left. You live on it yourself as well: one goes every 20 seconds, so do not take too long. When it changes colour it is not enough for all of them.
- **With the first worker nothing changes:** the nest is as you have dug it, and you are still the
  queen. She has enough for about ten of them. The small button leads to that worker whenever you
  like, and back.
- **A queen alone** does the same at the very beginning of a game. If she has a bit of fungus with
  her, the button plants it as soon as her chamber is wide enough. If she dies, the next one is in the air at
  once, over another land.
- **Several nests of your own.** You can have as many as there is room for, about five. All of them are one
  colony: ants carry food, meat and brood to where they are missing, and stay there to live. Golden
  arrows beside your ant point to the others, smaller ones the further away they are. You get there on foot,
  and live wherever you walk in. If something happens in one of them, an ant comes running to tell you.
- **Another nest on foot,** without a young queen: take a worker with nothing in its jaws far away from every
  hole, and hold the button until the ground breaks open. Carry three larvae down there, and others will
  move in. Such a nest has no queen, so its brood comes from your other ones.
- **Rain** washes the trails away and runs into every entrance without a wall of earth around it.
  A cloud before the sun at the top says that it is coming. The first entrance has a wall. One
  that you dig has none at first: drop earth around it, in the gaps where you see water run in,
  or close the shaft. In the nest the water fills the deepest chamber, and the ants carry the
  larvae up. A pit that you dig beside the shaft catches it. Wet soil is easier to dig.
- **The year** takes 40 minutes: each season is a day with its night, and the sign beside the
  sun says which it is. In summer there are more insects, in autumn more seeds and nuts. In
  winter snow lies outside, nothing grows and nobody goes out: the colony lives on what you
  have stored, so fill the stores in autumn with what keeps. In spring the snow melts and runs
  into every hole without a wall.
- **Autumn:** ants eat themselves fat, one after the other. The bar below the number of ants
  says how far they have got. Yours eats when it stands at food. Fat ants need nothing more
  until spring.
- **Winter:** a button with a moon is there. When it is bright, tap it and the colony sleeps
  until spring, in about half a minute. When it is pale, the small sign says what is wrong, and
  a tap points there: somebody is outside, a shaft is open, the larvae are cold, or there is
  nothing left to eat.
- **In the ground** there are seeds too, for whoever digs as far as that.
- Ants **grow old.** Young ones are pale brown, old ones greyish. Yours does not die of age
  while you steer it.
- **At the top** you see how many seeds, how many pieces of meat and how many of the fungus, how many ants and larvae
  the colony has, and what your ant carries. Food turns amber when there is none left, and
  ants when the nest has no room for another. So you know what to look for.
- The buttons in the **top right corner** pause the game and show scent plainly.
- **In the pause there is a small book.** It has a page for everything that you have met so far,
  with a picture and a short text. A golden number on the pause button says how many pages
  are new. Swipe to turn them, and the small squares show all of them.
- **Swipe into the ground** to dig, in the nest: every swipe is a bite that way, and
  two or three open a hole. Lift in between, or rub to and fro. When you break
  through into a chamber or a tunnel, pause for a moment before you dig on.
- The others carry the spoil out when they have nothing better to do. When the
  nest is crowded the queen waits, and one of them digs, nearly as fast as
  you. Whatever you dig is room too, once the loose dirt has been carried out: until
  then nobody gets in there but you, slowly. The button takes up some of it, three times as
  much as the others carry, and puts it down wherever you like, in a worm's way too. Outside
  it makes a brown hill, higher with every load, that everybody has to climb over.
- **Where you dig matters.** Workers make a chamber at the end of your last tunnel. Larvae
  are carried into a deeper chamber as soon as there is one. A wider nursery has room for
  more of them: their number turns amber when it is full. And the first crumb you put down
  on the floor of a chamber makes it a store.
- **Dig up** through the top of the ground, and you have made another entrance. It
  comes out on the surface as far left or right of the first as it is in the nest.
  The others use it once you have carried food in through it.

The tools are hidden at first. Rest a finger on the numbers at the top for three seconds,
and **Tune** and **Colony** appear in the top left corner. The phone remembers it, and
another three seconds hide them again.

**Colony** shows the whole nest at once, and **Surface**
the ground above it. Your ant lives by itself meanwhile. Time can run up to 60x:
a colony takes about an hour to grow up. **Your ant** goes back to it, and
**Restart** begins another colony, and **Worm** sends a worm at once. In a game with rivals **Scout** sends their scout, and **Raid** lets them gather for a raid whatever she has seen. The panel in
the corner says how the colony is doing, how long the machine takes for a tick,
and how many frames it draws a second. **Tune** has sliders for all of it.

## Playing colonies headless

`tools/colony_run.gd` plays many colonies at once, much faster than real time,
and prints how they went: ants, larvae, food and deaths over time, and which
colonies died out. By default it plays 12 colonies for an hour each, which takes
about a minute on four cores:

```sh
"$GODOT" --headless --path . -s res://tools/colony_run.gd
```

Each colony has a nest of its own, as in the game. After `--` it takes other
numbers for that run only, for anything in `data/tuning.json`, along with how
many colonies to play, for how many minutes, and from which minute on no food
grows back outside. `own_nests=0` puts all of them into the hand-made nest, and
`small=1` lets them begin with a small one. `ants=1` plays harvesters and `ants=2` leaf-cutters:

```sh
"$GODOT" --headless --path . -s res://tools/colony_run.gd -- colonies=8 minutes=120 famine=60 colony.egg_interval=40
```

After pulling changes, run `tools/check.sh` or open the editor once first:
Godot finds new classes only then.

## The icon and the splash screen

`tools/draw_art.gd` draws them in the game's own ground and colours and writes them to `art/`.
Run it again when the look of the ground or of the ants has changed. It needs a
screen, so without `--headless`:

```sh
"$GODOT" --path . -s res://tools/draw_art.gd
```

With `-- food`, `-- plants` or `-- bark` at the end of that line it draws the pictures of the food, of all leaves
and blossoms, or of bark and needles instead, in `game/pictures/`. **Not if you have put pictures of your own there:** it draws over them.
`ART.md` lists everything that is drawn, and how to replace it.

## Version numbers

The app says which version it is, for example 0.10.7: the milestone (`v0.10`), and which part of it. Android
shows that in the settings, under Apps. Every patch raises it:

```sh
tools/set_version.sh 0.10.8
```

That sets the name, and the number that Android compares: a new app is only installed over an old one if its
number is not smaller. Close the Godot editor first, or it may write its own version over that.

It also puts the version into the name of the file, so that Godot's export window suggests
`The Hive 0.10.8.apk` by itself, in the folder that you chose last. If you type another name there, it
stays until the next version. The files of older versions stay where they are until you delete them.

## After deleting or renaming a scene or script

Delete `.godot/` and `android/build/` before the next Android export. A stale
UID cache produces an Android build that runs but draws nothing, with no
error beyond `Unrecognized UID` in the remote debugger.

## License

TBD
