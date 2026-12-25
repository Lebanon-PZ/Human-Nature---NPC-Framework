# Kahlua and Lua 5.1 for Project Zomboid B42 modding

Collected 2026-12-15 from the ALife NPC Overhaul brief (CLAUDE.md), the pz skill, and that project's memory notes. Tags show the source: [brief], [skill], [memory].

Facts date from game 42.19 to 42.23. Treat them as settled unless a newer log overturns them.

## 1. Setup

- `lua5.1` and `luac5.1` on PATH (`C:\lua51`). Never use Lua 5.5. [brief]
- Vanilla Lua: `C:\Steam\steamapps\common\ProjectZomboid\media\lua` [brief]
- Game jar: `C:\Steam\steamapps\common\ProjectZomboid\projectzomboid.jar`; JDK 25 on PATH. Decompile only the classes needed with CFR 0.152: `java -jar cfr-0.152.jar <jar> --outputdir <dir> --jarfilter '^zombie\.(...)$'` [brief]
- pz skill: `C:\Users\josep\.claude\skills\pz`. Set `PZ_SKILL` to this path for harness tests. [brief]

## 2. Core rule: evidence before code

- Never guess an engine or mod API. Read the real source (vanilla B42 Lua, the other mod, the jar). If unverified on the current version, mark it "unverified" and guard it. Ask Joe for source files rather than inventing calls. [brief]
- Kahlua cannot ask a Java object whether a method exists. A call to a missing one throws a Java exception that is logged with a stack trace even inside `pcall`. A wrong guess means log spam every tick and an aborted function. [skill]
- `pcall` is null safety, not existence testing. [skill]
- Seen in game (42.23, 2026-12-16): an existing Java method that threw inside its own code (IsoDoor.ToggleDoor, NullPointerException) logged a full stack trace, but the Lua function went on to its next line; no pcall failure was reported. Don't count on either behavior: avoid calls known to throw. [observed]
- B42 changes signatures between minor versions. [skill]

## 3. Kahlua differences and traps

### Language and libraries
- No native `next()`. This broke work zones and wood stockpiling once. [brief]
- Seen in game (42.23, 2026-12-21): Human Nature v0.1.127 called `next()` and the console said "Object tried to call nil in tidy". Use `for _ in pairs(t) do return false end`. The harness runs real Lua 5.1, which has `next`, so a test now reads the mod's files for it. [observed]
- `string.format` has no precision: `%.0f`, `%.1f`, `%.2f` throw. Use whole numbers (`math.floor(x + 0.5)`), round by hand (`math.floor(v*100+0.5)/100`), or build the digits yourself. [skill, memory]
- A back-reference inside a PATTERN (`"(%a)%1"`) always throws "invalid capture index" on 42.21 (StringLib.checkCapture assert is inverted). `%1` in a gsub replacement is fine. Plain lua5.1 does not catch this. Grep for `%[1-9]` in patterns before release. [memory]
- Seen in game (42.23, 2026-12-25): with debug on, a file or function that declares more than 200 locals in all does not load ("Index 200 out of bounds for length 200 at LexState.new_localvar"). All of them count, also those of loops that have ended, and three hidden ones for each `for`. Plain Lua only counts the ones alive at the same time, so the harness and `luac -p` say nothing. `bash tools/locals.sh .` finds them. Without debug (most players) it loads.
- The `%` operator gives a different answer for a negative left side. In the game, `(-1) % 8` came out negative (Java's rule, the sign of the left side); plain Lua 5.1 gives 7. A direction index became 0 and `DIRX[0] * ax` threw "__mul not defined" in game only (v0.1.95, Human Nature's fleeing). Human Nature uses `HN.mod(a, b)` (`a - math.floor(a / b) * b`) for every `%`, and the harness fails on any bare `%`. Plain lua5.1 does not catch this. [Human Nature, 2026-12-19]
- `tostring()` on a table can route through `__index`. Do not tostring arbitrary or metatabled tables in logs. [skill]
- `k:sub()` on keys failed inside a metatable `__index`. Use `string.sub(k, ...)` there. [skill]

### Plain Lua mistakes that keep biting
- `x and settings[key] or nil` turns a `false` setting into the default. Use explicit nil checks and if-blocks. [brief, memory]
- `ok and nil or X` always returns X. [memory]
- `x and f() or "default"` gives the default when `f()` returns nil or false. [memory]
- In patterns `-` is magic. Escape it as `%-`. [memory]
- A `cond and {...} or nil` entry in the middle of a list leaves a hole, and `ipairs` drops everything after it. Use `false` and compact the list. [memory]
- Two functions with the same global name collide (`bandOf` caused a `__le not defined` crash). [brief]
- Grep for a global name before creating it. [memory]
- Unescaped quotes in one string broke a whole UI file and no harness test loaded it. Run `luac5.1 -p` on EVERY .lua in the mod, not only changed files. [memory]

## 4. Java objects from Lua

- Field access on a Java object does not return a callable method: `pcall(obj.method, obj)` is a silent no-op. Use colon syntax in a closure: `pcall(function() return obj:method() end)`. [skill]
- `getClass()` returns a `java.lang.Class` Kahlua cannot index ("attempted index: getName of non-table"). Use `instanceof(obj, "ClassName")`. [skill]
- Some exposed Java wrappers return nil for a missing method instead of throwing (the map API objects did). Capability checks by indexing are valid only there. Establish which kind you have from a log. [skill]
- Put every uncertain engine call behind a `tryOnce()` guard: first failure logs one line, then that call is retired for the session. Template: `assets/guard_template.lua` in the pz skill. [skill]
- Some Java collections have no `:get(i)` / `:size()`. On 42.21 `getCell():getVehicles()` is a HashSet: iterate it. Grep every `:get(i)` on a Java collection. `pcall` hides the failure but Error Magnifier still logs it. [memory]
- `ScriptItem:getTags()` returns a set: `size()` and `contains()` work, `get(i)` does not. `tostring()` on it prints the contents. [skill]

## 5. Lua tables and classes in the game

- Lua tables are safe to enumerate. `ISMiniMap`, `ISWorldMap`, timed actions and so on are Lua tables; `type(t.k) == "function"` cannot throw. When a Lua class is unknown, dump its method list to console. [skill]
- `ISBaseObject:derive("X")` creates no global `X`. [memory]
- Java `UIElement.onRightMouseUp` treats a nil Lua return as consumed, ignoring `setConsumeMouseEvents(false)`. Full-screen overlays must return `false` from every mouse handler. [memory]
- A module that calls its own `local` functions cannot be changed by wrapping the table field. Hook a function it calls through the table. [memory]

## 6. Wrapping and hooking

- Prefer companion or patch mods over editing other people's mods. Wrap, never replace: keep the original, call it, return its result untouched. [skill, brief]
- Guard against double-wrapping with a flag on the class (`if Cls.__PZTag_wrapped then return end`). Log which function you attached to. [skill]
- When several modules chain the same function at load, an early wrap misses later links. Wrap again at `OnGameStart` and track the wrapped function object, not a single flag. [memory]
- If a wrapper errors after calling the original and re-runs it on error, the original runs twice. `pcall` the post-work; never `error()` after the original. [memory]
- Prefer events over file overrides. [skill]
- Fail once, log one line, disable that hook for the session. [skill]

## 7. Loading and files

- PZ loads Lua files sorted by path, case-insensitive. Renaming a folder changes load order. Anything read at load must come from a real `require`, never from folder order. [memory]
- Tests stub globals before loading a file, so guard order requires: `if X == nil then require "..." end`. [memory]
- 42.23: `getFileWriter` / `getFileReader` from a mod use `Zomboid/mod_storage/<modid lowercase>/` (reader falls back to `Zomboid/Lua`). [memory]
- 42.23: `reloadLuaFile` and `ConfigFile.write` are blocked for mods; `getModFileWriter` is removed. [memory]
- Most mod Lua files here are CRLF. Text-replace scripts and `sed -i` can miss or strip that. [memory]

## 8. Engine calls that bite from Lua

- `getModData()` creates a table on objects without one. Use `hasModData()` first when only reading, and never `getModData()` on zombies or floor items in loops. [skill, brief]
- `HaloTextHelper` is client-only. A nil guard on it in shared logic silently hides every multiplayer message. [memory]
- `getWorldAgeHours() * 60` drifts as a float ("3 minutes later" can read 2.999). Round to whole minutes in timers. [memory]
- `%` in sandbox option labels breaks them. [brief]
- 42.21 reads `Sandbox.json` translations, not the legacy `.txt`. [brief] (The skill still says `Sandbox_EN.txt` is needed; that note is from the 42.19 era.)

## 9. Performance

- No table, closure or string allocation inside OnTick / OnRenderTick / OnPlayerUpdate / UI render paths. Preallocate, reuse, throttle, cache lookups. [skill]
- Say how often each piece of code runs and why. No new per-tick loops over zombies, squares or floor items. [brief]

## 10. Testing

### Order of work [brief, skill]
1. Read real source, write Lua, `luac5.1 -p` every file.
2. Harness test with the pz skill's `scripts/kahlua_harness.lua`: old code must FAIL the new test, new code PASS. If the broken version cannot be made to fail, the test does not cover the bug.
3. For multiplayer mods run both the single-player path and a simulated client-server-client round trip.
4. Report two lists: verified (harness) and not verified (engine behaviour, other mods, timing, render, save state), with the console line that would confirm each in game.

The harness is plain Lua 5.1 with stubs. It is not Kahlua and not the game. [skill]

### What the harness emulates [skill]
- `string.format` throws on any `%.Nf` / `%.Ne` / `%.Ng`.
- `H.java(name, methods)`: stand-in Java object; a missing method throws AND writes a trace line, even under `pcall`.
- `getModData()` creates, `hasModData()` reports truthfully.
- `Events.<Name>.Add/Remove`, driven with `H.fire("OnTick", ...)`.
- `print` is captured (`H.logged`, `H.count`, `H.log`, `H.clear`).
- `getTimestampMs`, `getPlayer` / `getSpecificPlayer` (returns `H.player`), `instanceof` (checks `__class`), `isClient` / `isServer`.

### Example [skill]
```lua
local H = dofile((os.getenv("PZ_SKILL") or "/home/claude/pz") .. "/scripts/kahlua_harness.lua")
H.load("MyMod/common/media/lua/client/MyMod.lua")   -- runs the real file
H.expect(H.logged("%[MyMod%] loaded"), "load line printed")
H.player = H.java("IsoPlayer", { getX = function() return 10 end })
H.fire("OnTick")
H.expect(H.count("%[MyMod%].*disabled") <= 1, "guard logs at most once")
H.done()
```
Run with `lua5.1 tests/test_mymod.lua`.

Self-test after editing the harness: `lua5.1 tests/harness_selftest.lua assets/guard_template.lua` gives 7 pass; `... tests/broken_example.lua` must fail 3.

Cover failure shapes too: missing method, method that runs but does nothing, late values, repeat calls, out of range.

### Harness tips [memory]
- The harness swallows `print`, so debug scripts must use `io.write`.
- Add to stubs what the game has and plain Lua lacks: e.g. make `string.find/match/gsub/gmatch` error on `%1`-`%9` in the pattern.
- Set `package.path` to the mod's `shared/?.lua;client/?.lua` plus any parent mod's `shared/?.lua`, so real files load.
- Stub a heavy dependency with `package.loaded["Module/Name"] = true` and a small table holding only the functions used.
- `ModData.getOrCreate(n)` returns a shared table per name; make `getGameTime():getWorldAgeHours()` settable.
- Multiplayer round trip: stub `sendClientCommand` / `sendServerCommand` to queue messages, flip `isClient` / `isServer`, feed them to the handlers.
- Old-must-fail: unzip the previous release and point the test's mod root at it.
- A fake player needs `getZ` as well as `getX` / `getY`, or position checks can pass silently.
- Keep tests in the project (docs/tests/), not in a scratch folder.

## 11. Shipping checks

- `luac5.1 -p` clean and layout validated: `python3 scripts/pack_mod.py <ModFolder>` (pz skill) does both and warns on `%.Nf`. [skill]
- Print a load line (`[Tag] loaded vX`) so console.txt confirms the file loaded. [skill]
- ALife project only: `tools/audit_static.py` flags unassigned globals (via `luac -l`), dead guarded calls, `next()`, `%.Nf`, pattern back-references and the `false or default` trap. Reuse it by copying it over and adjusting. [memory]

## Appendix A: other facts filed with the skill's Kahlua notes

- `AddXP` has several signatures and perks disagree. 5-arg form: `AddXP(perk, amount, passiv, ignoreMultiplier, dontUnlock)`. Strength is passive and silently refuses unless `passiv = true`. Axe and Fitness take the plain form.
- Do not try several signatures in one award. One call per perk per event.
- XP asked is not XP landed. Log both: `asked 12 LANDED 4`.
- Item tags are namespaced lower case (`base:choptree`); `contains()` is case-sensitive and silently false on a wrong spelling.
- `ISChopTreeAction.lua` `animEvent` calls `IsoTree.WeaponHit` per swing. `OnTileRemoved` / `OnObjectAboutToBeRemoved` fire when a tree topples.
- `IsoTree` has no `getSize` / `getTreeSize` / `getState`. Sprite name is the only size source: `e_<species>[JUMBO]_<variant>_<stage>`.
- Sandbox options are fixed at world creation. Give a config `.lua` fallback and read `SandboxVars.<Page>.<Option>` at `OnGameStart`. No slider widget.

## Appendix B: listed under "Kahlua gotchas" in the brief, but A-Life only

- Raw position moves over 20 tiles trip A-Life's watchdog (respawns the NPC). Use the `AA_Move.lua` helper.
- `ALifeLLMTalk_Main.lua` `M.VERSION` is the bridge protocol version, not the mod version.
