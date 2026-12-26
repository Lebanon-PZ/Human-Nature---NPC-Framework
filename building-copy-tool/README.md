# Building Copy Tool

Copy a building you made in Project Zomboid, right in the game, and turn it into a module: a piece you can place again anywhere, share with a friend, or send back to us.

![The old cabin at the left, its copy in the hand at the right](placing.jpg)

*Left: the cabin that was built. Right: its copy, about to be placed.*

You need **Project Zomboid build 42.23** or newer, single player. The tool is built into the mod in this repository: switch on Human Nature and it is there.

## Install

1. On the main page of this repository click **Code**, then **Download ZIP**. Unzip it.
2. In it, open `Contents/mods` and copy the folder `HumanNature` into your own mods folder: `C:\Users\<you>\Zomboid\mods` (Linux and Mac: `~/Zomboid/mods`). You should end up with `Zomboid/mods/HumanNature/42/mod.info`.
3. Start the game, open **Mods** and switch on **Human Nature**.
4. Start a **new** Sandbox game with it. Old saves won't do.

## Copy a building

1. **Have a base.** Stand in a house and press **;** (the key can be changed in the mod's options). Under **Land**, pick "This house", or "Draw a base" to mark open ground.
2. **Build something** with the game's own build menu. Walls, floors, doors, stairs, crates, fences: anything with a building recipe. (To make modules quickly, start the game with `-debug` and switch on the build cheat.)
3. Press **;** again. Open **Build**, then **Whole pieces** at the bottom of the list on the left, then **Yours**, then **Copy a building**.
4. **Click the building** to take all that is built together, or **drag** over just the part you want. It reads upwards from the floor you stand on.
5. Look at the card on the right. It says how many things were read, what they cost, and what was left out. Left out are found furniture (it is only named) and anything without a recipe, such as the walls of the map's own houses. Those squares are red on the ground.

## Points: where people go

Pick a kind, then click a square inside the building. **R** turns the way they look. Click a point again to take it away.

| Point | Where to put it | What survivors do there |
|---|---|---|
| Stand | On the free square they stand on | Stand about for a while when they have nothing to do |
| Sit | **On the chair's own square**, not in front of it. They sit the way the chair faces. Without a chair: on a free square, and they sit on the ground, looking the way the point looks | The same, sitting |
| Guard | On the free square they stand on | Keep watch, looking that way |
| Cook | On a free square beside the stove or the fire, two squares away at most | Cook there rather than anywhere else |
| Store | **On the square of the crate or cupboard itself** | Keep things in it. It takes the first kind of thing the base has no store for: food, tools, building materials, medicine, clothes, weapons, rounds |
| Farm | On each square of open ground that may be dug, outdoors | Dig beds there |

The points start to work when the whole module has been built. As many as you like.

## Joining rules: what fits onto what

Pick a kind, then click or drag along an outer side.

| Join | Meaning |
|---|---|
| Way through | People walk in and out here. It meets another way through |
| Wall goes on | The wall ends here, and another one can go on from it |
| Keep clear | Nothing may be put against this side |

Two modules join where both have a join of the **same kind** on **opposite** sides (north to south, east to west). The tool sets the first ones itself, from your doors and loose wall ends.

Below the joins you choose **who may join there**: "Anything that fits", or only the modules you click. Click a join on the ground to pick another one; click it once more to take it away.

With a module in your hand, it jumps onto the nearest join that fits.

![A second cabin in the hand has jumped onto the door of the first](joining.jpg)

## Keep it, and place it

Press **Keep it** and give it a name. It is now under **Yours** in every world you play. Pick it, turn it with **R**, and click to place it on your land. It goes up as see-through plans and is built one thing after the other from real materials, by the people who live with you or by yourself (Plans, "Build it myself").

A building with stairs can only be turned two ways: the game has stairs for two directions only.

To change one later, pick it under **Yours**; "Change it", "Rename it", "As a text" and "Throw it away" are at the end of the list.

## Modules survivors build by themselves

Give your module a job, and survivors who live somewhere can choose it and build it at their own place. The tool writes the name for it and tells you what is missing. The rules: [NAMING.md](NAMING.md). Follow them if you want a module of yours in the mod.

## The file, and passing it on

Every module is one small text file:

```
C:\Users\<you>\Zomboid\mod_storage\humannature\modules\<name>.txt
```

- **Give it away:** send that file. Or pick the module, press "As a text", and paste it into a chat.
- **Take one in:** put the file into the same folder and press "Look again" under Yours. Or copy the text and press "From a text".
- **Send it to us:** open an **Issue** in this repository, put the module's name in the title, and paste the text or attach the file. A picture of it helps.

The file is only read, never run, so a module can't do anything to your computer. What is in it, line by line: [FORMAT.md](FORMAT.md). An example to try: [modules/small_cabin_a1b2c.txt](modules/small_cabin_a1b2c.txt).

## What is still being worked on

- **Upper floors:** your people build the ground floor and the stairs, and lay some of the floor above. They can still get stuck at the foot of stairs they have just built. Then finish it yourself: go up, press **;**, and pick "Build it myself" under Plans.
- **Survivors who choose modules by themselves** (the [naming rule](NAMING.md)): new, and so far checked only outside the game. The names will stay as they are, so you can use them now.
- **Stand and Sit points:** the places get marked in your base, but nobody has been seen using them in the game yet.

## Something wrong?

Open an Issue and say what you did and what happened. Attach `C:\Users\<you>\Zomboid\console.txt` if you can: it says what the game was doing.

## For people who read code

Everything is in `Contents/mods/HumanNature/common/media/lua`:

- [shared/HumanNature/HN_Copy.lua](../Contents/mods/HumanNature/common/media/lua/shared/HumanNature/HN_Copy.lua): reads a building, turns it, writes and reads the file, the joining rules
- [shared/HumanNature/HN_Points.lua](../Contents/mods/HumanNature/common/media/lua/shared/HumanNature/HN_Points.lua): what survivors do with the points
- [client/HumanNature/HN_BaseCopy.lua](../Contents/mods/HumanNature/common/media/lua/client/HumanNature/HN_BaseCopy.lua): the tool on the screen
- [client/HumanNature/HN_CopyTest.lua](../Contents/mods/HumanNature/common/media/lua/client/HumanNature/HN_CopyTest.lua): its test in the game

An add-on brings modules of its own with `HumanNature.Copy.bundle(text)`.

What you may do with the mod and its files is in [LICENSE.txt](../LICENSE.txt).
