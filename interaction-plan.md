# Interaction: survivors and other people

Written 2026-12-23 at Human Nature v0.2.104, after Living was finished and combat was parked. Nothing here is built. It is a design: stages, one test per stage, how often things run, and Joe's choices.

Joe, 2026-12-23: "plan interaction. give me design choices, but we are still trying to keep things true to vanilla or IRL".

So every rule below is one of two kinds, and says which:

- **The game's**: the game already has a rule for players (emotes, shouting, trading, treating someone, factions, safehouses). Survivors follow it.
- **Real life**: the game has no rule (it has no people but players). Then the rule is what a real person would do, weighed, never a fixed number.

## 1. In very simple words

- Today a survivor looks after themselves well: eats, drinks, sleeps, keeps a home, treats their wounds, fights zombies, and defends themselves against you.
- But **other people do not exist to them.** Two survivors in one street walk through the same houses in a line and never look at each other. You can walk right up to a stranger and they say "hey", and say it again 25 seconds later.
- This module makes people real to each other, in this order: they **see** each other, they **size each other up**, they **remember** what someone did for them and to them, they **talk** by signs and a few words, they **give, treat and trade**, they **go along together**, they **fall out and fight**, and at the end two or three who trust each other **share a home**. That household is the first group.
- Late on, the game's own moods (bored, unhappy, stressed) give them a reason to seek company, and people far away start meeting too.
- It stops there. Groups against groups (politics) is the plan after this one.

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
| P4 | **Signs and a few words** | Survivors use the game's own emotes, and read yours when they see them: a wave, "stop", "come here", hands up. They hear a shout. A short list of things to say for what a sign cannot carry | "Sign test" | Large |
| P5 | **Giving and treating** | You hand a survivor food and they remember it. One who trusts you lets you treat their wound, and may treat yours. Survivors do both for each other | "Give test", "Tend test" | Medium |
| P6 | **Trade** | Swap things with a survivor. What a thing is worth to them depends on what they are short of. No money | "Trade test" | Medium |
| P7 | **Going along together** | Ask someone to come with you; they weigh it. Two walk as a pair: one follows the ground the other walked, they keep pace, wait at doors, tell each other what they know. Pairs form between survivors too | "Together test" | Large |
| P8 | **Falling out** | Survivors hold grudges against each other, rob when desperate (a demand first), defend their home against a stranger, and fight, with the wound rules they already have. Others who see it help the one hurt | "Feud test", "Trespass test" | Large |
| P9 | **A shared home: the first group** | Two who trust each other move into one house, share its food, treat each other and stand by each other. A third can be let in if those inside trust them. People leave when it stops being good | "Household test" | Large |
| P10 | **Word of mouth** | What you did reaches people who did not see it, only by being told, face to face, and weaker each telling | "Told test" | Small to medium |
| P11 | **Company and mood** | Survivors get bored, unhappy and stressed by the game's own rules, and company eases boredom, as it does for a player. Someone who has been alone a long time seeks people out; a loner does not | "Mood test" | Medium |
| P12 | **Life far away catches up** | People you cannot see meet, fall out, and move in together too, by dice, once a game hour | "Far test", extended | Medium |
| P13 | **Self-test, a long run and fresh eyes** | Nothing new. An "Interaction self-test"; the Day test with a dozen people for two days; two helpers who did not write it look for faults | "Interaction self-test" | Small |

P1 to P3 are the ground floor: nothing else works without them. P4 to P7 are the friendly side, P8 the unfriendly side, P9 to P12 the group and its life.

## 7. Each stage, in a few lines

### P1. They see each other

- **Rule (real life; the game has no people but players):** the same eyes they have for you. Distance, light, weather, the cone they are facing, walls. No new sight rule is invented.
- **What is kept.** For this session, per survivor: who they see now and where. Saved, per survivor: a short list of people they have met (first seen, last seen, how often). A face seen once and never again is forgotten after some days, so the list stays short.
- **What it changes at once**, with nothing else built:
  - Fear spreads: someone running in terror raises the worry of those who see it, and they look where that person came from (brain review gap 8).
  - A house someone is already searching counts for less, so three people do not file through one kitchen.
  - A home somebody is seen living in is known to be theirs (today "taken" is known by magic).
- **Cost first.** Everyone looking at everyone grows with the square of the crowd. So: one shared job; a pair is checked once and the answer serves both of them (if nothing stands between A and B, nothing stands between B and A; only the facing differs); far pairs are checked less often, as for players; a fixed number of wall checks a pass, the rest wait their turn. Section 8 has the numbers.
- **Test.** Three pairs are set up: face to face, back to back, a wall between. PASS when only the right ones know of each other.

### P2. Sizing someone up

- **Rule (real life):** a stranger is judged by what shows. Things that count, each a weight: a weapon in hand, and whether it is up; blood on them; how hurt they look; running or calm; alone or with others; what they are doing (fighting zombies, going through a house, standing in my home); how close, and whether they are coming closer; day or night; and whether I am armed, hurt, cornered, or at home.
- **Against their own nature:** trust (read for the first time), caution, nerve, kindness.
- **The answer is a stance toward that one person**, blurred per person and moment: at ease, wary, afraid, or set against them. It shows in what they do: carry on; turn and keep watch; keep so many tiles off; move away or go indoors; or the warning that already exists ("back off").
- **It applies to you.** Walking up to a stranger with an axe in your hand is not the same as walking up with empty hands. The repeated "hey" goes: one greeting, when the stance allows it.
- **A challenge before anything else.** A wary person who cannot or will not move off (at home, cornered, or steady and armed) tells you to stop there, and to put the weapon away. You answer by what you do, with things the game already has: stop, put it away, the surrender sign, walk back. Doing it eases them; ignoring it makes it worse. A calm ending is remembered, so the same person does not challenge you again an hour later.
- **You cannot read their mind.** What a stranger thinks of you shows only in what they do. The reason in words is for "Show them" and the tests.
- **The game's part:** what shows on a player shows on you (weapon in hand, the blood the game draws on clothes, a limp).
- **Test.** The nearest survivor is given three fixed natures in turn while you stand armed, then unarmed. PASS when each stance is the one that nature should give. The line over their head says why ("wary: stranger, weapon out").
- Rate: asked when someone comes into view, and again when something that shows changes (a weapon drawn, coming closer by a band). Not on a timer.

### P3. What they hold for you, and against you

- **Rule (real life), built on the grudge memory:** one memory per person about each person they know. Against: blows (built), a weapon held on them, theft they saw, a broken deal. For: saved from a zombie (built), a wound treated, food or goods given, a fair trade, time spent near each other in peace, a fight fought side by side.
- **Trust in someone is worked out, never stored:** what they hold for you, less what they hold against you, plus how long they have known you, through their own trusting nature. A trusting person gets there in days; a wary one in weeks.
- **Fading:** as grudges do, and toward their own resting view of people, not toward nothing: a trusting person drifts back to mild goodwill, a wary one to mild doubt. A small kindness fades in days. Someone who saved your life is not forgotten, as a really bad wound is not.
- **Who started it.** A blow is judged with what was going on. Accidents are let go already (a zombie on the line); the same now for a gun pointed past them at a zombie. And whoever struck or threatened first is the one it is held against: hitting back is not held against you by anyone who saw the start. Someone who saw only the end may judge it wrong, as in life.
- **The reason is kept in words** (the memory already keeps the worst of it): "you treated my leg", "you robbed me". Every refusal later in this plan says its reason from here.
- **What reads it:** the stance of P2 (a friend may come close with a weapon out), steadiness in a fight and running to friends (the hook that exists), and every later stage.
- **Test.** A deed raises it, a blow lowers it, an unseen deed does nothing, and it never drops below the share that "never goes".
- Rate: on the event only. Nothing ticks; "how much now" is worked out from "how much, since when", as today.

### P4. Signs and a few words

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
- **Words (real life: people talk).** Signs cannot say "do you have water?" or "I'll trade". A short list on right-click for those, shown as a line over your head and answered by a line over theirs. Which way to go is Joe's choice 1. The game's own rule for the rest: the right-click entries a player gets on another player (Trade, Medical check) are the first two things on the list, and a said line carries 30 tiles, so others in earshot hear it too.
- **One thing to settle in game first:** a line of text over a survivor's own head. The game's "say" refuses a zombie body; a lower-level call should draw it. If it does not, their lines stay where they are today.
- **Survivor to survivor:** the same signs, the same reading. They greet, warn and beckon each other.
- **Test.** Each sign in turn at the nearest survivor, once seen and once behind their back. PASS when the seen ones are answered by stance and the unseen ones are not.
- Rate: on the sign. Reading one is a handful of compares for each person who sees the signer.

### P5. Giving and treating

- **The game's rule:** a player treats another player by asking ("Medical check"), within 2 tiles, and the other must say yes. First Aid decides how much of the wound they can see, how long it takes and how well it holds. A Hemophobic person cannot do it. There is no "give": players trade with nothing asked back.
- **Giving.** You offer a survivor an item, as a trade with your side only; they take it if they want it. What it counts for depends on their need: bread to someone starving counts for a lot, a fifth tin to someone with a full larder for little. Survivors give to someone they trust who is in need, by kindness and by what they can spare.
- **Treating.** The "yes" the game asks of a player is the weighing here: a survivor lets you treat them if they trust you enough, or if they are hurt badly enough not to be choosy. They may offer to treat you. Between survivors, the more skilled one does it. Treating someone is the second deed that mends a grudge (Joe's call of 2026-12-23, waiting since then).
- **Witnesses help** (combat's C3): someone who sees a person struck may go to them afterwards and treat them.
- **Test.** "Give test": a hungry survivor is handed food; trust goes up by more than for one who is full. "Tend test": a wounded survivor who trusts you is treated; one who does not, refuses.

### P6. Trade

- **The game's rule:** you ask, they say yes or no; both stay within 2 tiles; each side puts in up to 20 things; both seal the offer, then it happens. The game's own trade window only works between players in multiplayer, so ours is a window of our own that follows the same steps.
- **Real life for the rest:** no money. A survivor values a thing by their own need: what they are short of is worth more to them, what they have plenty of is worth less. They will not trade away the last of what keeps them alive. A fair deal counts for you a little; a deal they felt forced into counts against you.
- **Test.** A survivor short of water and long on food is offered water for food and takes it; offered a bad deal, refuses and says why.

### P7. Going along together

- **Rule (real life):** people travel together when it is safer or easier than alone. Asking is a sign or a word; the answer weighs trust in you, their own need (hungry and alone says yes sooner), their nerve, how much they like company at all (the loner number, choice 16), and what they would leave behind (a home, a stocked larder). A "no" says why.
- **How it looks.** The pair moves as tactics stage T1 already describes: one follows the ground the other walked, keeps pace, goes through a door one at a time, waits when the other falls behind. No teleporting, no magic leash.
- **It is not obedience.** A companion eats, sleeps and flees by their own needs. They can say no to a thing, and they leave when being with you is worse than being alone: starved, hurt by you, or dragged into fights.
- **They tell each other things:** where water is, which house is empty, where zombies were. Told when together, not sent through the air. How much they tell follows trust: the truth, something vague, or nothing.
- **Between survivors:** pairs form the same way, without you.
- **Test.** A survivor who trusts you is asked along and follows through a door and round a corner; one who does not, refuses. PASS on both.
- Rate: a follower picks their place about once a second while moving, nothing while standing.

### P8. Falling out

- **Rule (real life):** people do not attack strangers for nothing. A fight between survivors needs a reason, and the reasons are: a grudge; hunger or thirst bad enough to rob (a demand first: "leave the bag"); a stranger in their home who will not go; or the rare hostile nature that already exists.
- **One gate before any first blow between people:** a warning and a few seconds to answer it, unless the other struck first. The hostile warning that exists becomes this gate, for everyone.
- **Lesser wrongs count too**, each small: a weapon held on someone, taking from their home, breaking into it. Defending your own home is never a wrong.
- **What is reused:** the grudge memory with a survivor's name in it; the weighing of fight or get away; the warning; the wound rules a body already has; guns, with the hold-fire rule for friends in the line.
- **Witnesses** pick a side by what they hold for each of the two, and by their own nature: keep clear, leave, step in, or help the one hurt afterwards.
- **Stealing.** Taking from a house nobody lives in is scavenging. Taking from a home they know is someone's happens only to the desperate or the unkind, and being seen at it is held against them. Joe's choice 6 covers your own things.
- **Getting away from a person** gains what getting away from zombies has: a known door, the furthest room, a look out before coming back (left open in combat's G2).
- **Test.** "Feud test": one survivor is given a heavy grudge against another; PASS when the weighing, the warning and the fight or flight all happen between two bodies, and a third who sees it acts by nature. "Trespass test": a stranger is walked into someone's home; PASS when they are warned before anything else.

### P9. A shared home: the first group

- **The game's rule:** in multiplayer a faction has an owner and members who were asked and said yes; anyone can leave; there is no size limit. A safehouse is a claimed house its members share: a real house, claimed from inside, with nobody else in it, one each. Whether strangers may walk in, and whether only members may take things, are the owner's choices. A claim nobody visits lapses. That is the model: asked, accepted, a shared house, free to leave. The game's unfinished survivor code had the same shape: a group was its members, a leader and a house.
- **Real life for the rest.** A group here is a household: people who share one home and its food. It starts when one of two who trust each other asks the other in. There is no size limit; what limits it is beds, food, and that a newcomer has to be trusted by the people already inside (the wariest of them counts most).
- **What members do for each other:** share the larder, treat each other, stand by each other in a fight (the "sides" combat was waiting for), come home to the same place, tell each other what they saw.
- **Who leads:** nobody has to. When something must be decided for all, the one the others trust most is listened to (the tactics plan builds on this). Ambition is read here for the first time: it is who wants to be that person.
- **Leaving:** when the home is worse than being alone (no food, danger), or after harm from a member; sooner for some than others (the loyalty number, choice 16). A household of one is just a home again.
- **Asking in and being refused:** the answer says why, and roughly how far off you are ("we don't know you well enough yet").
- **You:** a household can ask you in, and you can ask someone into yours. Joe's choices 7 and 8.
- **Test.** Two survivors with high trust in each other and one home between them: PASS when they share its food, one treats the other, and both stand against a stand-in threat. A stranger asking in is weighed and refused.

### P10. Word of mouth

- **Rule (real life):** people talk. What someone saw you do is told to those they trust when they are together: at home in the evening, walking as a pair. Each telling is weaker than seeing, and a tale about a stranger counts for less than one about someone known.
- So a household comes to share a view of you over a few days, not at once, and a wrong done in one street can reach the next, slowly.
- **Test.** A sees a deed, B does not. After they spend an evening in one home, B holds a share of it. Kept apart, B holds nothing.
- Rate: when two who trust each other have been together a while; a few compares. Nothing per second.

### P11. Company and mood

- **The game's rule:** a player has boredom, unhappiness and stress. Boredom rises indoors and with nothing to do, and falls while speaking and (slowly) with people near. Unhappiness follows boredom and stress. Stress comes from noise, wounds and blood. The stage starts by reading each sum from the jar, as the needs were read.
- **What they do about it:** worked out from time gone by, like hunger. A bored or unhappy survivor has one more thing the goal picker can score: go where people they know are, sit with them, swap a few lines. This is what makes two neighbours visit each other with nothing to trade.
- **Real life for the rest:** how much company someone wants is their own (the loner number). Nothing is invented beyond the game's three moods: no loneliness meter.
- **What it changes elsewhere:** the game makes an unhappy player slower at tasks; the same for them. A stressed person is quicker to be wary (P2).
- **Test.** A survivor made bored, with someone they know nearby and with nobody: PASS when the first goes to them and their boredom falls at the game's rate, and the second does not.
- Rate: worked out when asked; scored with the other goals, on news only.

### P12. Life far away catches up

- People far away already live at real houses, once a game hour. Added by dice at the same rate: two whose homes or searching overlap can meet; a meeting goes well or badly by their natures; trust drifts; a pair can move in together; a household can split.
- So the world is not frozen where you are not looking, and a street you come back to after a month has changed.
- Still no fights played out on paper in detail: a bad meeting is a dice roll for a wound and a grudge, with the same rules a real one would use.
- **Test.** The Far test with two people made neighbours and given a game month: PASS when they have met and hold something for or against each other.

### P13. Self-test, a long run and fresh eyes

- An "Interaction self-test" in Run all checks, one step per stage.
- The Day test with a dozen people over two game days, counting: meetings, greetings, gifts, fights, households, errors, and the work done per second.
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

- **Groups against groups**: sides, territory, alliances, feuds between households, raids. The next plan ("Groups and politics"), once households exist and have been watched for a while.
- **Squads, formations, tactics**: `tactics-plan.md`. Its first stage (two together) is this plan's P7.
- **Custom sign clips** (throat slit, and any sign the game lacks): with the looks round, `combat-plan.md` piece 16.
- **More than one player in every corner of the code**: the memory is keyed by name from the start, so it carries; the rest is multiplayer work.
- **Teaching skills, lending books, romance, children.**

## 10. Joe's choices

None of these is settled. Each has a suggestion and the reason for it (the game's rule, or real life). They are his.

| # | The choice | The options | Suggestion, and why |
| --- | --- | --- | --- |
| 1 | How do you talk to a survivor? | (a) Only the game's emotes and shout. (b) Those, plus a short right-click list of things to say. (c) A dialogue window with trees. (d) Typed chat matched on key words | **(b).** The emotes are the game's own and cost nothing. But a sign cannot say "trade?" or "are you hurt?", and real people talk. Windows of dialogue trees and typed chat are what the other mods do; both are a lot of written lines for a thing deeds do better here |
| 2 | Do you know a stranger's name? | (a) Names always shown. (b) "Stranger" until you have spoken; the name after | **(b).** Real life. It also makes meeting someone feel like something |
| 3 | How wary is an ordinary stranger? | (a) Friendly unless given a reason. (b) Wary unless given a reason. (c) By nature only | **(b), weighed by nature.** Months into the end of the world, a stranger with an axe is a risk. A trusting person still greets you; most watch and keep a few tiles off; a few leave |
| 4 | Does a weapon in your hand change how they treat you? | Yes / no | **Yes.** Real life, and it gives you something to do: put it away, or show your hands |
| 5 | What earns trust? | Deeds seen; time together in peace; gifts by how much they were needed; fair trades; words | **All but words.** Words open a door (a greeting eases a stranger once) but talk is cheap; deeds and time do the work |
| 6 | Will survivors take from your things? (living-plan call 4) | (a) Never from a player's rooms. (b) As from anyone's home: only the desperate or unkind, and it is held against them if seen | **(a) until P8 is built and watched, then (b).** Real life is (b), but it needs testing where nothing of yours is at stake |
| 7 | Can a survivor household ask you in, and can you ask people into yours? | Both / only you ask / neither | **Both.** The game's faction rule is invite and accept, either way |
| 8 | Do people living with you obey you? | (a) Always. (b) Weighed by trust, like anyone's word | **(b).** Already your call for squads (tactics plan, 6): high trust is close to always |
| 9 | How often do strangers turn violent? | (a) Never without a grudge. (b) Robbery when starving, a demand first; trespass defended; the rare hostile nature. (c) Bandits as a kind of person | **(b).** Real life: need and fear make violence, and a demand comes before a blow. No "bandit" kind: it is a hungry unkind person, not a class |
| 10 | Do some survivors start out knowing each other? | (a) Everyone starts alone. (b) Some start as a pair (family, friends) who already trust each other | **(b), pairs only.** Real people did not all end up alone, and the game's own unfinished survivors could be made alone or as a family. A pair is small, so it keeps "nothing spawns big" |
| 11 | Mood: stress, boredom, unhappiness | (a) Build the game's own rules for them as a stage of this plan, and let company weigh on them. (b) Leave mood to its own later plan | **(a), as a late stage.** The game has rules for all three, and one of them is about company: boredom falls while you talk and when people are near. So it is vanilla, it is small, and it gives survivors a reason to seek each other out. No loneliness is invented |
| 12 | Does this plan end at households? | (a) Yes; groups against groups is the next plan. (b) Plan politics now too | **(a).** Politics should be designed from how real households behave once you have watched some |
| 13 | Far away: do people meet and form households where you cannot see? | Yes / only near you | **Yes** (P12). Otherwise the world waits for you, which is not real life |
| 14 | Is a weapon held on someone worth a grudge? (combat's A2, still open) | Yes, about half a blow's / no | **Yes, half a blow's.** It goes into the same memory in P3 |
| 15 | The order | As listed / unfriendly side (P8) before the friendly side (P4 to P7) | **As listed.** The friendly side is what you will meet every day |
| 16 | Two numbers the game's makers gave their survivors and we lack: **loner** (wants company, or not) and **loyalty** (stays when it gets hard, or not) | Add both / fold them into trust and kindness | **Add both.** They are the game's own, and they answer two questions nothing else does: who seeks people out, and who leaves first. Fresh saves only, so adding them costs nothing |
| 17 | Do survivors ever lie to you? | (a) No: they tell the truth, something vague, or nothing, by trust. (b) Those set against you may lie (send you the wrong way) | **(a) for now.** Real people lie, and A-Life does it. But a lie you cannot tell from a bug is no fun; worth adding once you can catch one out |

## 11. Handover: for whoever builds this

Read `CLAUDE.md`, then `living-plan.md` section 6 (how things are put together, how to check your work, git): all of it holds here. Then `session-notes/living.md` and `session-notes/combat.md`.

Particular to this module:

- **Start with P1's cost.** Measure the shared job with the Stress test (many bodies) before anything is built on top of it.
- **Do not take `HN_Flee.lua` apart** to give it people as threats without a plan of its own: it is the most tested part of the mod (see combat's G2 note).
- **The memory is `HN_Grudge.lua`'s**, widened. Do not start a second one beside it.
- **Every choice in section 10 has a suggestion, not an answer.** Build to a suggestion only when Joe has said go, and say it is his to change.
