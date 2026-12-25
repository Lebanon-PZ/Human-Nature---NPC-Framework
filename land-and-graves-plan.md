# Clearing zombies, and burying the dead

Joe, 2026-12-25: "NPCs should also clear zombies, bury dead survivors." Branch `night/land-and-graves`, cut from `night/all` (v0.3.30).

## Clearing (`HN_Cull`, goal "cull")

1. Somebody who lives somewhere sees zombies on the land round their home (25 tiles). They remember it and tell whoever of the household is near.
2. By day, if they are armed, well and rested, and it is in their nature, they go out and kill them.
3. Too many for one: they ask the others who live there. Too many for all of them: nobody goes.
4. By hand, no guns. They stop when hurt, worn out or outnumbered, when it gets dark, and when the land is clear.
5. Far away: once a day, by the numbers of the living world. It makes home safer for a day.

The fighting itself is what is there already: they are given a zombie the way friends are (`HN_Stand`, `HN_Ask`).

## Burying (`HN_Bury`, goals "bury" and "mourn")

1. When a survivor dies, those who were close to them or lived with them want to bury them. Strangers and enemies do not.
2. By day, when it is calm, one of them with a shovel digs a grave, a real one of the game's: near home, else near where they fell, and beside earlier graves.
3. They drag the body there, lay their things beside it, bury them and fill it in. Others who cared come and stand by. A few words.
4. No shovel: they look for one while stocking up. After four days they let it be.
5. Friends who travel with you do it while you stay near.
6. Far away: a grave is there when you come by, in place of the body.

## Joining it with the body dump on main (`HN_Zone`)

- The dump's goal is "clear"; these are "cull", "bury" and "mourn".
- `HN_Zone` should leave a body alone when `HN.Bury.keeps(corpse)` says so.
- Both drag a body the same way. When `HN_Zone` is there, `HN_Bury` uses its drag.

## Not in it

Clearing other people's houses or streets for good, burning bodies, a cross with a name, funerals with everybody.
