# Morning: weather and food

Branch `night/weather-food`, in `C:\Users\josep\HN-night\weather-food`. Local commits only, nothing pushed, no version bump.

**None of this has run in the game.** Every desk check passes, and two reviewers who had not seen the code found 14 faults, all fixed.

## Done

- **Weather:** rain soaks them, frost and heat wear on them, wet and cold gives them a cold. They go indoors and wait it out.
- **Warm clothes:** in the cold they look for jackets, jumpers, hats and gloves, and put them on where you can see it.
- **Fires:** fireplace, wood stove, barbecue, or a campfire when there is no house near.
- **Cooking:** raw meat and eggs in a real oven or on a real fire, taken off before it burns.
- **Food outside:** foraging; fishing with a rod and bait.
- **Garden:** dig, sow, water, harvest, also while you are away.

## Not done

- **Traps.** The game lets a trap catch something only when you are over 80 tiles away. There our survivors have no body to set or empty one.
- Recipes with several ingredients, umbrellas, washing clothes, medicine for a cold.
- Frozen meat is left in the freezer.

## Game tests wanted (Merge and Test)

Test window, page Needs. For a self-run the names are `wild wildWeather wildCook wildGarden`.

1. `wild` first: it asks the game about every call. Ten of ten, or it says which is wrong.
2. `wildWeather`: near a house.
3. `wildCook`: near a kitchen, power on.
4. `wildGarden`: in a house, by day, spring or summer.
5. The Day test: still about as many alive, housed and fed as before?
6. No button yet: sit by a fire, a campfire, foraging, fishing. Save while a steak is in the oven, load, and see that the oven goes off.

If one part fails, it can be switched off alone: `ON = false` at the top of its file (`HN_Weather`, `HN_Dress`, `HN_Fire`, `HN_Cook`, `HN_Forage`, `HN_Farm`). Switching off Weather also stops Dress and Fire.

## For your eyes

- Do jackets and hats sit right on them, and in the right order over the shirt?
- Putting on a jacket uses the game's bandaging move, as the game does for you. Good enough?
- Searching the ground, digging, watering: do the moves look right? The rod is not shown in their hand.
- Rain: do too many run indoors, too soon, or stay too long?
- A cold: they sneeze every 10 seconds or so, as you do, and zombies hear it. Too much?
- The garden: is the spot beside the house a sensible one?

## Picks I made, yours to change

- Hard frost can kill somebody undressed near you, after two game hours at least. Far away nobody dies of cold.
- Friends with you do not leave you for rain, only when they are Freezing or Sunstruck.
- An oven nobody comes back to goes off half a game hour after the food was done. No house burns down that way.
- Careful people do not eat berries and mushrooms they do not know, unless starving.
- They never touch your food in an oven, your plants, or things in a building you made.
- A campfire needs an hour of wood and no stones or kit.

## For whoever merges

- Shared files touched: `HN_Runtime` (requires, two clock lines, one job, one line of text, reset and forget), `HN_Goals` (one condition), `HN_TestWindow` (four rows), and counts in the two old test files: 31 jobs, 17 queued at the hour, 161 buttons.
- New check file: `tests/test_weatherfood.lua`, about a second.
- `LESSONS.md` has six lessons headed "Weather and food", without numbers.
- One old check needs the clips git leaves out: run `python tools/make_upper_clips.py` in a new copy first.
