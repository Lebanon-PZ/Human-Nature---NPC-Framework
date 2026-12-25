# Interaction, dialogue and UI: handover (planned 2026-12-23)

**(What came after: `session-notes/tactics.md`.) START HERE. State at v0.3.1, 2026-12-24: Interaction, dialogue and UI are built, all stages, and talks flow** (`HN_Flow.lua`: leads, turns, and talking weighed against everything else they could do; `HN_Gab.lua`: survivors' own talks, a table of beats). v0.2.124 is on GitHub. Everything below this block is history, newest on top.

| Plan | Built | Not built, on purpose or waiting |
| --- | --- | --- |
| Interaction | P1 to P13 | item weights and group prices in trade (Joe: later); mood extras; survivors swapping among themselves; you following somebody (`Moment.leadsHook`) |
| Dialogue | D1 to D10; D11 but for real players; talks that flow and end by themselves (v0.3.0), survivors' own (v0.3.1) | habits of speech per person; talk drawing zombies at 15 tiles; pasts from outside Knox (`Past.townHook`, with spawning) |
| UI | U1 to U6 | U7; a real controller has not been tried (only the test rig) |

- **Waiting for Joe:** his marks on the three reading pages (links below); playing it; a controller; the OK to push (`git log --oneline origin/main..HEAD | wc -l`).
- **Where things are:** `HN_Party` along with you, `HN_Feud` falling out, `HN_House` homes, `HN_Chat` among themselves, `HN_Trade`, `HN_Word` promises lies news, `HN_Press` threats, `HN_YouKnow` (client) what you have seen, `HN_WalkUp` they come to you, `HN_Manner` voices and memory of talk, `HN_Past`, `HN_Folk` whom they know, `HN_Moment` just now, `HN_Mood`, `HN_FarFolk` far away, `HN_Social` self-tests, `HN_Pad` (client) controller. Each header says its rules, numbers and call rate.
- **A new thing to talk about:** a thread in `writing/` (with what it leads to: `writing/FLOW.md`), `lua5.1 tools/talk.lua`. A new fact: one line in one of the files in `T.ENGINE`. How often lines repeat: `lua5.1 tools/talksim.lua` (now under half a line in 100 in a month; the goal is 1).
- **Tests in game:** Trade, Word, Flow (People page); Gossip, Overhear, Household, Walk-up, Mood, Neighbors, Together, Feud (Company page); Interaction and Dialogue self-tests (Living page). Tests put a survivor beside you: run them from an open spot, not in the evening for anything about visiting.
- **The harness** switches Stance, Signs, WalkUp, Mood and FarFolk off by default and talks with a small old writing (`tests/talk`); sections 134 to 145 are this work. `HN.shift` moves the world's clock for a test.
- **What went wrong and would again:** a survivor is a zombie underneath, so the game's own code may ask them for something only a player has and throw you out to the menu, outside any Lua (the leap over a fence, `Chase.onState`, the Leap test on the Sight page): after a long run look for `IngameState.updateInternal> Exception` in console.txt; a goal's `ownStop` is handed the goal, not the body; a panel can only open once the talk window is up; a test's player needs every call a fact makes; `writing/said.txt` and the rounds must not say the same line; a self-run stops at its time limit (the Day test needs 1100 s, alone).

**Update, 2026-12-23, v0.2.109: U1, P1, P2, U2 and P3 are built** and self-run in game (Talk, Prompt, Notice, Stranger, Name and Trust tests). D2 (the talk engine) is built, v0.2.110, and waits for Joe's test; he asked to test after each of D2, D3 and D4. Then P4.
- P4 (signs) is built, v0.2.111: `HN_Signs.lua` (who reads what, and what they sign themselves), `HN_SignWheel.lua` (wraps the game's wheel). The harness switches `Signs.ON` off by default, as with `Stance.ON`. `st.wary.hold` keeps somebody stopped who is at ease with you.
- P5 with U3 (giving, treating, the medical panel) is built, v0.2.112. Joe's order (2026-12-24): P5 with U3, P6 with U4, D6 and D7, D8 (round 2), **one at a time, stopping for his test after each**. A panel of the next kind is one table: `Side.kinds.trade` in `HN_SidePanel.lua`. A thing a survivor says from outside a thread: `Talk.tell(id, thought)`, its words in `writing/said.txt`. Something they bring up as a talk opens: a thread with `raise <facts>` (that is D7's start).
- P7 (travelling together) is built, v0.2.113: `HN_Party.lua`, `HN_TogetherTest.lua`. A goal can now do its own walking (`own`, `ownStop` in `Goals.add`), and `Goals.mayHook` can say "not now" to a goal. Joe's order (2026-12-24): P7, P8, P9, then D9 and D10; trade (P6, U4), D6, D7 and D8 from his order before it are not built. He wants me to run the test and send screenshots instead of stopping for his.
- P8 (falling out) is built, v0.2.114: `HN_Feud.lua`, `HN_TheftWatch.lua`, `HN_FeudTest.lua`. `st.feud` is the state; `Goals.livedHook` keeps them out of other people's homes; `Fight.oursHook` tells a blow at one of ours from a blow at you.
- P9 (a shared home) is built, v0.2.115: `HN_House.lua`, `HN_HouseTest.lua`. "Are these two together?" is `Party.kin` everywhere. 
- D9 (survivors talk to each other) is built, v0.2.116: `HN_Chat.lua`, `HN_ChatTest.lua`, words `chat...` in `writing/said.txt` in three voices (eight with D3). It holds the first half of P10, word of mouth.
- D10, round 3 of the writing, is drafted in `writing/round3` (`HOW.md` there is the brief; `lua5.1 tools/talk.lua draft round3` checks it). The reading page is https://claude.ai/artifact/DF5ysxo2JXP2xs5Az6gwFp (slug `63252569-bc09-43cb-ab84-92d55b89b53b`, marks in its database, collection `marks`). It waits for Joe's marks, D3, D4 and the facts it names (dialogue-plan.md section 8). 
- D8, round 2 of the writing, is drafted in `writing/round2` (help, deals, hard talk, telling, you and them). Page: https://claude.ai/artifact/F4VnVchjZQtCHwV56YGQ9B (slug `71dce95b-2848-4440-a411-910eea4ca27e`, collection `marks`). All three rounds together: 404 threads, 28,663 lines; Joe has promised at least 20,000, so don't let cuts take it under that.
- **Joe's order now (2026-12-24, his newest):** P6 with U4, D6, D7, D8 into the game; then P10 to P13, U5, U6, D11; one at a time; session notes at the end. His rule from the same day stands: self-run the test, send pictures, go on.
- P6 with U4 (trade) is built, v0.2.117: `HN_Trade.lua`, `HN_TradePanel.lua`, `HN_TradeTest.lua`, `writing/trade.txt`. A panel kind may bring a window of its own (`Side.kinds.x.Win`).
- D6 (talk that does things) is built as rules, v0.2.118: `HN_Word.lua` (promises, lies, news, sorry), `HN_Press.lua` (demands, threats, who would win), `HN_YouKnow.lua` (what you have seen, map marks). They add their own facts, slots and effects; `T.ENGINE` in `tools/talk.lua` lists such files; `Thread.load()` runs after all of them. The threads that use them are the drafted rounds.
- D7 (they come to you) is built, v0.2.119: `HN_WalkUp.lua`. The harness switches `WalkUp.ON` off by default.
- **The writing is in the game, v0.2.120** (D3, D4, D5, D8, D10 together): `T.FILES` in `tools/talk.lua` lists the rounds. What only works with code behind it (giving, joining, moving in, swapping) is in `aid.txt`, `road.txt`, `roof.txt`, `trade.txt` and `said.txt`, in three voices that the nearest of the eight say (`Thread.NEAR`). Facts: `HN_Past`, `HN_Folk`, `HN_Moment`, `HN_Word`, `HN_Press`, `HN_Mood`. Joe can still mark lines on the three reading pages; a marked line is changed in `writing/round*` and rebuilt.
- The harness's older sections talk with a small old writing (`tests/talk`), by `REAL_TALK = false`; section 139 has the real one.
- `leads.you` (you follow them) has no code behind it yet: `Moment.leadsHook`. Before any of the writing can go in: D3 (eight voices and mood), D4 (memory of talk, the simulator), and the facts the rounds ask for (`T.TO_MAKE`, `T.ROUND2`, `T.ROUND3` in `tools/talk.lua`).
- D5, round 1 of the writing, is drafted and waits for Joe's marks: `writing/round1` (how it stands: `dialogue-plan.md` section 8). The reading page is https://claude.ai/artifact/Q5yv8GUAoTuCYmsGftwH8g; his marks are in its database, collection `marks` (each: text, where, note; `voice_<name>` for a whole voice). D3 and D4 were passed over on his order of work (P4, then D5) and are needed before round 1 can go in.
- Talk: threads are written in `writing/*.txt` (how: the top of `said.txt`), built by `lua5.1 tools/talk.lua` into `IG_UI.json` and `HN_TalkData.lua` (never change those two by hand), run by `HN_Thread.lua` (facts, slots, effects), refused by `HN_TalkCheck.lua`. A new fact is one line in `HN_Thread.lua`. D3 replaces the three voices by eight: `Thread.VOICES`, `Talk.manner`.
- All dialogue choices are settled (2026-12-24, in the plan's section 13).
- Not in yet: talk drawing zombies (15 tiles, whisper 6, shout 30). It belongs to the talk engine and is still to be built.
- P3 is `HN_Bond.lua` on top of `HN_Grudge.lua`: read section 7's P3 in the plan for what is wired and waits.
- P1 is `HN_Meet.lua`, P2 `HN_Stance.lua`, U2 `HN_NameTag.lua`; tests in `HN_PeopleTest.lua`. One lock for all tests of this kind: `RT.talkTesting`. While a one-press test runs, sizing up is off (`Stance.quiet`), but for its own tests and the Stress and Day tests (`RT.inPlay`).
- The harness switches `Stance.ON` off by default (startSession): switch it on in a section that is about it.
- Joe's answers that day: the plan's mix of strangers; P1 before P2; no whispered "hey", greetings organic; a known name shows whenever you point at them in sight, "Stranger" only near; he may bring an open-source voice pack for basic lines later; from now on stop for his test only when it needs a judgement call.
- U1 (section 2 below is what it was asked to be), v0.2.105:
- Files: `HN_Talk.lua` (shared: who is meant, may they stop, the hold, the small talk), `HN_TalkUI.lua` (the buttons and the window), `HN_Style.lua` (the three looks), `HN_Options.lua` (the options page, the test window's key too), `HN_TalkTest.lua`, and the words in `shared/Translate/EN/IG_UI.json`.
- The four things to settle in game are settled: see `ui-plan.md` section 5. The CleanUI mod does not touch our windows.
- Joe's answers that day, all in the plans: the Talk key is T and can be changed; Sleek is on at first; the window can be dragged and remembers its spot; pausing is the player's choice (off at first); no words over their head while a window is open with them; "Stranger" until learned; whole-sentence replies and a grey line inside the window only; how somebody talks is their personality, not one tone for the mod.
- Later stages plug in here: `Talk.willingHook` (P2: will they talk to you?), `Talk.mannerHook` (D3's voices), `Talk.begin` / `Talk.choose` / `Talk.view` (D2's engine replaces the small talk behind them; the window only reads the view).
- To see it without Joe: the self-run steps `do:talkShow` (opens, then says goodbye), `do:lookSleek`, `do:lookVanilla`, `do:lookClean`, `shot:<name>`; tests `talk` and `prompt`. The game does not write over a picture that is there already: delete the old one first.

Paste this into a new session to restore context. Project: Human Nature, Joe's Project Zomboid B42 NPC mod (Lua only, survivors on zombie bodies). Folder: `C:\Users\josep\Zomboid\Workshop\HumanNature`. Read `CLAUDE.md` and `KAHLUA-LUA51.md` first; they are the law here and they are short.

## 1. Where we are

- The mod is at **v0.2.104**. Living (needs, health, survival) is finished and pushed. Combat is parked: do not raise it unless Joe does.
- This session wrote **three plans and built nothing**: no code changed, no version bump.
  - `interaction-plan.md`: survivors and other people, stages P1 to P13, ending at parties and households.
  - `dialogue-plan.md`: the big dialogue tree, stages D1 to D11, writing rounds R1 to R3.
  - `ui-plan.md`: the player's windows, stages U1 to U7. **Its section 6 is the build order of all three together.**
- Drawings Joe chose from are in `mockups/` (HTML and PNG). They are drawings, not screenshots.
- Git: the plan commits are local only, on `main`, ahead of `origin/main`. Push only on Joe's word.
- Tests, unchanged, from the folder, with `PZ_SKILL=C:/Users/josep/.claude/skills/pz`: `C:\lua51\lua5.1 tests/test_bootstrap1.lua` (5184 of 5184) and `tests/test_testwindow.lua` (389 of 389).

## 2. The next thing to build: U1, the door and the window

It needs nothing from Interaction: survivors already see a player. It is `ui-plan.md` stage U1 and `dialogue-plan.md` stage D1, as one build.

What Joe will see:
- Facing a survivor within a few tiles, small buttons show just above the hotbar: Talk, Trade, Medical, each with its key on it. Only Talk does anything yet; the other two are dimmed.
- Press the key or click Talk. The survivor stops and faces him. The talk window opens above the hotbar with their portrait, a grey stage direction, their line, and numbered replies. What is said shows over both heads.
- It closes on Esc, when he walks off, or when danger comes, and the survivor goes back to what they were doing.
- Three looks, switched in the game's mod options: Vanilla, CleanUI, Sleek. Sleek is `mockups/sleek-merge-d.png`.
- A "Talk test" button in the test window that opens it on the nearest survivor, plays a short exchange by itself, closes, and says PASS when each step happened and they resumed.

**Four things U1 must settle in game before anything is built on them** (each is "read from the jar, not seen"):
1. A line of text over a survivor's own head. The game's `Say` refuses a zombie body; `addLineChatElement` has no such check. Does the bubble draw and time out on a body?
2. The game's 3D portrait (`ISUI3DModel`, `setCharacter`) fed from a survivor's body.
3. The prompt picking the right person when several stand close.
4. The window letting go of the person if it is lost (the hold is refreshed about once a second and runs out by itself).

Also to try in U1: our windows with the CleanUI mod switched on (it may restyle them on top of our own CleanUI look).

Then, in order: P1, P2, P3 with U2; D2 to D4; and on down `ui-plan.md` section 6. **Start P1 by measuring its cost with the Stress test** before building on it.

## 3. What Joe settled, in his words

Each is recorded in the plan it belongs to, with the date. Do not reopen them.

| About | His words |
| --- | --- |
| The rule for everything | "We stay true to vanilla and when we can't, we use real world logic" |
| Talk | "i want a massive diaglogue tree actually, its a big selling point" |
| How talk should feel | "dialogue tree should feel organic and rarely repeated" |
| Later modules | "we cna also plan hooks for lateer stuff"; "group politics, diplomacy, and trade will come later" |
| The framework | "remember this is a framework, modules can change it": one way in the core, a hook at every number and choice, no optional modes |
| Numbers on screen | "never. not even in a seperate mode" |
| What holds people | "i still want some level of love, fear, and need, for a reason to stay partied with you or work at your base. Think: Love is Rick, Fear is Negan, Need is Jesus from the walking dead" |
| Who you meet | "there should be the rare few that kos, the not so rare few that want nothing to do with you, etc. make it a natural balance of who youd expect in a world setting like TWD" |
| Mood | "we can expand it outside of the games base stuff" |
| Personality | Loner, loyalty, pride and honesty are added: "YES" |
| A weapon pointed | "melee is a reation, a ranged weapon is a threat after a warning to put it down" |
| Parties | "in this module we should start seeing npc's party up" |
| Noise | "talking and shouting should both draw zombies at different ranges depending on the zombies hearing" |
| Reaching the UI | "i want to avoid using context menus for ui. keybinds or buttons on screen are the way to go for virality" |
| Looks | "we have 3 looks with a toggle. Sleek, Vanilla, and CleanUI"; Sleek is "our signature ui"; "i also plan to hook vanilla ui to change it" |
| Colour | "its like 70% primary color, 25% 2nd color, and only the most important actions be a third color" |
| Sleek | "eye line merged with lamp with a slightbackground", "without the 'eyes' and back to portrait", "the answer is D" |
| Placement | "it shouldnt be centered, cuz it blocks view. place it just above the hotbar, scaled to match depending on resolution and ui scaling" |
| A finished copy | He asked what would change "if i said i was building a version to release as a finished copy" and said yes to: all 300 threads before release, repeats measured over a game month at under 1 line in 100, a face in the talk window, real players before release, and survivors taking from his things once that stage is built |

## 4. What is still open

Do not settle these. Build to a suggestion only when Joe has said go, and say plainly that it is his to change.

- **Interaction** (`interaction-plan.md` section 10): choices 2, 3, 4, 5, 7, 8, 10, 13, 15 and 17 are taken as following his earlier mod, because he was asked "Follow Overhaul on everything except the six I flagged?" and answered the six. Not confirmed one by one. The shares of natures in P2's table are a guess.
- **Dialogue** (`dialogue-plan.md` section 13): choices 1, 3 to 9, 11 to 13 and 15 are open, each with a suggestion.
- **UI** (`ui-plan.md` section 8): choices 1, 4, 5, 7 and 8 are open. Choice 8 matters for U1: one Talk key with Trade and Medical as buttons (the suggestion), or three keys. The keys in the drawings (Y, U, H) are stand-ins.
- **Not asked yet:** whether the window may be dragged. The plan says no, as part of the look; he was told and has not answered.
- **Not drawn:** he asked for four more Sleek directions "just trying to get a comparion", then went straight to the merge and chose D. He was told they were not drawn.

## 5. Things worth knowing before touching the game

Game facts read on 2026-12-23 (42.23), all "read, not seen":
- A speech bubble is one line, wrapped at 75 letters, replaced by the next, seen within 30 tiles, scrambled near the edge of earshot. It is shorter-lived on fast-forward.
- Ordinary talk makes no noise in the game; only the shout does (30 tiles, 6 when sneaking). Joe wants talk to make noise too: 15, 6 and 30 through our own noise call, which the zombie's hearing already scales.
- The game's own right-click and controller Interact list only ever find players. Who the buttons are for is worked out by us.
- The game's ready-made message box sets the game back to normal speed when it closes. Build windows from the parts, not from that box.
- 42.23 reads translations from JSON only, from fixed file names, by key prefix (`IGUI_...` in `IG_UI.json`). Our mod's old `Sandbox_EN.txt` is dead weight.
- No window pauses the game. No UI scale setting was found; windows scale through font heights.
- Emotes: the game's own way of playing one does not work on a zombie body; our rule files play the same clips. The player's wheel is the game's and stays untouched.

Where things are:
- **Joe's own earlier mod**, A-Life NPC Overhaul: `C:\Users\josep\Zomboid\Workshop\ALifeChatPlus` (plans in its `docs` folder). It holds his earlier answers and his own lines. Look there before asking him a design question. Its ideas carry over; its code was written round another mod's people and does not.
- **CleanUI**: `C:\Steam\steamapps\workshop\content\108600\3437629766\mods\CleanUI`. Read only: match its look with our own drawing, copy nothing, and read its licence first.
- **Other NPC mods**: `C:\Users\josep\Zomboid\alife-source`, read only, nothing copied. Leave `Bridge` and both `StayWithMe` folders unread, and tell helpers so.
- The game jar and its Lua: paths are in `CLAUDE.md`. `javap` every new game call before the first game run.

How to work here (from `CLAUDE.md`, the living plan's section 6, and what held up):
- `HN_Runtime.lua` is at Lua's limit of 200 top-level locals: new helpers go on `RT.`.
- New harness sections go last in `tests/test_bootstrap1.lua` and are called last. Prove each new check catches a mistake with `tools/mutate.sh`.
- In game without Joe: `bash tools/autotest.sh "<steps>" [seconds]`. One run at a time. It refuses to run while a game is open: that game may be his, and a game you did not start is never closed.
- Never edit animation rule files while his game is open.
- One commit per finished step, staged by exact path. `CLAUDE.md` has edits that are not ours and `art/` is not ours: never stage them. Commit messages read like patch notes: no names, file names, function names, test talk or other mods, and never "untested". Bump the version in `HN_Core.lua` and `42/mod.info` together when code changes. A lesson in `LESSONS.md` with each built step.
- Joe is not a reader and often follows from his phone. No narration. Report in under 100 plain words when done, stuck, or when he must decide. Show him pictures to choose from, not descriptions. Put any question and its choices in the message itself.
- Faster turns: batch, run things in parallel, use helper agents for wide reading.

## 6. What went wrong in this session

- **Counting commits by hand.** The count of commits waiting to be pushed was reported one too high several times. Ask git: `git log --oneline origin/main..HEAD | wc -l`.
- **A first design that broke his colour rule.** The first Sleek guess had gold trim everywhere. Name the three colours and check where the third lands before showing anything.
- **Right-click was assumed** because the game uses it for players. He does not want context menus for anything a player uses.

## Prices (2026-12-25, branch night/values)

What Joe asked for on 2026-12-24 as "item weights" is built: `prices-plan.md`. `HN_Value.lua` is the thing itself and the world, `HN_Price.lua` who they are, what they have, and the hooks into `Trade.weigh`, `Trade.seal`, `Barter.worth`, `Barter.offer` and `Barter.done`. The game loads both by itself (every file in `shared`); nothing had to be added to `HN_Runtime`. The old sums in `HN_Trade` and `HN_Barter` stay as the fallback.

- **One rule to keep:** what a side has is counted the same way before and after a swap. Any new reason for a price goes into what a thing is (`Value.of`), what the world does (`Value.today`), who they are (`Price.bend`), or how short they are; never into the act of buying or selling. Else somebody can trade round in circles. `tests/test_prices.lua circles` and `milking` watch it.
- **Words:** a new reason needs its lines in `writing/why.txt` (`why_<word>`) and its word in the list in the check `words`.
- **Tests:** `lua5.1 tests/test_prices.lua` (`table` prints everyday things for three homes in July and January, `values` what things are in themselves, `time` how long it takes). It reads the real items out of the game's folder. In game: the Prices test (Company page), then the Trade test.
- **In the game (2026-12-25):** the Prices test and the Trade test pass by self-run; the loot tables take 43 ms once, while the world loads; no errors.
- **How a player sees it:** the grey line in the swap panel; "What would you give the most for?", "What are you known for around here?", "What's getting hard to find?".
- **Not built:** what a group pays well for, shown on the base's Trade tab. `Price.likes(rec)` and `Price.why` are there for it. Gifts still go by need alone (`Give.worth`).
