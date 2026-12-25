# Weather and food: survivors living with the weather and feeding themselves

Written 2026-12-25, overnight, on the branch `night/weather-food`. Read `session-notes/living.md` first: it says what eating, drinking, stocking up, a home and the larder already do.

Rule for all of it (Joe, 2026-12-23): the game's own rules for a player; where there are none, the real world. Traits and the situation say how careful somebody is. No fixed maximums, no menus.

## In very simple words

1. Rain soaks them, wind and frost cool them, a coat and a fire warm them, by the player's own sums.
2. They get out of the rain, put on something warm, light a fire, wait until they are dry.
3. They cook what is better cooked, on a real stove or fire, and take it off before it burns.
4. With empty cupboards they look for food outside: berries, mushrooms, a fish, a trap.
5. With a home and seeds they plant a few beds and look after them.

## What was there before

| Thing | State |
| --- | --- |
| Hunger, thirst, tiredness, eating, drinking, a pack, a larder, being ill | built and tested in game (Living) |
| Raw and rotten food | left alone until they starve (`HN_Ill`) |
| Clothes | a look only, plus bite protection. Never changed |
| Weather | sight, hearing and talk know it. Bodies did not |
| Colds, cooking, foraging, trapping, fishing, farming | not built |

## Stages

| Stage | File | What |
| --- | --- | --- |
| W1 | `HN_Weather` | body heat, wet, cold and heat, catching a cold; getting under a roof |
| W2 | `HN_Dress` | warm and dry clothes: taking, putting on, taking off |
| W3 | `HN_Fire` | a fireplace, a wood stove or a campfire: fuel, lighting it, sitting by it |
| F1 | `HN_Cook` | cooking on a stove or a fire, for real |
| F2 | `HN_Forage` | looking for food outside; a rod or a trap where the game's rules can be used |
| F3 | `HN_Farm` | dig, sow, water, wait, harvest |

Each stage works without the others, so one that fails in game can be taken out alone.

## Not in it

Medicine for a cold, umbrellas, washing and mending clothes, recipes with many ingredients, animals, more than one player online.

## As built, 2026-12-25

All six stages are built and checked at the desk; none has run in the game. `MORNING-weather-food.md` has the tests wanted and the picks made. The game's rules and numbers are in the header of each file.

- Order matters: `HN_Runtime` loads the six files last, each wraps the ones before it (`Carry.readHook`, `Stock.weigh`, `Stock.have`, `Goals.mayHook`, `Fire.spare`). Always change such a function through its table, never a local copy.
- Each file has `ON`. The old test files switch all six off.
- Not built: traps (see `HN_Forage`), frozen food, a rod seen in the hand.
