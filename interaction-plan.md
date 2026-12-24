# Interaction: survivors and other people

Written 2026-12-23 at Human Nature v0.2.104, after Living was finished and combat was parked. Nothing here is built. It is a design: stages, one test per stage, how often things run, and Joe's choices.

Joe, 2026-12-23: "plan interaction. give me design choices, but we are still trying to keep things true to vanilla or IRL".

So every rule below is one of two kinds, and says which:

- **The game's**: the game already has a rule for players (emotes, shouting, trading, treating someone, factions, safehouses). Survivors follow it.
- **Real life**: the game has no rule (it has no people but players). Then the rule is what a real person would do, weighed, never a fixed number.

## 1. In very simple words

- Today a survivor looks after themselves well: eats, drinks, sleeps, keeps a home, treats their wounds, fights zombies, and defends themselves against you.
- But **other people do not exist to them.** Two survivors in one street walk through the same houses in a line and never look at each other. You can walk right up to a stranger and they say "hey", and say it again 25 seconds later.
- This module makes people real to each other, in this order: they **see** each other, they **size each other up**, they **remember** what someone did for them and to them, they **talk** by signs (and by a dialogue tree, planned on its own), they **give, treat and trade**, they **go along together**, they **fall out and fight**, and at the end two or three who trust each other **share a home**. That household is the first group.
- Late on, the game's own moods (bored, unhappy, stressed) give them a reason to seek company, and people far away start meeting too.
- **By the end of this module you see survivors party up**: two or three who met on the road walking together, by their own choice, and some of those parties settling into one house (Joe, 2026-12-23: "in this module we should start seeing npc's party up").
- It stops there. Group politics, diplomacy and trade between groups come later (Joe, 2026-12-23).

## 2. The rules that shape it (Joe's calls so far)

| His call | What it means here |
| --- | --- |
| Vanilla first, then real life | Each stage starts by reading the game's own rule. Section 3 is the list |
| All organic; groups start small; nothing spawns big; no kingdoms | Nobody is born into a group. A group is two people who came to trust each other, then a third |
| Knowledge from sight | A survivor knows what you did only if they saw it, or someone told them. No shared mind, not even inside a household |
| Weigh, don't cap | No "maximum group size", no "trust level 3 unlocks trading". Every choice is a need against a cost |
| Grey, not black and white | Two people in the same spot need not choose alike. Every line is blurred per person (`HN_Grey`) |
| Survivors follow a player's rules | What a player can do to a player (treat, trade, give, sign, shout), a survivor can do, by the same rule |
| Baseline now, traits later | One small function per number a trait could change |
| Call rates | Section 8. Seeing each other is the costly part, and is planned first |
| Witnesses act by nature; grudges mend by deeds (combat, 2026-12-23) | Both already built for you. Here they are widened to everyone |
| Never a number on screen (2026-12-23: "never. not even in a seperate mode") | What someone thinks of you shows only in how they act and what they say. No setting turns numbers on |
| "This is a framework, modules can change it" (2026-12-23) | The core holds one way of doing each thing, with a hook at every number and every choice, so an add-on can change it. No optional modes inside the core |
| Love, fear and need (2026-12-23: "Love is Rick, Fear is Negan, Need is Jesus") | Three separate reasons a person stays with someone or works for them. Stage P3 |
| A natural spread of people (2026-12-23: "the rare few that kos, the not so rare few that want nothing to do with you") | Who you meet is the mix you would expect in that world. Stage P2 |

## 3. What the game gives us

Read from the game (42.23: its Lua and the jar) on 2026-12-23. Read, not run: each stage checks its own calls again before building.

| Thing | The game's rule for players | What we take |
| --- | --- | --- |
| **Emotes** | A wheel on a held Q with 23 signs in four groups. Friendly: wave hi, wave bye, clap, thumbs up, thank you. Hostile: insult, stop, surrender, thumbs down. Group: follow me, come here, yes, no, shrug, undecided. Signal: cease fire, OK, move out, freeze, follow behind, fire, come front, salute. Most have versions for a two-handed weapon, a gun and sneaking | You already have the wheel: nothing to build for your side. The game's own way of playing one does not work on our bodies, so survivors play the same clips through our rule files, as they do for eating and reloading. The game layers a sign over the legs; our bodies cannot, so a survivor signs standing still, or with an upper-body copy of the clip (the tool for that exists) |
| **Shouting** | A tap on Q: "HEY!", heard 30 tiles (6 when sneaking: "psst"; three times as far with a megaphone). Zombies hear it too | Survivors already hear a person's noise. A shout becomes something they can tell from a footstep |
| **Talking** | Text chat: say carries 30 tiles, a shout 60 | A line over a head is read only by those in earshot. The game's own "say" refuses a zombie body; one lower-level call should work, and needs one look in game (P4) |
| **Trade** | Right-click a player, "Trade": they are asked and say yes or no. Both must stay within 2 tiles. Up to 20 things a side; both seal the offer, then it is done | P6, rule for rule |
| **Giving** | There is no "give". Players trade with nothing asked back, or drop it | A gift is a trade with one side empty |
| **Treating someone** | Right-click, "Medical check": within 2 tiles, and they must say yes. Then you treat their wounds as your own. First Aid decides how much of the wound you can see, how long it takes, how long a bandage lasts and how much stitching hurts. A Hemophobic player cannot do it | P5, rule for rule. A survivor saying yes or no is the weighing |
| **Factions** (multiplayer) | A name, an owner, members. The owner invites, the other says yes or no. One faction each. Members can leave; the owner can remove someone or hand it over. No size limit | The model for a household (P9): asked, accepted, free to leave, no limit |
| **Safehouses** (multiplayer) | A claimed home. Only a house (it needs rooms a home has), not a spawn house, one each, you must be inside, and **nobody else may be inside: no zombie, no person**. The owner lets members in. By server choice: strangers can be kept out, and only members may take things. Left unvisited for 6 real days, the claim lapses | A survivor's home follows the same claim rules. "Members only take things" is the game's own answer to stealing: an owner's choice, not a law of nature |
| **Names** | By server choice: shown, hidden, or shown on mouse-over. Hidden when sneaking or behind you | Joe's choice 2 |
| **Mood and company** | **The game has one rule for company:** boredom falls while you are speaking, and falls slowly when survivors are near you. Unhappiness comes from boredom and stress. Stress comes from noise, wounds, blood (Hemophobic) and no cigarettes. There is no loneliness | Joe's choice 11. The company rule is the game's own |
| **What the game's makers left behind** | Unfinished survivor code is still in the game. Each survivor had eight numbers: bravery, loner, aggressiveness, compassion, temper, friendliness, favours indoors, loyalty. A count of **how often two had met**. Things one could **observe** about another: tough or weak, nervous or confident, aggressive or friendly, quiet or loud. A group had members, a leader and **a house**. Survivors could be made **alone, as a family, or as a group**, of three kinds: friendly, neutral, aggressive | Not code we can use, but it shows what the game meant: people judged by what shows (P2), knowing someone by having met them (P3), families (choice 10), a group being a leader and a house (P9). Two of their numbers we lack: loner and loyalty (choice 16) |

Not in the game at all: a relationship between two people, dialogue, orders, a give action, loneliness.

## 4. What other mods taught us

Read on 2026-12-23: Bandits and its Week One add-on, Knox Event Expanded, ProjectSurvivors, Superb Survivors, and a closer read of A-Life and its Jimmy add-on (Joe: "a-life does this well"). Read only, nothing copied; Stay With Me left unread. What follows is what they do, in our words, and what we take.

**What A-Life does well, and where it goes in this plan**

| A-Life's idea | Here |
| --- | --- |
| One row per person about you: a number, when, and **the strongest reason in words**. It drifts back toward that person's own resting view of people, not toward nothing | P3. Our grudge memory already keeps the number, the time and the worst of it in words. Added: the resting view is their own trusting nature, so a trusting person drifts back to mild goodwill and a wary one to mild doubt |
| A blow is **judged a moment later, with what was going on**: an accident, a rescue, self-defence. Whoever acted first stays "the one who started it". A couple of accidents are forgiven | P3 and P8. We judge accidents already (a zombie on the line). Added: who started it. Hitting back at someone who came at you is not held against you by those who saw the start |
| **News travels only with someone who saw it and got away.** Hearsay is weaker, fades faster, and cannot make an enemy by itself | P10, as written, and it is our rule already (knowledge from sight) |
| **A fairness gate before any first blow**: a warning and a few seconds, or you could plainly see them, or you struck first | P8. One gate for every first blow between people, yours included. The hostile warning that exists becomes this gate |
| A **stand-off instead of a fight**: a stranger who is uneasy tells you to stop, to put the weapon away, asks who you are. You calm it by what you do: hands up, weapon away, weapon lowered, backing off. A calm ending is remembered for a day | P2 and P4. A wary survivor challenges before anything else, and you answer with deeds the game already has (the surrender sign, putting a weapon away, walking back) |
| Aiming a gun at someone counts, and is excused when a zombie is the nearer thing on the line | Built (the Threat test). The excuse is added in P3 |
| What they **tell** you depends on what they think of you: the truth, something vague, nothing, or a lie. Patience runs out; they stop and face you to talk, and break off for danger | P4 and P7. Truth, vague or nothing by trust. Lies are Joe's choice 17 |
| **"Stranger" until you know them** | Joe's choice 2 |
| Trade priced by their need and by what they think of you; paying over the odds counts as a gift | P6 |
| A refusal that **says why**, and how far off you are ("I don't know you well enough") | P5 to P9: every "no" gives its reason in a line |
| Seeing each other kept cheap: one shared list of bodies, one sight answer per pair kept a moment, a cap on sight checks a pass | P1, the same three ideas |

**Where we part from A-Life, on purpose**

- **No factions.** A-Life's people are born into about 176 factions with a fixed table of who hates whom; a stranger's first view of you comes from that table. Ours has no table: a stranger's view comes from what shows of you and from their own nature. That is Joe's "all organic".
- **One memory, not four.** A-Life stacks a faction table, a world reputation, a faction standing and a personal opinion, plus a yes-or-no grudge on top. They contradict each other and several are switched off. We keep the one memory per person.
- **Survivors notice each other.** In A-Life a person only ever notices an enemy; two neutral people do not exist to each other, and their talk is for show. Here P1 comes first, and everything a survivor can do with you they can do with each other.
- **Nobody is recruited by a switch, and nobody teleports.** A-Life's companions come from a list of people who can be hired, never leave unless written to, and jump to you when unseen. Ours weigh it, can leave, and walk.
- **Nothing is permanent.** A-Life's own notes list what went wrong: hostility that never ended, one stray blow turning a whole base, the nearest player blamed for what another did, warnings that came too fast. Each is a rule here: grudges fade and mend, blame needs sight, the warning has its seconds.

**From the others**

| Mod | Worth learning | Their trouble |
| --- | --- | --- |
| Knox Event Expanded | What two people think of each other is **worked out from memories that fade**, each marked took part, saw it, or heard it. A meeting has three beats: notice, challenge, settle, with one person speaking for a group. Trespass gets warnings first. Groups merge when their leaders get on | Gossip, leaving and quests left unfinished |
| Superb Survivors | **A group grows round a claimed building**: a loner settles, the next one to settle there joins. Hungry members leave. A loner who sees a stranger calls out, walks over and greets them once | Joining is a dice roll with no reason; nobody replaces a dead leader |
| ProjectSurvivors | You **cannot tell what a stranger is until they act**. Putting your hands up or paying buys a truce. Two people swap a couple of lines when they pass | Whole groups are rolled friendly or hostile when made, and flip for good on one blow; groups never grow |
| Bandits Week One | **Lesser wrongs count**, not only blows: breaking a window, taking from a shop, aiming at people. Defending your own home is allowed. The emote wheel is mapped to things said | Every wrong scans every person; nothing is ever forgiven |
| Bandits | A cheap distance sum before any sight check | Hostile or not is a flag; joining is instant |

**What almost all of them get wrong:** hostility for ever; blame with no need to have seen it; nearly everything is about the player, and person to person is only fighting or chatter; groups made whole instead of grown; scanning everyone on every event.

## 4b. What Joe already decided: A-Life NPC Overhaul

Joe, 2026-12-23: "look at the features of my npc mod to see where i already made those decisions". His earlier mod, A-Life NPC Overhaul (his own work, on top of A-Life; stopped in favour of Human Nature), was read on 2026-12-23: its documents and the header and tuning tables of about 150 of its files. Its own status notes say most of it after 0.8.7 was written and checked outside the game but not played, so these are his design calls, mostly unproven in play.

**His rules there, in his words**

- "You never see a number for any of it, only how they act around you." Numbers were shown early on and taken out.
- "Nothing spawns."
- "Your camp is one more group." "You're not the hero of the map." "They don't wait for you, and they don't need you."
- "Realism: if it works that way in real life, the mod does it."
- The mirror: "NPCs can do to the player everything the player can do with them."
- A group "only knows what its people saw, heard on the radio or were told", and some of it is old or wrong.

**What he decided, against this plan's choices** (the numbers are section 10's)

| # | In Overhaul | Against this plan |
| --- | --- | --- |
| 1 | Typed and spoken talk with an optional AI, and 73 topic trees of two or three choices, each offered only when its facts are true. A table of things to talk about with no AI was planned | The dialogue plan starts from these |
| 2 | "Stranger" until they say their name, you ask, or someone says it in earshot. A liar may give a false one, found out when someone uses the real one | The same pick, with two more ways to learn a name |
| 3 | Wary but civil: "polite, a little wary, but you can still chat and joke". They will not answer personal questions, take orders, or walk up to chat. By temperament | The same pick. Wary is not unfriendly |
| 4 | Yes. They size you up: your weapon's real power and state, your armour, your health, your people against theirs | The same pick |
| 5 | Time together, fighting beside them, saving them, gifts, medicine, a kept word, and kind words (a little, capped a day). Lost by cruelty that was seen, a broken word, a caught lie, time apart | **Pick changed:** words count a little, capped a day; a promise kept or broken counts |
| 6 | They do steal from you, for a reason: resentment, greed, hunger. Unseen, nobody knows. You stealing from them is held against you when seen; the second time they face you with it: pay back, talk it out, or run | The same pick: not until P8 is built, then yes. The "face you with it" step is added to P8 |
| 7 | Both ways. You ask them; a friend may offer to settle or travel with you; strangers turn up uninvited. They may come and look first, ask questions, and set one condition. Those already living there have a say | The same pick. The visit and the condition are added to P9 |
| 8 | Not automatic. "They can say no, and tell you why." They leave when neglected. Someone held only by fear resents it, steals, and turns on you when you are hurt or asleep | The same pick |
| 9 | "Personality alone never makes anyone hostile." Violence comes from need and grudges, always with a warning or a demand first. A grudge grows in steps: fists, then a weapon, then coming back later with friends | The same pick. The steps are added to P8. **One thing already built here differs:** the hostile nature of combat's H8 turns on you from nature alone (with a warning). His to keep or drop |
| 10 | Yes: family, partners, best friends, rivals. Grudges pass to family. Slow romance. Children: rejected | The same pick, wider: a starting pair may be family, partners or friends. Romance forming in play moves from "not planned" to "later, with dialogue" |
| 11 | Much more than the game has: grief and funerals, loneliness, stress, breakdowns, a camp's morale | Settled 2026-12-23: mood may go beyond the game's own. See choice 11 |
| 12 | A whole layer of group politics: leaders, councils, votes, splits, merges, war with demands first, trade, radio | Unchanged: its own plan, starting from these |
| 13 | Yes: people far away eat, travel real road hours, trade, fight and die | The same pick |
| 14 | Aiming alone draws words, "no opinion change". A spoken threat or a hold-up is remembered | **Pick changed** to match |
| 16 | Loyalty as its own thing, and nineteen traits, among them proud, greedy, deceitful, paranoid, loyal | **Pick widened:** loner and loyalty (the game's), plus pride and honesty |
| 17 | Yes, both ways. They lie about feelings, names and places; you can lie and it is checked against what they later see. A caught liar is trusted less | **Pick changed** to yes |
| new 18 | Three things hold a person to you: love, fear and need, plus loyalty | Settled 2026-12-23: three, kept apart |
| new 19 | No numbers shown, ever. A vague cue at most ("Wary of you. Hand near the knife.") | Settled 2026-12-23: never, in any mode |

**What he found did not work there** (from its own notes): riding on another mod's people and fights; building new things on things not yet played ("content on untested content = bad"); idle people; about forty windows and menus; visible relationship numbers; a friendly word being taken as an invitation to move in.

## 5. Stock-take: what is built that this stands on

| Built | Where | What Interaction adds |
| --- | --- | --- |
| Seeing a player: 70 tiles by day, light, weather, sneaking, last place seen | `HN_Sense.lua` | The same eyes pointed at other survivors |
| Remembering who hurt them, fading over about two weeks, mended by a deed | `HN_Grudge.lua` (`rec.gr[who]`, any name fits) | A good side to the same memory, and survivors' names in it |
| Struck: fight back or get away; a warning first; pinned; a hostile nature; a gun held on them | `HN_Defend.lua` | A survivor in the player's place |
| Witnesses: keep clear, leave, or step in | `Defend.witness` | Helping the one struck |
| Six personality numbers; **trust and ambition are read by nothing yet** | `HN_Traits.lua` (`rec.pe`) | Trust is read from stage P2 on; ambition waits for groups |
| "Who do I trust" hook, used for steadiness in a fight and running to friends | `Flee.alliesHook`, `HN_Pressure.lua` | Filled from the memory of stage P3 |
| A voice: "hey", grunts; text over heads | `HN_Voice.lua`, `RT.say` | More to say, and a reason to say it |
| A home, and "somebody lives there" counting against a house | `HN_Home.lua` (`Home.taken`) | Seeing who lives there; sharing it |
| Food kept at home; a pack; knowing what they are short of | `HN_Larder.lua`, `HN_Pack.lua`, `HN_Stock.lua` | What they can spare, and what a thing is worth to them |
| Treating their own wounds, every step the game has | `HN_Treat.lua` | The same hands on someone else |
| Life far away, at real houses, once a game hour | `HN_Paper.lua` | Meeting there too |

## 6. The stages

One commit each, one test button each, a lesson each. Sizes: small is one build, medium two or three, large a stage of its own. Each stage starts by reading the game's own rule from the jar or its Lua.

| # | Stage | You will see | One-press test | Size |
| --- | --- | --- | --- | --- |
| P1 | **They see each other** | A survivor turns to look at another who comes into view. Someone sprinting past in terror makes others look where they came from. Two do not go through the same house in a line | "Notice test" | Medium |
| P2 | **Sizing someone up** | A stranger does not let you walk right up. By their nature and by what they see of you (weapon out, blood, hurt, alone or not), they carry on, watch you, keep their distance, move off, or warn you away. The same toward each other | "Stranger test" | Medium |
| P3 | **What they hold for you, and against you** | Deeds they saw count for you as blows count against you. A survivor you have helped lets you nearer and steadies beside you. "Show them" lists who they know and what they think | "Trust test" | Medium |
| P4 | **Signs, and the door to talk** | Survivors use the game's own emotes, and read yours when they see them: a wave, "stop", "come here", hands up. They hear a shout. Talk itself (the dialogue tree) has its own plan and plugs in here | "Sign test" | Large |
| P5 | **Giving and treating** | You hand a survivor food and they remember it. One who trusts you lets you treat their wound, and may treat yours. Survivors do both for each other | "Give test", "Tend test" | Medium |
| P6 | **Trade** | Swap things with a survivor. What a thing is worth to them depends on what they are short of. No money | "Trade test" | Medium |
| P7 | **Partying up** | Ask someone to come with you; they weigh it. Two walk as a pair: one follows the ground the other walked, they keep pace, wait at doors, tell each other what they know. Pairs form between survivors too | "Together test" | Large |
| P8 | **Falling out** | Survivors hold grudges against each other, rob when desperate (a demand first), defend their home against a stranger, and fight, with the wound rules they already have. Others who see it help the one hurt | "Feud test", "Trespass test" | Large |
| P9 | **A shared home: the first group** | Two who trust each other move into one house, share its food, treat each other and stand by each other. A third can be let in if those inside trust them. People leave when it stops being good | "Household test" | Large |
| P10 (built, v0.2.116 and 121) | **Word of mouth** | What you did reaches people who did not see it, only by being told, face to face, and weaker each telling | "Told test" | Small to medium |
| P11 (built, v0.2.121) | **Company and mood** | Survivors get bored, unhappy and stressed by the game's own rules, and company eases boredom, as it does for a player. Someone who has been alone a long time seeks people out; a loner does not | "Mood test" | Medium |
| P12 (built, v0.2.122) | **Life far away catches up** | People you cannot see meet, fall out, and move in together too, by dice, once a game hour | "Far test", extended | Medium |
| P13 (built, v0.2.123) | **Self-test, a long run and fresh eyes** | Nothing new. An "Interaction self-test"; the Day test with a dozen people for two days; two helpers who did not write it look for faults | "Interaction self-test" | Small |

The windows a player uses for all this (the on-screen buttons, the talk window, the trade and medical panels; no right-click menus) are planned in `ui-plan.md`, and the order of all three plans together is its section 6.

P1 to P3 are the ground floor: nothing else works without them. P4 to P7 are the friendly side, P8 the unfriendly side, P9 to P12 the group and its life.

## 7. Each stage, in a few lines

### P1. They see each other

**Built, v0.2.106 (2026-12-23), `HN_Meet.lua`.** Notice test passed in game by self-run. Cost, by the Stress test (20 survivors, 40 zombies): 53.5 ms of work a second before, 58.5 after, 236 and 235 frames a second. "Taken" is still known by magic to people on paper (far away), until P12.

- **Rule (real life; the game has no people but players):** the same eyes they have for you. Distance, light, weather, the cone they are facing, walls. No new sight rule is invented.
- **What is kept.** For this session, per survivor: who they see now and where. Saved, per survivor: a short list of people they have met (first seen, last seen, how often). A face seen once and never again is forgotten after some days, so the list stays short.
- **What it changes at once**, with nothing else built:
  - Fear spreads: someone running in terror raises the worry of those who see it, and they look where that person came from (brain review gap 8).
  - A house someone is already searching counts for less, so three people do not file through one kitchen.
  - A home somebody is seen living in is known to be theirs (today "taken" is known by magic).
- **Cost first.** Everyone looking at everyone grows with the square of the crowd. So: one shared job; a pair is checked once and the answer serves both of them (if nothing stands between A and B, nothing stands between B and A; only the facing differs); far pairs are checked less often, as for players; a fixed number of wall checks a pass, the rest wait their turn. Section 8 has the numbers.
- **Test.** Three pairs are set up: face to face, back to back, a wall between. PASS when only the right ones know of each other.

### P2. Sizing someone up

**Built, v0.2.107 (2026-12-23), `HN_Stance.lua`.** Every number is at the top of that file, all Joe's to change. Left for later: the surrender sign as an answer (P4 reads signs), how many are with you (P7), your armour, and a demand from those who take what they can (P8; until then they warn and attack, as in combat's H8). His word that day: the automatic whispered "hey" goes, greetings are organic; recorded voices for basic lines may come later from an open pack (`Talk.say` is the one place every line goes through).

- **Rule (real life):** a stranger is judged by what shows. Things that count, each a weight: a weapon in hand, and whether it is up; blood on them; how hurt they look; running or calm; alone or with others; what they are doing (fighting zombies, going through a house, standing in my home); how close, and whether they are coming closer; day or night; and whether I am armed, hurt, cornered, or at home.
- **Against their own nature:** trust (read for the first time), caution, nerve, kindness, temper, and the four new numbers (Joe's choice 16, settled: loner, loyalty, pride, honesty), which this stage adds to every person.
- **A natural spread of people (Joe, 2026-12-23).** Nobody is given a label. The spread of those numbers is set so that the world holds the mix you would expect, and the shares below are a starting guess, his to change:

  | What they are like to a stranger | Roughly | How it shows |
  | --- | --- | --- |
  | Open | 1 in 6 | Greets you, lets you near, talks |
  | Wary but civil | nearly half | Watches, keeps a few tiles, will talk, not about themselves |
  | Wants nothing to do with you | 1 in 4 | Moves off, or tells you to keep walking; will not talk |
  | Takes what they can | 1 in 10 | Friendly or quiet until they have the edge, then a demand |
  | Kills on sight | 1 in 30 | No warning. Still weighs the odds: they are deadly, not stupid, and do not start what they would lose |

  The same person is not the same to everyone: someone who wants nothing to do with strangers may be warm to a person who has earned it. The shares are about first meetings.
- **The answer is a stance toward that one person**, blurred per person and moment: at ease, wary, afraid, or set against them. It shows in what they do: carry on; turn and keep watch; keep so many tiles off; move away or go indoors; or the warning that already exists ("back off").
- **It applies to you.** Walking up to a stranger with an axe in your hand is not the same as walking up with empty hands. The repeated "hey" goes: one greeting, when the stance allows it.
- **A challenge before anything else.** A wary person who cannot or will not move off (at home, cornered, or steady and armed) tells you to stop there, and to put the weapon away. You answer by what you do, with things the game already has: stop, put it away, the surrender sign, walk back. Doing it eases them; ignoring it makes it worse. A calm ending is remembered, so the same person does not challenge you again an hour later.
- **You cannot read their mind.** What a stranger thinks of you shows only in what they do. The reason in words is for "Show them" and the tests.
- **The game's part:** what shows on a player shows on you (weapon in hand, the blood the game draws on clothes, a limp).
- **Test.** The nearest survivor is given three fixed natures in turn while you stand armed, then unarmed. PASS when each stance is the one that nature should give. The line over their head says why ("wary: stranger, weapon out").
- Rate: asked when someone comes into view, and again when something that shows changes (a weapon drawn, coming closer by a band). Not on a timer.

### P3. What they hold for you, and against you

**Built, v0.2.109 (2026-12-23), `HN_Grudge.lua` (the memory) and `HN_Bond.lua` (trust, love, fear, need).** `Grudge.deed(rec, who, kind)` is the one way in for anything good; its kinds and their worth are `Grudge.DEEDS`, with treated, gift, trade and promise ready for P5, P6 and dialogue. `Bond.why(rec, who)` says what would hold somebody, for P7 and P9: today nothing asks it but the list and the test. Need has one source so far, safety; food, care, water and a home are wired and wait for the stages that give them. Left for later: theft (P8), lies and broken promises (dialogue D6), and that they thank you with more than words. All numbers are Joe's to change.

- **Rule (real life), built on the grudge memory:** one memory per person about each person they know. Against: blows (built), a weapon held on them, theft they saw, a broken deal. For: saved from a zombie (built), a wound treated, food or goods given, a fair trade, time spent near each other in peace, a fight fought side by side, a promise kept, and a kind word (a little, and only so much in a day). A broken promise and a lie found out count against.
- **Trust in someone is worked out, never stored:** what they hold for you, less what they hold against you, plus how long they have known you, through their own trusting nature. A trusting person gets there in days; a wary one in weeks.
- **Fading:** as grudges do, and toward their own resting view of people, not toward nothing: a trusting person drifts back to mild goodwill, a wary one to mild doubt. A small kindness fades in days. Someone who saved your life is not forgotten, as a really bad wound is not.
- **Who started it.** A blow is judged with what was going on. Accidents are let go already (a zombie on the line); the same now for a gun pointed past them at a zombie.
- **A weapon pointed at them (Joe, 2026-12-23).** A bat or a knife raised at someone draws a reaction and nothing more. A gun pointed at someone draws a warning to put it down; kept on them after that, it is a threat: held against you, feared, and answered as a threat is today. And whoever struck or threatened first is the one it is held against: hitting back is not held against you by anyone who saw the start. Someone who saw only the end may judge it wrong, as in life.
- **The reason is kept in words** (the memory already keeps the worst of it): "you treated my leg", "you robbed me". Every refusal later in this plan says its reason from here.
- **Three reasons to stay with someone (Joe, 2026-12-23: "i still want some level of love, fear, and need, for a reason to stay partied with you or work at your base. Think: Love is Rick, Fear is Negan, Need is Jesus").** Kept apart, per person about each person, because they feel different and end differently:

  | | Comes from | Someone held by it | It ends when |
  | --- | --- | --- | --- |
  | **Love** | The good side of the memory: saved, treated, fed, time together, a kept word | Stays through hard times, stands by you, forgives a mistake | Harm from you, a broken word, long neglect. Slowly |
  | **Fear** | What you did to them or in front of them, and how dangerous you and yours look beside them | Does as told, says little, resents it. Small signs: things go missing, they hang back | The fear lifts: you are hurt, asleep, outnumbered, or gone. Then they leave, or turn on you |
  | **Need** | What they get from you that they could not get alone: food, a safe bed, treatment, protection. Read from their real hunger, wounds and safety | Stays and works while it lasts. No warmth owed | You stop providing, or someone offers better |

  Any one is enough to keep a person in a party or a home; which one it is decides how they behave there and how it ends. A person can hold more than one. Love is the only one that survives bad weeks. Loyalty (the new number) is how hard any of them is to break.
- **No numbers on screen, in any mode** (Joe's choice 19, settled). What someone thinks of you shows in how they act and what they say. The numbers can be read by an add-on through a hook; the core never draws them.
- **What reads it:** the stance of P2 (a friend may come close with a weapon out), steadiness in a fight and running to friends (the hook that exists), and every later stage.
- **Test.** A deed raises it, a blow lowers it, an unseen deed does nothing, and it never drops below the share that "never goes".
- Rate: on the event only. Nothing ticks; "how much now" is worked out from "how much, since when", as today.

### P4. Signs, and the door to talk

**Built, v0.2.111 (2026-12-24), `HN_Signs.lua` and `HN_SignWheel.lua` (which listens to the game's wheel).** The door to talk was already there (U1, D2). Every number is at the top of the file, all Joe's to change. A sign to somebody is for those you face; hands up and cease fire for all who see. "Follow me" is read as "come here" until P7. A shout brings a friend who has no zombie near and is not busy. Left for later: signing while walking (needs upper-body copies of the clips), a survivor putting their own hands up (P8, with hold-ups), survivors beckoning each other (P7), and yes, no, shrug and the squad signs, which say nothing to them yet.

- **The game's rule:** players already have a wheel of 23 signs (hold Q) and a shout (tap Q). So you need nothing new to sign to a survivor.
- **Survivors sign.** Our rule files play the game's own sign clips on a body, as they already play its eating, drinking and reloading clips. Standing still at first; signing while walking needs upper-body copies of the clips, which the reload-at-a-walk tool can make.
- **Survivors read.** A sign counts only if they saw it; a shout only if they heard it. What it does is weighed by their stance toward the signer, never obeyed like a switch:
  - a wave: a greeting. Eases a wary stranger a little, once.
  - stop / freeze: a wary person halts; one set against you does not care.
  - come here, follow me: weighed by trust (P7).
  - hands up / surrender: takes "threat" off what shows of you.
  - an insult, a thumbs down: a small thing held against you. A thank-you, a thumbs up: a small thing for you, once.
  - cease fire: weighed by one who is fighting you, as backing off is today.
  - the rest of the wheel (move out, fire, come front, follow behind) are orders for a squad: the tactics plan.
- **Words: the dialogue tree (Joe's call, 2026-12-23).** Signs cannot say "do you have water?" or "I'll trade". Talk is a big dialogue tree with a plan of its own: `dialogue-plan.md`. What this stage leaves ready for it: a survivor who stops and faces you to talk and breaks off for danger; what they are willing to tell, by trust (the truth, something vague, nothing); the reason in words behind every yes and no (P3); and who is in earshot (the game's say carries 30 tiles). Trade and Medical check, which the game gives a player for another player, sit beside it as on-screen buttons (`ui-plan.md`).
- **One thing to settle in game first:** a line of text over a survivor's own head. The game's "say" refuses a zombie body; a lower-level call should draw it. If it does not, their lines stay where they are today.
- **Survivor to survivor:** the same signs, the same reading. They greet, warn and beckon each other.
- **Test.** Each sign in turn at the nearest survivor, once seen and once behind their back. PASS when the seen ones are answered by stance and the unseen ones are not.
- Rate: on the sign. Reading one is a handful of compares for each person who sees the signer.

### P5. Giving and treating

**Built, v0.2.112 (2026-12-24), with `ui-plan.md` U3: `HN_Give.lua` (what a thing is worth to them, giving away), `HN_Tend.lua` (your hands, who says yes, a survivor doing it), `HN_Hands.lua` (your timed actions), `HN_SidePanel.lua` (the docked panel).** All numbers are at the top of the first two, Joe's to change. The rules of treating are still `HN_Treat`'s, which now asks a pair of "hands". A survivor goes to help another who has been hurt for five seconds with nothing done about it, witnesses included; food and water are shared between people at ease with each other. A friend who sees you hurt brings it up when you talk; coming over to you by themselves is dialogue's D7. Left for later: treating by a survivor far away, taking a splint off, burns and poultices (nothing burns them yet), and a debt remembered for what they gave you (D6). Cost, by the Stress test: 59.8 ms of work a second with 20 survivors and 40 zombies (58.5 before); 193 frames a second (235 in the run before P2; the save has gathered corpses since).

- **The game's rule:** a player treats another player by asking ("Medical check"), within 2 tiles, and the other must say yes. First Aid decides how much of the wound they can see, how long it takes and how well it holds. A Hemophobic person cannot do it. There is no "give": players trade with nothing asked back.
- **Giving.** You offer a survivor an item, as a trade with your side only; they take it if they want it. What it counts for depends on their need: bread to someone starving counts for a lot, a fifth tin to someone with a full larder for little. Survivors give to someone they trust who is in need, by kindness and by what they can spare.
- **Treating.** The "yes" the game asks of a player is the weighing here: a survivor lets you treat them if they trust you enough, or if they are hurt badly enough not to be choosy. They may offer to treat you. Between survivors, the more skilled one does it. Treating someone is the second deed that mends a grudge (Joe's call of 2026-12-23, waiting since then).
- **Witnesses help** (combat's C3): someone who sees a person struck may go to them afterwards and treat them.
- **Test.** "Give test": a hungry survivor is handed food; trust goes up by more than for one who is full. "Tend test": a wounded survivor who trusts you is treated; one who does not, refuses.

### P6. Trade

**Built, v0.2.117 (2026-12-24), `HN_Trade.lua`, `HN_TradePanel.lua`.** All numbers are at the top of the first, Joe's to change. **Later (Joe, 2026-12-24):** "items will be weighted so trades are more fair. And then depending on the survivors/groups needs, the trade prices change": a weight for every item (`Trade.base`), and a group's needs on top of one person's (the hook). Left for later: survivors swapping among themselves (those who live together already share), haggling in words, and news as payment (round 2 of the writing has the lines).

- **The game's rule:** you ask, they say yes or no; both stay within 2 tiles; each side puts in up to 20 things; both seal the offer, then it happens. The game's own trade window only works between players in multiplayer, so ours is a window of our own that follows the same steps.
- **Real life for the rest:** no money. A survivor values a thing by their own need: what they are short of is worth more to them, what they have plenty of is worth less. They will not trade away the last of what keeps them alive. A fair deal counts for you a little; a deal they felt forced into counts against you.
- **Test.** A survivor short of water and long on food is offered water for food and takes it; offered a bad deal, refuses and says why.

### P7. Partying up

**Built, v0.2.113 (2026-12-24), `HN_Party.lua`; the talk is `writing/together.txt`.** Joe's order that day: P7, P8 and P9, then dialogue D9 and D10; "run the test and send screenshots instead" of stopping for his. All numbers are at the top of the file, his to change: over 16 they come along, under 4 they leave (lower for the loyal). Survivors pair up once they have known each other half a game hour or met before; the one with more ambition and nerve leads. The sign "follow me" asks somebody at ease with you. Left for later: seats in a car, ropes, lies among what they tell (dialogue D6), a leader choosing where to go by what the others need, and more of life far away (P12: today a far follower is simply where the one they follow is).

- **Rule (real life):** people travel together when it is safer or easier than alone. Asking is a sign or a word; the answer weighs trust in you, their own need (hungry and alone says yes sooner), their nerve, how much they like company at all (the loner number, choice 16), and what they would leave behind (a home, a stocked larder). A "no" says why.
- **How it looks.** The pair moves as tactics stage T1 already describes: one follows the ground the other walked, keeps pace, goes through a door one at a time, waits when the other falls behind. No teleporting, no magic leash.
- **Survivors party up with each other, not only with you.** Two who meet, get on, and are each better off not alone start walking together; a third can fall in. This is the thing to see by the end of the module. A party is people travelling together; if it settles in one house it becomes a household (P9).
- **What holds a party is love, fear or need** (P3), and it shows: a party held by love waits for its slowest and shares its food; one held by need splits when the food runs out; one held by fear loses people in the night.
- **It is not obedience.** A companion eats, sleeps and flees by their own needs. They can say no to a thing, and say why. They leave when none of the three holds them any more.
- **They tell each other things:** where water is, which house is empty, where zombies were. Told when together, not sent through the air. How much they tell follows trust: the truth, something vague, or nothing; and from a dishonest person who is set against you, a lie (choice 17). A lie is found out only by what is seen later.
- **Between survivors:** pairs form the same way, without you.
- **Test.** A survivor who trusts you is asked along and follows through a door and round a corner; one who does not, refuses. PASS on both.
- Rate: a follower picks their place about once a second while moving, nothing while standing.

### P8. Falling out

**Built, v0.2.114 (2026-12-24), `HN_Feud.lua` and `HN_TheftWatch.lua`.** Every number is at the top, Joe's to change: a grudge of 8 is words, 20 shoves, 40 weapons; a warning lasts six seconds; somebody robbed puts down about half their food and drink. Between two survivors all four reasons work. Toward you: told twice to leave their home, or seen taking from it twice, they face you, then weigh it as if struck. Left for later: a survivor asking *you* for your food at gunpoint, and you holding *them* up (both need the hard talk of dialogue's round 2; today a hostile one warns and attacks, as in combat's H8), coming back later with friends, and houses you have built yourself, which are still left alone by everybody.

- **Rule (real life):** people do not attack strangers for nothing. A fight between survivors needs a reason, and the reasons are: a grudge; hunger or thirst bad enough to rob (a demand first: "leave the bag"); a stranger in their home who will not go; or the rare hostile nature that already exists.
- **One gate before any first blow between people:** a warning and a few seconds to answer it, unless the other struck first. The hostile warning that exists becomes this gate. **The one exception is the rare few who kill on sight** (P2): no warning from them.
- **A grudge grows in steps,** as it would: words and keeping away, then fists, then a weapon, then coming back later with someone who will stand with them.
- **It works both ways.** You can hold a survivor up as they can hold you up: whether they fold is the sizing up of P2 (a gun pointed counts for more than a gun held, a weapon for more than a threat with empty hands, which is called as a bluff).
- **Lesser wrongs count too**, each small: a weapon held on someone, taking from their home, breaking into it. Defending your own home is never a wrong.
- **What is reused:** the grudge memory with a survivor's name in it; the weighing of fight or get away; the warning; the wound rules a body already has; guns, with the hold-fire rule for friends in the line.
- **Witnesses** pick a side by what they hold for each of the two, and by their own nature: keep clear, leave, step in, or help the one hurt afterwards.
- **Stealing.** Taking from a house nobody lives in is scavenging. Taking from a home they know is someone's happens only to the desperate or the unkind, and being seen at it is held against them. Joe's choice 6 covers your own things. Someone who knows who took from them does not go straight to a fight: they face them with it first, and it can be paid back or talked out.
- **Getting away from a person** gains what getting away from zombies has: a known door, the furthest room, a look out before coming back (left open in combat's G2).
- **Test.** "Feud test": one survivor is given a heavy grudge against another; PASS when the weighing, the warning and the fight or flight all happen between two bodies, and a third who sees it acts by nature. "Trespass test": a stranger is walked into someone's home; PASS when they are warned before anything else.

### P9. A shared home: the first group

**Built, v0.2.115 (2026-12-24), `HN_House.lua`; the talk is `writing/home.txt`.** All numbers are at the top, Joe's to change: over 32 they move in, everybody there must think 12 of the newcomer. Whoever moves in stops trailing after the other: ask them along again when you go out. Your home is any house nobody else lives in where you ask somebody to stay. Left for later: coming to look first and setting a condition, chores beyond bringing food home and shutting the house up at night, ambition and who is listened to (the tactics plan), and households far away meeting and splitting (P12).

- **The game's rule:** in multiplayer a faction has an owner and members who were asked and said yes; anyone can leave; there is no size limit. A safehouse is a claimed house its members share: a real house, claimed from inside, with nobody else in it, one each. Whether strangers may walk in, and whether only members may take things, are the owner's choices. A claim nobody visits lapses. That is the model: asked, accepted, a shared house, free to leave. The game's unfinished survivor code had the same shape: a group was its members, a leader and a house.
- **Real life for the rest.** A group here is a household: people who share one home and its food. It starts when one of two who trust each other asks the other in. There is no size limit; what limits it is beds, food, and that a newcomer has to be trusted by the people already inside (the wariest of them counts most).
- **What members do for each other:** share the larder, treat each other, stand by each other in a fight (the "sides" combat was waiting for), come home to the same place, tell each other what they saw.
- **Who leads:** nobody has to. When something must be decided for all, the one the others trust most is listened to (the tactics plan builds on this). Ambition is read here for the first time: it is who wants to be that person.
- **Leaving:** when none of love, fear or need holds them any more (P3): the home is worse than being alone, the one they feared is gone or weak, or a member did them harm. Sooner for some than others (the loyalty number). A household of one is just a home again.
- **Working at your base.** Someone living with you does a share of the work for the same three reasons, and how they do it follows the reason: gladly, grudgingly, or for as long as they are fed.
- **Coming to look first.** Someone asked in may come and see the place before deciding, and may set one condition (a friend comes too; a bed of their own).
- **Asking in and being refused:** the answer says why, and roughly how far off you are ("we don't know you well enough yet").
- **You:** a household can ask you in, and you can ask someone into yours. Joe's choices 7 and 8.
- **Test.** Two survivors with high trust in each other and one home between them: PASS when they share its food, one treats the other, and both stand against a stand-in threat. A stranger asking in is weighed and refused.

### P10. Word of mouth

**First half built early, v0.2.116 (2026-12-24), `HN_Chat.lua`:** survivors tell each other about you and about others as hearsay (a third of what the teller holds, by trust, at most 8, once to each). Left: you telling them, being found out, and tales travelling where nobody is near.

- **Rule (real life):** people talk. What someone saw you do is told to those they trust when they are together: at home in the evening, walking as a pair. Each telling is weaker than seeing, and a tale about a stranger counts for less than one about someone known.
- So a household comes to share a view of you over a few days, not at once, and a wrong done in one street can reach the next, slowly.
- **Test.** A sees a deed, B does not. After they spend an evening in one home, B holds a share of it. Kept apart, B holds nothing.
- Rate: when two who trust each other have been together a while; a few compares. Nothing per second.

### P11. Company and mood

**Built, v0.2.121, `HN_Mood.lua`.** Rates from the 42.23 jar, at the default one-hour day. Left for later, as below: breakdowns, a good day that lifts somebody, a household's shared morale; stress from noise and blood; reading or a good meal against unhappiness.

- **The game's rule:** a player has boredom, unhappiness and stress. Boredom rises indoors and with nothing to do, and falls while speaking and (slowly) with people near. Unhappiness follows boredom and stress. Stress comes from noise, wounds and blood. The stage starts by reading each sum from the jar, as the needs were read.
- **What they do about it:** worked out from time gone by, like hunger. A bored or unhappy survivor has one more thing the goal picker can score: go where people they know are, sit with them, swap a few lines. This is what makes two neighbours visit each other with nothing to trade.
- **Real life for the rest:** how much company someone wants is their own (the loner number).
- **Beyond the game (Joe, 2026-12-23: "we can expand it outside of the games base stuff").** The game's three moods by the game's rules are the base. On top, from real life and from his earlier mod:
  - **Grief:** someone who loses a person they were close to grieves. It weighs on their mood, fades over days, and for the closest never quite goes.
  - **Loneliness:** long alone wears on most people, less on a loner. It is what sends a person toward others, and into a party.
  - Later, each its own small build: breakdowns under long strain, a good day that lifts someone, a household's shared morale.
- **What it changes elsewhere:** the game makes an unhappy player slower at tasks; the same for them. A stressed person is quicker to be wary (P2).
- **Test.** A survivor made bored, with someone they know nearby and with nobody: PASS when the first goes to them and their boredom falls at the game's rate, and the second does not.
- Rate: worked out when asked; scored with the other goals, on news only.

### P12. Life far away catches up

**Built, v0.2.122, `HN_FarFolk.lua`.** In a month eight people on one street met some 600 times, most of it a nod or a good word; four moved in with somebody. The numbers are Joe's to change.

- People far away already live at real houses, once a game hour. Added by dice at the same rate: two whose homes or searching overlap can meet; a meeting goes well or badly by their natures; trust drifts; a pair can move in together; a household can split.
- So the world is not frozen where you are not looking, and a street you come back to after a month has changed.
- Still no fights played out on paper in detail: a bad meeting is a dice roll for a wound and a grudge, with the same rules a real one would use.
- **Test.** The Far test with two people made neighbours and given a game month: PASS when they have met and hold something for or against each other.

### P13. Self-test, a long run and fresh eyes

- An "Interaction self-test" in Run all checks, one step per stage.
- The Day test with a dozen people over two game days, counting: meetings, greetings, gifts, fights, parties formed and broken, households, errors, and the work done per second.
- Two helpers who did not write it, asked only for faults a player would meet, with proof.

## 8. How often things run

| Thing | How often | Why that often |
| --- | --- | --- |
| Who sees whom (P1) | One shared job. A pair within 12 tiles: every 2 s. 12 to 40 tiles: every 4 s. Further: every 8 s, and only by day. People without a body: never | People move slower than a glance; these are the bands already used for seeing a player |
| Wall checks for that | At most a fixed number a pass (to be measured; a start of 12), shared out in turn. One check answers for both of the pair | This is the game call that costs. With 40 bodies there are 780 pairs; unbounded it would be hundreds of calls a second |
| Sizing up (P2) | When someone comes into view, and when what shows of them changes | Nothing to think about otherwise |
| The memory (P3) | On a deed or a harm | Worked out from time gone by when asked, like grudges |
| Signs (P4) | On the sign | An event |
| Giving, treating, trade (P5, P6) | On the act | An event |
| Following (P7) | Once a second while moving | The rate the tactics plan sets for keeping a place |
| A fight between two (P8) | Four times a second, only for the two in it | The rate their fight with you already has |
| Household (P9), word of mouth (P10) | When members are together; once per game hour at most for telling | Slow things |
| Mood (P11) | Worked out when asked; a goal like any other | Like the slow needs |
| Far away (P12) | Once a game hour | The paper rate that exists |

Nothing here runs every frame. A world where nobody is near anybody pays for the shared job's distance sums and nothing else.

## 9. Not in this plan

- **Group politics, diplomacy and trade between groups** (Joe, 2026-12-23: "group politics, diplomacy, and trade will come later"): sides, territory, alliances, feuds, raids, deals, caravans. Their own plan, after dialogue, starting from what his earlier mod decided. Swapping things between two people (P6) stays in this plan.
- **The dialogue tree** (his call): its own plan, `dialogue-plan.md`, built alongside this one.
- **Squads, formations, tactics**: `tactics-plan.md`. Its first stage (two together) is this plan's P7.
- **Custom sign clips** (throat slit, and any sign the game lacks): with the looks round, `combat-plan.md` piece 16.
- **More than one player in every corner of the code**: the memory is keyed by name from the start, so it carries; the rest is multiplayer work.
- **Romance forming in play:** later, with the dialogue plan. **Children:** rejected by Joe in his earlier mod.
- **People arriving from outside the world's edge** (Joe, 2026-12-24): when spawning is dealt with, those who come after the start get histories from outside Knox County, "to give the feel of immigration". See `dialogue-plan.md`, section 7.
- **Teaching skills, lending books.**

## 10. Joe's choices

Joe answered on 2026-12-23. Settled in his words: 1, 9, 11, 12, 14, 16, 18, 19; and 6, for a finished copy. For the rest he was asked "Follow Overhaul on everything except the six I flagged?" and answered the six, so they are taken as following his earlier mod (section 4b) until he says otherwise. All of it stays his to change.

| # | The choice | The options | Suggestion, and why |
| --- | --- | --- | --- |
| 1 | How do you talk to a survivor? | Emotes only / a short list / a dialogue tree / typed chat | **Settled by Joe, 2026-12-23: a big dialogue tree.** "i want a massive diaglogue tree actually, its a big selling point. we'll plan that next". A plan of its own, next. Signs and the shout stay as the quick way to say something from a distance |
| 2 | Do you know a stranger's name? | (a) Always shown. (b) "Stranger" until you learn it | **Settled by Joe, 2026-12-23: (b), as in Overhaul:** learned when they say it, when you ask, or when someone says it in earshot |
| 3 | How wary is an ordinary stranger? | (a) Friendly unless given a reason. (b) Wary unless given a reason. (c) By nature only | **(b), by nature, as in Overhaul:** wary but civil. They will talk, but not about themselves, and will not be told what to do |
| 4 | Does a weapon in your hand change how they treat you? | Yes / no | **Yes, as in Overhaul.** They size up your weapon, armour, how hurt you are, and how many you are |
| 5 | What earns trust? | Deeds seen; time together; gifts by need; fair trades; a kept word; kind words | **All of them, as in Overhaul;** words only a little, and only so much in a day. Deeds and time do the work |
| 6 | Will survivors take from your things? (living-plan call 4) | Never from a player's rooms / as from anyone's home: for a reason, and held against them if seen | **Settled by Joe, 2026-12-23, for a finished copy: as from anyone's home, on from the day P8 is built,** not held back. As in his earlier mod: for a reason (resentment, greed, hunger), and it only counts against them if seen |
| 7 | Can a household ask you in, and can you ask people into yours? | Both / only you ask / neither | **Both, as in Overhaul,** and as the game's factions work. They may come and look first, and those inside have a say |
| 8 | Do people living with you obey you? | (a) Always. (b) Weighed, and they say why not | **(b), as in Overhaul** and as your call for squads |
| 9 | What makes people violent? | A grudge only / a grudge, need, a stranger in their home / bandits as a kind of person | **Settled by Joe, 2026-12-23:** "there should be the rare few that kos, the not so rare few that want nothing to do with you, etc. make it a natural balance of who youd expect in a world setting like TWD". Most people need a reason and give a warning or a demand first. The spread of natures (P2's table) includes a rare few who kill on sight. The shares are a starting guess, his to change. The hostile nature built in combat stays |
| 10 | Do some survivors start out knowing each other? | (a) Everyone starts alone. (b) Some start as a pair | **(b), pairs only:** family, partners or friends, as in Overhaul and as the game's own unfinished survivors could be made. A pair keeps "nothing spawns big" |
| 11 | Mood | The game's three only / plus grief / all his earlier mod had | **Settled by Joe, 2026-12-23:** "we can expand it outside of the games base stuff". The game's three by the game's rules as the base; grief and loneliness on top in P11; breakdowns, good days and a household's morale as later small builds |
| 12 | Does this plan end at households? | Yes / plan politics now too | **Settled by Joe, 2026-12-23:** "group politics, diplomacy, and trade will come later". This plan ends with parties and households |
| 13 | Do people meet and form households where you cannot see? | Yes / only near you | **Yes, as in Overhaul** (P12) |
| 14 | Is a weapon pointed at someone held against you? (combat's A2) | Always / never / by kind of weapon | **Settled by Joe, 2026-12-23:** "melee is a reation, a ranged weapon is a threat after a warning to put it down". A melee weapon raised at someone: a reaction only. A gun: a warning to put it down, and a threat if it stays on them |
| 15 | The order | As listed / the unfriendly side (P8) before the friendly side (P4 to P7) | **As listed.** The friendly side is what you will meet every day |
| 16 | New personality numbers. Today: nerve, caution, kindness, trust, temper, ambition | None / loner and loyalty / those plus pride and honesty | **Settled by Joe, 2026-12-23: "YES".** Loner, loyalty, pride and honesty are added, in P2 |
| 17 | Do survivors lie to you, and can you lie to them? | (a) No. (b) Yes, both ways | **(b), as in Overhaul:** by how honest they are and what they think of you. Found out only by what is seen later; a liar found out is trusted less. Most of it lands in the dialogue plan |
| 18 | What holds a person to you? | Three kept apart / one memory | **Settled by Joe, 2026-12-23:** "i still want some level of love, fear, and need, for a reason to stay partied with you or work at your base. Think: Love is Rick, Fear is Negan, Need is Jesus from the walking dead". Three, kept apart (P3's table) |
| 19 | Do you ever see a number for what someone thinks of you? | Never / a vague cue / numbers | **Settled by Joe, 2026-12-23:** "never. not even in a seperate mode. remember this is a framework, modules can change it". The core never draws one and has no setting for it; an add-on can read them through a hook |

**The shares in P2's table: Joe chose the plan's mix, 2026-12-23** (open 1 in 6, wary nearly half, wants nothing to do with you 1 in 4, takes what they can 1 in 10, kills on sight 1 in 30). His to change once he has met a dozen people.

## 11. Handover: for whoever builds this

Read `CLAUDE.md`, then `living-plan.md` section 6 (how things are put together, how to check your work, git): all of it holds here. Then `session-notes/living.md` and `session-notes/combat.md`.

Particular to this module:

- **Start with P1's cost.** Measure the shared job with the Stress test (many bodies) before anything is built on top of it.
- **Do not take `HN_Flee.lua` apart** to give it people as threats without a plan of its own: it is the most tested part of the mod (see combat's G2 note).
- **The memory is `HN_Grudge.lua`'s**, widened. Do not start a second one beside it.
- **Joe's earlier mod holds his earlier answers.** A-Life NPC Overhaul is in `C:\Users\josep\Zomboid\Workshop\ALifeChatPlus` (its `docs` folder has the plans). Before asking him a design question, look there for what he already decided; section 4b is the start of that. It is his own work, but it was written round another mod's people, so its ideas carry over and its code does not.
- **Every choice in section 10 has a suggestion, not an answer.** Build to a suggestion only when Joe has said go, and say it is his to change.
