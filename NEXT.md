# What comes next

Written on 28 December 2026, after version 0.11.5, because the work goes on in a new chat. Whoever finishes something here takes it out, and adds what is new.

What is built is in `CLAUDE.md` (the list of items), why it is so in `DESIGN.md`, and what has been tested in `TESTS.md`. This page only says what is left.

## How a new chat begins

1. **You** apply the patch of 0.11.5 and push it. A new chat starts from what is on GitHub, and Claude never pushes. As long as `master` lacks the patch the new chat knows nothing of what is in it.
2. Then paste this into the new chat:

   > Read CLAUDE.md, NEXT.md and DESIGN.md. Then tell me in a few words where we are, and ask me about the next thing in NEXT.md before you build it.

3. **Claude** sets Godot up as `tools/checks/README.md` says under "Setting up", and runs `tools/check.sh` once before changing anything. What to do before a patch is given to you is in the same file, under "Before a handover".

## What is left, in this order

1. **Play 0.11.5** (you). It has everything about the rivals in it: v0.11, items 13 to 16. In the Colony panel **Scout** and **Raid** send them at once, so you need not wait for them. What Claude would like to know:
   - Does it get more interesting with a neighbour, or is it only one more thing to look after?
   - Do you notice their scout and the ant that comes to tell you, and is there enough time then?
   - What do "ms a tick" and "fps" say in the Colony panel, with two large colonies?
2. **What comes out of playing.** So far that has always been the next thing to do: faults first, then what feels wrong.
3. **v0.12, a new look: later.** You wrote "later" on 27 December. It is to be asked about again in plain words before anybody begins with it (`DESIGN.md` §15.11).
4. **v0.13, a fungus, and a choice of ants at the beginning.** Workers cut leaves for a garden below, as leaf-cutting ants do. Decided so far: "Species selection and both together as separate gameplay modes for now". Its details have not been asked about yet.
5. **Your friend plays it** (v0.6, item 8).
6. **Some day:** multiplayer and 3D (`DESIGN.md` §17), and what joins two nests to a supercolony.

## What Claude decided alone

You said: "You can still ask me about previous assumptions as well." None of these has been talked about yet. Say if one of them is wrong.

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
- Should `tools/check.sh` fail when the engine has a warning about a script? Now only `tools/checks/warnings.sh` looks for them, before each patch.
