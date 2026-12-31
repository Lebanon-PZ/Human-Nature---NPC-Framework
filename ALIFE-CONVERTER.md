# From A-Life to Human Nature, on a world you already have

For a single player world that was played with A-Life. It lets you switch A-Life off and go on with the people you know.

## How

From the main menu: **Human Nature: a world you have**.

1. Pick the world. Those with A-Life among their mods say so.
2. Pick how its people should be: the same presets and settings as for a new world.
3. Make a copy of the world. Human Nature can't do this for you: the game lets no mod copy a save. It opens the folder, tells you what to do, and looks whether a new folder has appeared. It can't check that the copy is complete, so wait until the copying is done. (A world from an older version of the game is also copied by the game itself when it converts it, to `<name>_backup`; it writes over an older one of that name.)
4. On the game's own Load screen change that world's mods: A-Life and its add-ons off, Human Nature on. **Leave every other mod as it is.** Without its map mods a world may not open; without a mod that gave your character a trait, the game can not load the character. (A-Life itself adds no traits.)
5. Load it. A screen asks whether to bring A-Life's people over, and says how many would come. Nothing happens before you say yes.

You can also skip the menu tool and just switch the mods: the question comes up all the same.

Too far from some of them? Go near and ask again: Options, Mods, Human Nature, "Bring people over from A-Life". As often as you like; nobody comes twice.

A line for every person, brought or not and why, is written to `Zomboid/mod_storage/humannature/HumanNature_alife.txt`.

## The rest of the world

The first time a world is played with Human Nature it gets its own people, as a new world does, as many as you picked. Those who came over from A-Life count toward that number. It happens once: bringing people over again fills nothing a second time. Say "not now" and the world is filled all the same.

## What comes over

- Who: those who followed you, the group you joined, and everybody friendly or neutral within 300 tiles of you with the rest of their group.
- Their name, and where they stand.
- Their weapons and what they carry, as worn and as loaded as it was, as far as the game knows the thing and they can carry it.
- Whether they like you or are wary of you, roughly. Whether you know their name.
- Who they were with.
- Their house, if it stands on this map and nobody has it now.

## What can't come over

- Clothes and exact face. A-Life does not save them. The first name decides between man and woman; a name that says nothing is decided by chance.
- What A-Life made of them (soldier, raider, doctor ...), their skills, orders, wounds and health. Human Nature gives them a trade, traits and a nature of its own.
- Loose rounds A-Life only counted, and parts fitted to a gun.
- Things from mods you no longer use, broken things, and what is too heavy for them. The log names each.
- Factions and where you stood with them, outposts, far squads, captives, missions, radio contacts, news, cars, and the stores of a house.
- Anybody dead, anybody who hates you, anybody A-Life never wrote into the save (it leaves out most passers-by).
- What add-ons for A-Life kept.
- Multiplayer worlds: not yet.

## What to look out for

Where A-Life's people stood when you last saved, the game may have left ordinary zombies. Nothing marks them as A-Life's, so the converter can't tell them from the dead who belong there, and it leaves them alone.

## The seven rules, and where each is kept

| Rule | How |
|---|---|
| Conservative | Nothing without your yes. In doubt a person is left behind and counted. |
| Keeps the source | A-Life's data is only read. Nothing of it is changed or removed, so you can go back to it; it will not know what happened since. |
| Overwrites nothing silently | It only adds. A house somebody has, a base, a household of yours, a survivor who is here: left as it is, and the log says so. |
| Logs every conversion | One line per person, and a sum at the end. |
| Validates | Every record is checked before, every survivor after. One who fails is taken out again whole, and logged. |
| Repeatable without doubles | A-Life's own id of a person is kept on ours. Who is here is left as they are now; who has died since stays dead. |
| Says what can't come | On the screen, in the log, and here. |

At most 450 people live in a world, however they came. Those near you come first; the log says who found no room.
