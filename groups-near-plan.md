# Groups, near you: the plan

Written 2026-12-25, from Joe's words that day: the three missing pieces of groups "are needed", the feel is The Walking Dead, and coalitions come after. Branch `night/groups-near`, cut from the joined build `night/all` (v0.3.30). The far-away part is in `groups-plan.md` (G1 to G7) and stays as it is: this plan is what **you** see and do.

Rules that hold all through: all organic, no kingdoms, nothing spawns big; nobody appears where you could see it; nothing from nowhere (a thing leaves one place and is in another); you know only what you saw, were told, or found; never a number on screen; nothing is decided for you.

## Stage 1: it comes to you

### What you see

| | What happens | What you do |
|---|---|---|
| **A caller** | One or two people of a group you have had to do with walk up your road, stop before your house and call. If you are there, the one who speaks comes to you: "Got a minute?" | Press Talk. They say why they came. You answer. |
| **They ask** | Their people are short of food, water or bandages. | Give it; lend it (they owe you, and pay it back in about a week); say you have none to spare; send them off. |
| **They trade** | They carry real things from their stores, and say what they are short of. | The trade window, with what they brought. Or no. |
| **They bring something** | A gift, or what they owe you. | Take it. |
| **They warn you** | "Stay away from us." It is about something you or yours did. | Say it will not happen again (a promise they hold you to); shrug it off; or threaten them back: how that goes depends on how strong each side looks. |
| **They make a demand** | Two to four, armed, a few steps off. "Food, or there will be trouble." | Pay; offer less; refuse; or threaten. They weigh what they see: you, your people, your weapons, their own. They leave, or they take it now, or they come back another day. |
| **They offer peace** | After blood between you. | Take it (a truce both sides remember), or send them off. |
| **A raid** | Two to four come on foot, gather, and go for whoever of the house is nearest, you too. Fighting is the same as any fight with people (cover, backing off, losing heart). When a third of them is out of it they run. When the house is beaten or empty they go to the food store, take what they can carry, and go home. | Fight, hide, run, or be somewhere else. Somebody on watch sees them come and shouts. |
| **You were out, or asleep** | Callers wait a while at the door and call. Somebody who lives with you hears them out and tells you when you are back. Nobody home: they leave a note at the door, or come another day. Raiders who find nobody take from the food store. | You find the note, or the gap in the store, or are told. |
| **You go to them** | Walk to a house whose people you know. Somebody comes to the door. | The same things, the other way round: ask, bring a gift, pay what you owe, warn, demand, offer peace, trade. |
| **Meeting one of them on the road** | What their people have in mind for you, they say there and then. | Answer as at the door. |
| **Who you know** | A window (not in the base mode): the groups you have met, where they live if you know, how many of them you have seen, what was last said and done between you, what is owed, a truce, a promise. In words, as of the last time you met. | Read it. Send people of yours from there: later (see "Not in stage 1"). |

### How it works underneath

- A group that has something in mind for you (it already does: `Envoy.intents`) sends people when it **knows where you live**: one of them has seen you at home, or you told them. Otherwise it waits for a chance meeting.
- They walk the whole way. Far off on paper, by the clock; from where the ground near you begins, in person. The change is out of your sight. Going home is the same backwards.
- What is said to you counts from the moment it is said (`Envoy.told`), what you answer from the moment you answer. Their people at home know of it when the callers are back.
- Everything they weigh is what the far-away part already weighs (`Envoy.wouldGive`, `Envoy.wantsTruce`, `War.folds`, `War.odds`), with you and yours as they look to the callers.

### Files

| File | What |
|---|---|
| `HN_Visit.lua` (shared) | the walk here and home; the spot before the house; calling; the door; the raid; the food store; signs left behind |
| `HN_Parley.lua` (shared) | what is said and answered: facts and effects for the talk, both at your door and at theirs; the log of what happened between you |
| `HN_Others.lua` (client) | the window "People you know" |
| `HN_VisitTest.lua` (client) | one-press tests: Caller, Demand, Raid, Away, Their door |
| `writing/groups.txt` | the lines |
| `tests/groups/near.lua` | desk checks |

Shared files touched, as little as can be: `HN_Runtime.lua` (load the files before the talk is read; one job a second), `HN_TestWindow.lua` (buttons), `tools/talk.lua` (two names), and the two made files (`HN_TalkData.lua`, `IG_UI.json`).

### Call rates

- The walk: once a game second, one pass over the visits under way (nearly always none: one compare). Near you each caller is one more goal, looked at once a second like any goal.
- At the door: once a second for the one who speaks.
- A raid: once a second while it is being fought.
- Signs and "do they know where you live": once a game minute, a handful of compares.
- The window: twice a second while it is open; nothing while shut.

### Joined with the base chat's draft (`draft/errands`)

Kept from the draft: stopping before the house on the side they come from, calling, somebody coming to the door, the raid that ends at a third lost, going to the food store, the lines already written, the tab's layout as the window's. Kept from Groups: the groups themselves, shared stores, memory with reasons, debts, promises, truces, prices, what a quarrel costs. Dropped from the draft: its own group and standing files (two ways of saying who is a group would disagree), dice in place of weighing, and its tab in the base mode (that mode is being reworked; the window stands alone and says where it should plug in).

### Built (2026-12-25)

`HN_Visit.lua`, `HN_Parley.lua`, `HN_Others.lua` (the window: period key), `HN_VisitTest.lua` (three buttons on the People page), `writing/groups.txt` (9 threads, 74 thoughts in three voices). Shared files touched: `HN_Talk.lua` (one who came to say something talks, grudge or not), `HN_War.lua` (the raid hook answers whether anybody went), `HN_Watch.lua` (the guard's shout asks HN_Visit), `HN_TestWindow.lua`, `tools/talk.lua`, the two made files, and three test files. Desk: 521 checks in `tests/test_groups.lua`, 36 break-it runs, two readers (22 faults, all mended, each with a check).

Choices made on the way (Joe's to change, numbers at the top of each file):

- They come only when they know where you live: one of them has seen you at home.
- Callers who find you asleep call, and you wake. Callers who find nobody wait about an hour, then leave a note (not with a demand).
- A demand is two or three people. Paying is three things of what they ask. They only ask or demand food, water or bandages.
- A demand you refuse may be taken at once: they weigh what they see of you and yours against themselves, their temper, and their need.
- A raid ends when one in three of them is out of it (they run), or nobody of the house still stands (they go to the food store). Nobody goes on at you while you lie on the ground. After two minutes with nobody to fight they take the store.
- Raiders come when you are out, too. What they could carry is missing from your store when you next stand before it. (`Visit.AWAY = false` switches that off.)
- They do not send to you more often than every two days.
- The window shows steps to their house and days left of a truce. No other numbers.

### Not in stage 1

Sending your own people from the window (stage 2, with recruiting: it needs them to say yes or no to you); callers who break a door; prisoners; standing deals.

## Stage 2: recruiting

Joe, 2026-12-25: "And groups, have that take care of recruiting and merging." Groups that need hands look for people and ask loners in. People can be won over from another group, or walk out of a bad one. Two whole groups can join, yours too: everybody weighs it, and there is a say over who leads and where to live.

### What you see

| | What happens | What you do |
|---|---|---|
| **They ask you in** | A group that wants more hands and thinks well of you sends somebody to your door, or says it when you meet: "Come and live with us." | Say yes (you live at their house from then on, and whoever lives with you is asked along); say no (nothing held against you); or say "come and live with me instead" (they weigh that). |
| **They ask to join you** | A small group in trouble, on good terms with you: "Can we come and live with you?" | Yes: they all move into your home, with what they carry, and their stores follow. No. |
| **You ask them** | Talk to one of them: "Come and live with us, all of you", or "Let me live with you". | They weigh it: each of them what they think of you and yours, how badly off they are, what they would leave, and whoever has the say among them what becomes of that say. Some may stay behind. |
| **Somebody of theirs comes over to you** | The ordinary asking (come along, move in) works on people of a group too: they weigh what they would leave. | Their old group remembers who took one of theirs, unless it had driven them out. |
| **Somebody of yours leaves** | When nothing holds them any more: no bond, hunger in the house, a quarrel that is going badly. They say so and go. | Keep people fed and safe, and on good terms. |
| **Far away** | The same among others: groups take in people who are alone, small groups move in with bigger ones, people walk out of bad ones. You notice when you next see them: other faces, another house. | |

### How it works underneath

- **Wanting hands** (`Recruit.wants`): few people, enemies or fear, against mouths to feed and a voice who likes to be alone. Weighed, with a blurred line.
- **Being worth joining** goes into the weighing every survivor already does when asked to move in or when deciding to stay (`House.more`): a fed, safe group with a good name pulls; a hungry, beaten one pushes.
- **A whole group** decides by everybody's view of the others, weighed by how much each is listened to. Whoever has the say counts what would become of it: the proud and the ambitious do not go under somebody else lightly. Those who are strongly against it do not come.
- **Where to live**: the worse-off side moves. With you: your pick, and theirs to accept.
- **Who leads**: among others, whoever is listened to most in the new group; nobody is made leader. In a group with you in it, you have the say, as now (Joe's to change: see the choices).
- **With a group but not of it**: room is left for it (somebody held, or a guest); nothing is built.

### Files

`HN_Recruit.lua` (shared): all of the above. Callers at your door are HN_Visit's (two more kinds: "invite", "join"); the answers are HN_Parley's.

### Call rates

Once a game day for each group (one pass over the faces its people know). The weighing: when somebody is asked, or once an hour for each survivor on paper as before. Nothing every second.

## Stage 2b: who leads, and your second

Joe, 2026-12-25: "Yes, an NPC can lead a group. They just can't take you over unless you die, at which case it passes to a lieutenant that you've chosen or voted for depending on your group ethics and they take over. The Lt. Also runs the base while you're away and reports back over radio. Radio operates with vanilla radio ranges"

### What you see

| What | How you see it |
|---|---|
| You lead your own people | Nobody of them takes that from you while you live. |
| You move in with others | Their leader leads. The house goes on deciding for itself: it sends callers, trades, quarrels. People who come to the door speak to the leader, not to you. |
| Your second | Tell one of yours: "If anything happens to me, you're in charge." They say yes or no. If you name nobody, your people look to the one they listen to most. The window "People you know" says who it is. |
| You are out and somebody comes to the door | Your second, if at home, answers what one of the house can: gives food or turns them away, pays a demand or defies it, takes in what is brought. Trade, warnings, peace and living together wait for you. |
| The report | Your second says it into their walkie there and then. You hear it if yours is on, on your people's channel, and within the reach of their set. If not, they tell you when you are back. |
| What they gave | It is gone from your food store when you look. |
| You die | Your second leads your people. The houses and the base are theirs. Your next character is a stranger to that lead and can ask to live there. |

### How it works underneath

- `HN_Lead.lua`. `Lead.of(gid)`: you, when the group formed round you; the one who was left the lead (`g.lead`), in a house you moved into or after your death; nobody in particular among survivors only (whoever is listened to most, as before).
- `Group.voice` and the new `Group.youLead` ask it through one hook (`Group.leadHook`). The daily thinking of a group (callers, trade, feuds, recruiting) stops only for a group you lead.
- `Lead.second(gid)`: kept with you, not with a group (`Lead.mine(key).lt = { id, how }`), so it survives groups merging and parting. Chosen in a talk (thread `second`; they weigh it), or settled by the group (most say). Which of the two holds is the group's way (`HN_Ways.lua`, `ethics-plan.md`): where the one who leads decides, only the one you named; where everybody has a say, the one they settle on.
- At the door: `Lead.door` from `Visit.absent` (on paper) and from the door talk between two bodies. What was given is a sign `owed`, taken out of the store when you stand at it.
- The report: `Air.speak` from the second's own set. Reach, channel and battery are the set's own; nothing is added. Whether you heard it is the game's to say: only when your set really gave the words out, whole (the game's own event), is it counted as told.
- Death: `Events.OnPlayerDeath` (in `HN_Others.lua`) calls `Lead.youDied`.

### Call rates

- `Lead.of`: whenever somebody asks who speaks for a group. One table read for a group with no player in it and no lead left to anybody; a few more otherwise. Nothing by the clock.
- `Lead.second`: when somebody is at your door, in a talk, and twice a second while the window is open.
- `Lead.door`, `Lead.report`: once for each caller while you are out.
- `Lead.youDied`: on your death.

### Not in stage 2b

- More of group ethics than "who decides" (`ethics-plan.md`, stages E2 to E4).
- You answering over the radio ("give them nothing"). The second decides alone.
- More of "running the base" than the door: jobs, building and stores belong to the base.
- You rising to lead a house you moved into while any of those whose house it was is left. (When none is left, it is yours.)
- Your next character is still known to everybody as the old one (the whole mod has no notion of a new character yet).

## Stage 3: real wars

Raids and fights can kill, near and far. Groups have ground they care about, and can lose it or win it. A war starts for reasons people can name, spreads through friends of the harmed, and ends by peace, by leaving, or by one side being finished.

**Raids and prisoners have a plan of their own now: `raids-prisoners-plan.md`** (Joe, 2026-12-25). What follows on giving up is the older note, and its "no prisoner economy" no longer holds.

**Giving up** (Joe, 2026-12-25: yes to all eight open features of the Overhaul audit; this one belongs here). Somebody who can't win and can't run may drop their weapon and ask for their life, by who they are and what they know of you. Then it is your call: let them go, take their things, tie them up, take them in, or worse; whoever sees or hears of it remembers. It works both ways: you and yours can give up too, instead of only dying. Groups do the same with each other far away. No prisoner economy, no trade in people. Read the audit's entry first: `hn-night\audit\overhaul-audit.md` (branch `night/audit`).

## Stage 4: coalitions (design only, for Joe to see first)

Groups standing together against a common danger: what each brings and wants, who speaks for them, what makes it fall apart, betrayal.
