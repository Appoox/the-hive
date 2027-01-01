# The Hive — what has been tested, and how it came out

Asked for on 28 December 2026: "You ran a lot of tests this chat, maybe keep a record of it like a doc or something in the repo with the details and screenshots?"

This is the record of the tests that Claude has run from v0.5 (24 December 2026) to 0.14.4 (1 January 2027). New ones are added with every patch (see [Keeping this up to date](#keeping-this-up-to-date)). How to run them is in `README.md` and in `tools/checks/README.md`.

**Where they ran:** on a computer in the cloud, without a phone and without a graphics card. So nothing here says how the game feels in the hand. Only playing shows that, and playing has found many of the faults below.

- [In short](#in-short)
- [What nobody has tested yet](#what-nobody-has-tested-yet)
- [What the tests have found](#what-the-tests-have-found)
- [Every screen, by touch](#every-screen-by-touch), with screenshots
- [The rules](#the-rules)
- [Whole colonies](#whole-colonies)
- [Single dangers](#single-dangers)
- [How long a step takes](#how-long-a-step-takes)
- [Colonies from older versions](#colonies-from-older-versions)
- [The app](#the-app)
- [Version by version](#version-by-version)
- [Keeping this up to date](#keeping-this-up-to-date)

## In short

| What | How much | Last result |
|---|---|---|
| **The rules** of the colony | 1,469 unit tests in 84 files, which look at 103,041 things | All pass |
| **Every screen,** by touch | 52 checks, which look at 903 things | All pass |
| **Whole colonies,** played without a screen | About 1,490 different games since v0.5, 940 hours of colony life | In the last 32 games no colony died within 40 minutes. With a player there were 23 and 27 ants after 20 and 40 minutes, beside a rival colony that raids, and with leaf-cutters 32 and 36. Each further nest brings more |
| **One step** of the simulation (there are 20 in a second) | Timed over some minutes | With 50 ants 1.8 ms on average and 20 ms at worst. 0.13.1 took 2.3 ms on the same computer. Five nests and the rivals take 4 to 6.4 ms together |
| **Colonies that older versions have kept** | 13, one each from 0.10.6 to 0.10.10, 0.10.12, 0.10.13, 0.11.1, 0.11.3 to 0.11.5, 0.11.7 and 0.13.1 | All go on without an error |
| **The app** as the phone gets it | Packed and started. The Android app is built, 49 MB | Starts without an error |
| **Warnings** of the engine | All 272 scripts | None |

## What nobody has tested yet

- **Speed of this version on a real phone.** The Colony panel shows "ms a tick" and "fps". In your pictures of 0.13.1 it says 3 to 17 ms for a step, with one nest of yours and that of the rivals. What it says in 0.14.1, with several nests, and with the app that `tools/apk.sh` builds, is not known yet.
- **Hours on end on a phone:** whether it gets warm, and how long the battery lasts.
- **The buzz** while a plant is cut, and when an ant drums because there is danger. The tests only see that the app asks the phone for it.
- **Phones with another shape of screen.** All checks run at the shape of the OnePlus 12.
- **Colonies older than 100 minutes.** The longest games since v0.5 were that long.
- **A player who uses everything.** The scripted player scouts, digs, eats, cuts leaves and raises the alarm. It does not found stores or gardens, pull out mould, raise queens, look after aphids, steal larvae or sleep through the winter. The one whose thumb moves by chance does anything, but none of it on purpose.
- **Whether one wants a second nest,** and whether one leads the queen about once she has workers. The tests only say that both work.
- **Whether the garden is fun,** and whether leaf-cutters feel like other ants. The tests only say that a colony can live on it.

## What the tests have found

"You" is the person who designs and plays the game. The version is the one that had the fault. Where it says "not handed over" the fault was gone before anybody got to play it.

### It would have stopped the game

| Version | What was wrong | How it came out | Now |
|---|---|---|---|
| 0.10.1 to 0.10.5 | The app would not have started on a phone. The picture of all food lay in a folder that the export leaves out, and in the editor all was well | A look into the finished app | Before every handover `exported.sh` runs what the phone gets, and `tools/check.sh` looks for files like that |
| 0.11.1 | The game froze when a store lay below a shaft that is open at the top. The heap looked for the ceiling for ever | The check of the flight hung | Check `heap` |
| 0.11.1 | The game froze when one carried a crumb to the very rim of an entrance | The check of the hands hung | Mended in 0.11.2, with a unit test |
| 0.11.5, not handed over | Every step took six seconds as soon as the scout of the rivals was in your nest: she was led along the walls of her own | A unit test that never came to an end | She goes by the walls of the nest that she is in |
| 0.13.1, not handed over | On the new start pictures the phone's own way back led nowhere and only wrote errors | The check of the start | It waits until the app has been told, and the check goes that way too |
| 0.10.10 to 0.11.7 | An error when an ant looked for the way to one with a drink whose ground had been dug away in the same moment | Once in 24 games of 40 minutes with two colonies | She looks again a moment later |
| 0.13.1, not handed over | An error when a worker had cut a leaf off right at its stalk and fell down with it | Twice in the same 24 games | She falls, and goes home with it |
| up to 0.10.5 | An error when an ant wanted to step across to a wall that had just been dug away | Once in 24 games of 80 minutes | The ant waits until it knows a new way |
| 0.11.5 to 0.13.1 | In 5 of 18 raids **you became one of the rivals' ants.** Their first worker counted as the one who is steered over there, and when she came into your nest you went on as her. After she had left you were nobody until the next worker was born, which took 52 seconds on average | A player who does anything at all, in a family of several nests. Then 18 raids in 0.13.1 | Nobody over there counts as steered. And as long as anybody of your colony lives you are somebody, in colonies from older versions too |
| 0.11.4 to 0.13.1 | When a wide shaft was filled up, the earth could reach right to the top. Then there was ground in the middle of the hole, no way led to it any more, and every ant that looked for one stood still with an error | The same player | The hole goes on beside that, or it has fallen in if nothing of it is left |
| 0.14.1, not handed over | An error when a worm died in a nest that a young queen had only just begun when it came | The same player | The chronicle counts it from its end |
| 0.14.1, not handed over | Errors in every step of a nest without a queen: she counted as being far beyond the edge of the map | Games with one nest and with two, compared | Where there is no queen, the foot of the shaft stands in for her |

### Ants that starved or stood still

| Version | What was wrong | How it came out | Now |
|---|---|---|---|
| 0.6 | The worm stood still in front of a closed tunnel | You, while playing. Measured after that: in 6 of 48 raids, for up to 104 seconds | In 76 more raids never for longer than about a second |
| 0.8 | Loose dirt cut workers off from the food, and they waited there for ever | You: "the other worker ants are not moving the loose dirt" | Whoever is cut off clears the way first, however hungry it is |
| 0.8 | An ant whose larva starved in its jaws never did anything again | An error while a second nest was played | It lets go, and goes on with its life |
| 0.9, not handed over | An insect that was dropped into the nest got stuck in the wall of the shaft | A film strip of a falling insect | It tumbles down to a floor |
| 0.9, not handed over | With a small drag of the thumb nothing heavy moved | One of six scripted players pulled for nine minutes | Your ant always pulls with all it has |
| 0.10.6, not handed over | An ant that walked straight at the stem of a plant got stuck | The check of the plants | It goes round, and since 0.10.9 it climbs up |
| 0.10.5 to 0.10.11 | After a winter 43 ants starved beside 131 seeds. A worker had closed the shaft between the brood and the store | One of eight long games | No shaft is closed that would cut a store off |
| 0.10.5 to 0.10.12 | The queen starved beside a full store, because her nurse was stiff with cold and gave up on the way | In 146 long games 11 queens had died, most of them right after a winter | An ant's patience runs as slowly as it does |
| 0.10.5 to 0.10.12 | Up to ten workers starved, each with a larva in its jaws, because there was a hole in the nursery or water | The measuring tool warns when ants go hungry beside a full store | The brood lies beside such a hole, or in another chamber |
| up to 0.10.13 | All workers waited with a larva in their jaws, because the way to the new nursery was still full of earth. And two more old faults of this kind | Games in nests that the young queen had founded | Nobody waits for a way that is blocked |
| up to 0.11.1 | In 13 of 40 new nests the empty chamber could not become a store | 40 nests, looked through one by one | It can in all 40 |
| 0.11.4, not handed over | When a colony was taken up again the rivals' ants knew no way in their nest any more, and stood still | The check of the start | Their ways are worked out anew too, and a unit test compares where everybody is |
| 0.11.4, not handed over | An ant could be walled in: the last earth closed the way before everybody was out | A unit test | A gap along the far wall stays open until nobody is behind it |
| up to 0.11.5 | The ant that comes to fetch you fell into the next hole that lay in its way, a second entrance or one that a worm had dug, stayed at home and forgot you. Nobody else came for 45 seconds | The check of the digging worm, which failed as soon as it took pictures | On the way to you it minds no hole, and a unit test has one in the way |
| 0.11.5, not handed over | The ant that was to tell you of a stranger on your hill ran from that stranger, forgot about you, and never came | The check of the raids | One that fetches you minds nobody on the way |
| 0.11.2, not handed over | Ants that were cut off from their store began a new, empty one, and nobody cleared the way any more | Two older unit tests | They only begin one when all stores are under water |
| 0.10.5 to 0.11.6 | When the hole of a worm fell in after some rains, the earth could fill your own shaft as well. In three of 16 nests nobody got in or out any more, for six minutes in two that were followed, until the next worm dug a way | Drawings of nests in which a worm's tunnel could not be closed, and then 16 nests in which its hole falls in | The earth fills only the worm's own tunnel, and only as far down as every other entrance stays open |
| 0.11.4 to 0.11.6 | Ants went on going in by the hole above a shaft that had been filled up with three loads of earth, and stood in it for up to four minutes | Four nests in which ants had used that hole before | Such a hole falls in as soon as everybody is out |
| 0.11.7, not handed over | One ant with a larva that was just coming home by the hole of the worm was enough for the workers to open its tunnel again. Right after a raid that was so in five of seven nests | Colonies that 0.11.5 had kept | She goes out again with the larva, and home by another entrance |
| 0.8 to 0.11.7 | Somebody had dug at the foot of the shaft, and there was more loose dirt in it than all who were shut in could take into their jaws. So thirteen workers stood there with a load each, and the colony starved beside a full store | One of twelve long games. The measuring tool warns when ants go hungry beside a full store | Whoever finds no way out presses her load into the walls after three seconds, and goes on clearing |
| up to 0.11.7 | The way to the last bits of loose dirt ended on the wall across from them, a hair's breadth too far away. Two workers reached for them for ever, and would have starved there | A player who does anything at all, and a look at who had not moved for two minutes | She reaches a little further, and gives up after four tries |
| 0.5 to 0.11.7 | Whoever came home with a load of dirt, because of a worm, strangers or rain, kept it in her jaws for good. With full jaws nobody can eat | One of sixteen long games: five ants starved beside a full store. Two of them had stood there with dirt in their jaws | She goes out with it again |
| 0.10.8 to 0.11.7 | A worm that dug its way down along a coated shaft was held up at every step, once for over two minutes. All that time there was alarm, and nobody eats then | The same game, followed second by second. In a unit test it stood in front of clay for 119 seconds | Each further wall takes it half as long: 10 seconds in that test. And whoever would starve eats in spite of the alarm |
| 0.7 to 0.11.7 | Loose dirt lay on the floor of the nursery for many minutes, because there was so much of it elsewhere. Nurses stood in front of it, one for three minutes, and the larva behind it went hungry | A look at who stands still for long, in eight games | It is carried away first, and nobody stands in front of it for longer than two seconds |
| 0.8 to 0.11.7 | Nobody got to a larva that hung just beyond the edge of a hole in the nursery's floor | The same look | It has a way of its own |
| 0.13.1, not handed over | The garden's floor is half a tile lower than the brood's. A nurse from there stood right in front of the queen, a hair's breadth too far below her mouth, and gave up after 45 seconds. That happened seven times in twenty minutes in one game | The same look | She reaches up |
| 0.13.1, not handed over | In a nest that a leaf-cutter queen had founded alone no larva grew up. The only gardener chewed leaves all the time, beside a garden with plenty in it | Such games: three and five ants after half an hour | Hungry larvae come first. 25 and 30 ants |
| 0.13.1, not handed over | A worm had come down through the garden. Single tufts lay at the bottom of its hole, and all gardeners stood where these had been, until the garden was eaten up and the colony starved | One of the first long games with leaf-cutters, followed minute by minute | What stands on one floor is a garden. A large part beyond the hole becomes one of its own, and what has fallen comes back to the rest |
| 0.13.1, not handed over | Hardly any leaves came in: ants ran past a plant within a second and looked for one only now and then | The first games with leaf-cutters | They look four times a second, and go out by themselves when the garden is empty |
| 0.6 to 0.13.1 | **Each time the app was opened again all loose dirt but for one heap was forgotten.** Nobody could carry it off any more, and it blocked the way for good. In three nests two thirds of it were lost like that, and ten minutes later up to 3,300 of their cells were full of dirt, where there should have been none | A player who does anything at all, whose colony is kept and taken up again, and a comparison of both byte by byte | Every heap has its own again. A colony from an older version gets its lost dirt back into heaps when it is opened |
| up to 0.13.1 | Where a tunnel led up at a slant from the end of the nursery, its ramp counted as floor. Larvae were laid into the ground below it, and the larder would have been there too | The same player, and a drawing of the ground around each such larva | Nothing is laid or stored where there is only ground |
| 0.10.5 to 0.13.1 | Waste lay in a part of the nest that loose dirt had shut off. One worker after the other went for the same piece and stood there for two and a half minutes | A look at who had not moved for a minute and a half | She leaves off at once, and the next one takes another piece |
| 0.14.1, not handed over | An ant that was to go over to another nest when the way out was shut stood there for ever | The same look | She gives it up, and clears the way |
| up to 0.13.1 | Somebody filled up the tunnel behind them and then dug up to the top from there. The new hole led nowhere, and ants went home by it and stood at its bottom for ever | The same look, and a drawing of that nest | Such a hole falls in as soon as everybody is out |
| 0.10.5 to 0.13.1 | Loose dirt lay between the store and the queen in winter, when nobody carries any out. The nurse stood there with food in her jaws, and the queen would have starved within a minute | The same look: a nurse that had not moved for a minute and a half | That dirt is cleared at once, and pressed into the walls in winter |
| up to 0.13.1 | What was left of less than a whole piece in a larder that was given up was gone from there, but still counted. In the end the number at the top told of meat that lay nowhere | The same player, and a sum of all heaps | It goes to the next larder |
| up to 0.13.1 | When the nursery had been filled up with earth, the larvae were carried to beds inside of that | The same player, and a drawing of that place | The brood moves to another chamber |
| 0.14.1, not handed over | The garden of a new nest was planted into solid ground, where nobody could get at it | The same games | There is one only where there is a floor for it |
| 0.14.1 and 0.14.2 | A young queen could not take up again what she had put down herself | You: "The button to pick up dirt doesnt always appear for the new queen", with a picture | She can. What she closes her shaft with she still leaves there |
| 0.14.1 and 0.14.2 | She got no button for her fungus or for an egg, although her shaft was full of earth. Only three full loads in one certain place counted, and that could be far up and out of sight | You: "Even when the hive was closed, there was no button to lay the fungus or eggs" | It counts however the shaft was closed. The place is right above her chamber, and one sees it with empty jaws, too |
| 0.14.1 and 0.14.2 | Less than a third of a load did not count at all when she closed her shaft. Whoever took up little each time went on for ever | The check of a queen alone, as soon as she could reach dirt from further away | All of it adds up |
| 0.14.1, not handed over | When somebody died alone in a hole that was to become another nest you were nobody, although many lived at home. The same when only a young queen was left in a nest | A player who does anything at all | You go on as somebody in another nest, or as the queen if there is no other ant |

### Too hard, too easy, or of no use

| Version | What was wrong | How it came out | Now |
|---|---|---|---|
| 0.5, its first part | No worm ever got a larva, and raising the alarm did more harm than good | Single raids, ten of each kind | The worm is slower and soldiers hold it back. Being far out costs about 2 larvae, and being at home with the alarm raised 0.3 |
| 0.8, not handed over | Everything new together was too much: 11 ants after half an hour, where it had been 18 | Games in which one new thing at a time was switched off | 24 ants |
| 0.9, not handed over | 200 seeds lay unused while meat ran out, so nobody would have looked for seeds | Games of half an hour | Fewer seeds, and insects more often |
| 0.10.6, not handed over | Worms that get 1.4 times as strong each time were too strong: 12 to 31 ants were left after 80 minutes | Four nests each with 1.2, 1.3 and 1.4 | 1.3 it was, with 17 to 49 ants |
| 0.10.6, not handed over | Poppies died out within three years, and berry bushes never got more | Years of plants without any ants | Poppies have more seeds, and bushes send out runners |
| 0.10.12, not handed over | The roof over the hill cost 8 of 41 ants. The workers who built it would have followed the next trail | The same eight nests with a roof and without | Only workers to spare build it, and it costs nothing that one could measure |
| 0.11.4 and 0.11.5 | Hardly anybody ever told you of a raid of the rivals: of 3 in 28, and at most 9 seconds before they went in. They gather at their own hill, where nobody of yours goes. And when the ant did come, a few thin arcs round its head were all there was to see | You: "Not everytime". Then eight games in which it was measured | Two of yours on patrol, who tell you of all raids: of 20 in 20, and of half of them about a minute ahead. And an arrow and a buzz |
| 0.11.6, not handed over | The patrol only looked at the nearest hole of the others, and they gathered at the other one. And it stayed at home while the worm was in the nest, which is when the rivals like to come | Following each patroller through a game | She looks at every hole, and goes during alarm too |
| 0.11.6, not handed over | One patroller in eight was bitten near the other hill | The same | They keep five tiles away from any stranger, and one in 90 is bitten |
| 0.11.6, not handed over | Poor colonies could not spare a worker for the patrol, and so they were not warned | Eight games: told of 2 of 7 raids in the two poorest nests, and of all others | A soldier goes if there are too few workers |
| 0.11.6, not handed over | The patrol cost four to six ants in each of two nests, because two workers were missing at the food | The same nests with and without a patrol | They rest longer in between, and take food along on their way home. In eight nests there are 20 and 21 ants after 20 and 40 minutes, where 0.11.5 had 19 and 15 |
| 0.11.4, not handed over | Whoever met a stranger far from home ran at once, so nobody ever fought one against one | A unit test | An ant dares to if it has more than 0.6 friends for every stranger |
| 0.11.5, not handed over | A raid of the rivals killed ten of 18 ants, everybody who lived there. And after that was softened, the raiders lost six of ten and brought nothing home | Two colonies left alone, with every raid noted | They bite only those that attack them, and go home when three of ten have fallen. What a raid costs goes by how many are at home |
| 0.11.5, not handed over | With a player no scout of the rivals ever got home, so no raid ever came. The workers on the hill chased her away by themselves | Three games with a scripted player | She comes back until she has been chased three times or bitten |
| 0.11.5, not handed over | A queen that had been bitten never got over it, so the second raid would have killed her | Single raids, eight of each kind | Her wounds heal in two minutes, as those of any ant |
| 0.10.12 | Worms of random strength wore every colony down in the end: 23 ants after 100 minutes | Eight nests for 100 minutes | How strong a worm can be goes by how many ants there are. 30 ants |
| 0.13.1, not handed over | In four of eleven games with leaf-cutters the queen was killed, once after five and a half minutes. They began with two soldiers, and both fell against the first worm | Games of 40 minutes in the same eight nests | They begin with as many as the others |
| 0.13.1 | A young queen who had landed was attacked by four strangers out of nowhere, two seconds later and wherever that was | You: "4 random ants appear from the edge of the screen to kill her, why?" | Only the rivals, and only if they come across her |
| 0.13.1 | What you had dug as the young queen was swapped for a ready nest as soon as her first worker hatched | You: "Total disregard to what I built as the alate queen when normal game starts" | It stays as you have built it, and nothing appears. She raises about ten workers on what her own body gives |
| 0.13.1 | Meat was always stored beside the brood, whatever you did | You: "Can't change the location of meat storage" | Three pieces in another chamber, and the others go on there |
| 0.11.1 to 0.14.3 | A young queen alone lived for ever if she did nothing: only eggs and meals cost her anything | You: "the queen doesnt seems to starve either" | One of her 50 meals goes every 20 seconds, until her first worker is there |
| 0.11.4 to 0.13.1 | While a worm was about, whoever bit one of the rivals hurt the worm as well, and could be bitten by it, no matter how far away it was | Reading that part anew, when several nests were to share one worm | Only whoever is close enough to bite it does, and only they are bitten |
| 0.14.1, not handed over | In nests that nobody looks at only every other step is worked out. What was told in the one between, such as a rain that begins, was lost there | A unit test of the flight | Whatever is told only once reaches all of them |
| 0.8 to 0.11.6 | You could not close the tunnel of a worm: the workers had it open again after 3 to 19 seconds | You: "Once a tunnel has been dug by a worm, other workers don't allow me to close it". Then five nests | It stays closed, unless they need what is behind it |
| 0.11.5 and 0.11.6 | In a tunnel the button took an ant along instead of closing it, whenever one with nothing to do stood close by. With 24 ants that was so at every fifth moment | The same tunnels in eight nests, looked at once a second for four minutes | Closing comes first. A tap takes the ant along |
| 0.10.5 to 0.11.6 | In three of twelve nests the button did not offer to close the tunnel of a worm anywhere: it runs into the shaft right below the top | Closing it in twelve nests | It can be closed right below its hole |
| 0.5 to 0.11.6 | Around a bend the button offered to close a tunnel, and nothing happened however long one held it | Eight nests, looked through place by place: in 24 of 2,200 | The earth comes down a little further behind the ant |

### Slow

| Version | What was wrong | How it came out | Now |
|---|---|---|---|
| 0.8, not handed over | One step took up to 53 ms while workers planned a chamber | Timing every step | None took longer than 14 ms |
| 0.10.5, not handed over | Leaves and sticks took a third of every step | Switching off one thing at a time | 0.29 ms instead of 0.45 in a small colony |
| 0.10.6, not handed over | 700 plants took 18 ms of a step | Timing a meadow | 1.1 ms |
| 0.11.4, not handed over | Two colonies on one land took twice as long as one, all in the same frame | Timing every step | Each has its turn in a frame of its own |
| 0.11.4, not handed over | The nest of the rivals took 110 ms to be drawn for the first time, just when one goes in | Timing every frame on the way there | It is made ready on the way, a piece in every frame. The longest took 11 ms |
| 0.14.1, not handed over | One step took 600 ms in a nest beside one where there was alarm. It had got some of that down its shaft, did not know from where, and looked for the wall that is nearest to the corner of the map | A player who does anything at all, with every step timed | It looks where the scent is strongest. And that search takes 5 ms on average now instead of 73, from 280 places all over the ground |

### Looks

| Version | What was wrong | How it came out | Now |
|---|---|---|---|
| 0.10.2 to 0.10.13 | Stones, twigs and later the roof were gone for up to eight seconds when an ant turned round at the entrance | You: "graphics around the entrance disappears randomely" | The check `coming_out` compares two pictures place by place |
| 0.10.5 to 0.13.1 | Water in the nest did not run. Each bit of it was put where it would come to lie, so some of it hung in the air above a shaft that had been opened | You: "fluid dinamics is broken", with pictures. Then single steps of it, drawn one after the other | It falls faster and faster, spreads along the floor, and stands equally high in two shafts that meet below |
| up to 0.13.1 | Dead ants stuck to the walls of the shafts, and crumbs and meat to slopes | Your pictures of 0.13.1, looked at closely | They drop off and tumble down to a floor |
| up to 0.13.1 | Small pieces of earth hung in the air where somebody had dug around them | The same pictures | They come down as loose dirt |
| 0.11.1 to 0.13.1 | The screen went dark when the first worker of a young queen hatched, and then you were somebody else | You: "a cutseen, better if that's continuous" | Nothing changes. A button leads from the queen to the workers, and back whenever you like |
| 0.8 to 0.14.2 | A young queen was drawn as a large worker outside, and as another ant in her nest | You: "The new queen inside and outside the hive looks differet" | The same body, size and stripes in both |
| 0.6 to 0.11.5 | The buttons Tune and Colony were white on white when there was snow | A look at them in every season, after you wrote that you could not get at them | They have a dark ground like the game's own buttons |
| 0.8 to 0.11.3 | Some of the cracks around a digging worm were missing for a moment, and each time that wrote an error | In the log of another check | They are drawn in another way |
| 0.10.6 to 0.11.4 | The Tune panel covered up to two thirds of the screen in groups with many pages of sliders | The check that nothing lies on top of anything else, after a group had grown | It shows only as many tabs as fit, and one that goes on to the others |
| 0.11.4 | Ten pictures of the small book were stored without loss and without smaller copies: larger than need be, and they flickered when drawn small | A look at how the new ones are imported | All are stored in the same way, and the tool that takes them sees to it |
| 0.11.5, not handed over | The border to the rivals had thin lines across it, because the graphics chip goes in steps between two points | The check of the raids, in its picture | What lies between is worked out in the shader |
| until 0.10.13 | Tunnels that you dug looked like worm bites | You: "currently workers can build good looking chambers while ours look like worm bites" | Level to the side, and smooth every other way |
| until 0.10.13 | Eggs and larvae were flat shapes | You: "improve the grsphics of the eggs and larvae" | Painted anew |
| 0.10.9 to 0.11.2 | After coming in, the heap in a store was as tall as spikes for up to a second and a half | Two of the screenshots for this record | Mended in 0.11.3, and `coming_out` looks at the heap too |
| 0.13.1, not handed over | The fungus looked like rock, in three attempts | A look at each picture | Painted as soft balls of wool |
| 0.13.1, not handed over | Leaves that lay at the end of a garden were half sunk into the floor | The pictures for the small book | They lie on it, on their straight side |
| 0.13.1, not handed over | Leaf-cutters saw the strands of seeds and insects, which are of no use to them | A picture of a queen alone in the air | They only see those of sweet things |

| Before | Now |
|---|---|
| ![Tunnels with wavy walls, dug by strokes](docs/tests/digging-before.jpg) | ![The same tunnels, level and smooth](docs/tests/digging-now.jpg) |
| Tunnels dug by the same strokes, 0.10.13 | and since 0.11.1 |
| ![Flat shapes of eggs, larvae and pupae](docs/tests/brood-before.jpg) | ![Painted eggs, larvae and pupae](docs/tests/brood-now.jpg) |
| Eggs, larvae and pupae, 0.10.13 | and since 0.11.1. The grey one is starving |
| ![A heap of seeds as tall as spikes](docs/tests/heap-before.jpg) | ![The same heap as it should be](docs/tests/heap-now.jpg) |
| The heap right after coming in, until 0.11.2 | and since 0.11.3 |

| One moment | A little later |
|---|---|
| ![A hill with a roof of needles](docs/tests/roof-gone-1.jpg) | ![The same hill without its roof](docs/tests/roof-gone-2.jpg) |
| Two pictures of the film that showed why the roof was gone, 0.10.13 | |

### Tests that were wrong themselves

- **0.10.10:** the check of the sliders broke off in the middle, and its last line still said "0 failed". It took a whole part until that was noticed. `touch.sh` says BROKEN now when a check breaks off.
- **0.10.12:** the check of the view that tips over waited for ever, because nothing was drawn any more to save time.
- **Again and again:** a new test for a fault passed on the version that still had the fault. Such a test proves nothing, so it was written anew until it failed there. For the roof that vanished it took three tries.
- **0.11.2:** the check of the hands failed in about one of twelve runs. It laid a beetle nine tiles beside the first entrance, and in some nests the second one is just there. So the beetle was home at once, and nobody could drag it. The check was mended three times before that was understood.
- **0.11.4, not handed over:** the Colony panel said 0.06 ms a tick where it was 2. That is just the number that counts on a phone. The check of the Colony view found it, because time did not run as fast as such a number would allow. Now it compares the number with how long a step takes by itself.
- **0.11.4, not handed over:** two pages of sliders had the same name, so the one with the worm's strength was shown all the time, on top of every other. Two checks hung because of that. At first they were only given more time, because the machine was busy. The panel reports it now when a name is taken.
- **0.11.5, not handed over:** the check of the numbers at the top failed in one of three runs, because the ant that it had begun with had died of old age meanwhile. And three checks still looked for what had been there before the followers and the raids.
- **0.11.5, not handed over:** the tool that lets an older version keep a colony kept one without rivals, also with 0.11.4. So nothing had shown yet that a colony with them goes on after an update. It keeps them now, and sends them on a raid afterwards.
- **0.11.5:** `touch_all.sh` counted a check as passed as soon as it had come to its end, even if a point in it had failed. That only came out because Claude read the lines above its sum. It counts such a check as failed now. The one that failed was `rest`, which looks at how fast time goes by: with two others beside it the computer was too slow. So it runs last and by itself.
- **0.11.4:** five checks by touch went by a plant, a stone or a puddle at a certain place. On the wider land something else is there, so they look for what they mean now.
- **0.13.1, not handed over:** with the rivals on the land the scripted player let its own colony live twice as fast as theirs, unless it was also asked about warnings. So the first games with leaf-cutters said nothing, and were played again. It came out because winter came after fifteen minutes. The games for 0.11.6 and 0.11.7 had all been played with warnings, so they were right.
- **0.14.1, not handed over:** the sum of 24 long games said that five colonies had died out, and it was only their queens. The same script had counted right as long as nobody lived on without one.
- **Up to 0.13.1:** the check of the strokes failed in one of forty runs, because its thumb wobbles by chance and it wanted one bite more than twelve strokes always make.
- **0.14.1, not handed over:** the check of winter waited 40 seconds for a stiff ant to be carried home, and that depends on who is about. It waits three minutes now. And the check of the Colony view moved your ant while it was up on a plant, which the game never does.
- **0.14.1, not handed over:** a player who does anything at all said that a kept colony goes on differently. Most of the time that was so: see above. But sometimes it was only that ways or beds are looked for anew on that occasion, and the other one still had those from a moment ago. It compares them with that taken out.
- **0.11.2:** Claude said that nine colonies from older versions go on. For this record the files were compared, and three were copies of others. It had been six. Now it is eight, all different.

## Every screen, by touch

A script moves the finger over a screen that nobody sees, and looks whether the right thing happens. The number says how many things it looks at. The pictures are from 0.11.2, those of the rivals and of walls from 0.11.4 and 0.11.5, those of the patrol and the arrows from 0.11.6, those of the worm's tunnel from 0.11.7, those of the start, the garden and leaf-cutters from 0.13.1, and those of the queen alone, of several nests, of running water, of another larder and of what falls from 0.14.1.

**Beginning, end and help**

| ![The first start picture](docs/tests/start.jpg) | ![The three kinds of ants](docs/tests/start-ants.jpg) |
|---|---|
| `start` (35): the three signs, a colony that is kept when the app is left, and tools that are hidden at first | then the ants, on three large pictures |
| ![The three ways to begin](docs/tests/start-nests.jpg) | ![The page of twelve signs](docs/tests/choose.jpg) |
| and then the ways to begin. An arrow goes one page back, and so does the phone | `choose` (24): what is in the game, a colony without some of it, and a page that remembers what was chosen |
| ![A queen in the air](docs/tests/alone-air.jpg) | ![The queen in her chamber, full of loose dirt](docs/tests/alone-fills.jpg) |
| `alone` (36): a queen alone comes flying in. If the bird catches her the next one is in the air at once | What she digs lies there. She carries it into the shaft until that is closed |
| ![Her first worker beside her](docs/tests/alone-settled.jpg) | ![The queen again, with a worker and her brood](docs/tests/alone-queen.jpg) |
| and her first worker, in the same chamber, beside the garden that has grown from her bit of fungus | One tap leads to that worker, and one back to the queen |
| ![A page of the book](docs/tests/book.jpg) | ![A hand that shows a stroke](docs/tests/hands.jpg) |
| `book` (25): pages that come by themselves, turning them, the overview, and what it remembers | `hands` (27): when each hand comes, and that it goes for good |
| ![The end of a colony](docs/tests/end.jpg) | ![The tools for tuning](docs/tests/tools.jpg) |
| `end` (11): a colony without its queen, and what is shown when its last ant is gone | `colony_view` (42) and `touch_tuning` (57): the Colony panel, time, and that every slider arrives in the game |

**Digging and building**

| ![Loose dirt that is carried](docs/tests/loose-dirt.jpg) | ![A hill of dirt outside](docs/tests/hill.jpg) |
|---|---|
| `dirt` (11): loose dirt that is taken up and put down, closing a wide tunnel. Also `strokes` (12), `touch_nest` (36) and `touch_through` (3) | and a hill of dirt outside, which ants climb over |
| ![Clay from deep down](docs/tests/clay.jpg) | ![Resin that drips from the pine](docs/tests/resin.jpg) |
| `build` (19): clay from deep ground, and pressing it into a wall | and resin from a wound of the pine, for the store |
| ![A roof of needles](docs/tests/roof.jpg) | ![The view tips over](docs/tests/tipping.jpg) |
| `roof` (14): needles laid on the hill, a hole that is covered at night, and a warm chamber below | `tip` (11): the view that tips over between nest and surface, without a jump. Also `camera` (8) |

| ![A wide shaft](docs/tests/walls-wide.jpg) | ![The same shaft, narrower](docs/tests/walls-narrow.jpg) |
| `walls` (11): a shaft that is too wide. The button lays earth along the wall | Workers have gone on until it is as narrow as others |
| ![The third load in one place](docs/tests/walls-third.jpg) | ![The shaft is closed](docs/tests/walls-closed.jpg) |
| Three loads in one place | and it is filled up from wall to wall |

**Brood and queens**

| ![Eggs, larvae, pupae and nurses](docs/tests/brood.jpg) | ![Three larvae make a nursery](docs/tests/nursery.jpg) |
|---|---|
| `brood` (3): eggs, larvae and pupae, nurses, and feeding | and three larvae that make a new nursery |
| ![A young queen in the nest](docs/tests/young-queen.jpg) | ![Winged males on the hill](docs/tests/flight-males.jpg) |
| Young queens, and raising one | `flight` (29): the males on the hill, flying, the bird, |
| ![A young queen in the air with a golden edge](docs/tests/flight-room.jpg) | ![The young queen in her chamber](docs/tests/flight-chamber.jpg) |
| landing where there is room for another nest, which is where she has a golden edge, | and the first chamber, eggs and meals, until the first worker is there |
| ![An ant with a blue arrow and a golden one](docs/tests/nests-arrow.jpg) | ![A hole with larvae and two ants](docs/tests/nests-foot.jpg) |
| `kin` (18): the golden arrow points to your second nest, and the blue one home. Walking over there and back | and another one that was founded on foot, with three larvae and the first ant that has moved in |

**Food**

| ![Ants that drag a beetle](docs/tests/drag.jpg) | ![A piece of an acorn](docs/tests/acorn.jpg) |
|---|---|
| `foods` (21): drinking, biting pieces off an insect, and dragging it home with others. Also `eating` (9) | `trees` (8): climbing over a root, the bark, and a piece of an acorn |
| ![Ants bring meat to a new larder](docs/tests/larder.jpg) | ![Seven moments of a dead ant that falls down a shaft](docs/tests/falls.jpg) |
| `heap` (15): your third piece of meat makes a larder of another chamber, and the others go on | and whoever dies on the wall of a shaft falls down it |
| ![Up on a sunflower](docs/tests/on-plants.jpg) | ![A stem that leans over](docs/tests/cutting.jpg) |
| `on_plants` (28): up the stem, onto a leaf and below it, seeds, nectar, and falling | `cutting` (37): a half-moon out of a leaf, and gnawing through a stem until the plant falls |
| ![A ladybird that flies off](docs/tests/aphids.jpg) | ![A plant that gets see-through](docs/tests/plants.jpg) |
| `aphids` (31): drinking, carrying one to another plant, a ladybird that flies off, eggs, guards | `plants` (13): a seed that takes root, and leaves that turn see-through over your ant |

**The garden**

| ![Mould in the garden, and a hand that shows a stroke](docs/tests/garden-mould.jpg) | ![A hand that rubs over a leaf](docs/tests/garden-chew.jpg) |
|---|---|
| `garden` (25): strokes pull mould out, and do not dig | rubbing the thumb over a leaf chews it, and walking past does not |
| ![The third piece makes a garden](docs/tests/garden-third.jpg) | ![The three sizes of leaf-cutters in their garden](docs/tests/leaf-cutters.jpg) |
| With the third piece the others go on with a new garden | `leaf_cutters` (20): going on as each of the three sizes, and what a tiny gardener can do |
| ![A leaf-cutter with a leaf beside a hazel](docs/tests/leaf-cutters-outside.jpg) | ![Your ant in the garden of the rivals](docs/tests/garden-theirs.jpg) |
| One of them with her leaf, full of sap | Your ant in the garden of rivals who are leaf-cutters, too. One brings a leaf, and a tiny one takes a bit of fungus to the brood |

**Dangers**

| ![Alarm in the nest](docs/tests/alarm.jpg) | ![A soldier bites the worm](docs/tests/soldier.jpg) |
|---|---|
| `worm` (23): the two buttons, larvae, closing a tunnel, a worm that comes. Also `thumb_buttons` (10) | `soldier` (5): going on as a soldier, and biting |
| ![A worm that digs in](docs/tests/worm-digs.jpg) | ![A worm under a fallen plant](docs/tests/worm-under-plant.jpg) |
| `digger` (13): a worm that comes through the ground, the dead as food, and an ant that fetches you | A plant that falls on the worm hurts it and holds it |
| ![Your ant closes the tunnel of a worm, with others about](docs/tests/worms-tunnel.jpg) | ![The same place three minutes later](docs/tests/worms-tunnel-closed.jpg) |
| `worms_tunnel` (14): a worm has dug the left one of these two shafts. The button closes it, although others are about | and three minutes later it is still closed. The hole outside has fallen in |
| ![Thief ants carry the brood off](docs/tests/thieves.jpg) | ![Ants on a stone](docs/tests/stone.jpg) |
| `thieves` (4): their gallery, how they carry larvae off, and closing it | `climb` (4): over a stone and a twig, slowly up and faster on top |

**The rivals**

| ![A stranger holds your ant, and a hand shows what to do](docs/tests/rivals-held.jpg) | ![The trail of the rivals](docs/tests/rivals-trail.jpg) |
|---|---|
| `rivals` (18): the haze around a stranger that is close by, being held and rubbing oneself loose, biting | and their trails, which one sees while the scent button is on |
| ![Your ant with a larva in their nest, and one of them holds on to it](docs/tests/visits-caught.jpg) | ![Outside again with the larva](docs/tests/visits-out.jpg) |
| `visits` (19): in their nest, with a larva in the jaws, and somebody has noticed. Also the app that is left in there and opened again | and out again. From here on the larva is one of yours |
| ![Ants in a row behind yours](docs/tests/leading-row.jpg) | ![Their hole, half full of earth](docs/tests/plugging.jpg) |
| `leading` (12): ants that you have fetched at home, on the way to them | `plugging` (14): filling their hole with earth. Also a worm that goes to them, and others who settle there |
| ![Ants of the rivals walk round their hole](docs/tests/raid-gathers.jpg) | ![An ant with violet waves round its head](docs/tests/raid-told.jpg) |
| `raiding` (29): they gather for a raid | An ant that has seen their scout comes and tells you, and an arrow points to that one |
| ![An ant with violet waves round its head, and three violet arrowheads](docs/tests/raid-arrow.jpg) | ![One of yours on her way around the hill](docs/tests/patrol.jpg) |
| Somebody on patrol has seen them gather. Three arrowheads point to their hill | One of yours sets out on patrol, around your hill first |
| ![Raiders come down into your nest](docs/tests/raid-inside.jpg) | ![The border, with the scent button](docs/tests/border.jpg) |
| They come down to your larvae | and the border between the two colonies, while the scent button is on |

**Weather and the year**

| ![Rain runs into the entrance](docs/tests/rain.jpg) | ![Ants swim in the nest](docs/tests/swimming.jpg) |
|---|---|
| `rain` (10): clouds, rain, and water that runs in where the wall has a gap | and water in the nest, in which ants float |
| ![Water runs down the wall of the shaft](docs/tests/water-shaft.jpg) | ![Water spreads over the floor of a chamber](docs/tests/water-pool.jpg) |
| It runs down along the wall, and over whoever hangs there | and spreads over the floor in waves |
| ![The four seasons at one place](docs/tests/seasons.jpg) | ![Night outside](docs/tests/night.jpg) |
| `year` (10): the four seasons at the same place | `night` (4): the sky, and the dark outside, in which scents shine |
| ![Frost in the nest](docs/tests/frost.jpg) | ![A stiff ant is carried home](docs/tests/snow.jpg) |
| `winter` (17): frost that comes down the shaft | and an ant that has gone stiff in the snow and is carried home |
| ![The colony rests](docs/tests/rest.jpg) | ![The waste heap](docs/tests/waste.jpg) |
| `rest` (26): the moon, what it says is wrong, sleeping until spring, and waking up when something happens | `waste` (7): husks that are carried out to a heap |

And `hud` (18) looks at the numbers and the pause, `coming_out` (7) at whether everything looks right after going in and out, and `touch_dig` whether the ground that is redrawn around a bite is the same as when all of it is.

## The rules

1,469 tests in `sim_tests/` try each rule by itself, without a screen. The project's own check (`tools/check.sh`) runs all of them, since 0.14.1 as many files at a time as the computer has cores. With four that takes four minutes, or seven if something else is going on.

| About | Tests | In (`sim_tests/test_….gd`) |
|---|---|---|
| The garden, leaf-cutters, a queen alone, and soldiers who help | 83 | garden, harvest, leaf_cutters, alone, soldiers |
| The ground, and how ants find their way | 177 | terrain, surface, map_shapes, outline_graph, distance_field, movement, nest_plan |
| Digging and building | 186 | digging, further_digging, hauling, loose_dirt, closing, walling, entrances, earth_field, paving, clay, resin, roof |
| Plants, and what lives on them | 146 | plants, trees, climbing, cutting, nectar, aphids |
| Food | 134 | colony, foods, crumbs, eating, sharing, hoarding, waste |
| Brood, queens and new nests | 194 | brood, brood_stages, queen, queen_moves, queen_led, rearing, flight, founding, kin, nests |
| Your ant, and the game as a whole | 107 | possession, soldier_and_seeds, world, world_colony, world_state, scene_sim, rng, chronicle, choice |
| Weather and the year | 101 | daytime, weather, shower, swimming, seasons, winter, rest |
| Worms, alarm and thieves | 123 | alarm, defence, raids, digging_worm, worms_tunnels, messenger, worm_scent, thieves |
| Scouts and trails | 77 | pheromone_field, foraging, surface_sim, obstacles, litter |
| The rivals | 141 | rivals, brawl, border, visits, leading, raiding, patrol, plugging |

Three of them matter most. **The same seed gives the same game,** byte for byte, also with worms and rain in it. **A colony that is kept and taken up again** goes on as if nothing had been. And **nothing in `sim/` knows about the screen,** which `tools/check.sh` looks for before it runs the tests.

## Whole colonies

A scripted player goes out to scout, lays trails, digs when it gets crowded, and runs home to raise the alarm. "Left alone" means that nobody steers. Each game is another nest, and the same nests are played with a new rule and without it.

How many ants there were, on average. The numbers are as they were measured then, so versions were not all played in the same nests:

| Version | Games | 20 min | 30 min | 40 min | 60 min | Remarks |
|---|---|---|---|---|---|---|
| 0.5 | 4 | 20 | 32 | 44 | | Without worms 60 after 40 minutes. Left alone two of four died |
| 0.5, second round | 7, 4 | 21 | 32 | 36 | | Any worm can kill the queen now. Left alone three of four died |
| 0.6 | 8 | 20 | 28 | | | A nest of its own for every game. In a small nest 15 and 23 |
| 0.8 | | | 24 | | | 11 before the numbers were made softer |
| 0.8, second round | 6 | 14 | 21 | 25 | | Food is really eaten, and the queen is fed |
| 0.8, third round | 6 | 20 | 27 | 34 | | More soldiers from the beginning |
| 0.9 | 6, 4 | 27 | 38 | 44 | 55 | Three kinds of food. Left alone 28 after half an hour, and after an hour too |
| 0.10.1 | 4 | 27 | 35 | | | Food goes bad |
| 0.10.3 | 4 | 26 | 39 | | | Rain. Left alone 29, with rain and without |
| 0.10.4 | 3 | 26 | 40 | 43 | | Seasons |
| 0.10.6 | 4 | 27 | 39 | 39 | 38 | Plants, and worms that get 1.3 times as strong each time |
| 0.10.7 | 4 | 29 | 39 | 38 | 39 | Trees. Without them 47 after an hour, in the same four nests |
| 0.10.8 | 8 | | 36 | | 39 | Stones, clay and resin. Without them 35 and 33 |
| 0.10.9 | 8 | | 34 | | 34 | Climbing plants |
| 0.10.11 | 8 | | 38 | | 41 | Aphids |
| 0.10.12 | 8 | 24 | | 36 | 37 | A roof, and worms of random strength. 23 after 100 minutes |
| 0.10.13 | 8 | 24 | | 35 | 37 | Worms by the number of ants. 30 after 100 minutes |
| 0.11.1 | 8 | 23 | | 32 | 25 | Workers dig much faster, trails fade sooner |
| 0.11.2 | 8 | 22 | | 29 | 33 | Chambers, winter, rain |
| 0.11.4 | 8, 8 | 20 | | 24 | | A rival colony on the land, but no raids yet. Without it 22 and 29, in the same eight nests |
| 0.11.5 | 8 | 22 | | 26 | | The rivals raid, and one worm visits both. The same eight nests |
| 0.11.6 | 8, 8 | 20 | | 21 | | A patrol. Nests 1 to 8 (`seed=1` and so on). 0.11.5 had 19 and 15 in them, and one colony died out. In which nests the rows above were measured has not been written down |
| 0.11.7 | 8 | 20 | | 21 | | Nests 1 to 8 again, and the very same games to the last ant: the scripted player closes no tunnels |
| 0.13.1 | 8, 8, 8 | 23 | | 26 | | A garden, in nests 1 to 8 again, each kind of ants in all of them. This is the default game |
| 0.14.1 | 8, 8, 8 | 23 | 27 | 27 | | The same nests and kinds, with a single nest of one's own |

**The three kinds** (0.13.1): with harvesters, who live as all did before, it was 20 and 24 ants, and with leaf-cutters 32 and 39. No colony died out. Three of 24 queens were killed. A queen who begins alone has, half an hour after her first worker and without rivals, 38 to 40 ants in the default game, 28 with harvesters and 25 to 30 with leaf-cutters, in five games.

**0.14.1:** harvesters had 21 and 25 ants after 20 and 40 minutes, and leaf-cutters 32 and 36. Nobody died out, and five of 24 queens were killed by worms. So as long as one has a single nest the game is as hard as it was.

**A queen who begins alone** (0.14.1, `alone=1`), with no rivals: 22 ants half an hour after her first worker in the default game, 20 with harvesters and 16 with leaf-cutters, in nests 1 to 5 each. That is about half of what it was while her nest was swapped for a ready one. None of the 15 colonies died out. Worms killed three of the queens, all leaf-cutters. Since 0.14.4 she lives on her own body herself as well, and begins with more of it. A quick player gets eight or nine first workers, as before, one who is two minutes slower seven, and one who is four minutes slower six.

**Several nests** (0.14.1, `measure.sh nests`), with rivals, and nobody steering, in nests 1 to 6: 24 ants after 40 minutes with one nest, 33 with a second one that a young queen had founded after 15 minutes, and 26 with one that had been begun on foot then. Where nobody looks a step stands for two. Eight colonies that lived like that for 25 minutes did as well as with single steps.

**Leaf-cutters left alone,** without worms and rivals, had 33 ants after 40 minutes and 56 after 80, in one nest. Around it there were 164 plants then, and 47 at the beginning.

**How sure is that?** Not very. In 0.11.2 single games ended with anything from 15 to 50 ants. With eight games a difference of five or six ants on average can be chance.

And all of these numbers are a little too low. When the ant of the scripted player is killed it goes on as another one, and if that one had dirt or a stone in its jaws it kept that for good, did nothing more, and starved. A person would press the button. That came out after the games of 0.13.1, and the script does so from now on.

**The rivals** (0.11.4) had 13 to 25 ants after 40 minutes beside a player. When nobody steered, your colony had 21 ants after half an hour and theirs 23. One or two of each fell in fights in that time.

**With raids** (0.11.5) they had 9 to 29 ants in the same eight nests. Their scout got home 28 of 29 times, and five raids came of it, which took seven larvae and crumbs in all. Two of each colony fell per game. No colony died.

**Whether you hear of a raid in time** (0.11.6, `warnings=1`): with scouts and raids sent one after the other by day the player was told of 20 raids in 20, between 2 and 84 seconds before they went in, and of half of them 56 seconds or more. In 0.11.5 it was 3 in 28, and at most 9 seconds. Of scouts it was 13 in 28, and 13 in 32 before.

**Second nests** (0.11.1): one that a player founds with six eggs had 34 ants after half an hour, and one that the young queen founds alone 37. Eight nests of each kind.

**Doing anything at all:** a player whose thumb moves by chance, with worms, thieves and nights coming thick and fast, and a colony that is kept and taken up again and again. In v0.8 that was 72 minutes with about 575 walks between the two nests, without an error. In 0.13.1 it was seven games of 8 minutes with a garden, some with leaf-cutters: no error, and no garden that fell apart. But in one of them two ants stood still for good (see [above](#ants-that-starved-or-stood-still)).

**The same in a family of several nests** (0.14.1, `measure.sh anything_nests`): 96 games of eight to nine and a half minutes each, with one to seven nests, all three kinds of ants and a queen alone. They found about twenty faults, each of which is above, and eight of them were older than several nests. In the last 16 games there was no error, nobody stood still for good, and one fault of a moment's length came out, which is mended.

## Single dangers

- **Raids** (0.5): a ready-made colony of 11 ants and the second worm, ten times each. Far out it cost 2.1 larvae, at home with the alarm raised 0.3, and none if the shaft was closed as well. The whole table is in `DESIGN.md` §15.4.
- **Raids of the rivals** (0.11.5): 11 of them against a nest with 16 ants at home, eight times: 1.5 larvae lost, and 4.5 of theirs fallen. With 11 at home it was 2.5 larvae, as many crumbs, and two of eight queens. Against 26 at home 15 of them got nothing, and lost seven.
- **The bird** (0.11.1): it catches a young queen in 7 of 100 passes if she turns aside in time, and in about half if she never does. 200 passes each.
- **Landing** (0.11.1): in 300 landings nobody died who took a second or two for each press of the button. On poor ground she is bitten more, because it takes longer to get in.
- **New nests** (0.6): in 240 of them every chamber could be reached from every entrance.
- **Trails** (0.5): 83 of 100 ants that come across a fresh trail of yours get to the food. Before there was wind it was 93.
- **Alarm** (0.5): one press rouses 84 of 100 ants within six seconds if you run down to the brood, and 18 if you stay where you are.

## How long a step takes

The simulation takes 20 steps in a second, so there are 50 ms for each, together with everything that is drawn. These are times on the computer in the cloud. A phone may take longer.

| Version | Ants | On average | At worst | Remarks |
|---|---|---|---|---|
| 0.5 | 58 | 0.9 to 1.3 ms | 1.7 to 4 ms | In a raid 1.7 to 2.3 ms, and 7 at worst |
| 0.9 | 51 | 1.8 to 2.3 ms | 14 to 26 ms | While somebody digs 2.1 to 3 ms, and 18 at worst |
| 0.10.5 | 62 | 1.9 ms | 16 ms | In winter 2.5 ms, and 19 at worst |
| 0.10.8 | 62 | 2.5 ms | 27 ms | |
| 0.11.1 | 50 | 2.0 to 2.4 ms | 19 to 21 ms | From here on by another script |
| 0.11.2 | 50 | 2.2 to 2.4 ms | 16 to 19 ms | |
| 0.11.4 | 50 | 2.3 to 2.6 ms | 21 to 25 ms | One colony. Two of about 20 ants each take 2.5 ms together, spread over several frames, and one of them alone 1.3 to 1.7 |
| 0.11.5 | 50 | 2.4 ms | 20 to 25 ms | One colony. Two of 30 and 20 ants take 3.5 to 4 ms together, 3.5 to 5 in a raid, and 39 at worst, spread over several frames |
| 0.11.6 | 50 | 3.6 to 4.2 ms | 33 to 43 ms | One colony. The computer was slower this time: 0.11.5 took 3.6 to 3.9 ms on it, and 33 at worst |
| 0.13.1 | 50 | 3.1 to 3.7 ms | 26 to 30 ms | One colony with a garden, in three nests. 0.11.7 took 3.0 to 3.4 ms on the same computer, and 25 to 30 at worst |
| 0.14.1 | 50 | 1.7 to 1.9 ms | 19 to 20 ms | The same three nests on a faster computer. 0.13.1 took 2.2 to 2.4 ms on it, and 20 to 21 at worst. Of 100 steps 99 took less than 4.8 ms, where it was 7.5 to 9.5 |

**Several nests** (0.14.1): five of them and the rivals take 4 to 6.4 ms a step, with 44 to 106 ants in all. A nest that nobody looks at takes half as many steps. To write such a family down takes 40 to 50 ms, once a minute, and since 0.14.1 the game waits for a moment without a thumb on the screen for that.

**What is drawn** (0.11.1): about 80 draw calls in the nest and 160 outside. In the air, where one sees more of the land, it is about 510, and 650 for the whole surface at once, as the Colony view shows it.

## Colonies from older versions

`tools/checks/old_colony.sh` takes an older version out of git, lets it play and keep a colony, and lets the present one go on with it for a quarter of an hour. A colony that a player has begun must not be lost with an update.

| Kept by | Ants then | A quarter of an hour later, in 0.11.2 |
|---|---|---|
| 0.10.6 | 16 | 23 |
| 0.10.7 | 16 | 25 |
| 0.10.8, with a second nest | 19 and 12 | 30 and 14 |
| 0.10.9, with a second nest | 19 and 12 | 22 and 17 |
| 0.10.10 | 19 | 28 |
| 0.10.12, with a second nest | 21 and 19 | 21 and 21 |
| 0.10.13, with a second nest | 25 and 15 | 28 and 17 |
| 0.11.1, with a second nest | 25 and 19 | 27 and 23 |
| 0.11.3, with a second nest | 26 and 14 | 25 and 14, in 0.11.4 |
| 0.11.4, with a second nest and rivals | 24 and 18 | 27 and 20, in 0.11.5. The rivals had 19, and 15 after a raid |
| 0.11.5, with rivals | 15 | 17, in 0.11.6. The rivals had 15, and 13 after a raid |
| 0.11.7, with a second nest and rivals | 18 and 19 | 18 and 21, in 0.13.1. The rivals had 24, and 21 after a raid |
| 0.13.1, with a second nest and rivals | 20 and 14 | 25 and 23, in 0.14.1. The rivals had 18, and 20 a quarter of an hour later |

With 0.11.4 those from 0.10.13 and 0.11.1 were tried once more, with 0.11.5 those from 0.10.13 and 0.11.3, with 0.11.6 the one from 0.10.13, with 0.13.1 the one from 0.11.5, and with 0.14.1 those from 0.10.8, 0.10.13 and 0.11.7, each with a second nest. They go on as well. In 0.14.1 such a second nest stays beyond the edge of the land. A colony from before 0.13.1 gets a small garden, if there is room for one. No rivals come to a colony that was begun without them. To one that 0.11.4 has begun with them they come with their raids too.

A colony from before 0.11.7 has not noted where worms have dug. It knows the holes of worms all the same, by when they were dug. That was tried with nine colonies that 0.11.5 had kept right after a raid: in each the tunnel of the worm could be closed, and was still closed two minutes later.

## The app

Before every handover, on a fresh copy of the repository:

- `tools/check.sh`: nothing in `sim/` reaches out to the screen, nothing that the game loads is left out of the app, and all unit tests pass.
- `tools/checks/exported.sh`: the game starts from what the phone gets, and not from the project.
- The Android app is built, and the number of its version is raised.
- All scripts are loaded once to see whether the engine has any warnings.
- The patch is applied with `git am` and with `git am -3` on a copy of GitHub's `master`, and what comes out is compared with what was built. It must not differ in a single line.

## Version by version

| Version | December | Unit tests | Scripts by touch | New in it |
|---|---|---|---|---|
| 0.5 | 24 | 438 | 12 | The worm, alarm, soldiers, wind |
| 0.5, second round | 25 | 471 | 12 | A queen who walks, the worm's scent, digging by strokes |
| 0.6 | 25 | 493 | 15 | Keeping a colony, the start picture, the end, nests of their own |
| 0.7 and 0.8 | 25 | 567 | 22 | Loose dirt, digging worms, nurses, night, thief ants, a second nest |
| 0.8, second round | 25 | 589 | 25 | Food that is really eaten |
| 0.8, third round | 25 | 610 | 26 | Climbing over stones, a hungry worm, earth outside |
| 0.9 | 26 | 641 | 27 | Seeds, sweet drops and insects |
| 0.10.1 to 0.10.4 | 26 | 685 | 30 | Six kinds of food, a view that tips over, rain, seasons |
| 0.10.5 | 26 | 736 | 32 | Ground that changes, winter in the nest, the waste heap |
| 0.10.6 | 26 | 781 | 33 | Plants |
| 0.10.7 | 26 | 800 | 34 | An oak and a pine |
| 0.10.8 | 26 | 845 | 35 | Stones, clay and resin |
| 0.10.9 | 26 | 885 | 36 | Climbing plants, falling |
| 0.10.10 | 27 | 911 | 37 | Cutting plants |
| 0.10.11 | 27 | 944 | 38 | Nectar and aphids |
| 0.10.12 | 27 | 974 | 40 | A roof, and choosing what is in the game |
| 0.10.13 | 27 | 977 | 40 | Worms by the number of ants |
| 0.11.1 | 27 | 1,032 | 42 | The young queen's flight |
| 0.11.2 | 28 | 1,090 | 44 | The book, chambers, winter, rain, raising a queen |
| 0.11.3 | 28 | 1,090 | 44 | This record, and the heap without spikes |
| 0.11.4 | 28 | 1,155 | 47 | A rival colony, stealing larvae, walls of earth |
| 0.11.5 | 28 | 1,224 | 50 | Ants that follow you, raids of the rivals, a border, one worm for both nests |
| 0.11.6 | 29 | 1,252 | 50 | A patrol, and an arrow and a buzz when there is danger |
| 0.11.7 | 30 | 1,272 | 51 | Tunnels of worms that stay closed |
| 0.13.1 | 31 | 1,367 | 54 | A garden, three kinds of ants, a queen alone, new start pictures, soldiers who help |
| 0.14.1 | 1 January | 1,460 | 54 | Several nests of one colony, a queen who founds one and stays the queen, water that runs, and steps that take a quarter to a third less time |
| 0.14.2 | 1 January | 1,460 | 54 | The version in the name of the app's file. The game itself is 0.14.1, so its tests were not run again. Godot's export and `tools/apk.sh` were tried |
| 0.14.3 | 1 January | 1,465 | 54 | A young queen who looks the same everywhere, can always take up dirt, and is shut in however her shaft was closed |
| 0.14.4 | 1 January | 1,469 | 54 | A young queen who lives on her own body herself, and starves if it takes too long |

What was measured before v0.5 is in `DESIGN.md` §15.1 to §15.3.

## Keeping this up to date

With every patch:

1. Bring *In short* up to date, and add a line to *Version by version*.
2. When colonies were played or steps were timed, add a line to those tables, with how many games it were and in which nests (the number after `seed=`), so that the next version can be compared in the same ones.
3. Every fault that was found goes into *What the tests have found*: the version that had it, how it came out, and what guards against it now. That goes for faults in the tests too.
4. A new screen gets a check and a picture. `tools/checks/touch_all.sh out=/some/dir` runs all checks and takes their pictures. The ones that are shown here lie in `docs/tests/`, 900 pixels wide, as JPG. `docs/.gdignore` hides that folder from Godot, so it does not get into the app.
5. Take something off *What nobody has tested yet* only when it really has been tested.
