# Claude's own checks

Scripts that Claude wrote while building v0.1 to v0.5. They try the game by touch on a
screen that nobody sees, play colonies with a scripted player, and measure what things
cost. Claude runs them by hand when a change concerns what they look at.

They are no part of the game, and `tools/check.sh` does not run them. The empty file
`.gdignore` hides this folder from Godot, its editor included. So none of these scripts
goes into the Android build, and they need no `.uid` files.

A script that opens `nest_view.tscn` sets `begins_at_once` on it before it enters the tree.
Otherwise it gets the start picture, and writes a colony to `user://`.

What came out of them, for each version and with screenshots, is in `TESTS.md`. Most of the balance
numbers in `DESIGN.md` §15.2 to §15.4 were measured with these, so later
ones can only be compared if they come from here too. When a change to the game breaks one
of the scripts, mend it along with the change. A touch check that breaks off in the middle has
"0 failed" as well, so `touch.sh` says "BROKEN" then, and shows the script error.

Drawing takes nine tenths of the time without a graphics card. So `touch.sh` draws nothing
unless pictures are asked for (`out=<dir>`), or a check looks at them itself. All the checks by
touch together (`touch_all.sh`) take about nine minutes that way, three side by side, and much longer with pictures.

## Setting up

Run these in a folder outside the repository:

    curl -L -o g.zip https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip && unzip g.zip
    export GODOT=$PWD/Godot_v4.8-stable_linux.x86_64

And then from the repository:

    "$GODOT" --headless --path . --import     # once, and again after adding a class
    tools/checks/tests.sh raids alarm
    tools/checks/touch.sh hud

`xvfb-run` has to be there for the touch checks. Everything they write goes to `out/`, which
git ignores. To try another copy of the project, set `PROJECT` to its folder.

## Before a handover

What Claude does before each patch, in this order. It takes about half an hour, and most of it can run side by side.

1. All of `touch_all.sh`, and `warnings.sh sim game tools sim_tests`.
2. `old_colony.sh` with the version on GitHub and the last one that was handed over.
3. `TESTS.md`, `CLAUDE.md`, `NEXT.md` and this page brought up to date, and `tools/set_version.sh` with the next number.
4. On a fresh copy of the repository: `tools/check.sh`, `exported.sh`, and the app itself with `"$GODOT" --headless --path . --export-debug Antdroid x.apk`. For those two the export templates of Godot 4.8 have to be there, and for the app an Android SDK and a debug key.
5. `git fetch origin`, `patches.sh`, and then the file is given to the user in the chat.

## What is there, and what it gave when it was last changed

| Run | What it does | Result |
|---|---|---|
| `exported.sh` | runs what the phone would get: the game as it is exported, with everything missing that the export leaves out. **Run it before every handover** | "ok, it runs with what is in the pack" |
| `tests.sh digging movement` | unit tests by file, side by side (a name also runs the files that begin with it) | all 1,469 pass |
| `one_test.sh raiding many_more_they_come` | single unit tests by a part of their names, side by side | |
| `warnings.sh` (`sim game tools sim_tests`) | every warning of the engine about a script, as the editor would show them | "0 warnings in 269 scripts" |
| `patches.sh <folder> 0.11.8 <last commit>` | the patch files of a handover, each tried on a copy with `git am` and `git am -3` | "0 lines differ" |
| `touch_all.sh` (`out=<dir>`) | every check by touch below, three side by side and `rest` by itself at the end, with one line for each. With `out=` they take their pictures too | "52 of 52 passed" |
| `old_colony.sh <commit>` (`seed=7 minutes=24 second=1`) | lets an older version, from v0.8 on, play a colony and keep it, and the present one go on with it for a quarter of an hour, with a raid of the rivals if there are any. **Run it with the version that is on GitHub before a handover** | "it goes on" |
| `touch.sh touch_nest` | crawling, digging, the stick, by touch, and that the colony is not written down while one steers | 36 checks |
| `touch.sh touch_tuning touch` and `… values` | the sliders, and that each value arrives | 34 and 23 |
| `touch.sh camera fps=60` | the camera follows, and stops at the edges | 8 |
| `touch.sh colony_view` | the Colony view, time, restart, both scenes, all sliders, and that no panel is too wide | 42 |
| `touch.sh hud` | the numbers and the pause | 18 |
| `touch.sh touch_dig case=floor` (`wall`, `slope`, `ceiling`) | digging by thumb every way | "equals a full rebuild: true" |
| `touch.sh touch_through` | a dig stops when it breaks through | 3 |
| `touch.sh start` (`out=<dir>`) | the start pictures one after the other, the way back by the arrow and by the phone, the hidden tools, and that a colony is kept when the app is left | 35 |
| `touch.sh alone` (`out=<dir>`) | a game that begins with a queen alone: the sign for it, flying in, a game that is left in the air, a bird that catches her and the next one who is in the air at once, dirt that lies there until three loads of it close the shaft, planting her bit of fungus, her first worker, and going over to that one and back without a break | 36 |
| `touch.sh garden` (`out=<dir>`) | the garden by thumb: a piece of fungus out of it and back, a leaf laid on it, rubbing that chews it and walking past that does not, strokes that pull out mould and do not dig, three pieces that begin another one, the hands and the buzz | 25 |
| `touch.sh leaf_cutters` (`out=<dir>`) | the game with leaf-cutters: the numbers at the top, the button that goes on as each of the three sizes, as the queen, and back to a worker, a gardener who weeds and feeds a larva, and a leaf that is laid down | 20 |
| `touch.sh end minutes=6` (`out=<dir>`) | a colony without its queen, and what is shown when its last ant is gone | 11 |
| `touch.sh hands` (`out=<dir>`) | the hands that show the strokes: when each comes, that it goes for good, and those for new things: a store, a queen, the moon, mould, a leaf to chew, and climbing a plant | 27 |
| `touch.sh dirt` (`out=<dir>`) | loose dirt that is taken up and put down, a store of the player's, closing a wide tunnel, and a hill of dirt outside | 11 |
| `touch.sh walls` (`out=<dir>`) | walls of earth: a wide tunnel that is made narrower while the button is held and one runs along it, workers that go on, and a place that three loads fill up from wall to wall | 11 |
| `touch.sh rivals` (`out=<dir>`) | a stranger outside: the haze from close by, who is held and rubs the thumb to get loose, biting with the button, the hand that shows how, and the trails of the others | 18 |
| `touch.sh visits` (`out=<dir>`) | in the nest of the rivals: walking in, the view that tips over into it, a larva taken with the button, the app that is left in there and opened again, being held and rubbing oneself loose, coming out with the larva, and one's own nest that looks as before | 19 |
| `touch.sh plugging` (`out=<dir>`) | at the hole of the rivals: filling it with earth while the button is held, workers that dig it open again, a worm that goes to them, and others who settle there when their queen is dead | 14 |
| `touch.sh leading` (`out=<dir>`) | ants that walk behind yours: touching them at home with the button held, the row through the shaft and over the land, into the nest of the rivals, a worker that brings a larva home by itself, and sending them home | 12 |
| `touch.sh raiding` (`out=<dir>`) | how the rivals come to you: the two buttons for that in the Colony panel, their scout on your hill, the ant that comes and tells you, with an arrow and a buzz, how they gather, wait before your hole and go in, larvae that they carry off, the border that the scent button shows, and your patrol, which sees them gather | 29 |
| `touch.sh worms_tunnel` (`out=<dir>`) | closing a tunnel that a worm has dug, with other ants about: the button, a tap that takes one of them along, three minutes in which nobody opens it, its hole outside, and a shaft of your own, which the others do open again | 14 |
| `touch.sh digger` (`out=<dir>`) | a worm that comes through the ground, how its head thrusts and the ground breaks, the dead as food, and the ant that comes to fetch you, with a red arrow and a buzz | 13 |
| `touch.sh brood` (`out=<dir>`) | eggs, larvae and pupae, nurses, and feeding larvae by the button | 3 |
| `touch.sh soldier` (`out=<dir>`) | going on as a soldier by the button beside the lower one, biting the worm, and seeds in the ground | 5 |
| `touch.sh night` (`out=<dir>`) | the sun and the moon among the numbers, the sky over the nest, and the dark outside | 4 |
| `touch.sh thieves` (`out=<dir>`) | thief ants: their gallery, how they carry larvae off, and closing it by the button | 4 |
| `touch.sh kin` (`out=<dir>`) | several nests: a young queen who founds one by herself, golden arrows to it, walking over and living there, news from the other nest, breaking the ground open on foot, three larvae, and one from before v0.14 beyond the edge | 18 |
| `touch.sh flight` (`out=<dir>`) | the young queen by the thumb: the button with the wings, the males, taking off, the wide view, the bird, the golden arrow to where there is room, landing, her wings, breaking the ground, carrying the dirt out, closing the shaft with three loads, eggs, meals, the first worker, and going on as her and back | 29 |
| `touch.sh book` (`out=<dir>`) | the small book: pages that come by themselves, the disc on the pause button, turning, the overview, and what it remembers | 25 |
| `touch.sh rest` (`out=<dir>`) | the button with the moon: round ants in autumn, what is the matter, the notch that points there, resting, waking up when somebody is outside, and spring | 26 |
| `touch.sh coming_out` (`out=<dir>`) | that the roof, stones, twigs, food and the waste heap look as before when your ant goes in and turns round at the entrance: two pictures that must be the same, and the same for the heap in a store after coming in | 7 |
| `touch.sh tip` (`out=<dir>`) | the view that tips over on the way out and in: that nothing jumps, that it can turn round halfway, and that nothing of it is left afterwards | 11 |
| `touch.sh rain` (`out=<dir>`) | clouds, rain and wet ground, rills at a gap in the wall, water in the nest, and all of it standing still in a pause | 10 |
| `touch.sh waste` (`out=<dir>`) | a husk taken up and dropped outside with the button, and workers that bring theirs there | 7 |
| `touch.sh winter` (`out=<dir>`) | frost in the nest, nuts dug out of the snow by strokes, an ant that goes stiff, and carrying it home with the button | 17 |
| `touch.sh year` (`out=<dir>`) | the four seasons: the sign at the top, what the ground looks like in each, and snow that falls and melts | 10 |
| `touch.sh plants` (`out=<dir>`) | a seed that is put down with the button and takes root, seeing through leaves around your ant, going round a stem, and seeds that fall in autumn | 13 |
| `touch.sh trees` (`out=<dir>`) | the oak and the pine: climbing over a root, being stopped by the bark, and a piece of an acorn taken with the button | 8 |
| `touch.sh on_plants` (`out=<dir>`) | your ant up on a sunflower: the view that leans over without a jump, out onto a leaf and round to its lower side, a ripe seed taken with the button and let fall, and down again; letting go from below a leaf and from a ceiling, and a drop of nectar | 28 |
| `touch.sh cutting` (`out=<dir>`) | an arc of the thumb that takes a half-moon out of a leaf, the view that comes closer meanwhile and goes back, a straight drag that still walks, strokes that gnaw through a stem until the sunflower falls over, a thumb that stays out there and goes round the stem, the buzz, the hands that show how, a plant that falls on the worm, and pieces taken up and put down | 37 |
| `touch.sh choose` (`out=<dir>`) | the page of signs where one chooses what is in the game, a colony without some of it, one that is kept and goes on so, the three kinds of ants after it, and a page that remembers what was chosen last | 24 |
| `touch.sh roof` (`out=<dir>`) | needles taken from under the pine and laid on the hill, a hole that a worker covers at night and that your ant pushes through, one that is open in the morning, and three larvae that make a nursery in the warm chamber below | 14 |
| `touch.sh aphids` (`out=<dir>`) | a herd on a sunflower: drinking drop by drop with the button, taking an aphid to a hazel and setting it down there, a ladybird that flies off when your ant gets to it, its larva that the button throws off the plant, eggs that are taken into the nest, and two workers who stay as guards | 31 |
| `touch.sh build` (`out=<dir>`) | what ants build with: a stone laid on the hill, clay from deep ground that is pressed into a wall while the button is held, and resin from the pine for the store | 19 |
| `touch.sh heap` (`out=<dir>`) | crumbs that are laid on the heap, taken from it and dropped, each of its kind, and fresh ones that go bad. Three pieces of meat that make another larder, and an ant that dies on the wall of a shaft and drops off. And a heap under a shaft that is open at the top, which once froze the game | 15 |
| `touch.sh thumb_buttons` (`out=<dir>`) | the alarm button is a thumb's width away from the one below it, on either side, and a thumb that slides up a little raises no alarm | 10 |
| `touch.sh eating` (`out=<dir>`) | an ant that eats at the heap, feeds another, a larva that is fed, a queen who is fed and one who starves, and yours that gets faint | 9 |
| `touch.sh foods` (`out=<dir>`) | the three kinds of food: drinking, biting a piece off an insect, pulling it along with others, one that falls into the nest, and the larder; sweet food that others come for, and a sip for the queen with the button | 21 |
| `touch.sh climb` (`out=<dir>`) | your ant walks over a stone and a twig: it tilts, is slow on the way up and at full speed on top | 4 |
| `touch.sh worm` | the two buttons for the free thumb, larvae, closing a tunnel, a worm that comes and is seen | 23 |
| `touch.sh strokes` | digging by strokes of the thumb, and that steering stays as it was | 12 |
| `R=2376x1080 touch.sh final_pics out=DIR name=x what=nest` (`surface`, `stone`, `dig`) | pictures of a colony that has lived for 36 minutes without worms, or `minute=` | |
| `measure.sh player player=1 dig=20 seed=1 minutes=30 every=10` | a player who scouts, and digs when it is crowded; `dig=0` only scouts, `player=0` leaves the colony alone, `famine=60` stops the food. `alarm=1` lets the player run home from violet strands and raise the alarm there, `own=0` puts it into the hand-made nest instead of one of its own, `small=1` begins with a small one, `alone=1` with a queen in the air, `ants=1` plays harvesters and `ants=2` leaf-cutters, `stands=1` tells who stands still for long although it has something to do (nobody should), `worms=0` keeps worms away, `rivals=1` lets the rivals live there as in the game. With that `warnings=1` sends their scouts and raids one after the other by day and says how many of them the player was told of, and how many seconds ahead. `warnings=2` does so with those that come by themselves | about 32 ants after 30 minutes with `alarm=1`, 41 with `worms=0` |
| `colonies.sh list.txt result.txt` | many of those, four at a time | scouts and digs: about 20, 32 and 36 ants after 20, 30 and 40 minutes, whether it raises the alarm or not; 60 without worms. Left alone three of four die after 12 minutes |
| `measure.sh raid ants=11 soldiers=3 larvae=9 health=130 at=far seeds=10` (`home`, `close`) | single raids on a ready-made colony, with the player far out, at home, or closing the shaft too. `LOG=1` shows one second by second | 2.0, 0.5 and no larvae lost |
| `measure.sh rivals seed=3 minutes=45` | your colony and that of the rivals, both left alone, with every scout and every raid noted. `raiding.from_day=1` or any other number of the tuning file can be changed for it | see `TESTS.md` |
| `measure.sh their_raid yw=12 ys=4 w=6 s=5 n=8` | single raids of so many workers and soldiers of theirs on a nest with so many of yours at home, `n` times | 1.5 larvae lost, and 4.5 of theirs |
| `measure.sh alarm ants=12 run=1` | how fast one tap of alarm rouses the nest, if the player's ant runs down to the brood (`run=0`: it stays) | 84% after 6 seconds, 18% if it stays |
| `measure.sh entrance second=1 trips=1` | what an entrance dug 30 tiles toward a find brings in | 193 crumbs in 10 minutes, and 195 with `second=0` |
| `measure.sh trail`, `measure.sh answer`, `measure.sh bends` | how well trails are followed, and how the colony answers yours | 83% of the ants on a fresh trail of yours get there from upwind (93% before there was wind) |
| `measure.sh tick ants=50 seed=1` | milliseconds per tick of one colony over four minutes, and at worst. The numbers in `TESTS.md` since 0.11.1 come from this one | 2.3 to 2.6 ms, and 21 to 25 at worst |
| `measure.sh cost ants=80` (`season=3`) | milliseconds per tick, also while somebody digs, or in winter | about 1 ms, and 15 to 25 at most while digging |
| `measure.sh bird turns=14 late=6 passes=200` | how often the bird catches a young queen who turns aside when it is so close, so many ticks late (`turns=0`: never) | 7% if she turns aside in time, and about half if she never does |
| `measure.sh landing late=1 wet=1 runs=0` | 300 landings of a young queen with strangers after her, `late` seconds before each press of the button | nobody dies with a second or two for each press, and she is bitten more on poor ground than on rich |
| `measure.sh founder seed=3 eggs=10 after=10` | the founding of a second nest on your land by a player who does it well, and how both live on | the first worker after a little more than two minutes, and eight or nine in the end. `measure.sh player … founds=10` plays on in it, and `founds=-1` in one that she has founded alone |
| `measure.sh nests seed=3 found=15 foot=5 until=40` (`rivals=1`, `ants=2`, `worm=0`) | a colony that nobody steers, with a nest more at each of these minutes, by a young queen (`found`) or on foot with three larvae (`foot`): ants in each of them, what has gone over, and milliseconds a step | see `TESTS.md` |
| `measure.sh anything seed=1 minutes=20` (`ants=2`) | a player who does anything at all; looks for errors, stuck ants and gardens that fall apart | nothing wrong |
| `measure.sh anything_nests seed=1 minutes=8` (`ants=2`, `alone=1`, `rivals=0`, `log=1`) | the same in a family with several nests: it founds them, walks from one to the other and into that of the rivals, flies queens, lets worms, raids and rain come, loses ants, queens and whole nests, and is kept and taken up again, which has to change nothing. It has found most of the faults of v0.14 | nothing wrong |
| `touch.sh stone_pics out=DIR name=x at=all` (`stone`, `twig`, `small`) | pictures of the surface with its stones and twigs | |
| `touch.sh draw_calls minute=12` | how much is drawn per frame in each view | 60 to 140 draw calls with 28 ants |
| `break.sh name sim/alarm.gd alarm < change` | breaks one rule on purpose, to see whether a test notices | |

New sliders have to be added to the `users` table in `touch/touch_tuning.gd`, and some
scripts use places in the present hand-made nest. Those that set `begins_at_once` play in it,
and the others (`start`, `end`, `hands`) in a nest of its own, as the game does.

A script that moves the player's ant with `Movement.follow` and then ticks the World with
an empty `TickInput` has to keep `ant.facing_gap_time` itself, or the ant gets stuck at the
first gap (see `_run` in `measure/raid.gd`).
