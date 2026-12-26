# Cars: riding along, and survivors who drive

Written 2026-12-25 at Human Nature v0.3.41, on branch `night/driving`.

Joe, 2026-12-25: "Also, driving. We need driving." "I don't want to spawn cars. Cars are also risky. Groups weigh when they drive them based on need and wealth." "Try real, and if we can't smooth it out, we fake it. The issue is getting them to drive. I want that."

## Where it stands (2026-12-25, v0.3.46): paused, read this first

Joe, 2026-12-25: "drivings gonna need some work with fable. so when drvings current work wraps up, lets pause that to finish other stuff". Driving is paused here. Nothing below is being worked on.

### The first thing to fix when driving starts again

Joe, watching the drives: "Drivers getting stuck on cars and light poles and furniture". And the spot: "There's a motel, lot of bedrooms, 2 stories. Light pole is near the corner when he tries to cut it".

**The spot to reproduce.** The test place is `go:10910,9780` in the self-run: the motel (its office is at 10910..10913 x 9743..9749) and the road beside it. The Road test sets its car down at 10925,9783 and drives south. The lamp post that stopped the first road drive stands at 10929,9819 (`lighting_outdoor_01_16`); the car stood against it at 10929.4,9817.2. Whether that is the same pole as the one at the motel's corner has not been checked: stand at the motel corner and run the Road test, and use that as the fixed test spot.

| What | Does the driver see it today? | What the car does when it touches one |
| --- | --- | --- |
| **Another car** | Yes, where its outline covers a tile (`Drive.inWay`: `getVehicleContainer`), by the look ahead and by the way-finder. But only three tiles abreast are looked at, and two cars side by side need four: a parked car one tile outside that strip is clipped. | Scrapes along it at walking pace under full push (seen: 5 to 9 km/h for ten tiles, run 4), or stands and is "stuck" after four seconds (`Drive.STUCK_S`), then the driver gets out. |
| **A light pole** | Since v0.3.45, yes (`Drive.inWay` reads the things on a tile for `lighting_outdoor_`). Before that, no: that is the pole of the first road drive. The same three-abreast limit holds: a pole at the inside of a corner is clipped when the car is a tile off its line, and it is up to 1.6 tiles off in a corner. | Stops dead against it, "stuck" after four seconds. |
| **Furniture** (benches, bins, mailboxes, chairs, tables) | Only what a person cannot stand on (`Body.isStandable`). **Not** the things a person can walk past but a car cannot: the game gives a post of its own to every movable thing and to some sports posts (IsoChunk's physics shapes: `isMoveAbleObject`, `recreational_sports_`), and `Drive.inWay` does not read those yet. | The same: scrape or stuck. |

**Where in the code.** `HN_Drive.lua`: `Drive.inWay` (what counts as in the way), `Drive.ahead` (three tiles abreast, going by on the free side), `Drive.look` (stuck, blocked), `Drive.corners` and `Drive.think` (how far off its line it runs in a corner). `HN_Lane.lua`: `kind` (what a tile costs), `Lane.BESIDE` (only a cost for driving right beside a thing, not a ban).

**What would fix it, in order.** (1) Read every thing the game makes solid for a car, not only lamps (movables, sports posts, player-built things). (2) A car is two tiles wide: look five abreast, and make the tile beside a thing no way at all in the way-finder where there is room to keep off. (3) Scraping: far slower than it means to be for some seconds is "stuck" too, and then back up and try again instead of getting out. (4) Hold the line better in a corner (slower in, or steer for the inside of the lane).

### What passed in the game (self-run, single player, debug on, the motel spot)

- **Ride test:** two who are with you get in by their own doors, are carried along as the car rolls, get out when you do. Passed five times. Two shapes shown in the seats.
- **Drive test:** no key and no hands for the wires: it will not go for them; hotwired; the driver waits for the one who is with them; stops 2.7 to 3.8 tiles short of somebody standing in the way; goes on; takes the corner within 0.9 tiles of the line; stands 0.4 tiles from the end; both get out; the tank is emptier. Passed four times; failed once, and that was the way-finder cutting straight across the L (mended: the way is worked out stop by stop).
- **Car test:** 41 parts the same after the car was taken out of the world and set down again. Passed once.
- **Road test:** passed once, on the last run: 101 tiles down a real road in 28 seconds, 39 km/h at most (the map calls it town). Before that it failed three times: against the lamp post; stopped in front of a wall the map's line led into; no way found by the way-finder (it looked at too much ground at once).

### What did not pass, and why

- **Trip test** (two drive off on a trip, out of the loaded ground, and come back). Out worked once: they took their car, drove to the edge, and car and both people went on, on paper, with the tank written down. Coming back in has never been seen to work: the first time the test did not wait for the game hour that lets them come on (mended in the test); the second time the drive out stopped in front of a wall and they got out and walked. So the whole round is **not proven**.
- **72 km/h** has never been reached in the game: every drive so far was in town (43 km/h at most). How the pushed car handles at speed, and whether it still stops for somebody, is desk work only.
- **Frames.** In the minutes the tests ran, the mod's own log showed single frames of 0.8 to 1.1 seconds. The tests' own set-up is the likely cause (a search for open ground, eight road routes worked out at once), but it has not been told apart from the way-finder (`Lane.STEP`, now 80 tiles a go). Measure before switching anything on.
- **The front wheels** are not turned: a Lua mod cannot reach that. (The main chat passed on Joe's answer, "Rolling wheels are fine"; it did not reach this chat in his own words.)

### Is it safe in the joined build?

- **Riding along in the player's car: yes.** It is on (`Ride.ON`), passed every time, and does nothing while nobody rides.
- **Survivors taking a car for trips of their own: no, not yet.** It is switched **off** as this branch stands: `Wheels.ON = false` in `HN_Wheels.lua`. That one switch turns off taking a car, trips on paper by car, and the car going on paper with its owner. Riding along and the tests are untouched by it. Turn it on only after the Trip test has passed and the three stuck cases above are mended.
- The driving itself (`HN_Drive`) only runs when something starts a drive: today that is the tests, and `HN_Wheels` when it is on.

### What comes next, when it starts again

1. The stuck cases above, at the motel corner.
2. The Trip test until it passes: out, back, the same car.
3. A long open road at 72 km/h: speed, corners, stopping.
4. Then switch `Wheels.ON` on, and go on with the plan: fuel as wealth, going round what is in the way, where far-away groups get a first car (Joe's call 4 in section 6).

## 1. In very simple words

- **No car is ever made from nothing.** Survivors use cars that really stand in the world. A car that is taken is gone from its place, and a car that is driven stays where it was left.
- **A car has to be got going**, as for a player: a key or a hotwire, fuel, a live battery, an engine that works, and somebody at the wheel.
- **A car is a risk.** The engine is heard a long way off by the dead and by other people. A crash hurts whoever is in it. A car can break down, run dry, be taken.
- **Whether to drive is weighed.** How much the trip matters, how far it is, how much fuel there is to spare. A poor group walks and keeps its last can. Nothing is decided by a fixed number.
- **Three stages.** D1: people who are with you ride in your car (built). D2: one of ours drives a real car along a way (built). D3: they choose when to drive, and far-away groups use cars too.

## 2. What the study found

Two studies, both read only (2026-12-25). The full notes are private and are not in this folder.

### 2.1 What the game allows (read from the game itself, 42.23)

- **The game can seat anybody, but only a player survives it.** A body put in a seat the game's own way rides along and is hidden, like a player. But on a hard crash the game hands out wounds to everybody in a seat, and our bodies have no wound sheet of the game's kind: the game breaks at that moment. Its only ways round are a debug switch and turning crash damage off for the player too. So our people are **not** entered in the game's seat list.
- **Nobody in a car is drawn.** The game hides everybody in a seat, the player too. A survivor in your car looks exactly like you do in it: not there. "Seeing them sit in the car" is not something the game does for anyone.
- **The game has a plain "do not draw this one" switch** for any character, and a car does not run over a character that belongs to a car. Those two are enough to keep a real body inside a car.
- **The game drives a car only for a player at the wheel.** Pedals, wheel and gears are read from the keyboard or pad and nothing else; a mod cannot reach them. There is no "driven by the computer" switch. With nobody at the wheel the game puts the brake on every moment.
- **What a mod can do to a car:** start and stop its engine, switch on its cruise control, push it with a force, or set it down a little further on. It can read everything about it: fuel, battery, engine, key, locks, speed.
- **The engine draws the dead by itself**, driver or not. Louder with more revs.
- **A save does not keep who sits where** except for players. We keep that ourselves.
- **Multiplayer:** the game tells other players only about players in seats. Who of ours sits where has to be sent by us. Later.

### 2.2 What other mods do (as a player meets it)

- One big mod seats its people the game's way and switches crash damage off for everyone while they ride. Its cars are made from nothing and driven by pushing them along every moment. It works, and it needed a road map of its own, a way-finder for cars, and four separate watchdogs that put things right again: cars that sink or stall, crews that sit in a car forever, people left standing inside the car, cars that turn up facing a wall.
- Another makes followers vanish near the car and turn up beside you when you get out. Its second car slides along exactly where yours drove.
- Another has traffic that only goes dead straight, and is made and deleted at the edge of sight.
- One mod drives properly, but it is not a Lua mod: it changes the game's own code. Not open to us.

### 2.3 How ours will be better, as a player sees it

- No car out of thin air, and none deleted. Every car was standing somewhere, and stays where it is left.
- People get in by a door: they walk to it, it opens, they are in, it shuts. They get out by it again when the car has stopped.
- Nobody boards a moving car. If you drive off before they reach the door, they are left behind, as people are.
- A crash hurts them by the same rule that hurts you, and by the same setting.
- A seat is a seat: more friends than seats, and somebody says there is no room.
- Driving is weighed against walking, by need and by what they have.

## 3. D1, riding along (built, v0.3.42)

`HN_Ride.lua`. Whoever is with you (HN_Party) and sees you in a car comes to it.

- **Which seat:** a seat that is fitted, empty of people and of things, not the wheel, and not promised to another; of those, the one whose door is nearest to them. A door that is blocked is no way in.
- **Who comes:** whoever is with you and knows where you are: sees you, or hears you close by. Somebody who lost sight of you comes along the way you went, as ever, and finds the car at the end of it.
- **Getting in:** they walk to the spot outside that door. At the door (on that tile or the one beside it, no wall between), with the car standing (under `Ride.SLOW`, 2 km/h), the door opens, they are in, the door shuts. A locked door is unlocked from inside: you let them in.
- **In the car:** the same body, kept in the car and not drawn (the game draws nobody in a car). It is carried with the car four times a second. Their thinking on foot rests: no fleeing on foot, no going to look at a noise, no walking off for a drink. Hunger, thirst and tiredness go on, and a wound can be bandaged in the seat.
- **Getting out:** when you are out, or they are no longer with you, and the car stands. The door opens, they stand outside it, it shuts. A way out that is blocked, or somebody standing there: across the car and out by another door; with none, the nearest free ground. If you take their seat they move over, and with no seat left they get out.
- **A crash:** when the game hurts you in a crash, everybody of ours in that car is hurt by the same strength (`Ride.crash`; the hook for belts, luck and the like is `Ride.hurtMore`). With crash damage switched off in the game's settings nobody is hurt, you or them.
- **No room:** they say so, once, and stay behind as before.
- **Saved:** who rides in which car and seat is kept (`rec.ride`). After a load they are in the car again if that car stands within a dozen tiles of where they were; if not, they stand where they were.
- **If the game takes the body away** while they ride, they ride on without one and get a new one at the door when they get out. This is also the fake, should the real body not hold up: one switch, `Ride.BODY`.
- **Hooks:** `Ride.would(rec, st, car)` (will they get in at all), `Ride.hurtMore`, `Ride.changed(rec, what)`.
- **Call rates:** for somebody whose companion is in a car, once a second: a handful of reads of the car, and a walk order only when the door has moved. While anybody rides: four times a second each, two reads of the car and at most five calls to move the body; once a second each, a look at whether to get out. With nobody riding: one empty table looked at. Nothing every frame.

**How the player sees it:** the world shows it (they walk to the doors, the doors open and shut, they are gone into the car and come out of it by the door again); they say it when there is no room.

**Not in D1:** talking to them while you both sit in the car (the talk window and the wheel are closed in a car today); the game's seat picture showing them; them eating or drinking in the seat; the dead going for people in a car; more players.

## 4. D2, one of ours drives a real car (built, v0.3.43)

`HN_Drive.lua`. The question was: can a car be made to go down a way, round a corner and stop, smoothly, with one of ours at the wheel. It can, the real way.

- **How the car moves:** it is pushed, every frame, along its own nose: a real car on its own wheels, engine running, brake off. It rolls, bumps and crashes as any car does. Turning is a sideways push at the nose, which is what front wheels do. Slowing is a push against the roll. The game's own brake is only put on when the car stands: on at speed, it stops a car dead.
- **What was measured in the game first** (a car of 1,110 kg, the test's own): from rest to 28 km/h in nine tiles; a quarter turn in four seconds at 22 km/h; straight as a ruler until it met a shop wall, which is how we learned that the game sets a parked car down some degrees off the line it was asked for.
- **How it steers:** for the point four and a half tiles on along its way. The more the nose is off that point, the harder the sideways push and the slower it goes. It slows toward the end of the way and toward whatever is in it, and never backs up.
- **What is in the way:** four times a second it looks along the next tiles of its way, three abreast: a wall or fence, a thing, a tree, another car, you, one of ours on foot. It slows and stops short of it (`Drive.GAP`, 3.6 tiles from its middle), waits (`Drive.WAIT_S`, 25 s), and then gives up. The dead are not waited for.
- **Stuck:** pushing and not moving for four seconds: it stops pushing. Nothing is ground along a wall.
- **The driver** is a rider in the driver's seat (`rec.ride.drv`). `Drive.take(body, rec, st, car, path)`: in at the wheel and off. When the drive is over they get out, once the car stands. If you get in at the wheel, the car is yours and they are a passenger.
- **Ends:** there, blocked, stuck, taken (you took the wheel), gone (the car is gone), stopped. `Drive.over(c, why)` is the hook; D3 decides what they do next.
- **Tests:** "Drive test" (K, Cars page): somebody walks to the wheel of a car the test made, drives 22 tiles, stops for somebody standing in the way, goes on when they are gone, takes the corner, stands at the end, gets out. "Road test": you ride beside them for a hundred tiles down a real road, by the mod's own map of the roads (`HN_Roads`).
- **Cost:** every frame, for each car that is driven: about ten calls to the game and some sums. There is no way round every frame: a push that comes four times a second is a car that hops. With no car driven nothing runs every frame at all (the hook is put on with the first car and taken off with the last). Looking ahead: four times a second a car, up to 36 squares.
- **Hooks:** `Drive.over`, `Drive.speed(c, kmh)`.

- **How fast** (v0.3.46; Joe: "45mph seems reasonable, and they slow down for turns"): `Drive.KMH` 72 on an open road, times `Drive.TOWN` (0.6) where the map says town. By the person (`Drive.pace`): a careful one slower, a bold one faster. By the reason: getting away, 1.3 times as fast, and 1.3 times as fast into a corner as is wise, which is where a crash comes from. A square corner is taken at `Drive.CORNER` (3.4 m/s, about 12 km/h), a gentler bend faster; bends close together count as one corner; they slow in good time (`Drive.corners`).
- **The way keeps to the road** (v0.3.46, `HN_Lane.lua`): the stops `HN_Roads` gives are far apart and the line between them can cross a pavement or a lamp post. So the way is worked out over the ground itself, tile by tile, about a hundred tiles at a time, in the background: road tiles cheap, other ground dear, what is in the way no way at all, then pulled into a few long legs. The driver waits a moment at the wheel for the first stretch.
- **Heard** (v0.3.46; Joe: "you have to hear when they accelerate"): the engine's speed is set each frame, higher with the car's speed and with the push, so it rises as they pull away.
- **Seen** (v0.3.46; Joe: "even something as simple as a silhouette will work for the driver"): a dark head and shoulders is drawn at the seat of everybody of ours in a car (`HN_RiderShade.lua`). It is a picture over the world: it does not hide behind the roof.
- **The front wheels do not turn** (Joe: "Wheels have to turn"). Not done, and not for want of trying: the angle the game draws the front wheels at is read back from its own wheel physics, and the only thing that sets it is the game's pedals-and-wheel code, which reads the keyboard or pad of a player in the driver's seat. A Lua mod cannot call it or write to it. What would do it: a small Java patch (the same kind of thing as ZombieBuddy), which would also let them steer by the wheels instead of being pushed. That is Joe's call: this mod is Lua only.

**How the player sees it:** the world shows it: somebody gets in at the wheel, a dark shape in the seat, the engine starts and rises, the car drives off down the road, slows for the corner, stops for a person, stands, and the driver gets out.

- **A car as a player has it** (v0.3.44, `Drive.goes`): it will only go for them with fuel, a live battery, a working engine, and a way to start it: the key in it or on its door, a hotwired ignition, the world's easy-use setting, or hands that can hotwire it by the game's own rule for a player (Electrical 1 and Mechanics 2, or a burglar). Hotwiring takes `Drive.HOTWIRE_S` (12 s) at the wheel and leaves the car hotwired for anybody. They do not get into a car that will not go for them.
- **Fuel:** a push burns none of the game's, so the tank is emptied by our own sum: a full tank lasts `Drive.TANK_TILES` (3,000) tiles. Dry on the way: the car stands where it is.
- **Passengers:** the driver waits for those who are with them to get in, `Drive.BOARD_S` (25 s) at most. They get out when the driver does.
- **A crash:** with a player aboard the game says so itself (D1). With none, a car that loses more than `Drive.CRASH_KMH` (13 km/h) in a quarter second has crashed, and everybody of ours in it is hurt by the game's own sum for a player.

**Not in D2:** going round what is in the way, or backing up; a key carried in a pocket (`Drive.hasKey` is the hook); the engine's sound does not rise with the speed; lights only at night; more players.

## 5. D3, when they drive

Built so far: the rules of a car (v0.3.44, section 4) and the same car out of the world and back (v0.3.45, `HN_Car.lua`, below). The rest is planned here, in the order it will be built.

**The same car, out of sight (built, `HN_Car.lua`).** The game keeps a car going only where ground is loaded. A car driven out of it is taken out of the world as it is and written down (`Car.take`): make, colour, rust, key, every part with its state, the fuel, what lies in the boot. It is set down again where its driver leaves it (`Car.put`). Never one more car in the world than there was, and never one less. A car left where nobody is waits on the world's list and is set down when that ground is loaded and no player is near enough to see it appear (`Car.leave`, `Car.step`).

**Built in v0.3.45 (`HN_Wheels.lua`), desk-checked; the parts that need the edge of the map are not yet proven in the game:**

1. **A car goes with whoever has it.** One rule: somebody on paper who has a car (`rec.car`) has it parked where they are. When they lose their body out at the edge of the loaded ground (not at a save), their car near them goes on paper with them, unless a player could see it go; when they get a body again it is set down where it stood (`Wheels.parked`, `Wheels.built`).
2. **A trip by car on paper** (`Wheels.paper`, asked by `HN_Travel`): five times the ground an hour that walking covers (`Wheels.RATIO`), the legs spared, the tank emptied by the same sum as real driving. Dry: the car is left where it stands, and they walk on.
3. **Through your part of the map.** Somebody on a trip who gets a body with a car on paper is set down at its wheel and comes driving down the road, those who are with them in the seats. A drive that comes within `Drive.EDGE` (9) tiles of the edge of the loaded ground, with no player aboard, ends as "edge": car and people go back on paper (`Wheels.offEdge`).
4. **Taking a car** (`Wheels.travel`, asked by the goal "travel" once a second): one they can see within `Wheels.SEES` (25) tiles, that will go for them (`Drive.goes`), that is nobody's: not a player's (a car a player has sat in is marked) and not one somebody else means to take. Weighed (`Wheels.weigh`, HN_Grey): for it: how far, how much they carry, how hurt or tired they are, how many go, and a trip that cannot wait; against it: the fuel they would be left without (under `Wheels.KEEP`, 35 in 100 of a tank; a tank that cannot make the trip counts most; getting away, it counts for little), the dead along the way, a cautious nature.

**Still to build:**

5. **Fuel is wealth.** Counted in what a group has, carried in cans, traded, siphoned, fought over. Filling up before a trip.
6. **Going round what is in the way**, and backing up. Today: something at one edge of the way is gone by on the other side; anything else is waited for, then they walk.
8. **A test of the whole round** in the game: out over the edge on paper, and back in driving.

## 6. Joe's calls

0. **The front wheels.** You said they have to turn. From Lua they cannot be reached (section 4). The choices: (a) leave them straight; (b) allow one small Java patch for this mod, which makes them turn and lets the car steer by its own wheels; (c) fake the car (set it down a little further on each moment), which does not turn the wheels either. Everything else you asked for is in: the engine is heard speeding up, there is a silhouette, they do about 45 mph and slow for turns, by who they are and why they drive.

1. A locked door is opened from inside for a friend (assumed: yes).
2. Who drives when you and they both want to go somewhere: asked by the wheel of orders ("drive me there"), or their own choice? (D3; nothing assumed yet.)
3. People with no seat stay behind and lose you, as before (assumed). Other ways: they run after the car for a while; you are told before you drive off.
4. **Where do far-away groups get their first car?** A group you never see cannot take a car the game has not made yet (the game makes the cars of a place when you first go there). Three ways: (a) only near you: a group has a car only if it really took one where ground was loaded, so cars are rare among strangers at first; (b) a claim: on paper a group "finds" a car in a town, and when you first come to that town one of the cars the game puts there is taken away, so the count stays right; (c) both. Nothing is built for this yet.
5. A car that leaves your sight is taken out of the world and set down again where it is left (section 5). It is the same car, but its boot keeps things by kind and number only: a half-eaten tin comes back whole. Good enough?
