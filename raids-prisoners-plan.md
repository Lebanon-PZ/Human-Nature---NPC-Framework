# Raids and prisoners: the plan

Written 2026-12-25 on Joe's word ("Yes, write the raid and prisoner plan"). A plan, no code. It is written so that another chat can pick up any stage cold. Branch `night/groups-near` (folder `C:\Users\josep\Zomboid\hn-night\groups-near`), on top of the joined build v0.3.30.

Recruiting and whole groups joining are **not** in this plan: they are built (see `groups-near-plan.md`, stage 2, and `HN_Recruit.lua`).

## Joe's words (2026-12-25)

- "Prisoners require a surrender and rope to tie them. They follow you and obey every order. You can untie them as base and if they leave your base borders, they are a runaway, and the prisoner knows this and only leaves during an attempt. To release a prisoner, you remove the rope and talk to them. You can be captured the same way, and both you and NPC prisoners can do things to deceive or betray or gain trust or whatever to either get them to release you, or get them to turn on their leader or something. Make it fun."
- "Any group can do prison labor. Also chain gangs outside of base for things like cutting trees"
- "Prisoners can be Frontline fodder too"
- "Prisoners and romance are base" (part of the base mod, not an add-on).
- On raids: "Let's discuss the raid system for a minute. Work out the kinks."

This replaces "no prisoner economy" in the older notes.

## Rules that hold all through

All organic, no kingdoms, nothing spawns big. Nobody appears where you could see it. Nothing from nowhere: a thing leaves one place and is in another. People know only what they saw or were told. Weigh, don't cap: every choice is need against cost, with a blurred line (`HN_Grey`, `Group.over`). No number on screen. One way in the core plus hooks, no optional modes (two switches below are the exception, and are Joe's call). Every stage states how often its code runs; nothing runs every frame.

## What is already there (read these first)

| For | File | What it gives |
|---|---|---|
| A raid that comes on foot | `HN_Visit.lua` | `Visit.start(gid, "raid", key, who, data)`; legs in, door, loot, out; `Visit.attack`, `Visit.watch` (the end rules), `loot`, `Visit.looted`; `Visit.youDown`; `Visit.coming` (the guard's shout asks it); `Visit.absent` (you far away: paper fight, what they could carry is owed) |
| What is said at the door | `HN_Parley.lua`, `writing/groups.txt` | `Parley.matter`, `Parley.answer`, hooks `Parley.kinds[kind]`, `Parley.words[word]`; signs (told, note, raid); `Parley.mark` (the log the window shows); `Parley.yourMight`, `Parley.cowed` |
| Why a group raids | `HN_War.lua` | `War.motive` (grudge or need), `War.think` (warning, demand, raid), `War.onRaid`, `War.fight` (paper), `War.REST`, `War.cost`, `War.flee`, `War.sue` |
| Fighting people | `HN_Feud.lua`, `HN_Defend.lua`, the squad files (`HN_Skirmish`, `HN_Cover`, `HN_Read`) | `Feud.fightOn/away/finish`, `st.feud`; `st.foe` on you, `Defend.yield`, `Defend.breakOff`; they already re-weigh a fight when hurt or disarmed |
| Your hands up | `HN_Signs.lua` | `Signs.handsUp(player)`; a survivor who sees it may stand down (`Defend.yield`). Nothing more comes of it yet |
| Orders | `HN_Order.lua`, `HN_Wheel.lua` | orders are weighed, asked by the picture wheel |
| A base and its borders | `HN_Base.lua` | `Base.at(x, y)` (is this square on base land), `Base.of(key)`, areas as rectangles |
| Base work, guards | `HN_Work.lua`, `HN_Watch.lua` | jobs chosen by `Work.choose`; guard posts and turns |
| Who is of a group | `HN_Group.lua` | `Group.sync` reads groups off households (`rec.hh`) and parties (`rec.party`) |
| Deeds and word of them | `HN_Grudge.lua`, `HN_Bond.lua`, `HN_Group.lua` (`Group.note`), `HN_Fame.lua` | what one person holds, what a group remembers with its reason, the name people give you |
| Lies and news | `HN_Word.lua` | promises, lies told and found out, news true and false |
| Tests | `tests/test_groups.lua` (+ `tests/groups/*.lua`), `tools/mutate.sh`, `HN_VisitTest.lua`, `hn-night/run-game.sh` | desk checks on the mod's real files; break-it runs; one-press game tests; self-run in the game |

Two things the last build taught, to keep in mind: a goal's `name` must be unique (`Goals.add` silently keeps the older one), and tables counted by `Store.houseCount` must be changed with `Store.markHouse`.

---

# Part A: raids, without the kinks

What was wrong in the first version, seen in the game: three people ran up and the raid was over two seconds later, because one shove knocked the player down. There was no reason given, no moment to talk, no roles, and no warning.

## A1. A reason, and not too often

**You see:** every raid is about something, and they say what. "You took our food." "Give Marci back." "We need what you have."

- A raid carries its reason in `v.d.why`: `need`, `grudge` (a named deed: take it from the heaviest reason in `Group.reasons(gid, side)`), `rescue` (one of theirs is held by you: part B), `people` (they come to take somebody: part B).
- How often: a group raids the same side at most about once a week (`War.REST` is 3 days now: make it 7), sooner over a fresh grudge (a blow, a theft, somebody taken, within 3 days: then 2 days). Weighed, not timed: the longer since the last, the lower the line.
- **Files:** `HN_War.lua` (the rest between raids, the reason into the errand's data), `HN_Visit.lua` (`War.onRaid` passes it on), `writing/groups.txt` (one line for each reason, three voices).
- **Cost:** nothing new; once a game day for each group as now.
- **Checks:** a raid's data has a reason and it matches the heaviest thing they hold; no second raid within the rest; a fresh blow shortens it; the line said is the reason's.

## A2. The approach: slower, with room to talk

**You see:** they gather out of sight, come up together, and stop before the house. One of them calls out what they want and gives you a moment. You can pay, hand somebody over, give up, refuse, or threaten. Then it starts, or it does not.

- **Rally:** a new leg `rally` before `door`: a spot 25 to 35 tiles out, on their side, out of your sight (`player:CanSee` is not asked: use distance and a wall or building between, else just distance). They wait there for each other, at most two game minutes.
- **Terms:** at the door the one who speaks says the terms as a talk (`groups.raid`, raised like a demand; `Talk.cameHook` already lets a hostile caller talk). Picks, each a `Parley.kinds.raid` answer:
  - **Pay** (things of the kind they came for, from what you carry or "take it from the store": then they go to the store and you let them).
  - **Hand over** the one they came for (`rescue`, `people`): that one walks to them.
  - **Give up** (part B: you become their prisoner).
  - **Refuse**, **threaten** (`Parley.cowed` as now).
  - No answer within 45 seconds of real time, or you attack: it starts.
- A raid of revenge (`grudge` with blood in it) may skip the talk: weighed on the speaker's temper and how deep the reason is.
- **Files:** `HN_Visit.lua` (the leg, the timer), `HN_Parley.lua` (the kind), `writing/groups.txt` (thread `raid`: terms by reason, the answers).
- **Cost:** once a second for the one who speaks, as the door is now.
- **Checks:** they gather before they come; the talk opens; each answer does what it says (pay moves real things; refuse starts it; no answer starts it after the wait and not before); revenge skips the talk only above its line. Game test: extend "Raid test" to wait at the door, pay once, refuse once.

## A3. Roles

**You see:** not three people doing the same thing. One talks. Some fight. One or two go for the store when the way is clear. One hangs back and watches.

- Roles are handed out by what each is, when they gather: the one with the most say **speaks**; the strongest (`Group.might`) **fight**; the weakest or unarmed **carry**; with four or more, the most careful one is **lookout**.
- The lookout stays at the rally spot. They shout when zombies come or when you come home in the middle. If it goes badly they run home first: so their group learns what happened even when nobody else gets back (today a group never hears of a raid that nobody returns from).
- Carriers go to the store while the others hold the house (today they loot only after the fight).
- **Files:** `HN_Visit.lua` (role on `rec.vis.role`; `Visit.own` branches on it).
- **Cost:** none new.
- **Checks:** roles by nature; carriers start on the store while the fight is on; the lookout does not fight, and gets home when the rest are lost.

## A4. How a raid ends

**You see:** being knocked over once does not end it. It ends when the house is really beaten, or you give up, or they have had enough.

- **The house is beaten** when nobody of it has stood against them for 10 seconds (down, fled, hidden, or given up). A knock-down that you get up from within that time is not the end.
- **You give up** (hands up, `Signs.handsUp`, or the pick): it ends at once. Part B says what they do with you.
- **They have had enough** as now: one in three of them out of it, they run. Their own who are down may be left behind: yours to deal with (part B).
- **What they take:** food as now. Never everything: at most half of what the store holds, and they leave a day's food for each person of the house (Joe's call to change). With you far away the same share is "owed" as now.
- **Somebody down in a raid** is mostly taken along, not finished (part B). Somebody who hates you may kill: see the switches.
- **Files:** `HN_Visit.lua` (`Visit.watch`, `loot`, `Visit.absent`).
- **Cost:** once a second while a raid is fought, as now.
- **Checks:** a knock-down and getting up does not end it; ten seconds with nobody standing does; hands up ends it; the share taken is never over half and leaves the day's food; the same on paper.

## A5. Warning

**You see:** somebody on watch shouts "People coming!" before they are at the door. Your people wake and arm. If you are out with a walkie and somebody at home has one, you hear it.

- The guard's shout exists (`HN_Watch` asks `Visit.coming`). Add: those of the house get the goal to arm and stand by the door; a line over the guard's head with the side they come from; over the radio a short call (`HN_Air`), only if both ends have a set that works.
- No guard: no warning. That is what guards are for.
- **Files:** `HN_Watch.lua` (small), `HN_Air.lua` (one kind of call), `writing/said.txt` or `radio.txt`.
- **Cost:** the guard's look is once a second while they are on watch and a visit is under way; else one compare.
- **Checks:** a guard who can see them shouts once, not every second; the house wakes; the radio call needs two working sets.

---

# Part B: giving up, and prisoners

New files (all in `shared/HumanNature/` unless said): `HN_Yield.lua` (giving up), `HN_Held.lua` (being a prisoner: rope, following, borders, release), `HN_HeldMind.lua` (what a prisoner wants and tries), `HN_HeldWork.lua` (labor, chain gangs, the front line), `HN_Captive.lua` (you as the prisoner), `HN_Ransom.lua` (what a prisoner's own people do). Lines in `writing/held.txt` (add the name to `tools/talk.lua`'s two lists). One-press tests in `client/HumanNature/HN_HeldTest.lua`.

**One field says it all:** `rec.held = { by = side (a group id, or your key), who = whoever took them, at, rope = true or nil, base = base id or nil, trust, act, tries, warned }`, saved with the person. For you: the same under `Store.houses("held")[key]`.

**A prisoner is with a group but not of it.** `Group.sync` must leave out anybody with `rec.held` (one line in `HN_Group.lua`), and a prisoner has no `rec.hh` or `rec.party` of their captors. They count as a mouth to feed (`HN_Commons.have`: heads), not as a hand, a voice or a fighter.

## B1. Giving up

**You see:** somebody who cannot win and cannot run drops their weapon, puts their hands up and asks for their life. Then it is your call. And you can do the same.

- **When they give up:** at the moments a fight is already re-weighed (hurt, disarmed, friends down: `HN_Defend`, `HN_Feud`). Weighed: how the fight stands, whether they can get away, nerve, pride, what they know of you (somebody known to kill people who give up gets no surrender: they run or fight to the end), what they have to live for.
- **What it looks like:** the weapon really goes to the ground. Hands up needs a held move that looks right on their bodies. Until there is one: they stop, face you, and say it. (The audit notes the same gap.)
- **Your call** (a talk, thread `held.givesup`, and it can also be done without words): let them go; take their things; tie them (needs a rope: B2); ask them in (the ordinary asking, they weigh it); or kill them.
- **You give up:** hands up (the sign exists). Whoever faces you decides by what they are: rob you and go, let you go, tie you (if their people keep prisoners: weighed on kindness, need of hands, and what they hold against you), or kill (see the switches).
- **Everybody remembers.** New deeds for `HN_Grudge` / `Group.note`, seen or heard of: `spared` (good), `robbed`, `bound`, `killed one who gave up` (very bad, and it travels: `HN_Fame`, `HN_Word`). Killing somebody who gave up is the worst thing in the mod short of killing a friend.
- **Far away** the paper fight (`War.fight`) gets the same choice: the beaten may give up and be taken, by the same weighing.
- **Cost:** asked only when a fight is re-weighed; nothing by the clock.
- **Checks:** who gives up and who does not, by nature and by what they know of you; the weapon is on the ground and nowhere else; each of your choices leaves the right deed with the one it was done to and with those who saw it; your hands up, against each kind of captor.
- **Game test:** "Give-up test": one armed survivor is beaten down by the test; they give up; the test lets them go; then the same again and it ties them.

## B2. Rope

**You see:** with a rope in your pack and somebody who has given up (or lies knocked out) before you, you can tie them. From then on they walk behind you and do what you say.

- **Tying:** a button on the survivor's row when it applies (`HN_SidePanel` / the wheel: the UI chat owns those, give it the hook `Held.canTie(rec, player)` and `Held.tie`). Takes a few seconds beside them. One rope each, taken from your pack and kept on them (it is theirs to give back when you untie). The item: the game's own rope (check its name and that it exists in 42.23 with `javap` and the item scripts before use).
- **Following and obeying:** a goal `held` (a new, unique name) with a high score: stay within two steps of whoever holds the rope, or stand where told. Orders from the wheel are not weighed: a tied prisoner does them (Joe: "obey every order"). What is weighed is whether they try something (B4).
- **What they cannot do tied:** use a weapon, open a container, run. They can walk, carry in a pack, and talk.
- **Release:** untie (you get the rope back) **and** talk to them: "You're free to go." Both, as Joe said. They go home; the deed `freed` is large and good, for them and for their people when they hear.
- **NPC captors** do the same things by the same functions. Near you, you see people led on a rope.
- **Cost:** the goal once a second for each prisoner with a body, as any goal.
- **Checks:** no rope, no tying; tying needs somebody who gave up or is out cold; the rope leaves your pack and comes back; a tied one follows, obeys an order with no weighing, and cannot fight; untying alone is not a release; release needs both; `Group.sync` does not make a prisoner a member; saving and loading keeps it.

## B3. At your base: untied, inside the borders

**You see:** at your base you can take the rope off. They move about freely on your land, eat, sleep and work. If they step off your land, they are a runaway, and they know it: they only cross it when they mean to get away.

- **Untied at base:** `rec.held.rope = nil`, `rec.held.base = id`. Their goals are limited to those inside `Base.at`: eat and drink from what they are given or from the store if you allow it, sleep where you put them, and work (B5).
- **The border:** once a second for each untied prisoner with a body: one test of their square against the base's rectangles. They do not wander over it. Crossing it is always a decision (B4).
- **A runaway:** the moment they are off the land. Whoever of yours sees it shouts. They head for their own people. You, or yours, may go after them.
- **Warnings before blood** (a call made for Joe, his to change): a runaway who is caught is brought back and warned once, plainly. A second attempt may be met with force. Whether captors can kill for it is a switch (below).
- **On paper** (you far away): the same hour by hour: is anybody watching, do they try, does it work.
- **Cost:** one rectangle test a second for each prisoner near you; once a game hour for each far away.
- **Checks:** untied only on base land; they stay inside without being pushed; one step outside makes a runaway; a guard who sees it shouts; brought back and warned once; the same far away.

## B4. A prisoner's mind: trust, deceit, escape

**You see:** prisoners are people. Some sit quiet and wait. Some work hard and mean it, and one day ask to stay. Some work hard and do not mean it. Some talk to your people behind your back. Small things give them away, if you look.

Once a game hour for each prisoner (`HeldMind.hour`), weighed, never timed:

- **What they want** moves between four things: **out** (escape), **freed** (earn release), **in** (join you), **back at you** (turn somebody, or hurt you). It moves with how they are treated (fed, hurt, worked, talked to), who they are (nerve, loyalty to their own people, honesty, pride), what holds them at home, and what they see of you.
- **Earning trust:** working without being told, telling you true things about their people (where they live, what they have, who has the say: these go into what you know, `Parley.knowOf`), warning you of something real. It is real when they want **freed** or **in**.
- **Playing you:** the same things done by somebody who wants **out** or **back at you**: `rec.held.act = "playing"`. A lie about their people (`HN_Word`: it can be found out). Asking to work near the edge. Asking when the watch changes.
- **Small signs** (a suggestion Joe has not confirmed, cheap to build): they look at the border, they keep food back, they are friendlier than their nature, they talk to the one of yours who thinks least of you. Shown the way moods are shown now, and in what your own people tell you ("She keeps asking when I sleep").
- **Turning one of yours:** a prisoner talks to whoever is nearest and least loyal to you. Over days that one's regard for you can drop and for the prisoner rise (the ordinary `HN_Bond` deeds: time, words). If it goes far enough, that one helps them out, or leaves with them. You see the two talking; others may tell you.
- **The attempt:** weighed each hour and taken at a good moment: night, the guard asleep or away, you out, a raid on. Tied: they need the rope cut or loosened (by a tool they kept, or by one of yours they turned). Untied at base: they walk for the border.
- **Asking to stay:** a prisoner who wants **in** says so. Then it is the ordinary asking in (`HN_Recruit`, `HN_House`): they become one of yours, and `rec.held` goes.
- **Cost:** once a game hour for each prisoner, a dozen compares.
- **Checks:** each of the four wants can be reached by treatment and nature; true tells are true and reach what you know; a lie can be found out; signs show only when they are playing; an attempt happens only at a moment that is better than the usual; a turned housemate helps; one who wants in is asked in by the ordinary rule.

## B5. Work

**You see:** prisoners dig, carry, chop and build. At base they do base jobs. Outside, a guard takes a line of them out to the trees. Other groups do the same with theirs.

- **At base:** `Work.choose` may hand a prisoner the jobs you allow (a tick list by job kind: the UI chat's screens; the hook is `HeldWork.may(rec, job)`). No guard duty, no weapons, no store keys unless you say so.
- **Chain gangs:** a work party: one armed guard of yours and one to four prisoners on ropes, sent to a place (trees, a field, a house to clear). Outside the base the guard is the border: within about eight steps of the guard is "inside". Cutting trees gives real logs, carried back by the prisoners.
- **An axe is a weapon.** A prisoner with a tool in hand has a better chance at whatever they are minded to try, and they know it. It is in the weighing (B4), and the guard's nerve is in yours.
- **Any group:** on paper a group's prisoners add to what it gathers and builds (`HN_Commons`, `HN_Settle`), at the cost of food and of one guard's time. Near you, you see them at it.
- **Cost:** the jobs are the base's own, once a second for whoever works; a party's guard-distance test once a second for each prisoner in it.
- **Checks:** a prisoner takes only allowed jobs; a party goes out, works, and comes back with real wood; a prisoner past the guard's reach is a runaway; a prisoner with an axe and a mind to leave weighs it higher; on paper a group with prisoners gathers more and eats more.

## B6. The front line

**You see:** you can send prisoners ahead of you, into the dead or into a fight. They may do it. They may run the moment they are out of reach. They may go over to the other side. And the decent people with you will not forget that you did it.

- The order is the wheel's "go ahead" (`HN_Order`), obeyed like any order to a prisoner. Armed or not is your choice.
- At contact they weigh it once more: fight (to live), run (if the way is open and you are not right behind them), or change sides (if the enemy is their own people, or anybody who looks a better bet).
- **Word gets round:** a deed `shield` (using a prisoner as one), heavy for anybody kind who sees or hears. Kind companions may leave you over it (it goes into `House.more` / `Party.more` through `HN_Recruit`'s pull). Hard people do not mind.
- **Cost:** asked at contact only.
- **Checks:** the order is obeyed; at contact each of the three can happen, by nature and the way things stand; witnesses get the deed, by their kindness; it reaches people who were not there.

## B7. You, as the prisoner

**You see:** you can be taken the same way: you give up, or you go down in a raid and wake up tied. You are led to their place. It is not a game-over screen. There is always something to do, and always a way out.

- **Tied:** your hands are no use: no weapons, no opening containers. You must stay close to whoever holds the rope; falling behind gets a warning, then force. (How the game stops you using your hands needs checking in the jar before it is built: it may have to be done by putting things back as fast as you take them up, or by the game's own "restrained" state if there is one.)
- **At their base:** they may untie you. Their land is the border. Stepping off it is running.
- **Things to do**, each a real way out:
  - **Work** for them: trust grows, and one day they let you go or ask you to stay.
  - **Talk:** tell them true things, or lies (found out, lies cost you). Offer a deal: your people will pay (B8).
  - **Turn somebody:** the one who guards you, or whoever thinks least of their leader. Over days. They may let you out, or it may go further than that.
  - **Run:** at night, when the guard sleeps, during an attack. The mod's own sight and hearing rules decide whether you are seen.
  - **Wait for your people** (B8).
- **A way out, always:** nobody keeps a prisoner for ever. A group weighs the cost of feeding and watching you against what you are worth to them. After some weeks, with nothing gained, most let you go; hard ones put you to worse work, and that makes running easier.
- **Cost:** once a second while you are held (your distance to the rope-holder, or the border); their hourly weighing.
- **Checks** (on the desk, with a stand-in player): each of the five ways leads out; staying close is enforced with a warning first; a group lets a useless prisoner go after a while. **Game test:** "Captive test": the test has you give up, be tied and led; it checks the rope's reach, the base border, and one release.

## B8. What their people do, and yours

**You see:** take one of theirs and their people come: to pay for them, to demand them back, or to fetch them by force. Or they write them off. The same goes for your people when you are taken.

- By what the prisoner is to them (`HN_Bond`), how strong they think you are, and what they have: a **ransom** (a caller with goods: the trade is the person for the things), a **demand** ("Give her back": the door's demand with this reason), a **rescue raid** (reason `rescue`: A1 to A4), or nothing.
- **Your people when you are held** do the same by themselves. This is the one place where your side acts without your yes: you cannot give it. (Joe to confirm.)
- **A prisoner's news travels** as any news does: somebody saw it, and told.
- **Files:** `HN_Ransom.lua`; kinds `ransom` and reason `rescue` for `HN_Visit` / `HN_Parley`; a thinker in `Envoy.thinkers`.
- **Cost:** once a game day for each group that has somebody held.
- **Checks:** each of the four answers by bond and strength; a ransom moves real things one way and the person the other; a refused demand becomes the reason for a raid; your people come for you by the same rule.

---

## Order of building

| Stage | What | Needs | Size |
|---|---|---|---|
| 1 | A1 + A2: a reason, the approach, the talk | nothing | medium |
| 2 | A3 + A4 + A5: roles, the end, the warning | 1 | medium |
| 3 | B1: giving up, both ways (no rope yet) | nothing | medium |
| 4 | B2: rope, following, obeying, release | 3 | medium |
| 5 | B3: at base, the border, runaways | 4 | small |
| 6 | B4: a prisoner's mind | 5 | large |
| 7 | B5 + B6: work, chain gangs, the front line | 5 | medium |
| 8 | B7: you as the prisoner; raids that take people | 2, 4 | large |
| 9 | B8: ransom, demand, rescue; any group's prison labor on paper | 6, 8 | medium |

Each stage ends with: its desk checks green in `tests/test_groups.lua` (a new file in `tests/groups/`), each new check broken on purpose once (`tools/mutate.sh`), two readers who did not write it, one one-press game test run by `hn-night/run-game.sh`, a lesson, and a commit. Stages 1 to 3 can be built by different chats at the same time: they touch different files, except `HN_Visit.lua` (stages 1 and 2: one after the other).

## Two switches (Joe's call: the plan assumes "on")

1. **Raiders and captors can kill you.** Somebody who hates you may kill you when you are down or give up; captors may use deadly force on a second escape, after a plain warning. Off: you are always taken or left alive.
2. **Raids while you are out.** As now.

## Calls made for Joe on the way (his to change)

- A raid ends when nobody of the house has stood for 10 seconds, not at the first knock-down.
- Raiders never take more than half the food, and leave a day's food for each person.
- About one raid a week from the same group, sooner over a fresh grudge.
- Somebody down in a raid is mostly taken, not killed.
- A caught runaway gets one plain warning.
- Outside the base, the armed guard is the border (about eight steps).
- Nobody is kept for ever: a prisoner who is no use is let go after some weeks.
- When you are held, your people may come for you without your yes.

## Choices only Joe can make

1. The first switch: can you be killed when you give up or go down? On or off by default?
2. "Obey every order": does that include fighting for you with a weapon in hand, or only going where told?
3. When you are held: may your people pay, demand or raid for you by themselves?
4. Does it take one rope for each prisoner, and is the game's own rope the right item?
5. How dark may it show? Killing people who gave up is in the plan as a thing people can do and others remember. Say if that should be left out.

## To do: cars (Joe, 2026-12-25: yes)

Asked "should it add cars to the raid and prisoner plan?", Joe said yes. Nothing is written yet. When work starts again: its own section here, with no stage of this plan renumbered, taken from his own words about cars (ask him, or read them in the driving chat's notes; do not work from a summary).
