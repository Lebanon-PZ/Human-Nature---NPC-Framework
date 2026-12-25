# Morning: everything from the night in one build (v0.3.30)

It is in `C:\Users\josep\Zomboid\hn-night\all`, on the branch `night/all`. Nothing was pushed, and your main folder was not changed by me. **Nothing here goes into main until you say so.**

## Tested in the game

Run by itself in a separate game folder, so your saves were not touched. No errors from the mod in any run after the first.

| What | Result |
|---|---|
| Base, building, other people's homes, household, trade | pass |
| Weather, warm clothes, cooking, garden | pass |
| Radio: calling somebody, the dead man's walkie | pass |
| Groups self-test, two days far away, a month of neighbours | pass |
| Backing off in turns, helping each other up, drawing zombies off, meeting place | pass, after fixes |
| Gunfight with cover, gang-up, hold, letting each other by | pass, after fixes |
| Walking together, orders, asking, scouting, flanking, quarrel, duel, shooting, reloading | pass |
| 20 more people and 40 zombies | 234 frames a second (242 when calm) |
| A whole day with 12 people | pass: all 12 alive, 8 found a home, 227 frames a second |
| Roles: the nurse treats a cut leader | pass 3 of 3 in mild weather, 0 of 4 at 5 degrees: most likely because the leader goes indoors to get warm and she does not see the cut |
| Walking with you, told to wait, told to come | pass 6 of 6, after a fix |

**Only checked at the desk:** foraging, fishing, campfires, travellers on the road and the traces they leave, news passed on, raids, messengers, last words, names people have for you, telling what the other side is up to (T8), the Gunfight and Shoot-me tests (the spot did not suit them tonight).

## What is in it

- **A base of your own**, and other people improving their homes (from the base chat, up to v0.3.12).
- **Weather and food:** rain, frost, heat, colds, warm clothes, fires, cooking, foraging, fishing, gardens.
- **Radio:** walkie-talkies, a radio window (comma key), names people have for you, last words.
- **Groups:** shared stores, trade, debts, warnings, truces, raids. Nearly all of it far from you, so there is little to see yet.
- **Living world:** people travel by road, meet the dead, leave traces, and pass on news.
- **Squads:** falling back together, pulling each other up, cover and tactics against people.

## Bugs found and fixed while joining

Readers who had not written the code went through it, and nearly everything they proved is fixed. The game itself found more. The worst ones:

- An oven could stay on for good and burn the house down.
- People who ended up far from home never came back.
- Shared stores jumped to another house, or were lost.
- One thing nobody could reach stopped all building.
- A gunman went on fighting from cover long after you had left.
- Groups did not load at all with debug on. The desk could not see that.
- Friends stopped backing off as soon as you walked on.
- A friend told to wait while you walked off went on for up to 5 tiles first. (Older than this night.)

## Left out, or not connected yet

- **Guards do not call out strangers** and **groups do not build from their shared stores.** Both sides are written, by different chats, but not joined up.
- **No raid or messenger comes to you in person.** It is all on paper so far.
- **Traps** for food, and **several squads at once**, were not built.
- **People at your door** and the tab "Others". The base chat built its own version of groups, which passed its test in the game, and kept it apart on the branch `draft/errands`. It has what the Groups version lacks: errands you can see happen. Worth joining the two next.
- **Seen once, cause not found:** a friend stayed just outside a door after you had gone in.
- In the day test 4 of 12 people found no home, and one neither ate nor slept all day.

## What needs your eyes, most important first

1. **Walking and fighting with friends.** Go out with two or three and meet a crowd. Do they back off like people covering each other, or like a dance?
2. **The base mode** (`;`). Tabs, pictures, dragging a wall. Nice to use?
3. **The radio window** (comma, with a walkie in your hand). In the picture I took the grey text on see-through black is hard to read. Too much text?
4. **A gunfight with people** near walls and cars. Do they stand close enough to cover, does stepping out look right?
5. **Jackets and hats** on survivors in the cold. Do they sit right?
6. **Rain and cold.** Do too many go indoors, too soon? A leader who goes in to get warm takes the others off their job.
7. **Cooking, digging, watering, searching the ground.** Do the moves look right?
8. **A traveller passing you on the road.** Like somebody going somewhere?
9. **The new lines:** `writing/radio.txt`, `fame.txt`, `last.txt`, `squads.txt`.

## Your calls

- Is it all right to put this into main?
- About 50 journeys a month for 12 people far away: too many?
- Should a raid far away be able to kill? Now it only wounds.
- Survivors water their garden with their drinking water. All right?
- The version is 0.3.30, to stay clear of the base chat's numbers. Another number?

## How to try it

The game loads your main folder, so it does not see this build yet. Say the word and I put it into main, on your PC only. Or ask me to start it from its own test folder.

Pictures: `C:\Users\josep\Zomboid\hn-night\pictures`.

Each chat's own notes: `MORNING.md` in the main folder (the base), and here `MORNING-radio.md`, `MORNING-weather-food.md`, `MORNING-squads.md`, `MORNING-living-world.md`, `MORNING-groups.md`.
