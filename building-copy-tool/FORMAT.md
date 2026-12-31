# What is in a module file

Plain text, one thing a line, `name = value`. x runs east and y runs south, from `0,0` in the north-west corner. z is the floor. The first line has to be exactly this:

```
Human Nature module 1
```

| Line | Meaning |
|---|---|
| `id = my_cabin_7k2qa` | Its own name for the game: letters, figures and `_`. No two modules may share one |
| `name = My cabin` | What players see, up to 40 letters |
| `width = 3` | Squares from west to east |
| `height = 4` | Squares from north to south |
| `job = guard`, `tier = 2`, `maker = spiff` | Only for modules survivors build by themselves: [NAMING.md](NAMING.md) |
| `build = WoodenWallLvl1 n 0,0,0 1,0,0` | The game's name of a thing, the way it faces, and every place it stands at (x,y,z). As many lines as it takes |
| `stand = 1,0,0 S guard` | A point: place, the way they look (N, E, S, W, or `-`), and what for: `stand`, `sit`, `guard`, `cook`, `store`, `farm`. After `store` may come what is kept there: `arms`, `ammo`, `meds`, `tools`, `mats`, `clothes`, `drop`, `trade` |
| `socket = S 0-0 path` | A join: the side, from and to along it, and its kind: `path`, `wall`, `clear` |
| `socket = N 0-2 wall only shed_ab12c wall_log` | The same, for these modules only (their ids) |
| `carry = Bed x2` | Found furniture that belongs in it. Only named, never placed |
| `left = 0` | How many things were left out |

- A wall, a fence and a door stand on an edge: `n` is the north edge of the square, `w` the west one. So a wall on the south side has y = height, and one on the east side has x = width.
- The game puts the frame of a wall up first by itself. It needs no line.
- Anything that makes no sense is passed over. A thing that this game does not know (it came from another mod) is left out, and the card says so.
