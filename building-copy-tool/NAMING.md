# Names: modules that survivors build by themselves

Any module works for you, whatever you call it. If you want it in the mod, and want **survivors to pick and build it on their own**, it needs a name that says what it is:

```
t<tier>_<job>_<maker>_<title>          t2_guard_spiff_watchtower
```

You don't have to type it. When you copy a building (or press "Change it"), scroll the list down to **So survivors build it too** and pick what it is for. The tool works out the tier, asks who made it, takes the title from the module's name, and tells you what is still missing. When everything is right, it writes the name by itself when you press Keep it.

## Tier: how good somebody has to be to build it

The tier comes from the highest skill anything in the module takes. You can set it higher, never lower.

| Tier | Highest skill in it | For example |
|---|---|---|
| `t1` | 0 to 2 | Log walls, rough plank walls, stone walls, a cooking pit |
| `t2` | 3 to 4 | Crates, rain barrels, metal fences, better plank walls, a bed |
| `t3` | 5 to 6 | Wooden stairs, good walls, strong metal walls |
| `t4` | 7 and up | The best doors, fences, lockers and shelves |

A tier says who can build it and when. It does not limit how big it may be.

## Job: what it is for

One of these words, nothing else:

| Job | What it has to have | Built by survivors now |
|---|---|---|
| `sleep` | a bed that can be built | yes |
| `water` | a rain barrel that can be built | yes |
| `store` | a Store point, on a crate or a cupboard | yes |
| `cook` | a Cook point, by a stove or a fire | yes |
| `guard` | a Guard point | yes |
| `farm` | a Farm point | yes |
| `sit` | a Sit point | yes |
| `care` | a bed that can be built | yes |
| `work` | nothing special | yes |
| `wall` | nothing special | not yet: for you to place |
| `gate` | nothing special | not yet: for you to place |

## Maker and title

- **Maker:** your short name, 2 to 16 small letters and figures. Use the same one every time. It keeps modules of different people apart and shows whose it is.
- **Title:** the module's name in small letters and figures, words joined by `_`, up to 24. The tool makes it from the name you give.

Size and direction do not belong in the name: the tool knows them.

## What is checked

A module is **ready** when all of this is true. The tool shows a plain line for each thing that is not.

1. It has a job, a maker and a title, and its tier is not lower than what it takes to build.
2. Everything in it can be built in the game. Nothing was left out when it was read.
3. It has the point or the thing its job needs (the table above).
4. Every point can be walked to from outside. Points upstairs need a staircase.
5. No other module has that name.

Tier, job and maker are also lines in the file (`tier = 2`, `job = guard`, `maker = spiff`). The name and those lines have to say the same.

## How survivors choose

They take what they lack: a bed, water, a store, a lookout. Of the modules for that job they look only at those somebody in the house knows how to build. A higher tier is worth more to them, and many hours of looking for materials make it worth less, so a big group goes for the good one sooner than somebody alone. If there is no room for the best one, they try the next. A module with walls of its own goes on their land outside, the others into a room.

They do not tear down a simple one to put up a better one. Not yet.

## Good and bad names

| Name | |
|---|---|
| `t2_guard_spiff_watchtower` | Good |
| `t3_sleep_mo9_bunk_house` | Good: a title may have several words |
| `Watchtower_v2_FINAL` | Bad: no tier, no job, no maker, and capitals |
| `t1_tower_spiff_big_one` | Bad: `tower` is not a job. It is `guard`. And `t1` only if nothing in it takes more than skill 2 |

## Send it in

Open an **Issue** in this repository with the module's name as the title, and attach the file or paste the text. A picture helps.
