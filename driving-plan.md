# Cars: riding along, and survivors who drive

Written 2026-12-25 at Human Nature v0.3.41, on branch `night/driving`.

Joe, 2026-12-25: "Also, driving. We need driving." "I don't want to spawn cars. Cars are also risky. Groups weigh when they drive them based on need and wealth." "Try real, and if we can't smooth it out, we fake it. The issue is getting them to drive. I want that."

## 1. In very simple words

- **No car is ever made from nothing.** Survivors use cars that really stand in the world. A car that is taken is gone from its place, and a car that is driven stays where it was left.
- **A car has to be got going**, as for a player: a key or a hotwire, fuel, a live battery, an engine that works, and somebody at the wheel.
- **A car is a risk.** The engine is heard a long way off by the dead and by other people. A crash hurts whoever is in it. A car can break down, run dry, be taken.
- **Whether to drive is weighed.** How much the trip matters, how far it is, how much fuel there is to spare. A poor group walks and keeps its last can. Nothing is decided by a fixed number.
- **Three stages.** D1: people who are with you ride in your car. D2: one survivor drives one real car down a road (the proof). D3: they choose when to drive, and far-away groups use cars too.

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

## 4. D2, one survivor drives one car (next: the proof)

The question is only this: can a car be made to go down a road, turn a corner and stop, smoothly, with one of ours at the wheel.

- **First try: push the real car** along with a force each moment, with the engine really running. The car stays a real car: it rolls on its wheels, bumps, crashes, makes its noise, burns fuel by our own sum. The brake the game puts on an empty wheel-seat has to be let off.
- **If that cannot be made smooth: set the car down a little further on** each moment, along the road. It glides; a crash has to be worked out by us.
- **Test:** a "Drive test" button: the nearest car that can run, a survivor walked to its wheel, 40 tiles of road, a stop. It measures how far it got, how far off the line, how fast, and counts the game's errors.
- **Hard parts, named:** the brake on an empty seat; steering by pushing at nose and tail; not hitting things (a look ahead along the road, a few squares, a few times a second); stopping where meant; the game's own fast-forward.
- **Cost:** a driven car needs something every frame, there is no way round that: a push that comes four times a second is a car that hops. About ten calls a frame for each car driven near a player, and none at all otherwise. Few cars are ever driven at once, and none far away (section 5).

## 5. D3, when they drive (after D2)

- **Finding a car:** only one they have seen (knowledge from sight), and can get going: key in it, a key they carry, or the skill to hotwire it.
- **Weighing it** (HN_Grey, no fixed number): for: how far, how much is to be carried, how hurt or tired they are, how much the hurry matters. Against: fuel they would rather keep, the noise where the dead are thick, a road they do not know, nobody who can drive.
- **Fuel is wealth.** It is counted in what a group has, traded, siphoned, fought over.
- **Far away** nobody drives a car on screen. A trip by car is the same trip on paper (HN_Travel), faster, louder, and costing fuel. The car itself is moved only when nobody can see either end, and it is the same car with the same tank, dents and load: taken from where it stood, set down where it was left.
- **What can go wrong, by its real cause:** out of fuel, a flat, a wreck across the road, the dead drawn to the noise, somebody who wants the car.

## 6. Joe's calls

1. A locked door is opened from inside for a friend (assumed: yes).
2. A survivor never takes the wheel in D1, even with you in the back (assumed: yes, until D2 works).
3. People with no seat stay behind and lose you, as before (assumed). Other ways: they run after the car for a while; you are told before you drive off.
