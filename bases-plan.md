# Bases: claiming, building, and other people's

Written 2026-12-25, at Human Nature v0.3.9, from Joe's order of that night: "base claiming (like jeems extension, I want a ui like it) and base building both PC base and NPC base using ghost builds for PC base and modules for PC base and NPC bases". Each stage: built, checked on the desk and in the game, one commit, one lesson. Everything organic: a base is a house somebody lives in, and it grows because somebody does the work. Nothing appears by itself.

## What a base is

A name, one or more **grounds** (rectangles on the ground), and the **buildings** that stand in them. Inside it **parts**: rooms to sleep in, stores (a cupboard and what belongs in it), guard posts. Later: plans of things to build. Saved as `Store.houses("base")[id]`.

It joins what is there already. The house you live in with others (`HN_House`), "your base" for looking round (`Feud.yourBase`) and the larder (`HN_Larder`) all ask `HN_Base` as well, so nobody has to be told twice.

## Stages

| | Stage | What you can do then | Code runs |
|---|---|---|---|
| B1 | **Claim** | Open the base window with a key, make the house you stand in your base with one press, or draw its grounds on the ground; add land, rename, give it up; see it on the ground and on a small plan in the window | Only while the window is open or you draw |
| B2 | **Parts** | Mark sleeping rooms, stores by kind, guard posts. The people who live with you use them: food into the food store, a watch at the posts | On marking; for those who live there with the goals they have |
| B3 | **Ghost builds** | Choose a thing from the game's own list, place it as a ghost, many at once; build it yourself or let friends build it with real materials, tools and time. Too much for one go: several trips, laid down at the site | Drawing while ghosts are in sight; a friend's work once a second |
| B4 | **Modules** | Place a whole ready-made piece (a gate, a watch post, a fence corner) as ghosts in one go | On placing |
| B5 | **Other people's bases** | Households make their place better over days with the same modules: boarded windows, a fence, a store. Seen being done when you are near; on paper when far | Once a game hour for each household |

## How it is used: the base mode

The first version was a window: a list, a small map, numbered lines. Joe, the same night: "That UI is awful, look at jeems extension with its nice tabs. Look at rimworld with its nice ui. Look at fallout 4 with its mechanics". So it is not a window now but a mode you stand in (`HN_BaseMode`):

- **One key** (semicolon at first, in the options) in, the same key or Esc out. The world stays in sight and you walk about in it.
- **Along the foot:** tabs (Build, Zones, People, Stores, Plans, Land); in each, pictures in a grid; for building, its kinds down the side. At the right a card about the one you point at: what it takes, how much of that there is, who can do it.
- **At the left of the dock:** the base, its numbers and its floor plan. **Over the dock at the right:** what there is to build with. Everything that lies or is stored in the base counts, and what you carry.
- **Top right:** what is wrong or missing. Point at a line and the place lights up.
- **On the ground:** you place things where they go. Drag a wall both ways: all four sides of a room. R turns, X takes plans away, the right button puts down what is in your hand.
- **People to things:** pick a person, click a guard post: it is theirs.
- Colours as in `ui-plan.md`: ember only on what is in your hand. No right-click menus. With a controller: shoulder buttons for the tabs, the pad for the pictures and the mark on the ground.

## More like Jeem's (2026-12-25, v0.3.31 on)

Joe: "I want it more like jeems, but don't remove features. Needs to be pretty and sleek". So the mode stays (the world is the screen), and it gets what his extension has and ours lacked:

| | Stage | What you can do then |
|---|---|---|
| B6 | **Land and look** (v0.3.31) | A main area and a yard; resize, take land off; the floor plan always at the left; the new look |
| B7 | **Stores and rooms** (v0.3.32) | A store for each kind of thing, a drop box that is sorted; the crew's beds, a sick bay, rooms that are only yours; posts with names, a patrol; the alarm |
| B8 | **Work** (v0.3.32) | A dump for the dead, a woodlot, and work to give people |
| B9 | **The hub** (v0.3.32) | An overview with news, and hours of the day for each of your people |
| B10 | **Dealing with others** (v0.3.40) | A tab for trade: swap with whoever is near, send people to a group you know (trade, gift, ask, peace, warn, demand, raid); a trade stall; a garden |
| B11 | **One press** (v0.3.42) | The house looked over and everything suggested, shown before anything is marked; your people plan the rest; what happened while you were out; why they do what they do |
| B12 | **Work by numbers** (v0.3.43) | Who does what first, 1 to 4 or never; the stores as a list that can be sorted; whole pieces by what they are for |
| B13 | **Your own modules** (v0.3.48) | A building copied in the game and kept as a module; points for people in it (stand, sit, guard, cook, store, farm); which module joins which, and where; one text file each, to pass along |
| B14 | **Names survivors go by** (v0.3.49) | `t<tier>_<job>_<maker>_<title>`: a module with a job and everything it needs is chosen and built by survivors at their own place, by what they lack and what they know how to build. The rule: `building-copy-tool/NAMING.md` |

Joe, the same day: "keep making it a little more like Jeems, needs more functionality. This ui is the hub of your entire base, trading, etc". Trading with other groups needs the groups work of the night (`night/all`): its engine is done and has no screen. That tab is built where the two are joined.

What each mark does is written at the top of `HN_Zone.lua`. No mark is a label only. Left out, because nothing would come of it yet:

- **Kitchen and garden:** cooking and gardens came with another build (`night/all`); a mark for them belongs there, when the two are joined.
- **Trade stall:** the same: trade between groups came with that build. `Zone.storeFor(base, s, x, y)` finds a store by its kind; a kind of its own is one line in `BM.ZONES` and one in `Base.MOST`.
- **Compost:** what is rotten stays where it is.
- **Shifts by the clock:** six turns of four hours, as before.

- The base's name, numbers and plan are at the left of the dock now, and what there is to build with is a strip over it. The box at the top left is gone.
- Where main area and yard overlap it is main. The land has to hang together; one main piece always stays.

## My choices (Joe's to change, at the top of `HN_Base.lua`)

- No signs to be crafted, no cost: claiming is saying "this is mine". (Signs were his earlier idea; they can come on top.)
- Grounds from 3 to 60 tiles a side, together no more than 8 rectangles; bases may not overlap; no limit on how many bases.
- "This house": the building and three tiles round it.
- A base is not on a floor: it is the ground and everything over it.
- **Prefabs are built realistically** (Joe, 2026-12-25: "When I do incorporate prefabs, it's built realistically"): a prefab is a list of plans in order. People build it one object at a time, from real stock, with the skill and the time the game asks. It can stop anywhere and stay half built.
- Watch: the day in six turns of four hours, a third of the people at most; a post you gave somebody is theirs two turns out of three.
- Building: by daylight, by whoever has the skill (the game's numbers), after needs and watch. A wall wants its frame first: planned as both.
- Your people never break a window of your base to get in or out.
- Other people (B5): what they want is weighed (`Settle.wants`), one wish at a time, from the same ready pieces. Hours of work far away are one saved number; they are turned into things only out of your sight.
- The prefab workshop also made a planner for bigger bases that grow square by square, with a fence that follows cars, hedges and houses (`HN_Grow.lua` in its hand-off). It is not in the mod yet: it keeps tens of thousands of numbers for each base in the save, and small homes of one to four people do not need it. When groups get big it is the next step (its own hand-off notes say how).
- The big camps and compounds of the workshop are not in the mod either: they are laid out as whole rectangles, and nothing here appears whole.
