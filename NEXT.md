# What comes next

Written on 28 December 2026, after version 0.11.5, because the work went on in a new chat, and brought up to date with every version since. This is for 0.13.1, of 31 December 2026. Whoever finishes something here takes it out, and adds what is new.

What is built is in `CLAUDE.md` (the list of items), why it is so in `DESIGN.md`, and what has been tested in `TESTS.md`. This page only says what is left.

## How a new chat begins

1. **You** apply the patches of 0.11.6, 0.11.7 and 0.13.1 and push them. A new chat starts from what is on GitHub, and Claude never pushes. As long as `master` lacks them the new chat knows nothing of what is in it.
2. Then paste this into the new chat:

   > Read CLAUDE.md, NEXT.md and DESIGN.md. Then tell me in a few words where we are, and ask me about the next thing in NEXT.md before you build it.

3. **Claude** sets Godot up as `tools/checks/README.md` says under "Setting up", and runs all unit tests once before changing anything. `tools/check.sh` does that one after another and takes a quarter of an hour. What to do before a patch is given to you is in the same file, under "Before a handover".

## What is left, in this order

1. **Play 0.13.1** (you). What Claude would like to know:
   - Is the garden fun, or only one more thing to look after?
   - Is mould a danger that you notice in time?
   - Do the leaf-cutters feel like other ants, or like the same in brown? And are they too easy? In the tests they had 39 ants after 40 minutes, and the others about 25.
   - Is the beginning as a queen alone too hard, too easy or too long?
   - Can you close every tunnel that a worm has dug, where you want to (0.11.7)?
   - What do "ms a tick" and "fps" say in the Colony panel with two large colonies?
2. **v0.12, a new look: later.** You wrote "later" on 27 December. It is to be asked about again in plain words before anybody begins with it (`DESIGN.md` §15.11).
3. **Your friend plays it** (v0.6, item 8).
4. **Several rival colonies on one land:** "later, if possible" (31 December). What that would cost the phone has to be measured first: two colonies take twice as long as one.
5. **Some day:** multiplayer and 3D (`DESIGN.md` §17), and what joins two nests to a supercolony.

## What Claude decided alone

You said: "You can still ask me about previous assumptions as well." None of these has been talked about yet. Say if one of them is wrong.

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

- Should `tools/check.sh` run its tests side by side? It takes a quarter of an hour now, and would take about four minutes. And should it fail when the engine has a warning about a script? Now only `tools/checks/warnings.sh` looks for them, before each patch.
