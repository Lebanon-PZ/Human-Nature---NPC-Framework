# Reference notes: how other NPC mods handle the foundation

Read-only study of the mods in `C:\Users\josep\Zomboid\alife-source`, 2026-12-16, against Bootstrap 1 (v0.1.3). These are ideas in my own words; no code was copied. Each idea we took was checked in the 42.23 jar before use.

| Piece | What they do | What Human Nature does now |
| --- | --- | --- |
| Making a body | ProjectSurvivors (PS) uses the same `createZombie` call we use, then turns off random dressing, makes it useless, gives it no teeth and god mode, and dresses it from the record | Same calls. Added no teeth and the random-dressing switch in v0.1.3 |
| Tagging a body | PS writes a ModData marker on the body. A-Life sets an animation variable (`ALifeActor`) and also uses ModData | Animation variable `HumanNature` only. Our rule forbids body ModData |
| Look | PS stores skin, hair, beard and hair color and puts them back; colors kept strictly between 0 and 1 | Same idea, built before reading theirs. PS also sets the beard color; we don't yet |
| Save | PS removes every body at OnSave and lets them come back after; one ModData root with a schema number and upgrade steps | Same |
| Range | PS builds within 42 tiles, removes past 45, and also checks distance to the edge of the loaded area (builds 14+ inside, removes within 10). A-Life measures the same edge distance | 30/40 tiles plus the same edge rule (added v0.1.3) |
| Teleport | PS removes all bodies when the player jumps 40+ tiles at once | Covered by the edge rule: after a jump the bodies are near or past the edge and get removed |
| Leftover bodies | PS sweeps every 3 s for quiet bodies that aren't its own. A-Life remembers where a body was lost and removes plain zombies that appear there for 30 minutes, because a lost body can come back as a plain zombie in the NPC's clothes | Sweep every 10 s: our tag only (never other mods' bodies), plus plain zombies in a person's clothes within 15 tiles of them |
| Losing a body | A-Life waits 2 s before calling a body lost, allows 3 misses, and logs place facts (edge distance, nearby chunks loaded) | One loss line with square, death, list, state and edge distance; rebuild waits 5-60 s; 45 s settle after loading |
| Start-up | PS waits 3 s after start, A-Life 5 s | 45 s, from our own tests: bodies built in the first ~30 s were lost. Cause still unknown; the edge distance in the loss line should show if it is the loaded-area check |
| Walk orders | After every walk order PS forces the pathfinder state (`bPathfind` on, not moving). The jar shows why: the straight-line state vanilla picks for a clear line sends useless zombies straight to idle | Same, from v0.1.4, after the v0.1.3 test showed walkers idling 2-6 tiles from open goals |
| Doors | PS does not trust the engine pathfinder with closed doors: it builds its own route over squares with a cost for closed doors. It opens a door by trying it and checking it opened, and treats interior doors as openable even if flagged locked | Walk to the near side first, then through (v0.1.2). Try-then-check and the interior-door rule added v0.1.3 |
| Stuck | PS moves a body boxed in for 10 s to the nearest open square and has give-up timers for doors and detours | 3 s without moving = retry, look for a door toward the goal, give up after 4 tries. No "move to open square" rescue yet |
| Fences | PS has its own vault handling for its human animations | The game makes a walking zombie body climb a low fence it bumps; nothing extra needed (Bootstrap 2) |
| Windows | PS opens a window by trying it and checking it opened | Same, at the near side, like doors. The game climbs the body through an open window by itself |
| Stairs | PS finds stairs within 25 tiles when the target is on another floor, walks to them first, then on | Same idea within 15 tiles (Bootstrap 2) |
| Fleeing | PS flees when hurt (within 4 tiles, 7 tiles away, 5 s at most) and runs with its own animation set | Flee from any zombie within 6 tiles, 12 tiles away, back to the old goal after 10 s calm. Walking speed until we have human animations |
| Human look | PS gives bodies human actions through its own anim set files that reuse the player's animations, switched on by one variable | Same idea, our own four rule files (idle, wait, walk, run) using Bob_Idle/Bob_Walk/Bob_Run, priority 20, switched on by the HumanNature tag (v0.2.1) |
| Zombie voice | PS and A-Life stop the voice sound after it starts | We point the voice at a name with no sound, so it never starts (v0.2.1) |
| MP owner | A-Life keeps each body's walk order on the server and has the owning client (where the body isn't remote) carry it out. Week One's movement lives in main Bandits, which isn't in the folder | Single player only for now. The code reading (42.23 NetworkZombieManager.updateAuth): the server gives every zombie an owner client, the one it targets or grabs, else the nearest player in range; it switches only when another player is 1.6 times closer, at most every 2 s; with no player in range the server runs it. A client skips the AI of a zombie it does not own (remote). So walk orders will probably have to reach the owner client. (This was the old Test C, removed in v0.1.108.) |

## Doors from inside, blocked windows, round a building (read 2026-12-19, for v0.1.82)
What the other mods do, in our own words, and what we took as an idea (no code copied).

| Problem | What they do | What we do |
| --- | --- | --- |
| Locked door from inside | A-Life, ProjectSurvivors and Bridge all use the game's own rule: the survivor's room must be the room of the door's square or of the square across the door's edge, and a door marked locked-for-good never opens. A-Life also checks the survivor is not on an outdoor tile | The same rule. Ours had asked for "the far side from the survivor", which is the street for someone indoors; fixed in v0.1.82 |
| Padlocks and code locks | A-Life refuses any door with a padlock, a code or a custom lock on any of its leaves | Not handled yet. Worth adding when survivors meet player-built doors |
| Doors the player locked | ProjectSurvivors and A-Life never unlock a door in the player's base | Not handled yet. Belongs with "your base" rules (Joe's plan: only hostile survivors break in) |
| Window with something in the way | Bridge wants both sides of the window free of solid things. A-Life marks a window "landing blocked", separately for going in and coming out | Both sides must be free, for doors and windows (v0.1.82) |
| Windows that won't open | A-Life refuses locked windows unless the survivor is raiding. Bridge never smashes while routing; smashing is its own job | Ours try the window, remember it, and smash only as the last resort (v0.1.80) |
| Round a building | A-Life takes the building's outline box, grows it by a tile, and walks the shorter way round by its corners, nudging a corner outward until it is open ground. Bridge has nothing | Same idea, found separately in v0.1.78. Ours uses the box round the rooms, because the game's outline box also covers a shop's forecourt (v0.1.82) |
| Walking in a loop | Bridge: the same door used 4 times in a short while is ignored for a while. A-Life: a crossing that times out is banned for a minute | A door or window stepped through twice from the same place on one walk is struck off for that walk (v0.1.82) |

Ideas kept for later: a ban that several survivors share (A-Life bans a window only after two different survivors fail it), and costing each way in by its distance round the building's edge rather than a straight line.

## Not taken (and why)
- PS turns bodies non-solid (`setSolid(false)`) so the player can walk through them. Joe decided 2026-12-16: NPCs stay solid.
- PS's own door pathfinding graph is large (thousands of lines). Our two-leg route is enough for Bootstrap 1; a real route planner belongs with the brain work.
- A stuck "move to open square" rescue: worth adding in Stage 1, after the basics pass in game.

## Fighting (read 2026-12-20, for combat-plan.md)
What the other mods do, in our own words, and what we take as an idea (no code copied). Read: the main zombie-body raider mod and its first-week add-on, ProjectSurvivors, A-Life (its strike, zombie-attack, body-guard, slot and choice files; not its health, weapons or shove files), Superb Survivors and Knox Event Expanded briefly. The `Bridge` folder was left unread: it turned out to be the main Stay With Me mod, whose licence allows reading only to make a mod work with it.

| Problem | What they do | What we plan |
| --- | --- | --- |
| Starting a swing | A player's attack clip played on the zombie body by the mod's own animation rule: either through the body's "bumped" state (a bump type per swing) or by a true/false variable on rules in the idle state | The variable way, as our window smash does. Rules in idle and pathfind so a swing can start from a walk |
| The moment of impact | An animation event at 30 to 40% of the clip sets a variable that Lua watches. ProjectSurvivors also has a clock behind it (700 ms) and a hard end (2 s). A-Life uses a fixed 150 ms timer only | The event at the player's own point (25%; shove 15%, stomp 33%), a clock fallback and a hard end, in game time |
| Hurting the zombie | Two call the game's own hit (one with the body as the one swinging, one with the game's spare "fake zombie") and get stagger, knock-down and death from it. A-Life writes health itself and had to rebuild stun, kill retries and dressing the corpse | The game's hit, with our body as the one swinging |
| The zombie's reaction | A reaction name per swing clip, put in the swinger's `ZombieHitReaction` variable before the hit | The same variable, set by our animation rule at the point the player's clip sets it |
| Damage numbers | Their own: max damage x a fixed factor; or a difficulty slider with an 85 to 100% hit roll | The game's sum for a player, no slider, no hit roll (melee has none) |
| Weapon wear | One ignores it and instead has a 1 in 4 chance the weapon sticks in the zombie. ProjectSurvivors calls the item's own wear check per hit and falls back to the next weapon or bare hands | The game's wear odds per hit; broken means bare hands |
| Zombies going for NPCs | Always home-made. Steer the real zombie (to a spot, to a "noise", or by setting its target), switch the game's own attack off, play a bite clip on the zombie, roll at the moment of the bite with reach, wall and facing checks | Our chase list already steers. Bite the same way |
| The bite roll | Two use the game's own wound table (less safe per extra biter, worse from the side and behind). One does flat damage: 1 to 3 bites kill | The game's table, part choice and clothes check |
| Infection | One follows the world's Transmission and Mortality settings and stores the turn time on the record. One has its own slow counter. One has none | The world's settings, worked out from time |
| Pile-on | Caps: 6 zombies sent at one NPC and 3 biting; or 8. Drag-down from 3 or 4 attackers | The game's drag-down rule. The chase list's own caps stay (8 per survivor, 40 in all) |
| Keeping the engine off the body | All three carry a watchdog: clear the zombie's own target on the body, force it out of lunge, clear leftover stagger and knock-down flags, get a stuck body up after 10 s. A-Life flags its bodies "zombies don't attack" and lifts it only for a bite | The "zombies don't attack" flag on our bodies always (the game's bite throws on a zombie body). Never start or land a swing while the game owns the body (stagger, fall, down, get-up, climb) |
| Fight or run | ProjectSurvivors ties how many zombies it will face to health (5 always run; 3 under 60 health; 2 under 50; any under 30) and fights when it can't get away. A-Life: hold on home ground, lure 8 or more away, kite 4 or more when tired, flee when wounded. Superb Survivors: a courage number (weapon, friends, injuries) against the count near | A baseline table by what is in hand, health, panic and breath; every number a function for traits |
| Footwork | Step back when the target is inside reach or 2 are close; sidestep when attackers are over 100 degrees apart; wait for a zombie that is coming. A-Life gives each attacker a place on a ring round the target | Wait for it, step back from two. Rings and flanks belong to the depth pass |
| Target choice | One score: distance, less for one already biting me, more for each friend already on it, a margin before switching, an ignore list for ones not reached in 10 s | Nearest known, biter first, a margin. Spreading over friends waits for groups |
| How often | ProjectSurvivors: decisions every half second from one shared zombie list; per frame only for a swing or bite in the air. The raider mod: everything per zombie per frame. A-Life: a 200 ms beat per zombie, with caps on path requests and sight checks | Decisions on news; 4 a second only while in reach; per frame only while a swing or bite is in the air |
| You hitting an NPC | The raider mod lets the engine's zombie hit land on real zombie health. ProjectSurvivors makes bodies unhittable and does its own arc test. A-Life raises the body's health so the engine can't kill it, then writes its own | Built in v0.1.133: the body takes nothing, the record takes the player-vs-player wound |
| Hitting you | Player wounds set by hand on a rolled part; or the game's `DamageFromWeapon` on the player | The game's own hit on a player, which runs `DamageFromWeapon` itself |

Traps they hit, worth remembering:
- Timers counted in frames (a bite landing "at count 14", sickness per update) run faster at high frame rates. Count game time.
- A zombie object is reused for another zombie. All three check it is still the same body before writing health or state to it.
- A swing or bite pose that never starts, or a body that never gets up: each needs a start deadline and a hard end.
- One misspelled reaction name silently drops that reaction. Test every name in game.
- The game's hit can throw on odd inputs (ProjectSurvivors guards it and logs); a kill can throw (A-Life retries). Guard ours and log once.
- A swing landed during the body's own stagger or get-up does nothing, or cuts the other animation off.

## Carrying (read 2026-12-20, for combat-plan.md stage 3)
A-Life only (its loot, scavenging, body-state, death-drop and companion-inventory files; not its robbery, trading or loot-rarity files). In our own words; no code copied.

| Problem | What A-Life does | What we do |
| --- | --- | --- |
| Where things live | Real items in the zombie body's own inventory while it is loaded. When it unloads, a small saved list: up to 8 weapons (with parts, ammo, jam state) and up to 24 other things, only those flagged as scavenged. A rebuilt body is emptied, given its job's kit and seeded pocket loot again, then the saved list is replayed | Entries on the record always; the real item made only when the game needs one. Nothing depends on a flag, so nothing is lost by coming in another way |
| What survives | Condition and uses. Not food age, fluids, or what is in a bag | Condition, uses, food age and how much is left, what is in a bag. Not fluids |
| How much | No weight sum of its own: it asks the game whether the container has room, plus flat caps (companions stop at 15 weight and take nothing over 3) | The game's sum for a player (Strength, traits, hunger, thirst), and Heavy Load |
| Bags | A back-slot clothing item; found again by the back slot, else the biggest worn container, else the biggest one in the inventory (the worn list is only filled on a client). Shown by adding the item's visual to the body's clothes | A worn bag entry with capacity and weight reduction. Showing it: not built; the clothes-visual way is the one to try |
| Choosing what to take | A score per item by kind (weapons, then ammo, medical, food and water), +200 for what they want right now; at most 96 items looked at per container; one thing per trip; a 15 s claim so two NPCs don't go for one thing; at most 3 things from a corpse | Not built. Carry.wants is the hook |
| Taking | From a cupboard: walk to it, a search pose for about 4 s, then remove and add with a check before and after and a roll-back. Off the floor (companions): at once, no delay | Off the floor: walk, stand a second, the game's own pick-up calls. Cupboards later |
| Ammo | Mostly a number per gun, not items: scavengers used to hoard real rounds that all dropped at death. Turned into real magazines only on the corpse, capped at what was carried | Guns are the last stage; worth copying the idea then |
| Death | The game's death list is rebuilt every time what they carry changes, and drops are rolled once per body (a keep chance per kind, wear applied). Food is held aside on a server and added back at death | Handed over once, at death, everything they have. The death list is wiped first |
| Reused bodies | The game reuses zombie objects with the last owner's clothes visuals, inventory and death list still on them. A-Life scrubs all of it when it takes a body, and stamps issued items with the owner's id | The death list is wiped before the hand-over. Our bodies' own inventories hold nothing |

Traps to remember: a list that only saves flagged items loses whatever arrives unflagged; equip events fire for zombie bodies and other mods react to them (A-Life filters them); food on the death list needs care in multiplayer.

## People against people (read 2026-12-22, for combat-plan.md stage 9)

Read: Bandits and its Week One add-on, ProjectSurvivors, A-Life and its Jimmy add-on, Superb Survivors (an older build where the people are real player objects), and the Lua part of Knox Event Expanded (its fighting is not in Lua). Stay With Me was left unread. Nothing copied; what follows is what they do, in our words.

| Question | What they do | What we take from it |
| --- | --- | --- |
| A person's blow landing on the player | Three ways. Bandits keeps its own wound model: health off, then a scratch, cut or deep wound by how big the blow was, no clothing roll for melee. ProjectSurvivors and A-Life call the game's own wound function for a weapon on the player. Superb calls the game's full hit, but its attackers are player objects | The game's wound function is the proven one from a zombie body. The game's full hit from a zombie body is proven by nobody: check it in the jar before leaning on it |
| Guards round that call | A-Life found it can throw (a player with no visual, a bad part number), that blunt weapons and fists opened cuts and deep wounds, that it tears too many clothes and tears them even in god mode, and that a weapon with zero damage does nothing. It tests first, tries again with "any part", and falls back to a plain wound. ProjectSurvivors wraps it and checks god mode first | Wrap it, check god mode, fall back, and say so once in the console. Decide whether a blunt blow may cut |
| The player's reaction | Weak everywhere: Bandits fakes a stagger or fall only if you were running; ProjectSurvivors sets one flinch; A-Life nothing | Ours to do properly: a flinch always, a knock-down by the game's own rule |
| A person hits a person | Always a separate, simpler health number for the people, never the player's rules | We already wound survivors by the player's rules: keep it |
| Who is whose enemy | Flags per side or clan (Bandits), group states calm / warned / attack (ProjectSurvivors), layers from faction down to a memory per person, written only to those who saw it (A-Life), a liking number per pair with memories of violence that fade over two or three weeks (Knox) | A memory per person of who hurt them and how badly, given only to witnesses, fading for a reason. Sides and factions are Interaction's |
| Noticing the player's hit | The game's "a zombie was hit" event, which comes before the game takes the health off; then they clear what the game leaves on the body for about half a second (flinch, stagger, knocked down, the lunge) | We listen to the weapon-hit event today and the body takes no damage: check which event is right for ours, and whether leftovers need clearing |
| Accidents | Forgive one or two blows per person in a window; never count a shove that wakes someone; not when a zombie was the nearer thing on the line of the swing | A hit while a zombie stood between is an accident; one blow from someone trusted is forgiven |
| Attacking first | Set at spawn everywhere. A-Life adds fairness: it must have been in your view 2.5 s and shouts 1.5 s before its first blow. ProjectSurvivors has a warning, a demand for goods, then the attack | Ours comes from who the person is (temper, kindness), and a warning fits real life |
| Stopping | Health lines with a gap (stop at 20, fight again at 35), a morale number moved by a mate's death, numbers, being cornered. Fights end by death, distance or a timer; nobody backs down | Our pressure number already does this for zombies: people go in the same scale |
| A swing | One named target, checked again at the moment of the blow: still the same body, still an enemy, in reach, the attacker not staggering or getting up. No arcs | As ours already is |
| Stun-lock | Reactions get cooldowns (a flinch under a second, a stagger a few, a knock-down six, protected for some seconds after getting up) | Needed before a player can beat a survivor down |
| Shoves | Bandits shoves a player who is right on them (a stagger, a fall one time in three, no damage). A-Life never lets a person shove a player. Nobody grapples, and nobody has anyone standing over or pinning someone down | The pinned contest is new ground |
| Guns (later) | Nobody uses the game's own shooting: a hit chance is rolled from weapon, aim, range and cover, then damage is applied as for melee | Stage 10 |

Traps they hit: other mods' hit handlers get a zombie body where they expect a player; a player's kill of a person counts as a zombie kill; "who attacked last" with no time on it blames the wrong one for a death by bleeding or fire; a hand-copied wound roll that could never give a deep wound; the player asleep or on fast-forward when hit; the game treating people near the player as zombies for sleep and fast-forward.

What none of them solved: a believable reaction of the player, the same wound rules for people and player, grudges that fade for real-life reasons, a fight that stops because one side backs down, and anything with someone on the ground.


## Guns (read 2026-12-23, for combat-plan.md stage 10)

What the other NPC mods do with firearms, in our own words. Nothing is copied. Stay With Me was left unread.

**What they agree on**
- Every mod that builds its people on zombie bodies rolls its own hit chance in Lua, one roll per round or per body in the bullet's path, with distance as the main input. Only the mods whose people are real player-type characters can lean on the game's own aiming.
- None of the zombie-body mods uses the game's bullet physics. Each walks the line of fire itself, tile by tile.
- Each ships its own animation rules that play the player's gun clips on the body (aim, fire, rack, load, unload, per kind of gun).
- The shot sound is always the gun's own, played from the shooter. The radius and volume for zombies hearing it come from the gun.
- The muzzle flash on a character is not available to them in Build 42, so they draw their own flash and tracer and add a short light.
- Out of ammo means melee. Shooters stand still or walk, never run. Nobody wears the gun out by firing it.
- Wounding the player is never left to the game's plain hit: either the game's wound roll alone, or a model of their own. (We proved the game's own hit works from a body, in H1. That is worth trying first for bullets too.)

**Where they differ**
- Accuracy inputs: one uses distance only (a smooth curve, about 9 in 10 point blank, half at 18 tiles, never under 1 in 8). One starts from the gun's own hit chance and scales it by how much of the gun's range is used. One adds skill, cover on the tiles between, and distance. The richest adds skill, bursts, walking, a hurt arm, cold, being shot at, time settled on the same target, and the target's speed. Nobody puts light into the roll; one uses light only to decide whether a target is noticed at all.
- Hitting zombies: the game's own hit (most), or taking health off directly and killing at zero (one, which found the game's kill call can throw).
- Ammo: real items and the game's own reload actions (the player-body mods); a real gun plus one number for spare rounds; plain counters turned back into loot on death; or a free refill after a timed reload.
- Jams: none; cleared at once; a flat 1 in 100; or a chance that climbs with each shot in a fight and locks the gun for 20 s.
- A friend in the line: hold fire and step aside when anyone is within about three quarters of a tile of the line (two mods); a check that was written and then switched off, with rounds passing through friends (one); nothing (one).
- Windows: smashed by the round; passed untouched unless fully boarded; or counted as cover only. Closed doors: block, or mostly block and take damage.
- Zombies hearing shots: a world sound with the shooter as its source; a world sound with no source (which could not later be told from anyone else's noise); or no sound at all, with nearby idle zombies simply pointed at the shooter every few seconds.
- Shotguns: several victim slots along one line; a few extras in a narrow cone at lower odds; or the pellet count as how many bodies one shot can touch.
- Rate of fire: from the gun's own recoil delay, or fixed timings per kind of gun with bursts.
- When to shoot: all keep a standoff band (shoot beyond melee distance, step back when something gets close, melee when it is on them). One holds fire entirely when a very large horde is near. One weighs starting a zombie fight with low ammo against it.

**Traps they hit**
- A line-of-sight answer of "clear through a closed door" has to count as blocked, or people shoot through shut doors.
- Shooting between floors needed special rules twice.
- The player's own bullets treat a survivor's body as a zombie. One mod makes bodies unshootable while the player aims; another lets the hit land and corrects it after. (We already take the hit over inside the hit event.)
- Cheap checks pile up with many shooters: line checks cached for a third of a second, a cap on shooters per second, the zombie alert at most once every few seconds.
- Guns from other mods return odd numbers (bad ranges, no shot sound): guard and fall back.
- Ammo kept as counters has to be saved, restored, and turned back into items on death by hand.
- Code left switched off in them marks trouble met in play: the friend-in-the-line check, looting ammo, random damage.
- One found the game's bullet damage on its people too low and bolted a wound model on top.

**What none of them does**
- Use the game's own hit roll and its own numbers for a shot from a zombie body (the player's rules for the shooter: skill, aiming time, movement, light, panic).
- Real magazines and rounds in a zombie-body survivor's pockets, reloaded the way a player reloads.
- Any of it weighed rather than switched: they use fixed range bands and fixed counts.


## People with people (read 2026-12-23, for interaction-plan.md)

How the other NPC mods handle meeting, trust, talk, giving, trading, companions and groups, with a closer read of A-Life: written up in `interaction-plan.md`, section 4 (what each does well, their trouble, and where we part from them on purpose). The game's own rules for players dealing with players are in section 3 of the same file. Stay With Me was left unread. Nothing copied.
