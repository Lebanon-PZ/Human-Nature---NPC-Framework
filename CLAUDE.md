# New NPC mod (working folder)
Joe's standalone Project Zomboid Build 42 NPC mod, replacing his use of A-Life. Lua only (Kahlua / Lua 5.1), NPCs built on zombie bodies so they work in MP and scale.

## Read first
- KAHLUA-LUA51.md in this folder: Kahlua and Lua 5.1 rules and gotchas. Follow it.
- Plan doc (Claude Doc): https://claude.ai/artifact/NtKfm8cCFxF5EZwcQRda3X. It is the design; stages, study findings, and Joe's open calls live there. Don't settle an open call yourself; ask Joe.
- The pz skill applies here.

## Rules
- Call rates: every change states how often it runs and why it needs to run that often. Most players have weak PCs or many mods. Nothing runs every frame unless it truly must.
- Vision: a TWD-style simulator with original groups and politics. All organic: groups start small and grow on their own; nothing spawns big. No kingdoms.
- Fresh saves only.
- Other mods' code (Bandits, Week One, Knox Event Expanded, Superb Survivors, ProjectSurvivors, Stay With Me, A-Life, Jeem) is read only: learn from it, write our own code, copy nothing. Never publish anything from the private alife-source repo.
- Joe doesn't use git himself: do git work for him, stage by exact path, and push, merge, tag or upload to the Workshop only on his OK.
- Explain things to Joe simply and briefly.

## Show what is hidden
Joe's call, 2026-12-25, narrowed the same day: "be real with the 'what players see' obviously they see pathfinding working when they walk and bases built when they are built".
- What a player can watch (walking, building, fighting, a grave) needs nothing extra: no message, no screen, no line in a report.
- What would stay hidden has to be shown: what happens far away or while the player was out, why somebody does something, what a group wants or lacks. People say it, the world shows it, or a screen shows it (the base mode's Overview, People and Trade tabs; add to those, make no second one).
- For Joe's own check: report such a thing in one line where it happens, `if HN.proof ~= nil then HN.proof("debt paid", rec, "two cans") end`. The header of `HN_Proof.lua` says how. Players never see that page.

## Git
- Every finished change or step forward gets its own local commit, made right away. Stage files by exact path only.
- Commit messages are public. Joe's call, 2026-12-18: assume players will read them, and maybe The Indie Stone. Write them for a player, like a patch note.
  - First line: the version, then what a player will notice in game. Example: "v0.1.23: survivors notice your flashlight, gunfire flashes and lightning at night".
  - Body: a few plain lines on what changed in play and any effect on performance. Say plainly if it has not been tested in game yet.
  - Leave out: Joe's name, our test sessions and chat, file and function names, engine class names, and how the tests are built. Those go in LESSONS.md or code comments.
  - Never mention other NPC mods or the private reference repo.
  - Keep it honest and modest: no hype, no promises about features that aren't built.
- Don't push after each commit. Push to GitHub only at a milestone (a bootstrap or stage done and tested in game), and only after Joe says OK.
- In each report, one line: what was committed, and how many commits are waiting to be pushed.

## Lessons
Joe's call, 2026-12-16: chat reports stay short, and each step's Lua lesson goes in LESSONS.md in this folder.
- After each finished step, add a lesson to LESSONS.md: what we built, the Lua or PZ idea it used (tables, closures, events, ModData, pcall and so on), a short real snippet from Human Nature, why it works, what went wrong and how we found it, and one small thing Joe can try himself.
- Plain words, assume nothing, and skip theory he doesn't need.
- In the chat report, one line saying a lesson was added. Commit LESSONS.md with the step.

## How to talk to Joe
- Joe isn't big on reading. Don't narrate while you work: no updates between steps.
- Speak only when you're done, when you're stuck, or when Joe has to decide something.
- Final report: under 100 words, plain words, no code names or engine terms. What changed, what Joe tests next, and any question.

## Reference mods (read only)
- Other NPC mods' source is in Joe's local clone of the private repo Lebanon-PZ/alife-source: `C:\Users\josep\Zomboid\alife-source`. Folders: BanditsWeekOne, KnoxEventExpanded, ProjectSurvivors, Superb-Survivors, ProjectALifeNPCs and ProjectALifeJimmy (A-Life), StayWithMeFlashlightBeam and StayWithMeViewpointFix (Stay With Me add-ons), Bridge. Main Bandits, main Stay With Me and Jeem are not in it.
- Before building each piece (spawning on zombie bodies, pathing, doors, saves, MP ownership, stuck checks, and so on), look at how these mods handled the same problem, and note what you learned in your own words.
- Read only: never copy their code into HumanNature. ProjectSurvivors and Stay With Me are licensed read-only; the rest have no license file, so treat them as all rights reserved. Write our own code.
- Never commit, push or publish anything from alife-source.
