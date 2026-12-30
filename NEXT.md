# What comes next

Written on 28 December 2026, after version 0.11.5, because the work went on in a new chat, and brought up to date with every version since. This is for 0.11.7, of 30 December 2026. Whoever finishes something here takes it out, and adds what is new.

What is built is in `CLAUDE.md` (the list of items), why it is so in `DESIGN.md`, and what has been tested in `TESTS.md`. This page only says what is left.

## How a new chat begins

1. **You** apply the patches of 0.11.6 and 0.11.7 and push them. A new chat starts from what is on GitHub, and Claude never pushes. As long as `master` lacks them the new chat knows nothing of what is in it.
2. Then paste this into the new chat:

   > Read CLAUDE.md, NEXT.md and DESIGN.md. Then tell me in a few words where we are, and ask me about the next thing in NEXT.md before you build it.

3. **Claude** sets Godot up as `tools/checks/README.md` says under "Setting up", and runs all unit tests once before changing anything. `tools/check.sh` does that one after another and takes a quarter of an hour. What to do before a patch is given to you is in the same file, under "Before a handover".

## What is left, in this order

1. **Play 0.11.7** (you). What Claude would like to know:
   - Do you notice the arrow and the buzz, and do you get home in time now?
   - Is a raid still exciting if you know of it a minute ahead?
   - Can you close every tunnel that a worm has dug, where you want to?
   - What do "ms a tick" and "fps" say in the Colony panel with two large colonies?
2. **v0.13, a fungus, and a choice of ants at the beginning.** You chose it on 29 December as the next big thing. Workers cut leaves for a garden below, as leaf-cutting ants do. Decided so far: "Species selection and both together as separate gameplay modes for now". Its details are to be asked about before anything is built: who cuts the leaves, what can go wrong with the garden, what you do in it yourself, and what "both together" means.
3. **v0.12, a new look: later.** You wrote "later" on 27 December. It is to be asked about again in plain words before anybody begins with it (`DESIGN.md` §15.11).
4. **Your friend plays it** (v0.6, item 8).
5. **Some day:** multiplayer and 3D (`DESIGN.md` §17), and what joins two nests to a supercolony.

## What Claude decided alone

You said: "You can still ask me about previous assumptions as well." None of these has been talked about yet. Say if one of them is wrong.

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

- Should there be a fourth way to begin: alone, with nothing but a queen?
- **Too many soldiers.** After some alarms up to half of the new ants become soldiers. Soldiers rarely die and workers often do, so a colony can end up with 15 soldiers and three workers, and starve. In one of eight nests a colony died of that in 0.11.5. In real *Pheidole* ants [grown soldiers keep larvae from becoming soldiers](https://scholars.duke.edu/individual/pub901318) when there are many of them. Claude would do the same: the more soldiers there are, the fewer are born, and never more than one to two workers.
- Should `tools/check.sh` run its tests side by side? It takes a quarter of an hour now, and would take about four minutes. And should it fail when the engine has a warning about a script? Now only `tools/checks/warnings.sh` looks for them, before each patch.
