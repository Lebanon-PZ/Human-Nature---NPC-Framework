# Squads: moving as a group, tactics and counter-tactics

Written 2026-12-24 at Human Nature v0.2.89, before Interaction. **Checked against what Interaction built on 2026-12-24, at v0.3.1 (section 3), and begun: T1 is built, v0.3.2, T2, v0.3.3, T3, v0.3.4, T4, v0.3.6, and T5, v0.3.7.** T6 is next.

Joe, 2026-12-24: "I also want you to plan something for later. Essentially, it helps groups move as a group, use squad tactics that actually play out, and counter tactics. For pvp or pve." And: "Make sure it covers human limitations, movement and formations, multi squad heirarchy for when groups get larger".

When it was written it sat on top of things that did not exist. Most of them do now: section 3 says which.

## 1. In very simple words

- **There is no hive mind.** A squad is people, each with their own eyes, nerve and judgement, who have agreed to do a thing together. A "tactic" is each of them choosing their own part of it. Nobody knows what a friend has seen until they are told or see it themselves.
- **A leader thinks for the group, and talks.** The leader weighs what they know and picks something to do. Then they have to say it: by voice, which carries and which zombies hear, or by hand, which needs to be seen. An order takes time to arrive, can be missed, and can be refused.
- **Moving together is following the person in front.** A formation is a set of places round the one leading. Each person keeps roughly to theirs. People who have not been through much together keep it badly.
- **Tactics are choices, weighed like every other choice here.** Hold the doorway. Split up the targets. Cover the one who is reloading. Pull back in turns. Against people: one part shoots to keep heads down while another goes round.
- **A counter is reading what the other side is doing and answering it.** Reading is done with eyes and ears, so it can be late or wrong.
- **Big groups are made of small ones.** One person can direct four or five others, no more. Past that a group is several squads, each with its own leader, and one person directing the leaders.
- **People fail.** They panic, tire, mishear, lose sight of each other, run out of rounds, freeze, bolt, and argue. A plan that works every time is a worse simulation than one that sometimes falls apart. That is the point of the whole design.

## 2. Joe's rules, and what each one means here

| Rule | Here |
| --- | --- |
| All organic; groups start small; no kingdoms | Squads form from people who trust each other. The chain of command is two levels deep, three at most. Past that it is politics, not orders |
| Knowledge from sight | No shared map. What one member sees reaches another only by being said, signed or seen. A leader directs only what they know about |
| Like a player | A survivor in a squad can do nothing a player in one could not. Voice, signs, the game's own weapons, pace, breath and wounds |
| Weigh, do not cap | Which tactic, which place in the line, whether to obey: each is a cost against a need. No "squads are 4 people" rule |
| Grey, not black and white | Places in a formation are bands, not spots. "Too far from the group" is a band. Recognising an ambush is a band |
| Baseline now, traits later | One ordinary careful person in each role first. One hook per number a trait or training could change |
| Call rates | Thinking is per squad, by its leader, every few seconds. A member's own part is a few compares a second. Nothing per frame |

## 3. What this waited for, and what is there now

Checked against the code on 2026-12-24, at v0.3.1.

| Needs | Now | What that changes here |
| --- | --- | --- |
| Survivors noticing each other | **Built** (`HN_Meet`) | Nothing in the way. Where somebody was last seen is kept five minutes for each person, so "last-seen per squad mate" (section 4) needs no new store |
| Trust, and groups with members | **Built**: trust, love, fear and need (`HN_Bond`), going along together (`HN_Party`), sharing a home (`HN_House`) | A squad does not have to be made: **a party is one**, whoever is followed with whoever goes along. A home has members but nobody who leads it |
| Saying things: voice and signs | **Half built.** Signs are read and answered (`HN_Signs`), survivors talk (`HN_Chat`, `HN_Talk`) | Four signs on the game's wheel are squad orders and still mean nothing to them: move out, fire, come front, follow behind. No order travels as a message yet. That is T3 |
| Survivor against survivor | **Built** (`HN_Defend`, `HN_Feud`, guns) | T7 no longer waits for anything but T4 to T6 |
| The server owning survivors | **Not built** | T10 still waits |

**Where what was built differs from this plan:**

1. **T1 was mostly built already, as "going along together"** (v0.2.113): following the ground the other walked, running to catch up, waiting, losing each other and finding each other again. What it lacked is what T1 is now (section 11).
2. **It is a star and not a chain.** Everybody follows the steps of the one in front, each at their own distance, and nobody follows the back ahead of them. It looks the same in a file, and nothing breaks when somebody in the middle drops out. Section 5 keeps the idea of a file and loses the chain.
3. **Nobody takes over yet.** When the one they follow dies, the others are on their own again. Sections 6 and 10 want a second. That is T4.
4. **"Been through together" has a start.** Fighting beside somebody, time spent near them and lives saved are remembered for each person already. T3 can add those up and needs no new count.
5. **People leave.** A party holds by love, fear or need, weighed every game hour. A squad can lose people in the middle of a plan, so a plan needs "somebody left" among the things that end it.
6. **Nobody obeys, and that is Joe's word now** ("natural autonomy", 2026-12-24). It fits his calls 6 and 8 in section 12 as suggested; both are still his to settle.
7. **You always lead.** Survivors follow you or each other. You going along with a survivor is not built (`Moment.leadsHook`), and a squad with a survivor in charge and you in it needs it.

What else exists and will be used:

- Each person's own fight-or-leave choice (`HN_Pressure.lua`), which already steadies with someone trusted in sight.
- Holding fire when a friend is in the line (`HN_Gun.lua`).
- The gun choice pricing noise by who would hear it.
- Slowing for people in the way, keeping a direction, and leaning the way others run (`pathfinding-sight.md` section 14).
- The hook where trusted people are named (`Flee.alliesHook`), filled by friends, those they go with and those they live with, and running to them when frightened.
- Fear that spreads: seeing somebody run for their life frightens (`HN_Meet`).
- Voice noise that zombies hear, by loudness (`HN_Sound.lua`).
- The Stress test, which is how all of this will be judged.

## 4. Human limits

These are not a stage to add at the end. Every part below is built with them in from the start, because without them the rest is a machine.

### What a person can know

| Limit | What it does | From |
| --- | --- | --- |
| Eyes | A view cone, darkness, walls. A friend behind you or round a corner is "somewhere back there" | Sight as built |
| Losing track | Where a friend was last seen, and how long ago. Old knowledge is acted on as if true until proved wrong | New: last-seen per squad mate, a few numbers each |
| Attention | A person in a fight tracks the few nearest threats and one or two friends. The rest drops out | A cap on what is weighed each look, tighter with panic |
| Telling who is who | At night or at range, a figure is a figure. A friend can be taken for a stranger, and a stranger for a friend | A chance by light and distance. Joe's call (section 12) |
| Ears | Gunfire and alarms drown speech. A shout carries; a whisper does not | The hearing that exists, applied to speech |

### What a person can say

| Way | Reach | Cost |
| --- | --- | --- |
| A whisper | A few tiles | Almost none |
| Talking | Further | Zombies near hear it |
| A shout | Far | Every zombie in earshot hears it |
| A hand sign | As far as they can be seen, and only if looked at | Silent. Needs a free hand and a line of sight |
| A whistle, a shot, a light | Very far | Agreed beforehand: it can only mean one or two things |
| A runner | Anywhere | Slow, and one fewer in the line |

An order is a message. It leaves when said, arrives if heard or seen, and is understood a moment later. Under fire, in the dark, or to someone in a panic, it can fail to arrive. Whoever did not get it carries on with the last thing they were told, and their own judgement.

### What a person can do

- **Reaction time.** Seeing, deciding, moving each take a moment. Longer when tired, hurt or scared; shorter with experience.
- **Breath, wounds and load**, as built. A squad moves at the pace of someone, and who that is, is a choice (section 5).
- **Hands.** One thing at a time: shoot, reload, bandage, sign, carry.
- **Rounds.** Counted. Someone who is out says so, or is seen to be.

### What a person will do

- **Nerve.** Each member's own pressure decides whether they hold. A squad does not break: people in it do, one at a time, and the others see it.
- **Fear spreads, and so does steadiness.** Someone bolting raises the pressure of those who see it. A leader standing firm lowers it. Both already have a place in the pressure sum.
- **Panic narrows.** By the game's four panic levels: slower to hear an order, less likely to keep their place, more likely to fire wildly or freeze.
- **Obeying is a choice.** An order is weighed: how far they trust who gave it, their own nerve, what it costs them. A cautious person told to go first may not. Refusing is seen, and remembered.
- **Loyalty to the slow one.** Wait for the limping friend, or leave them: by kindness, trust, and how close the danger is.

### What practice changes

One number per pair of people, or per squad: **how much they have been through together**. It goes up with fights and days survived side by side. It tightens formations, shortens the time an order takes, raises the chance a sign is caught, and makes the drills in section 8 possible. Strangers thrown together bunch up, talk too loud, and all hit the same zombie. That is correct.

## 5. Moving as a group

### The idea: follow the one in front

Each member does not chase the leader. In a file, each follows the person ahead of them, along the ground that person walked. That is how people move through a building, it needs no shared route, and it cannot cut a corner through a wall. In open ground, each keeps a place relative to the leader's heading instead.

### Formations

| Formation | Shape | Used when | Weak to |
| --- | --- | --- | --- |
| File | One behind another | Indoors, doorways, alleys, moving quietly | A threat from the front: only the first can act |
| Staggered file | Two loose files, offset | A street, a road | Little; slower to turn |
| Line | Side by side | Crossing open ground toward a threat; a firing line | A threat from the side |
| Wedge | Leader forward, others back and out to each side | Open ground, threat unknown | Narrow places |
| Ring | Facing outward round a middle | Stopped: resting, treating a wound, waiting | Being rushed from one side |
| Pairs in turn | One pair moves while the other watches, then swap | Closing on a threat, or backing off from one | Slow; needs practice |

The leader picks by weighing the ground they can see (indoors, how wide, how open) against what they expect. It changes as the ground changes: a wedge becomes a file at a door and a wedge again on the far side.

### Places, not spots

- A formation is a few places, each an offset from the leader along and across the way they are heading.
- **Who takes which**: by role (section 6), then by who is nearest. The ones who cannot fight go in the middle.
- **Keeping it**: a member's goal is their place, picked again about once a second from where the leader is heading. Their pace rises to catch up and falls to hold. A place is a band a tile or two wide, wider for people with little practice together, so they drift and correct like people.
- **Spacing** is weighed: close enough to help each other, far enough to swing a weapon (its reach is known), and against guns far enough that one burst does not find two people.
- The slowing and direction rules already built (v0.2.89) keep them from running into each other on the way.

### Pace, and the slow one

- The leader sets a pace by the slowest member they can see, if they choose to. The choice is the loyalty weighing in section 4.
- Someone falling behind calls out, if they can afford the noise.
- **Halts**: at a corner, a door, or after a run, the leader stops and the squad closes up into a ring. A head count is a look round, and can miss someone.
- **A place to meet**: agreed before trouble ("if we scatter, the house"). Scattering is each person's own flight, as built. Regrouping is each of them heading there afterwards and waiting.

### Doors and narrow places

- One at a time, in the file's order. The first through steps clear of the doorway. The last shuts the door if the group shuts doors.
- **Going into a place they do not know**: they gather beside the door first. Who goes first is by role: the steadiest with something in their hands.
- **Room by room**: the first looks, the second covers the way they came, and a room found empty is said to be ("clear"), quietly.

### Getting away together

Not a rout. The squad backs off in turns: some move while others face the threat, then swap. With little practice this falls apart into each person's own flight, which is what happens to real groups too.

## 6. Roles

A role is a lean, not a class. It comes from what a person carries, what they are good at and who they are, and it changes when someone falls or something is picked up.

| Role | Leans on | Does |
| --- | --- | --- |
| Leader | Trust from the others, nerve, ambition | Thinks for the squad; talks |
| Second | The next most trusted | Takes over when the leader is down, lost or not heard from |
| Point | Nerve, a hand weapon, quiet feet | Goes first; first through a door |
| Shooter | A gun with rounds, Aiming | Stays where they have a clear line; says when reloading |
| Rear | Steady, watches behind | Last in the file; shuts doors |
| Lookout | Eyes and ears (the game's traits for them) | Watches the side and behind; first to read the other side |
| Medic | First Aid, and something to treat with | Kept out of the front; goes to the hurt |
| Carrier | Strength, a bag | Carries; kept in the middle |

A squad of three has a leader and two people who are each several of these. Nobody is assigned a role by a rule: each is weighed, and the leader's say settles a tie.

## 7. Tactics against zombies

Each is a thing the leader can choose, or that members fall into by themselves when no one is leading.

| Tactic | What happens | Limits that bite |
| --- | --- | --- |
| **Share them out** | Each takes a different zombie; nobody doubles up while another is free | Claiming is seen, or said. In a panic two take the same one |
| **Hold the narrow place** | One or two fight in a doorway, a gap, a stair. The rest stand behind | Needs somewhere narrow, and a way out behind |
| **Swap out** | The one in front, winded or hurt, steps back and the next steps in | Stepping back with zombies on you is the hard part. Needs practice |
| **Cover the busy one** | Someone reloading or bandaging says so; the nearest stands between them and the zombies | Has to be heard or seen |
| **Quiet first** | No guns while hand weapons will do. The gun's price already counts who would hear; a squad adds its own people in earshot | One frightened person with a gun ends it for everyone |
| **Pull them away** | One makes noise and leads the zombies off while the rest pass, then loses them and comes back | The one doing it is alone. Needs breath and a way round |
| **Get them up** | Someone dragged down or pinned is fought free | Whoever goes is exposed |
| **Back off in turns** | Section 5 | Practice |
| **Shut it behind us** | The rear shuts doors to cut the chase | Someone can be left on the wrong side |
| **Watches** | At a home at night, one stays awake and looks out, in turns | The watcher gets tired and can nod off |

## 8. Tactics against people

For survivors against survivors, survivors against players, and squads with players in them.

| Tactic | What happens | Limits that bite |
| --- | --- | --- |
| **Use what stops a bullet or a look** | Stand where a wall, a car or a corner is between you and them; step out to shoot. What counts as cover is read from the game's own line and hit rules first | They only know where the enemy was last seen |
| **Keep their heads down, and go round** | One part shoots at where they are. Being shot at already raises a person's pressure, so they stay behind cover or fall back. The other part goes round the side, out of sight | The two parts cannot see each other. Timing is by an agreed sign or a guess |
| **Ambush** | Wait unseen along a way they will come; the leader's first shot starts it | Waiting people fidget, cough, and fire early |
| **Surround** | Close every way out of a building before going in, or instead of going in | Takes people, and the ring is thin everywhere |
| **Going in** | Section 5, with someone outside watching the other ways out | The first through the door knows it |
| **Break away** | Back off in turns to a place agreed beforehand; shut doors; go quiet | Leaving the hurt behind is a choice |
| **Bring the dead down on them** | Noise, an alarm or a shot near the other side, so zombies come to them and not to you | It works on you too. And it is ruthless: Joe's call |
| **Pick who to drop first** | Their shooter, their leader, their medic | Needs to know who is who |
| **Talk first** | Hands up, back off, a wave: the signs. A squad that can talk can avoid the fight | Needs both sides to see and believe it |
| **Give up** | A person whose nerve has gone throws down what they hold | What the other side does with that is theirs to decide |

## 9. Counter-tactics

A counter has two halves: **seeing what they are doing**, then **answering**. The first half is the hard one.

### Reading the other side

A squad reads only what its members have seen or heard, and only what has reached the leader. Each thing in the table is a sign, weighed, never a certain fact. Someone who has seen it done before reads it sooner (a count kept per person of what they have lived through).

| They are doing | What gives it away | A sound answer | Without practice |
| --- | --- | --- | --- |
| Shooting to pin you | Rounds coming in, few hits, from one place | Move in turns, or send some round, or leave | Stay down and get gone round |
| Going round you | The lookout sees movement at the side; their fire slackens | Turn part of the squad to face it; pull back to shorten the line | Nobody was watching the side |
| An ambush | The first shots, from close, from more than one place | Move out of it at once, in whatever direction the leader shouts, shooting back | Freeze, or each run their own way |
| Closing a ring | People seen or heard on more than two sides | Go out through the thinnest part, together, before it shuts | Wait inside |
| Bringing zombies onto you | Noise that makes no sense; an alarm near you | Do not go toward it; move off quietly; shut doors | Go and look |
| Running to draw you on | They break too easily, toward ground you cannot see | Do not follow past what you can see | Chase |
| A long shot from far off | One shot, someone down, nobody seen | Break their line of sight; move wall to wall | Stand and look for them |
| A rush with hand weapons | Running at you in a body | Back to a narrow place; guns | Scatter |
| Dropping your leader | The leader is down | The second takes over, and says so | Nobody does |
| Coming at night | Sounds, a light, a watch that does not answer | Lights out, everyone up, the meeting place | Wake one at a time |

### Counters to counters

It does not need designing. If both sides read and answer by the same rules, each answer is something the other side can read in turn. What matters is that reading costs time and can be wrong, so the side that sees first and talks fastest usually wins, as it should.

### Players

A group of players is read the same way: by where they are seen and what they do. Nothing reads a player's keys or intentions. Players reading a survivor squad have the same information a survivor would: where they stand, who talks, who goes first.

## 10. When groups get larger: several squads

### Why a chain at all

A person can direct four or five others by voice and sight. With eight, half of them cannot hear, and nobody can watch that many. So a larger group that wants to act together is several squads.

| Level | Who | Directs | How many |
| --- | --- | --- | --- |
| A person | Themself | Their own part | 1 |
| A squad | A squad leader | The members | 2 to about 6 |
| A band | A band leader | The squad leaders | 2 to about 4 squads |
| Beyond | Nobody gives orders | Several bands agree, or do not: politics | The vision's rule: no kingdoms |

These numbers are not caps. A squad of nine can exist. It just works badly, by the limits in section 4, until someone splits it.

### Orders go down as aims, not steps

The band leader tells a squad leader **what is wanted**: "keep them busy at the front", "get round the back", "stay here until you hear the whistle", "get the others home". The squad leader decides how, with what they can see. That is the only way it can work when the band leader cannot see the squad.

- **What comes back up**: a report, if someone brings it or shouts it. "They are in the shop." "We lost two." Often nothing comes back, and the band leader acts on what they last heard.
- **Messages between squads** go by the ways in section 4: a shout if close, an agreed signal if not, a runner otherwise. They are late.
- **Agreed beforehand**: the plan made before setting off carries most of it. "When you hear shooting, go in." A plan made beforehand does not change when things change, and that is where it goes wrong.

### Jobs for whole squads

| Job | Does |
| --- | --- |
| The ones who shoot | Stay put with a clear view and keep the other side busy |
| The ones who go in | Move while the others shoot |
| The ones held back | Wait out of the fight, for the moment they are needed, or to cover leaving |
| The ones who watch | Round the edge, looking outward for zombies and for anyone else |
| The ones who carry | The hurt, the young, the loaded: in the middle, moved first when leaving |

### Splitting, joining, and who takes over

- **Splitting**: a squad too big to hear its leader splits when someone the others trust enough steps up. Ambition and trust decide who.
- **Joining**: two squads worn down to two people each become one.
- **Taking over**: when a leader is down or gone, the most trusted member who knows it takes over. Until someone knows, nobody leads. In a band, the same one level up.
- **A squad on its own**: cut off, with no word, a squad leader does what they judge best: carry on, wait, or go home. By nerve and by what they were last told.

### What goes wrong at this size, on purpose

Squads arriving late. Two squads each waiting for the other. A squad shooting at shapes that turn out to be friends. The ones held back sent in too early or never. A band leader directing a squad that left ten minutes ago. These come from the limits, not from extra rules.

## 11. How it would be built

Each stage ends with a test button, and with the Stress test in a form that suits it (two sides, or a squad and a horde). Stages T1 to T3 are movement and can come as soon as survivors notice and trust each other. The rest need fighting between people.

| # | Stage | You will see | Waits for |
| --- | --- | --- | --- |
| T1 | **Two together** | **Built** (v0.2.113 and v0.3.2). One follows another by the ground they walked; they keep pace; one at a time through a door | Nothing |
| T2 | **A squad moves** | **Built** (v0.3.3). Three to six in a file, a line, a wedge, a ring at a halt; the shape changes with the ground; they keep it loosely | T1 |
| T3 | **Saying and hearing** | **Built** (v0.3.4). Orders as messages: range, noise, signs, delay, missed, passed on, refused. The "been through together" number | Voice and signs |
| T4 | **Roles** | **Built** (v0.3.6). Who goes first, who stays back, who carries, who takes over | T2, T3 |
| T5 | **Against zombies, standing** | **Built** (v0.3.7). Sharing them out; holding a doorway; swapping out; covering the busy one; quiet first | T4 |
| T6 | **Against zombies, moving** | **Built on the desk** (2026-12-25), not yet run in the game. Backing off in turns; pulling them away; getting someone up; shutting it behind; a meeting place and regrouping | T5 |
| T7 | **Against people** | **Built in part, on the desk** (2026-12-25), not yet run in the game. Cover; keep their heads down and go round; ambush; surround; break away | Survivor against survivor |
| T8 | **Reading and answering** | **Six rows built, on the desk** (2026-12-25), not yet run in the game. The table in section 9, one row at a time, each with a test where one side does it and the other must notice | T7 |
| T9 | **Several squads** | Aims handed down; squads with jobs; messages late and lost; splitting, joining, taking over | T4, and groups big enough |
| T10 | **Far away, more players, and a review** | Squads on paper as one roll each; squads with players in them; a two-sided Stress test at size | Paper life, multiplayer |

**T1 as built (v0.3.2, 2026-12-24).** The first run of its test was on the code as it stood. Following in file held up (3 tiles behind on average, never more than about a tile off the track). Two things did not: a friend with a hurt leg was left 13 tiles behind and nobody waited, and people going opposite ways through one door jammed, gave the door up as one that can't be reached, and walked right round the building.

| Part | Where | How |
| --- | --- | --- |
| The ground they walked | `HN_Party` | As in v0.2.113; far behind, they now go along the steps, at most eight ahead at a time, and not straight across |
| The one behind | `HN_Pace` | Runs with one who runs; left behind, jogs until back in place; walks easier when in place; who can't keep up calls out (15 tiles, and the dead hear it) |
| The one in front | `HN_Pace` | Walks at 0.9 of a full walk, slower when somebody drops back, waits, and stops to look round when no steps are heard. Only what they see or hear counts. Having had to wait, they go slower after it, and pick up again when all keep up. How long they wait is trust, kindness and loyalty against the dead near by; waited for in vain once, not again; one who calls and is not waited for remembers it |
| Doors | `HN_Turns` | A claim on the doorway that runs out after a second, for everybody and not only friends; a step to the side for whoever comes out; you always go first; nobody waits for more than seven seconds or when running for their life. The last one through shuts what the first one opened |
| Voices they know | `HN_Sound`, `HN_Pace` | The steps and calls of those they go with are no strange noise |

Every number is at the top of its file, Joe's to change. Test: "Walk-together test", Routes page. **For T2:** `Party.place` gives a spot along the steps; a shape needs a spot beside the way they are heading, and `Pace` needs only how far somebody is from it.

**T2 as built (v0.3.3, 2026-12-24), `HN_Form.lua`.** Joe, as it was being built: "more formations t han that", "but not too much", "give differnet tacticcal purposes, like flank, line forwards, line sideways, rear guard". So a shape is picked for what is so, and each has one job:

| Shape | When | Looks like |
| --- | --- | --- |
| File | Indoors, between walls, creeping | One behind another |
| Two loose files | A street, when wary or only three of them | Out of step, one to each side |
| Pairs | A street, nothing about, four or more | Two by two |
| Wedge | Open ground | Back and out to each side |
| Line | The dead ahead | Side by side, everybody with a clear way forward |
| Flank | The dead ahead but some way off, four or more following | A short line, and two well out to one side |
| Screen (a line sideways) | The dead to one side | Strung out on that side, between it and whoever leads |
| Rear guard | The dead behind | The last one or two hang back and look behind them now and then |
| Diamond | The dead on more than one side | One to each side, one behind |
| Box | One of them badly hurt, or the one in front (you, too) | The hurt one in the middle, wherever they have got to |
| Ring | A halt | Round whoever leads, facing out; with the dead on one side they keep the shape for that and face it |

- **"The dead" are those somebody of them knows of**, within 18 tiles. People are not counted as a threat yet: that is T7, and `dead()` in the file is where they go in.
- **A place lies beside the steps, not beside the leader**, so a shape bends round a corner; and it ends at whatever stands there, so at a door everybody falls into file one after another, with no rule about doors.
- **How well it is kept** goes by how long they have been together (`Form.practice`, T3's number goes there). **An order** would be points in `Form.more` (T3).
- **It is walked, not ordered** (Joe: "its a little clunky still"; after: "Much better"): one long walk past their place, held by the length of their stride. When the others turn right about they step aside and let them through.
- **Who takes which place:** whoever is nearest (T4: by role). Only the hurt one has a place of their own.
- Every number is at the top of the file, Joe's to change. Test: "Shape test", Routes page. The rest of the wheel (V, echelons) was left out on his "not too much".

**T3, how it would be built (planned 2026-12-24 at v0.3.3; the two choices at the end are Joe's).**

*An order is a message.* It leaves when you make it, arrives if it is seen or heard, is understood a moment later, and is then weighed. Whoever did not get it goes on with the last thing they were told, and their own sense.

| Way | Reaches | Needs | Zombies |
| --- | --- | --- | --- |
| A sign | 25 tiles | Them looking your way, light, a free hand | Hear nothing |
| A whisper | 6 tiles | Creeping | Only the nearest |
| A word | 15 tiles | Nothing | Hear it (15) |
| A shout | 30 tiles | Nothing | Come to it (30) |

*What can be asked.* The signs are the ones on the game's own wheel; four of them mean nothing to survivors yet.

| Order | Sign on the wheel | Said | They |
| --- | --- | --- | --- |
| Hold here | Stop, Freeze | "Hold here." | Stop where they are, face out, until told to come |
| With me again | Follow me | "Come on." | Every order is over: the shape by itself again |
| Close up | Come here | "Stay close." | Close behind you |
| Behind me | Follow behind (new) | "Behind me." | A file, whatever the ground |
| Beside me | Come (new) | "Line up." | A line |
| Go ahead | Move out (new) | "Go on ahead." | On to where you face, about 12 tiles, and hold there |
| Shoot | Fire (new) | "Shoot!" | Guns may be used, whoever hears them |
| No guns | Cease fire | "No guns." | Hand weapons only, till told otherwise |
| Spread out | none | "Spread out." | A wedge, wider |
| Watch behind | none | "Watch behind us." | A rear guard |
| Go round | none | "Go round the side." | A flank |
| Run | none | "Run!" | To the place agreed, or after you |

*From sight of it to doing it:* half a second to two seconds: longer when frightened, winded or new to each other; shorter for old friends. In a panic (the game's third level on) it may not go in at all. They show that they got it: a nod, a thumbs up, or a word when a word is safe. That is how you know who did not.

*Passed on.* Somebody who got it, and sees that a friend did not, tells them. So a shape at the back of a long file changes a moment after the front.

*A no says why* ("I'm not going in there first"), and is remembered on your side only by you: nobody is punished for it by a number.

*Been through together* (0 to 1 for each pair): hours side by side, fights side by side, lives saved; all of it is remembered already. It tightens the shape (`Form.practice`), shortens the wait, and makes a sign more likely to be caught.

*Survivors do the same to each other.* The one in front signs or says it, the others get it or miss it. The shapes that come by themselves today stay; an order only makes one more wanted (`Form.more`).

*An order wears off:* a shape after two minutes or when the ground makes nonsense of it, "hold here" when you are out of sight for long and they are the kind to worry, all of them with "with me again".

*Built in this order:* the message (reach, noise, seen, delay, missed, passed on); the wheel's four signs and the ones that exist; weighing and answering; spoken orders in whatever way Joe picks; survivors to each other. Test: "Order test": five people, each order once seen, once with their backs turned, once too far off, once in a fright. Cost: on the order only; what waits to be understood is a short list looked at four times a second.

**T3 as built (v0.3.4; `HN_Order.lua`, `HN_Ask.lua`, `HN_Wheel.lua`).** As planned above, with these differences:

- **Choice 6 is settled** (Joe, 2026-12-24): they weigh it. For: trust, and what they have been through with you. Against: the risk of it (`Order.KINDS`), the dead they know of, a poor nerve, a bad wound. Holding, coming along, closing up and falling in behind you ask nothing, and are nearly always a yes. One who is with you out of fear does as told.
- **Choice 7 is settled** (Joe, 2026-12-24, after turning down the emote wheel, a bar of twelve orders, pointing, a five-way wheel and copying you): "a visualized radial menu ... read and see at a glance and access it quickly ... a pinky or mouse button", "useful commands too not just RTS fluff", "main most used actions with one button that > niche/targeted commands". So: hold Caps Lock or the middle mouse button, push, let go. Your character says it.
- **First wheel:** come on, look around, food or water, wait here, patch me up, run, help me. **More:** scout ahead, clear building, watch behind, go round, stay close, no guns, shoot. A new one: `Order.KINDS`, its place in `Wheel.MAIN` or `Wheel.NICHE`, its words in `writing/ui.txt`, its picture in `tools/make_wheel_art.py`. Line up, spread out and behind me have no slice: the shapes come by themselves, and the game's signs still ask for them.
- **The useful ones are done, not only said** (`HN_Ask`): one who can comes and treats you, or brings food or water; they go through the cupboards and say what came of it; **they fight what is after you** (until now a friend only fought what was after them); they share out a building's rooms and go through them all.
- "Scout ahead" goes through a door when there is one within six tiles, and they hold there until you come. Said while you walk, they run till they are well past you.
- Passed on: whoever does it lets a friend within eight tiles know, if that one missed it (deaf, back turned). One who holds looks outward, and glances back for a sign from near by.
- "No guns" makes a gun worth much less to them; it ends where there is no way out and the other weapon falls short.
- "Run" is after you for twelve seconds. The place agreed on comes with T6.
- A survivor in front says the shape they want when the dead are about, at most every 20 seconds, in a whisper.
- Tests: "Order test" and "Ask test", Routes page. Harness sections 150, 151.

**T4 as built (v0.3.6; `HN_Role.lua`).** As section 6 has it, with these choices of mine where the plan was open (all numbers at the top of the file, Joe's to change):

- **"Scout ahead" sends one**, two when there are five or more with you: the best fitted who will. A no, or somebody who is gone by then, passes it to the next.
- **The medic is not sent into a house** when at least two others heard the order; with fewer she goes too.
- **Whoever carries too much** hands the strong one the heaviest thing at a halt: never the weapon they fight with, guns, rounds for a gun they have, bandages, tools for wounds, or their last food and water.
- **The second** is whom the others trust most, with a little for nerve and ambition; asked only when a survivor who leads dies. They take nobody along whom they can't stand, and whoever would not follow them goes their own way.
- **Not built:** somebody taking over while the leader is only down for a moment or out of sight (they get up, or the others look for them, as before), and nobody takes over from you: your friends look for you as they did.
- Test: "Role test", Routes page. Harness section 152.

**T5 as built (v0.3.7; `HN_Stand.lua`).** The first five rows of section 7, with these choices of mine where the plan was open (numbers at the top of the file, Joe's to change):

- **Friends help unasked**, you too, when the zombie is within 8 tiles of them. "Help me!" still does more: from further off, and whatever they are doing.
- **Who goes in:** trust + kindness + nerve (`Stand.will`). The badly hurt, the timid and those told to wait do not.
- **Nobody goes in** when there is more than one and a half times what the group can carry between them (`Stand.GO`), and those with nothing on them stay only while it is no more than about once (`Stand.HOLD`).
- **When you run, everybody runs.** Nobody stays behind to fight.
- **The doorway** is held only indoors, stopped for a moment, two or more with you, and the dead on one side beyond a real door. Not windows, stairs or gaps in a fence yet.
- **Swapping** works at a door only: in a line everybody is in front already.
- **Covering** is for a reload or a wound being seen to, not for a pump worked after a shot; they stand beside, not in the line of fire.
- **Quiet first:** a gun has to be worth up to three zombies more while hand weapons near by will do. "Shoot" on the wheel lifts it, and so does having no way out.
- Test: "Hold test", Routes page. Harness section 153.

**T6 as built (night of 2026-12-25; `HN_Back.lua`, `HN_Rally.lua`, `HN_Lure.lua`, and in `HN_Stand.lua`).** Built and measured on the desk, in a small world where people and zombies really walk (`tests/squad_world.lua`); not yet run in the game. The choices are mine where the plan was open (numbers at the top of each file, Joe's to change):

- **Backing off in turns.** Whoever has had enough first calls it, instead of running off alone; or the one in front, when it is plainly more than they can stand. One half goes some six tiles back, past the others; the other half holds with weapons up; then they change over. First go the winded, the hurt and the empty-handed. In ten fights each against nine and twelve zombies, with and without: they end up 10 tiles from their middle where it was 21 to 30, with well under half the wounds. They kill fewer: they are leaving.
- **Each still decides.** At the end of their nerve somebody runs, the others see it, and with fewer than two left there is no turn to take. Against more than two and a half times what they can stand nobody tries.
- **You.** You run: so do they. You stay: they wait for you some way off and call you.
- **Getting somebody up.** Somebody on the ground comes before anybody on their feet, from further off and against more. A friend beside them, with nothing near: they are on their feet sooner. You on the ground count as well.
- **A place to meet.** Said at a quiet halt ("if we get split up, we meet back here"); a new one 45 tiles on. Only who hears it knows it. Whoever has lost the others goes there and waits up to five hours; a survivor who leads goes too, and waits longer for those they care for.
- **Drawing them off.** Far too many, no way back, or somebody who can hardly walk: one with nerve, a kind heart, breath and good legs may offer. They shout, the zombies that are nearer to them turn, and they lead them about 35 tiles away. Nobody can be told to. There is no slice for it on the wheel: that is full, and Joe's.
- **Doors.** Backing off through a door, the last one through shuts it.
- **Not built:** somebody left on the wrong side of a door on purpose; the place agreed on shown on your map.
- Tests: "Back-off test", "Get-up test", "Meeting-place test", "Draw-off test", Routes page. Harness: `lua5.1 tests/test_squads.lua`.

**T7 as built (night of 2026-12-25; `HN_Cover.lua`, `HN_Skirmish.lua`).** On the desk, not yet run in the game. Who fights whom and why stays where it was (`HN_Feud`, `HN_Defend`); this is only what they do in it. My choices where the plan was open (numbers at the top of each file, Joe's to change):

- **Cover** is what the game's own line test calls blocked: walls, shut doors, corners. A window is none. A car stops half the shots at somebody right behind it. They go by where the other was last seen. They stay down longer the more has come their way, step out for a shot or two, and load behind the wall. Somebody comes round it: another place.
- **Distance.** With a gun and somebody at them with a bat, they get away and shoot again, three times at most.
- **A bat against a gun.** Ordinary people do not run at it across the open. They go from wall to wall, or leave. The reckless run; so does somebody whose friend is shooting at that one, or who sees them loading.
- **Two at a time** hand to hand. The others stand round, and come in when there is room or when they see a back.
- **Going round.** Three or more, one of them shooting, nothing gained for six seconds: one goes round the side.
- **Breaking.** Near misses, wounds, a friend down, dead or running wear on them (0 to 100), and it fades. At three marks they ask themselves again whether to go on. It is not HN_Pressure's number: that one drops to nothing in seconds when no zombies are about.
- **The next one.** One of theirs is down and his friends fight on: so do they. Friends who see it come in, by the same weighing, and nobody walks off because of the noise while friends are in it.
- Ten fights of three against three, with and without (measured again after the review): 47 percent of the time in some gun's sight where it was 80; 53 hits where it was 74, though the fights last longer.
- **Not built:** ambush, surround, bringing zombies down on them (Joe's call 4), talking first and giving up beyond what the signs do already, picking whom to drop first, a leader calling everybody off at once.
- Tests: "Firefight test", "Gang-up test", Routes page.

**T8 as built (night of 2026-12-25; `HN_Read.lua`).** Six rows of section 9's table, on the desk, not yet run in the game. Each reads for themselves from what they have seen; a sign adds up over seconds, faster for the lookout, the careful and whoever has lived through it before (saved). Then it is shouted, and those who hear it act. Going round (one or two turn on that one), closing in on three sides (out through the thinnest), a rush with hand weapons (each takes the nearest), pinned down (somebody goes round, or they weigh leaving), shots from nobody knows where (behind something, by a guess that is off), an ambush (out of it, one way; the shaky stand rooted a moment).
**Not built:** being drawn on (nobody chases so far), zombies brought down on them, a leader who is only knocked down, a night raid. Test: "Going-round test", Routes page.
**The review (2026-12-25):** two pairs of fresh eyes found eighteen faults in T6 to T8; all are mended, each with a check (`tests/test_squads.lua eyes`). What it changed in the design: you stand and fight with one of them on you, and it can be done: nobody backs off, they help you. Two fights at once: the nearer one has their feet. Being behind a wall keeps a fight going for twelve seconds unseen, no longer.
**T9 (several squads) is not begun:** it waits until T6 to T8 have been run in the game.

**Asked for by Joe on 2026-12-24, next after T5, each its own version:**

1. **Scouting is a trip (built, v0.3.8, `HN_Scout.lua`; numbers at the top of the file).** "scouting needs to be further ahead, outside of render. they look around, come back, and give a report". About 50 tiles out (the loaded ground is about 150 across, so they are really there and really see it), a look round, back to you, and a few sentences: how many of the dead and which way, people, what kind of place it is. Only what they saw. Turning back early when it gets too hot is part of it; so is not coming back.
   My choices: 50 tiles (24 at the least, else as before); two zombies or more within 16 tiles (by nerve) and they look from there; seven about them and they turn back; up to six counted exactly, then roughly, past 25 "too many"; compass directions from where you stand; two who go tell it once, for both; called back half way they tell what they have so far.
2. **Flanking by the ground (built, v0.3.9, `HN_Flank.lua`; numbers at the top of the file).** "flanking needs to be farther apart, and when not in open field, its done smart, opposite sides of the road, maybe taking cover in a house. as you move up, they move up to a new position". Positions, not places on a string: in the open far out to the side; along a road on the other side of it; by houses a corner, a doorway or a window. They stay in one while you stay, and go up to the next as you go up.
   My choices: about 13 tiles out (10 at the least, a little closer at night); on a road one goes left and one right of it; corners and windows, no doorways (people walk through those); a house only when its door is open or not locked; no post within 7 tiles of a zombie they know of; you run: they run with you; no way there: the other side once, then beside you for 20 s; the order lasts three minutes.
3. **Two people who meet head-on in a narrow place** make way for each other.

### How a squad thinks

- **One plan at a time.** A plan is an aim, who does what, a time limit, the things that end it early (the leader down, too many hurt, the other side gone), and a rest before it is tried again. A member's own brain asks one question of it: what is my part? Their own pressure can still override the answer.
- **Claims that run out.** A place in the formation, a zombie, a doorway, a room: taken for a few seconds and free again unless renewed. So nothing has to clean up after someone who fell or ran.
- **Sharing out targets** is a score: a zombie counts for less for each friend already nearer to it, and a new one must be clearly better before anyone switches.
- **The squad never moves anyone.** It hands a member a place or an aim. The walking, the fighting and the fleeing stay where they are built today.

### What it costs

- **A squad thinks once every few seconds**, by its leader, and once a second while in contact. It is a weighing over what the leader knows: a few dozen numbers.
- **A member** picks their place about once a second while moving, and otherwise only acts on messages as they arrive.
- **Messages are events.** Nothing polls for them.
- **Nothing compares everyone with everyone.** A member looks at their own squad, and the squad's known threats. A band leader looks at squad leaders.
- **Far away**, a squad is one roll an hour, as a person is today.
- The Stress test is the judge. It already caught what one-person tests could not.

### What is kept

- Per squad: who is in it, who leads, who is second, what they are doing now and since when. Saved.
- Per member, for the session only: what they were last told and when; where they last saw each squad mate; their place.
- Per pair or per squad: how much they have been through together. Saved.
- Per person: what they have seen done to them before. Saved.

## 12. Joe's calls, gathered

None is settled. Each has a suggestion; they are his.

| # | Call | Suggestion |
| --- | --- | --- |
| 1 | How big a squad is before it works badly, and how many squads one person can direct | About 6, and about 4: from how far a voice carries and how many a person can watch, not a rule |
| 2 | Can a friend be taken for a stranger at night or at range? | Yes, by light and distance. It is where the worst mistakes come from, and the best stories |
| 3 | Can they hit each other by mistake? | Follow the game's own setting for players hurting players |
| 4 | How ruthless: bringing zombies onto people, dropping the medic first, shooting someone who has given up | Possible for all; chosen by nature. A kind person will not |
| 5 | Does everyone know every tactic, or is it learned? | Everyone can try the simple ones. The ones that need timing need practice together |
| 6 | Do survivors in your squad always obey you? | **Settled 2026-12-24: they weigh it.** No: weighed like any order, by how far they trust you. High trust is close to always |
| 7 | How a player gives orders | **Settled 2026-12-24: a wheel with pictures** on Caps Lock or a mouse button: everyday things first, "More" for the special ones |
| 8 | Do squads form by themselves among strangers under attack? | Loosely: people near each other fall in with whoever acts first. A real squad needs trust |

## 13. Not in this plan

- How groups form, who trusts whom, and politics between groups: Interaction and groups.
- Vehicles: a convoy is a formation, and needs driving first.
- Building and holding a base: walls, traps, barricades as part of a defence.
- Throwing things, fire, explosives.
- Animals.

## 14. What the other mods taught us (read only, nothing copied)

Read 2026-12-24 by a study pass over the reference mods (Stay With Me left unread, as always). In our own words. It was a read of the code, not a test in game, and one mod's thinking is compiled so only its outline could be seen. Treat each line as a lead to check again before building on it.

| Problem | What others do | What we take from it |
| --- | --- | --- |
| Who leads | Mostly the first member on a list, or nobody. One promotes the next on the list when the leader dies, and scatters everyone outward first | Lead by trust, not list order. Taking over is section 10. Scattering blind can run people into the enemy |
| Following | Two have every follower walk to the leader's own square, so they bunch. One keeps rows behind a walking player and nudges walking speed to hold them. One teleports followers who fall behind | Places, never one shared square. Matching pace to hold a place is right. Never teleport |
| Formations | One mod has it close to right: a staggered file where the way is narrow, a loose wedge in the open, a ring when regrouping, places kept apart, and a short pause when someone is directly ahead | The same three shapes are in section 5. Our slowing rule (v0.2.89) is the pause |
| The slow one | Stragglers are ordered to catch up. Nobody slows for them | An opening: section 5's pace and loyalty weighing |
| Doors | One mod stacks beside a door, waits for all, opens, looks, then fans out one to a room. Another waits to shut a door until followers are through | Both are in section 5 |
| Roles | Written into a character's profile, or given by place on the list whatever they carry | Roles from what they carry and are good at, now: section 6 |
| Sharing out zombies | One mod scores a zombie worse for each friend already nearer to it, and only switches for a clearly better one. The rest all take the nearest | That score, with the margin, is how "share them out" works |
| Covering a friend who is reloading or bandaging | Nobody does it | An opening: section 7 |
| Not shooting friends | Two check a narrow lane to the target and step sideways out of a friend's line. One has the check switched off | Ours is built already (the gun holds fire with a friend in the line). Stepping aside to clear the line is worth adding |
| Flank | One mod: after a few seconds of nobody winning, one healthy shooter goes well round the side while up to two others keep firing. One plan a group at a time, with a time limit and a rest after. The end point is checked for a clear view; the way there is not checked for cover | One plan at a time, with a time limit, is the shape of every tactic here. Check the way, not just the end |
| Pushing | The same mod advances in a line when the other side is reloading, dry or down | Reading a reload is a counter in the making: section 9 |
| Being shot at | One mod keeps a "pinned" number that rises with near misses and fades, and lowers aim and holds fire while it is high | We have this already as pressure. One number, shared by every choice, is the right design |
| A long shot | One mod has people react to a sniper using a deliberately wrong guess of where it came from | Uncertain knowledge of where a shot came from fits "knowledge from sight" exactly |
| Reading the other side's plan | Nobody does it. What exists reacts to one enemy at a time | Section 9 is new ground. Build it one row at a time and expect surprises |
| Passing word | One mod shares a contact with the whole group at once, with no range and no delay. One alerts only members who can see the attacker | Never instant. Seen, said or signed: section 4 |
| Cost | The careful ones think per group every second or two, spread work over frames, and cache who is in a group. The careless ones have every member scan everything | Per squad, by its leader: section 11 |

**Kept as rules for building this:**
- **One plan at a time per squad.** It has an aim, who does what, a time limit, reasons to drop it, and a rest before it can be tried again. A member only ever asks "what is my part?". Several systems each giving movement orders is the fault every complex mod runs into.
- **Claims that run out by themselves.** A place, a target, a door, a room: claimed for a short while, and free again if nothing renews it. Nothing has to tidy up when someone dies or runs.
- **A plan with no time limit is a bug.**
- **Nothing is known by everyone at once.**
