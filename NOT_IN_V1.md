# The Hive — Not In v1

This is a **deferral** list, not a rejection list. Everything here was
considered and wanted. It is out of v1 so that v1 exists.

Check this before adding anything. If a request would build something on this
list, say so instead of building it.

---

## World and structure

1. **No continuous zoom between nest and surface.** Discrete transition by
   walking into an entrance. Decided on 26 December 2026: it stays that, but the view tips
   over from one to the other instead of going dark (`DESIGN.md` §15.9).
2. **No day/night cycle, weather, or seasons.** Wind is the exception: decided on
   24 December 2026, it comes in v0.5 and carries the smell of food. And since
   25 December 2026 there is day and night (`DESIGN.md` §10.4). Decided on 26 December
   2026: rain and seasons come in v0.10 (`DESIGN.md` §15.9).
3. **No rival ant colonies.** Decided on 26 December 2026: one comes in v0.11
   (`DESIGN.md` §15.10).
4. **No permanent surface map change** — worn paths, cleared obstacles. Decided on
   26 December 2026: in v0.10 seeds sprout, ants clear their paths, rain shapes the
   ground, things grow over and rot, and worms leave holes (`DESIGN.md` §15.9). Worn
   paths stay out.
5. **No roots, clay layers, or buried food** in the dirt. Soil, rock and air
   pockets only. Decided on 25 December 2026: there are seeds to dig up now
   (`DESIGN.md` §4.7). Decided on 26 December 2026: the lowest third of the ground is
   clay (§4.9). Roots are only to be seen outside (§10.9).
6. **No hard bedrock layer.** Depth-scaled dig time instead.

## Colony

7. **No satellite colonies or alates.** The v2 headline feature.
   Decided on 25 December 2026: a strong colony raises young queens now, and one of
   them founds a second nest (`DESIGN.md` §8.7).
   Decided on 27 December 2026: the player flies her, and founds it.
   Decided on 31 December 2026: she founds on the player's own land, and a colony has as
   many nests there as fit, which workers can begin on foot as well (`DESIGN.md` §8.12).
8. **No egg or pupa stages.** Larva to adult only.
    Decided on 25 December 2026: both are in now (`DESIGN.md` §8.2).
9. **No larval caste choice.** Caste is assigned at birth from the ratio.
10. **No death by old age.**
    Decided on 25 December 2026: ants grow old now (`DESIGN.md` §7.7).
11. **No nurse ants physically feeding larvae.** Larvae draw from the pool.
    Decided on 25 December 2026: nurses feed them now (`DESIGN.md` §8.2).
12. **No resource other than food.** No building material, no water.
    Decided on 25 December 2026: there are three kinds of food now, seeds, sweet drops and
    insects (`DESIGN.md` §8.8). Building material and water stay out. Decided on 26 December
    2026: in v0.10 ants lay small stones on their hill, bring in resin, and coat walls with
    clay (`DESIGN.md` §4.9). None of it is counted.
13. **No hard population cap.** The ceiling emerges from food and map size.

## Player and control

14. **No soldier possession.** Workers only.
    Decided on 25 December 2026: your ant can be a soldier (`DESIGN.md` §7.4).
15. **No voluntary ant switching.** Auto-swap on death only. The one exception is
    from a worker to a soldier beside it and back (#14).
16. **No follower squad.** Decided on 28 December 2026: with the rival colony in
    v0.11 you fetch ants at home, and they walk behind you
17. **No designation-based digging.** The other v2 headline feature.
18. **No fast-forward in the shipped build.** Pause only; 0.25x and 4x stay in
    the debug build.

## Enemies

19. **No second enemy type.** One worm.
    Decided on 25 December 2026: there are thief ants too (`DESIGN.md` §9.1).
20. **No enemy tunnelling.** Worms use existing tunnels and entrances. Asked for
    again on 24 December 2026, and left for v2 (`DESIGN.md` §17).
    Decided on 25 December 2026: big worms dig now, and any of them digs through a tunnel
    that you have closed (`DESIGN.md` §9).
21. **No environmental or spontaneous tunnel collapse.** Player-triggered only.

## Presentation

22. **No audio of any kind.**
23. **No walk-cycle animation until v0.5.** Rigid sprites rotated to surface
    normals. Decided on 24 December 2026: in v0.5 the legs really step, and
    digging looks more realistic (`DESIGN.md` §11.3).
24. **No commissioned or final art.** Coloured shapes.
25. **No text anywhere.** Numbers only. The game's name on the splash screen is the
    one exception, decided on 25 December 2026. Since 27 December 2026 there is
    another: a word below each sign on the page where one chooses what is in a game
    (`DESIGN.md` §15.9), so that a friend knows what it is. And a third was decided on
    the same day, after playing: a small book in the pause, with one or two short
    sentences on each page (`DESIGN.md` §11.5). Since 31 December 2026 there is a word
    below each of the three pictures of ants, and below the ways to begin
    (`DESIGN.md` §15.12).
26. **No minimap.**
27. **No messenger ants.** Entrance glow is the only off-screen signal.
    Decided on 25 December 2026: an ant comes to fetch you when there is alarm at home
    (`DESIGN.md` §7.6).

## Systems

28. **No pheromone type beyond FORAGE and ALARM.** The scent of the worm is the
    exception: decided on 25 December 2026, it stays on the ground for about a
    minute where the worm has been.
29. **No spoil as a player-facing economy.** Workers haul it in the background.
    Decided on 25 December 2026: loose dirt blocks the way, and the player can carry
    it and close wide tunnels with it (`DESIGN.md` §4.3, §4.6). It is still counted
    nowhere.
30. **No A\* pathfinding.** Gradient following plus the nest-distance field.
31. **No per-ant inspector UI, visible names, or stats screen.** The data
    exists; the interface does not.
32. **No corpses as food.**
    Decided on 25 December 2026: dead ants and worms are food now (`DESIGN.md` §7.5).

## Meta

33. **No meta-progression, achievements, or run history.**
34. **No difficulty settings.** One curve, adjustable in `data/tuning.json`. Two
    ways to begin come in v0.6, a nest with three chambers and one with a single
    chamber. They can become levels of difficulty in v2. Decided on 26 December 2026:
    a third way comes in v0.10, where you choose what is in the game (`DESIGN.md` §15.9).
35. **No tutorial, and no menus beyond start and quit.** Decided on 25 December
    2026: in v0.6 small hands show what the thumb does, each until it has been
    done once.
36. **No Play Store release.** Sideloaded APK only.
37. **No multiplayer.** Asked for on 28 December 2026 as something for the
    future. What it takes is in `DESIGN.md` §17

---

## Held for v2

In rough priority order, if v0.6 turns out to be worth continuing. Much of it was taken
off this list on 25 December 2026 and built (`DESIGN.md` §15.7). What is left:

1. Audio
2. Levels of difficulty
3. Designation-based digging, as far as it goes beyond workers that finish the tunnel
   you have begun (`DESIGN.md` §4.4)
4. Food that is brought in in three ways, each with a food of its own: from mouth
   to mouth, dropped near the entrance for others to carry on, and all the way
   (`DESIGN.md` §17)
