# What comes next

Written on 28 December 2026, after version 0.11.5, because the work went on in a new chat, and brought up to date with every version since. This is for 0.14.3, of 1 January 2027. Whoever finishes something here takes it out, and adds what is new.

What is built is in `CLAUDE.md` (the list of items), why it is so in `DESIGN.md`, and what has been tested in `TESTS.md`. This page only says what is left.

## How a new chat begins

1. **You** apply the patch of 0.14.3 and push it. A new chat starts from what is on GitHub, and Claude never pushes. As long as `master` lacks it the new chat knows nothing of what is in it.
2. Then paste this into the new chat:

   > Read CLAUDE.md, NEXT.md and DESIGN.md. Then tell me in a few words where we are, and ask me about the next thing in NEXT.md before you build it.

3. **Claude** sets Godot up as `tools/checks/README.md` says under "Setting up", and runs `tools/check.sh` once before changing anything. With four cores that takes four to seven minutes. What to do before a patch is given to you is in the same file, under "Before a handover".

## What is left, in this order

1. **Play 0.14.3** (you). What Claude would like to know:
   - Is it one game now, from the queen's flight until she has a colony? Is there anything at which it still feels like two?
   - Do you lead the queen about once she has workers, and is there a reason to?
   - Do you want a second nest, and does it help you? Or does it only take ants from the first?
   - Is the way between two nests too long on foot?
   - Does the water look like water now?
   - What does "ms a tick" say in the Colony panel, with the faster app that `tools/apk.sh` builds, and once with High Performance switched on in the phone's battery settings?
   - Is the garden fun, and do you see mould in time? That was open after 0.13.1 as well.
2. **The same game with its simulation in C++,** as a second app beside this one: "do 6 as the seperate version of the game", "Written by hand" (31 December 2026). Claude reckons with 15 hours or more. What was measured for it is in `DESIGN.md` §15.14.
3. **Your friend plays it** (v0.6, item 8).
4. **v0.12, a new look: later.** You wrote "later" on 27 December. It is to be asked about again in plain words before anybody begins with it (`DESIGN.md` §15.11).
5. **Several rival colonies on one land:** "later, if possible" (31 December). Each costs the phone about as much as another nest of your own.
6. **Some day:** multiplayer and 3D (`DESIGN.md` §17), and what joins two nests to a supercolony.

## What Claude decided alone

You said: "You can still ask me about previous assumptions as well." None of these has been talked about yet. Say if one of them is wrong.

**About the queen (0.14.1)**

- She is the last in the round of the small button: worker, soldier, gardener, queen. From her it leads back to the ant that you were before.
- She goes half as fast as a worker, does not leave the nest, carries nothing and does not dig once she has workers. Each piece that she has eaten is good for one egg.
- Three loads of earth close her shaft, right above her chamber, or three tiles of loose dirt anywhere on the way in (0.14.3). Her own body is good for 40 meals, and the next egg is ripe after seven seconds.
- She is slender at first, and fills out within five minutes once workers feed her.
- Her nest needs 26 tiles to the next hole of your colony and 28 to one of the rivals. A golden arrow points to the nearest place with room, and over such a place she has a golden edge.
- If nobody flies a young queen, there is a nest with four workers somewhere on your land three minutes later. There is one young queen at a time in each nest.

**About several nests (0.14.1)**

- Three larvae make a nest of a hole that you have dug on foot. With one or two others move in after two minutes. If there is none in it, and you are not there, it falls in after one.
- Whoever walks into a nest lives there from then on, you too. The numbers at the top are those of that nest.
- Workers go where there is more room, but a small nest gets more than its share. Brood goes where there are workers for it, and food to where there is less for each ant. At most one ant in ten is on the way.
- Nobody goes over during alarm, in the rain, at night or in winter.
- The worm goes to the nest that it smells most, the rivals' too. The rivals and your patrol keep to the nest that is nearest to them.
- A nest that you cannot see takes half as many steps, each twice as long.
- A hand shows from 25 ants on that you could dig another hole.
- When all nests have died out the picture at the end is about the one that had been there for the longest.
- A colony from before 0.14 keeps its second nest beyond the edge, and new ones are founded on its own land.

**About what falls (0.14.1)**

- Ants that die on a wall, crumbs, meat and husks fall to a floor. Small pieces of ground that hang free come down as loose dirt. One of more than a square tile stays as a pillar.

**About holes, dirt and who you are (0.14.1)**

- A hole that somebody digs up from a place without a way to the rest of the nest falls in as soon as nobody is in it.
- In winter loose dirt is carried away only where it lies between the ants and their food, the brood or the queen. It is pressed into the walls then, and nobody goes out with it.
- When the nursery is filled up with earth the brood goes to the chamber with the most room for it.
- If your ant dies and nobody is left in that nest, you go on as somebody in another one, and if there is no other ant at all as the queen.

**About the garden and the ants (0.13.1)**

- A colony that does both begins with five tufts, leaf-cutters with nine. A piece of leaf becomes two pieces of fungus, and nothing grows without leaves.
- In the default game nobody brings leaves by themselves, or hardly ever: it is up to you to begin. Leaf-cutters go by themselves, up to fourteen at a time.
- When a garden is nearly full the workers begin another one in the next chamber.
- They leave a weak plant alone, so nobody eats the land bare.
- Two in five of the leaf-cutters' workers are tiny gardeners. They stay at home unless you steer one.
- Leaf-cutters begin with as many workers and soldiers as the others, and with four tiny ones besides.
- Your followers do not take anything out of a garden of the rivals. Only you do.
- A queen alone brings a bit of fungus along in the default game, too. Whatever kills her, the next one flies over another land.
- There is a word below each picture of ants and below the ways to begin.
- Soldiers help when there are fewer workers than soldiers, and there is never more than one soldier for two workers.
- While there is alarm nobody eats, as before, but for those who would starve before long.
- Each further wall of clay holds a worm up half as long as the one before. Until now each took it up to 15 seconds, however many there were.
- Loose dirt on the floor of the nursery and in a garden is carried away before any other.

**About the tunnels of worms (0.11.7)**

- A tunnel counts as the worm's if a worm has dug more than half of the way across, or if it leads to nothing but holes of worms. Where it runs along inside your own shaft it is yours, and is opened again.
- They also open it if an ant is shut in behind it.
- It can be closed right below its hole. An entrance of your own cannot, as before.
- In a tunnel holding the button closes that, and a tap takes an ant along that stands beside yours.
- A hole above a shaft that three loads of earth have closed falls in as well, whoever has dug it.

**About the patrol and the arrow (0.11.6)**

- The oldest worker with nothing to do goes. The next one sets out 40 seconds later, the other way round. On her way home she takes food along that she comes across.
- They begin on the second day, when the scouts of the rivals do. A soldier goes instead of a worker if there are fewer than six workers for each of them, or nothing in the stores.
- They keep clear of strangers and do not fight. Their scout does not count them.
- They go on while there is alarm at home, but not in the rain, at night or in winter.
- The red arrow has three points like the one for a raid, and stands for any alarm at home, also one that you have raised yourself.

**About the rivals (0.11.4 and 0.11.5)**

- Ants with full jaws run from a fight. You can take food out of their stores too, not only larvae.
- Your followers go home when all of you are back from the others, or when you hold the button where there is nothing else to do.
- From three strangers on a nest raises the alarm. A single thief is only chased.
- It takes the rivals about 40 seconds to dig their hole open again.
- The scout comes once a day, from the second day on, and gives up when she has been chased three times or bitten. For each ant that she meets on your hill she reckons with five.
- Raiders only bite whoever attacks them, and go home when three of ten have fallen. A bitten queen gets over it in two minutes.
- The border goes back to the middle in about seven minutes if nobody does anything about it.
- Others who settle after their queen has died begin with four workers.

**Older ones**

- A larva with too little meat for a queen becomes a larger ordinary ant. Thin ants still eat in winter, larvae do not grow then, and ants age three times slower (0.11.2).
- Night lasts 3 of 10 minutes, ants live for 40 to 70 minutes, and a year has four days.

## Questions that are still open

- Should a young queen starve with time alone, before she has any workers? Now only eggs and meals cost her anything. You noticed it on 1 January 2027. Real ones [lose about half their weight while they are shut in, and only about half of that goes into their brood](https://pmc.ncbi.nlm.nih.gov/articles/PMC355912).
- Should `tools/check.sh` also fail when the engine has a warning about a script? Now only `tools/checks/warnings.sh` looks for them, before each patch.
