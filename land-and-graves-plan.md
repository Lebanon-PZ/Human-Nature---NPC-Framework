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

## Piling, burning and watching (`HN_Pyre`, goals "pile", "burn", "firewatch", "fromfire")

Joe, 2026-12-25: "And they clear dead zombies nearby, pile them, and burn them, as long as they aren't close enough to anything else to start a big fire. Someone watches the fire with water to put it out if it goes bad."

1. By day they look round home (22 tiles) for dead zombies, a few squares a second, every two hours. Only zombies three hours dead or more (time for you to look through them). Never a survivor, never one you drag, never you as you walked after death (all your things are on that one).
2. Two people drag them, one at a time each, onto ONE square: in the game one burning square burns every body on it, so a pile needs only one small fire. At most 12.
3. The place, 9 to 28 tiles from home, the nearest that will do: short grass or sand (no dirt, clay or paving within 3 tiles: they take no strength from a fire; no tall grass or bush within 2: they feed it), no tree, crop, container, generator or lying thing within 4, and no building, car or grave within 6. That is more than fire can cross on short grass (one square, three round an old pile). No such place: nothing is piled and nothing burnt. Looked at again the moment before it is lit.
4. Lighting takes 0.1 litre of petrol and one use of a light. The light may be lent by somebody at home. No petrol: the pile lies there, and they pick petrol up when they find some.
5. First somebody with a litre and a half of water or an extinguisher stands at the side the wind comes from, the water in their hands. Nobody has water: no fire.
6. They stay until all is out. What catches beside it they put out (a litre a square). Three squares: another with water is called. Nine: everybody runs. If they are hurt, fall or have to run, somebody else takes over.
7. It is lit only while you are within 33 tiles. It never burns where nobody is: you go more than 45 tiles off, or it burns longer than two minutes: it goes out. After a save somebody goes back to it.
8. Far away: on paper only.
9. The world lets nothing burn (sandbox or server): nothing is noted as burning, and they try again a day later.

Call rate: once a second; 170 squares a second for 12 seconds every two game hours while looking; 121 squares a second, by two of them, for the half minute that it burns.

## Joining it with the body dump on main (`HN_Zone`)

- The dump's goal is "clear"; these are "cull", "bury" and "mourn".
- `HN_Zone` should leave a body alone when `HN.Bury.keeps(corpse)` says so.
- Both drag a body the same way. When `HN_Zone` is there, one drag should serve both.
- `HN_Zone` moves a body with `setCurrent` only. It needs `setSquare` as well, or the body stays on every square it was dragged over (after a save it lies there many times). `HN.Bury.move` does it right.
- When you have marked out a dump and they may use your base, `HN_Pyre` carries nothing itself and burns what lies on the dump, with the same rules for the place.

## Not in it

Clearing other people's houses or streets for good, a cross with a name, funerals with everybody.
