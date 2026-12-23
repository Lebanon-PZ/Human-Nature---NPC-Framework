# Combat facts: the game's own rules (42.23.0)

Reference for `combat-plan.md`. Read from `projectzomboid.jar` with `javap` (bytecode), the vanilla Lua, the AnimSets and actiongroups XML and the weapon scripts, 2026-12-20. Version confirmed in `zombie.core.Core` (`GameVersion(42, 23, 0)`). Each rule names the class and method it came from. Read it again after a game update: Build 42 changes these between versions.

`Rand.Next(n)` is a whole number 0 to n-1. `Rand.NextBool(n)` is 1 in n.

## 0. Three facts that shape everything

- Only an `IsoPlayer` gets `bodyDamage`, `moodles` and `xp` (`IsoGameCharacter.<init>`). On an `IsoZombie` body `getBodyDamage()`, `getMoodles()` and `xp` are null. `stats` and `characterTraits` are made for every character, zombie bodies included.
- `CombatManager` is not exposed to Lua, and its swing pipeline casts the attacker to `IsoLivingCharacter` / `IsoPlayer`. Only `CombatConfig`, `CombatConfigKey`, `CombatConfigCategory` and the global `getCombatConfig()` are exposed (every config number can be read).
- `IsoZombie.Hit(...)` is the way in for an attacker that is not a player (section C).

## A. A zombie attacking a player

### A1. Flow, reach, timing
- States (actiongroups/zombie): `walktoward -> lunge` on `bLunge`; `lunge -> attack` on `bAttack && isFacingTarget && !bClient`.
- `bLunge`: a target, same floor, not in a vehicle, distance 3.5 or less, `PolygonalMap2.lineClearCollide` clear. `LungeState.enter` sets `lungeTimer = 180`.
- `bAttack` = `IsoZombie.getShouldAttack`: the target is not `isZombiesDontAttack`, invisible, in a vehicle or climbing a wall; z difference under 0.2; nothing between the squares (`isSomethingTo`); distance 0.72 or less standing, under 1.3 for a crawler or fake-dead.
- `getShouldAttack` drops the target (`setTarget(null)`) when the target `isOnFloor()` and is not in `BumpedState`.
- Clips (`AnimSets/zombie/attack`): `Zombie_Bite_Start` (speed 1.04) fires `SetAttackOutcome` at End: `success` if `bAttack` is still true, else `fail`. `Zombie_Bite_Success` fires `SetVariable PlayerHitReaction=Bite` at Start and `AttackCollisionCheck` at 20%. Also `Zombie_Bite_Fail`, `Zombie_EndDeath`, `Zombie_Idle_Lunge` (grace while `targetSeenTime < 0.5`). All end with `SetVariable ZombieBiteDone=true`.
- The damage frame (`AttackState.triggerPlayerReaction`) needs: distance 1.0 or less (crawler 1.3), z under 0.2, `LosUtil.lineClear` not blocked or through a closed door, `!isSomethingTo`, and the zombie not `isNoTeeth()` (a no-teeth zombie skips the whole block).
- A bite is cancelled when the target faces the zombie, is not aiming at the floor and is mid-swing (a non-empty `AttackType`); or is shoving with the zombie in front (always) or at the side (24 in 100).
- Beating it off (`IsoGameCharacter.testDefense`, once per attack, from `AttackState.execute`): only with the zombie in FRONT, not a crawler, and 3 or fewer attackers round the target. Chance in 100 = weapon level x 3 + Fitness x 2 + Strength x 2 - attackers x 5 - Endurance moodle x 2 - Heavy Load x 2 - Tired x 3 - Drunk x 2. Zombie Strength setting 1: -7; setting 3: +7. On success the player plays `BiteDefended` and the zombie gets the same reaction. Otherwise the player's bite reaction fires `PushAwayZombie` (about 47% in): zombie `setHitForce(0.03)`, `setStaggerBack(true)`.
- Sprinters only: during the attack the target is slowed, +0.03 a frame up to 0.5.
- "Attackers round the target" (`getSurroundingAttackingZombies`): zombies on the 3x3 squares that target this character, within 0.9 tiles, in an attack or lunge state.

### A2. The wound roll: `BodyDamage.AddRandomDamageFromZombie`
With n = attackers round the target, at least 1:

| Threshold | Base | From behind (Rear Vulnerability 3 / 2 / 1) | From the side (3 / 2 / 1) | Other |
| --- | --- | --- | --- | --- |
| T, no wound | 15 + melee mod - 10(n-1) | -15 / -8 / 0 | -30 / -15 / 0 | Thick Skinned x1.3, Thin Skinned /1.3 (before position); inactive zombie +20 |
| B, bite | 85 - 30(n-1) | -25 / -8 / 0, and -15 more if n > 2 | -7 / -3 / 0 | inactive +20 |
| L, laceration | 65 - 15(n-1) | -35 / -12 / 0, and -15 more if n > 2 | -27 / -12 / 0 | inactive +20 |

- Melee mod (`getMeleeCombatMod`) by weapon level 0 to 10: -5, -2, 0, +1, +2, +3, +4, +5, +5, +6, +7.
- Weapon level quirk (`IsoGameCharacter.getWeaponLevel`): Axe gives the Axe level; every other kind gives skill - 1 (at least 0); unarmed gives 0.
- A wound if `Rand.Next(100) > T`. Then laceration if `Rand.Next(100) > L`; bite if `Rand.Next(100) > B` and the zombie can bite (a bite wins over a laceration); otherwise a scratch. One zombie, in front, unarmed victim: about 89 in 100 wound; of those about 14 bites, 29 lacerations, 57 scratches.
- No wound: pain only (14 x the part's pain weight) and maybe a hole in the clothes.
- Part, standing zombie: 1 in 10 a random part from hands to groin, else hands to neck. From behind, `Rand.Next(100) < 10n + 5` makes it the neck. A head or neck pick is rolled again onto hands, arms or torso when `Rand.Next(100) >` 70 (front), 90 (behind), 80 (side).
- Part, crawler: half the time nothing at all; else legs and feet (1 in 10 including groin).
- Part order (0 to 16): hands L R, forearms, upper arms, upper torso, lower torso, head, neck, groin, thighs, shins, feet.
- Clothes: scratch and laceration use scratch defence, a bite uses bite defence (`getBodyPartClothingDefense`). Stopped if `Rand.Next(100) < defence`: no wound, no pain.
- Damage to the part: `Rand.Next(1000)/1000 x (10 + Rand.Next(10))`.
- Pain: scratch and laceration 18 x the part's weight, bite 25 x.
- Also: a helmet can be knocked off (head or neck); a spiked part hurts the zombie.

### A3. Infection
- Bite: always, unless Transmission is 4 (none). Laceration 25 in 100. Scratch 7 in 100. Wounds from weapons never roll.
- Transmission 2 or 4: scratches and lacerations never infect. Mortality 7: any infection is a fake one.
- Time to death (`BodyDamage.pickMortalityDuration`): Mortality 1 instant; 2: 0 to 30 s; 3: half to one minute; 4: 3 to 12 hours; 5: 2 to 3 days; 6: 1 to 2 weeks; 7 never. Resilient x1.25, Prone to Illness x0.75.
- Progress p = time since infection / duration. Overall health is capped at (1 - p^4) x 100. At p = 1: dead.
- Wound times x0.5 or x1.5 by Injury Severity 1 or 3.

### A4. Drag-down, and targets on the floor
- Drag-down (inside the wound roll): attackers at or over the threshold, `ZombiesDragDown` on, not god mode. Threshold 3; 2 with Strength setting 1; 6 with setting 3. Crawlers count only with `ZombiesCrawlersDragDown`. Effect: reaction `EndDeath`, the player's `Bob_EndDeath`, whose `Death` event kills.
- A target on the floor is dropped as an attack target and becomes an eat-body target instead, **except while it is in `BumpedState`** (`getShouldAttack`, read again 2026-12-21): a player who has tripped or been knocked over is in that state for the fall, the lying and the getting up, and can be bitten all through it.
- Running into someone (`IsoMovingObject.separate`) needs `WalkSpeed` over 0.2 and a `runningTime`, which is 0 for anyone who has just got up.
- Fence lunge (`shouldDoFenceLunge`): `ZombiesFenceLunge` on, 2 in 3, same floor, within 3.9.

- (Measured from the clips, 2026-12-21; head height as a share of the model, standing = 0.81.) `Zombie_Bite_Start` keeps the head at 0.82. `Zombie_BiteLow_Start`/`_Success` (in the files, used by no zombie rule; meant for someone sitting) go down to 0.64 and 0.44. `Zombie_IdleToEating` 0.38. `Zombie_IdleTo_OnKnees` (1.03 s) 0.19 at 60% and 0.14 at the end, hands on the floor: ours for someone lying down.
- A zombie given a target it has not "seen" loses it the next frame (`updateInternal`: `timeSinceSeenFlesh` over `memory`). Within 3.5 tiles even that one frame starts a lunge (`bLunge`), which breaks off a route; with no target the lunge ends and it is left idle. So never `setTarget` on a chasing zombie: use the chase list.

### A5. Zombie strength and toughness
- Strength setting moves only the drag-down threshold and the +-7 on beating a bite off. No bite-damage multiplier was found.
- Toughness is health (`IsoZombie.resetForReuse`): setting 1: 3.5; 2: 1.8; 3: 0.5; each plus 0 to 0.3; 4: 0.5 to 3.5 plus 0 to 0.3. It also moves a player's critical chance: -6 at setting 1, +6 at 3.
- Speed (`IsoZombie.doZombieSpeedInternal`, read 2026-12-22): the Speed setting is 1 sprinters, 2 fast shamblers, 3 shamblers, 4 random (`SprinterPercentage` in 100 are sprinters, the rest fast shamblers or shamblers evenly). In a shamblers world everything is a shambler. Otherwise two in three are "fake shamblers" (animation speed 0.55, walk `ZombieWalk1`) that still get the setting's walk type; the third is a fast shambler or a sprinter (animation speed 0.85). `speedType` 1 = sprinter, 2 = fast shambler, 3 = shambler. Walk types: `slow1` to `slow3` for shamblers, `sprint1` to `sprint5` for sprinters (the animation variable `zombiewalktype`). How far a zombie gets in a second is in the animation, not in the code: it has to be measured.
- Measured in game, 2026-12-22 (tiles a second): shamblers 0.38 and 0.41; a made sprinter 3.44 over its first 12 tiles (at least that); a survivor's body at a walk 2.24, a run 4.9, a sprint 6.78; a survivor walking backwards with a weapon up 1.13.
- Public and callable from Lua: `doSprinter()`, `doShambler()`, `doFastShambler()`, `doZombieSpeed(int)`, `setWalkType(String)`, `setSpeedTypeFromWalkType()`, `getSpeedType()`. `doSprinter()` and `doShambler()` do not ask the world's setting.
- How it is dressed: `getOutfitName()` (the outfit's name, or null; two field reads). `getPersistentOutfitID()` packs the outfit's index (bits 16 to 30), a female bit (31), a "hat fell off" bit (15) and a seed; male and female lists have separate indexes, so the name is the better key.
- Zombie clothing armour (`CombatManager.calculateTotalDefense`): (scratch defence x 0.5 + bite defence) x `ZombiesArmorFactor`, capped by `ZombiesMaxDefense`; damage x (1 - defence/100).

### A6. A vanilla zombie attacking something that is not a player
- The chase and the bite animation do play: `setTarget`, `bLunge` and `getShouldAttack` need only an `IsoGameCharacter`.
- It is not safe: (1) `AttackState.execute` calls `target.testDefense`, which reaches `getMoodles()`, null on a zombie body: NullPointerException when the target faces the attacker with 3 or fewer attackers. (2) At the damage frame `triggerPlayerReaction` casts the target to `IsoPlayer` with no check: ClassCastException, nothing damaged.
- `setZombiesDontAttack(true)` on the target makes `getShouldAttack` false, so the attack state is never entered. (`setNoTeeth(true)` on the attacker only skips step 2.)

## B. A player's melee swing, shove and stomp

### B1. Order of events
- `CombatManager.pressedAttack`: picks the attack type, sets `AttackFromBehind`, rolls the critical hit once.
- `SwipeStatePlayer.enter`: `calculateAttackVars`, event `OnWeaponSwing`.
- Anim event `AttackCollisionCheck` -> `CombatManager.attackCollisionCheck`. Per swing: `OnWeaponSwingHitPoint`, the target list, `processWeaponEndurance`, muscle strain.
- Per target: hit data -> hit damage -> world sounds -> `target.Hit(weapon, chr, damageSplit, ignoreDamage, rangeDel)` -> `applyMeleeEnduranceLoss` -> `OnWeaponHitXp` -> `processMaintenanceCheck`.
- A target nearer than the weapon's `MinRange` becomes a close kill (knife, 1 or no chasing zombie) or else a shove. A target on the floor sets floor aim.
- Who can be hit: within 3 tiles and half a floor (coarse); the dot between the weapon's `MinAngle` (/1.5 for floored targets) and `MaxAngle`; reach to the nearest bone at most `MaxRange x getRangeMod` (1.2 at Blunt, Axe or Spear 7+), +0.2 for a zombie lunging at you within 2 tiles; line of sight not blocked or through a closed door.
- How many: the weapon's `MaxHitCount`; 1 if `MultiHitZombies` is off; a shove 3 with a weapon held, 1 unarmed.

### B2. Miss and critical hits
- No random miss in melee. A floor attack can miss by geometry (head, spine, calves, feet checks); a head hit and a leg hit are flagged.
- Critical chance (`IsoPlayer.calculateCritChance`): the weapon's `CriticalChance` (x sharpness if it has one); 100 with `AlwaysKnockdown`; a third less for a two-handed weapon in one hand; a fifth less under 2 charge; + 3 x weapon skill; - 5 x Endurance moodle; - 5 x Heavy Load; - 1.3 x Panic; +-6 by zombie toughness; kept between 10 and 90. Then +5 from behind (`CombatManager.isCriticalHit`).
- Knives crit only on a close kill, and not with more than one chasing zombie. Tag `NO_CRITICALS`: never.
- Shove "crit" (a knock-down), same method: 35 (20 against players) - 5 x Endurance - 5 x Heavy Load - 1.3 x Panic + 2 x Strength, then +5 from behind.
- Critical damage: x max(2, `CritDmgMultiplier`).

### B3. Damage, in order
`CombatManager.getDamage`:
1. `Rand.Next(MinDamage, MaxDamage)` (sharpness narrows the top).
2. x skill (`HandWeapon.getDamageMod`): Blunt, Axe, Spear 3 to 6: x1.1; 7+: x1.2; others x1.
3. x Strength 0 to 10 (`getHittingMod`): 0.75, 0.8, 0.85, 0.9, 0.95, 1.0, 1.05, 1.1, 1.15, 1.2, 1.25.
4. Two-handed weapon in one hand: minus MinDamage.
5. Arm pain (legs for a stomp) over 10: / clamp(pain/10, 1, 30).
6. Underweight x0.8, Very Underweight x0.6, Emaciated x0.4.

`CombatManager.getHitDamage`:

7. / ((hit index + 1) x 0.5): first target x2, second x1, third x0.67.
8. Panic moodle over 1: -0.1 x level. Stress over 1: -0.1 x level. Never under 0.1.
9. Endurance moodle 1 to 4: x0.5, 0.2, 0.1, 0.05. Tired: the same table.
10. Floored target: head x3, legs x0.05. Then zombie clothing armour.

`IsoGameCharacter.Hit`:

11. A zombie's `hitTime` goes up 1 per melee hit; from the 4th hit damage x (hitTime - 2) x 1.5.

`IsoGameCharacter.processHitDamage`:

12. x rangeDel: (distance / MaxRange) x 2, or 1 if that is under 0.3.
13. x1.5 if the wielder is an `IsoPlayer` and the target isn't facing them.
14. x1.5 for targets that aren't players, x0.4 for players.
15. x (0.3 + 0.1 x weapon level), read off the wielder.
16. Weapon floor attack by an `IsoPlayer`: x max(5, CritDmgMult). Critical: x max(2, CritDmgMult).
17. Two-handed in one hand: x0.5.

`IsoGameCharacter.hitConsequences`:

18. x0.15 (`GLOBAL_MELEE_DAMAGE_REDUCTION_MULTIPLIER`), then health minus that.

### B4. What happens to the zombie
- Hit force: min(1, damage x rangeDel (/2.7 for a shove) x the Strength table); Strong x1.4, Weak x0.6; less when the wielder's endurance stat is low; x2 if the wielder is an `IsoPlayer` and it isn't a shove.
- Push direction: away from the attacker, by the weapon's `PushBackMod`.
- Reaction (`CombatManager.processHit`): read from the **attacker's** variable `ZombieHitReaction`, which the swing clip sets: `HeadLeft`, `HeadRight`, `HeadTop`, `Uppercut`, `Floor`, `KnifeDeath`, `HitSpearDeath1/2`, `Chainsaw`, `Shot...`. Empty: a plain stagger back. (It casts the wielder to `IsoPlayer` only for `Shot`.)
- Knock-down (`IsoZombie.hitConsequences`): `setKnockedDown(attacker.isCriticalHit() || isOnFloor() || isAlwaysKnockedDown())`. A critical hit is the knock-down rule. `KnockdownMod` in the weapon scripts was not found in use.
- Stagger length: clamp(35 x hit force x stagger mod, 20, 30); stagger mod = `PushBackMod` x knock-back mod (2 for Axe 6+) x Strength table; small blades 0.
- A real hit by an `IsoPlayer` on a standing zombie that is biting or lunging within 0.9: straight to a stagger. Players only.
- Becoming a crawler: 1 in 30 per hit; a stomp 1 in 15, 1 in 7 on a leg hit.
- Death: health 0 or less -> the attacker's kill count +1, `Kill(weapon, wielder)`, `OnZombieDead`.
- The hit zombie turns on its attacker: `IsoZombie.hitConsequences` sets the wielder as its target, always in single player. (As a multiplayer client it keeps a different target that is within about 3.2 tiles of it.)
- Instant kills: knife jaw-stab (close kill plus crit; the knife can stick); spear crit clips.

### B5. Shove and stomp
- Shove is the weapon `BareHands`: damage 0.2 to 0.4, MaxRange 1.1, MinAngle 0.5, PushBackMod 0.5, EnduranceMod 1.7, MaxHitCount 3, SwingAnim Shove.
- A player's shove sets `ignoreDamage` and modDelta x1.5: no health loss, force /2.7, +2 Strength XP per target.
- Who: living characters within reach and sight, no window between; standing ones for a shove, floored ones for a stomp.
- Stomp damage: (0.7 to 1.0 + Strength x 0.2) x the shoes' `StompPower` (x0.5 barefoot), then steps 9 to 18. Shoes wear; the foot can be hurt.
- (Read again 2026-12-21 for v0.2.17.) `CombatManager.getHitDamage`: when the attacker `isAimAtFloor()` and `isDoShove()`, the damage worked out so far (the weapon's roll, skill, Strength share, the x2 for the first target, panic and stress) is thrown away and replaced by `Rand.Next(0.7, 1.0) + getPerkLevel(Strength) x 0.2`; then `getWornItem(ItemBodyLocation.SHOES)`: none x0.5, else x `Clothing.getStompPower()`. The Endurance and Tired tables follow as for any melee hit. Shoe scripts: `StompPower` from 0.8 to 2.5 (most 2.1 or 2.5).
- Where a floor attack lands (`CombatManager.calculateHitData`): for a local player the foot or weapon is tested against the target's head bone (0.28), spine (0.28), calves (0.13) and feet (0.23); the head sets `hitHead`, the legs `hitLegs`, none of them is a miss. For a character that `isNpc()` the game has its own short rule in the same method: `hitHead = Rand.Next(2)`, never the legs, never a miss. `applyMeleeHitLocationDamage`: head x3, legs x0.05 (both from the combat config).
- Step 15 for a stomp: `getWeaponLevel()` reads the weapon in the PRIMARY HAND, not the bare hands the stomp is done with, so a stomp with a bat held is harder with Blunt skill. With empty hands it is 0 (the method turns its -1 into 0).
- Step 11, exactly (`IsoGameCharacter.Hit`): for any melee hit that is not `ignoreDamage` on a zombie, `hitTime` goes up by 1 first, and if it is then 4 or more (and the hit is not `remote`) the damage is x (hitTime - 2) x 1.5. `hitTime` is only ever put back to 0 when the zombie object is reused. `IsoZombie.getHitTime()` is public.
- A zombie's worn things: `IsoZombie` fills `wornItems` from its item visuals only in `DoZombieInventory` (at death) and `useDescriptor`. So `getWornItem(SHOES)` on a living zombie body is not to be trusted; the looks are (`getItemVisuals()`, each `ItemVisual.getScriptItem().isBodyLocation(ItemBodyLocation.SHOES)`, then `getInventoryItem()` or a new item of `getItemType()`, as the game itself does in `getBodyPartClothingDefense`).
- `IsoZombie.knockDown(boolean fromBehind)` is public: `setKnockedDown(true)`, `setStaggerBack(true)`, clears the hit reaction, hit force 1, and reports the event `wasHit`. Used by the Stomp test to put a zombie on the floor.
- The stomp rules (`AnimSets/player/stomp`): `StompDefault.xml` (`Bob_AttackFloorStamp`, speed 1.28, no conditions), and `Stomp2Hand.xml`, `StompSpear.xml` (`Bob_AttackFloorStamp_Bat`), `Stomp2H_heavy.xml` (`Bob_AttackFloorStamp_2Hheavy`), each extending the default with one condition on `Weapon`. Events: `ZombieHitReaction=Floor` at 10%, `AttackCollisionCheck` at 33%, `StompAnim` true at Start and false at End, `SetMeleeDelay` 5 at End, voice `MeleeStomp` at Start.
- XP for a stomp (`XpUpdate.lua`, `onWeaponHitXp`): Fitness +1 when not out of breath, Strength +1 a target; no weapon skill (bare hands are in no weapon category).

### B6. What it costs the attacker
- Breath per swing (`processWeaponEndurance`): (max(weight, 1) x 0.18 x weapon mod x Fitness mod x `EnduranceMod` x 0.3 + two-hand penalty) x 0.04; Asthmatic x1.2. Weapon mod 0.8 at Blunt, Axe, Spear 8+. Fitness mod 0 to 10: 1, 0.95, 0.92, 0.89, 0.87, 0.85, 0.83, 0.81, 0.79, 0.77, 0.75.
- Breath per target hit (`applyMeleeEnduranceLoss`): the same with 0.28 for 0.18; x2 for a stomp; x min(damage done / MaxDamage, 1); x0.2 on a close kill.
- Swing speed (`calculateCombatSpeed`, the `CombatSpeed` anim scale): 0.8 x the weapon's `BaseSpeed`; two-handed without the second hand x0.77; - 0.07 x Endurance moodle; - 0.07 x Heavy Load; + 0.03 x weapon level; + 0.02 x Fitness; x 1.1 to 1.2 at random; x arm-injury and body-heat mods; kept between 0.8 and 1.6; heavy two-handed x1.2 after.
- Rest between swings: anim event `SetMeleeDelay` at End: 12 (one-handed, two-handed, heavy), 8 (knife, spear, shove), 5 (stomp).
- Weapon wear (`InventoryItem.damageCheck`), per target hit: 1 in (`ConditionLowerChance` + Maintenance + weapon level / 2).
- XP per target (`XpUpdate.lua`, `onWeaponHitXp`): weapon skill + min(damage x 0.9, 3); Fitness +1 when not out of breath; Strength + targets hit; Strength +2 for a hit that doesn't kill with a knock-back weapon. Maintenance: half the hits, 2 XP.
- Muscle strain (`addCombatMuscleStrain`): only with sandbox `MuscleStrainFactor` over 0.
- Noise (`addWorldSoundUnlessInvisible(radius, volume)`): every `Hit`: 5; per target: 8; then 1 in 3 (always for a stomp): 10; otherwise 1 in 7: 16; a jaw stab 4.

### B7. Moodles and fighting
| Moodle | Effect |
| --- | --- |
| Panic | damage -0.1 x level (over 1); crit -1.3 x level |
| Stress | damage -0.1 x level (over 1) |
| Endurance | damage x0.5, 0.2, 0.1, 0.05; crit -5 x level; speed -0.07 x level; beating a bite off -2 x level |
| Tired | damage x0.5, 0.2, 0.1, 0.05; beating a bite off -3 x level |
| Heavy Load | crit -5 x level; speed -0.07 x level; beating a bite off -2 x level |
| Pain (arms; legs for a stomp) | damage / clamp(sum/10, 1, 30) over 10; hurt arms swing slower |
| Drunk | beating a bite off -2 x level |

## C. Using the game's hit for an attacker that is not a player

### C1. `Hit`
- `IsoZombie.Hit(HandWeapon weapon, IsoGameCharacter wielder, float damageSplit, boolean ignoreDamage, float modDelta, boolean remote)`; the 5-argument form passes remote = false.
  - `damageSplit`: the attacker's damage after steps 1 to 10 of B3.
  - `ignoreDamage`: a push only, no health loss (a shove).
  - `modDelta`: the range multiplier.
  - `remote`: the damage is final; skips `processHitDamage` and the reaction.
- What `IsoZombie.Hit` does: picks a part (upper or lower torso; 1 in 7 the head; on a crit 1 in 3 more the head); fires `OnHitZombie(zombie, wielder, part, weapon)`; `wielder.setLastHitCharacter`; the shared `Hit`.
- The shared `Hit` returns 0 with a null weapon or wielder, or if the hook `WeaponHitCharacter` says so. Otherwise: events `OnWeaponHitCharacter` and `OnPlayerGetDamage`, a world sound of 5 at the wielder, the hit direction, `setAttackedBy`, `processHitDamage`, `hitConsequences`.
- Read off the wielder: `getShovingMod()` (Strength level), traits Strong and Weak, the endurance stat, `getWeaponLevel()`, `isCriticalHit()`, `isItemInBothHands(weapon)`. `getPerkLevel` returns 0 for a character with no skill data, so a zombie body reads as level 0 everywhere.
- Skipped when the wielder isn't an `IsoPlayer`: the x2 force, the x1.5 from behind, the x5 floor bonus, shove handling, the biter interrupt. Checked with `instanceof`, so nothing throws.
- For free with a zombie-body wielder: health loss, death and corpse, kill count, blood, push, stagger or reaction clip (set `ZombieHitReaction` on the attacker first), knock-down (`setCriticalHit(true)` on the attacker first), the crawler roll.
- Not provided: who is hit, hit sounds, steps 1 to 10, breath, wear, XP.
- A player as the target (`IsoPlayer.hitConsequences`): a real hit runs `BodyDamage.DamageFromWeapon(weapon, -1)`, a knock-down on the wielder's crit. **With `ignoreDamage = true` it reads `wielder.xp` unchecked: NullPointerException with a zombie-body wielder.**

### C2. A weapon in a zombie body's hand
- `setPrimaryHandItem` / `setSecondaryHandItem` are on `IsoGameCharacter`. They fire `OnEquipPrimary` / `OnEquipSecondary`, call `resetEquippedHandsModels()`, and set the anim variable `Weapon`: `""`, `1handed`, `2handed`, `heavy`, `knife`, `spear`, `chainsaw`, `handgun`, `firearm`, `throwing` (from the script's `SwingAnim`: Stab, Heavy, Spear ...; else by `TwoHandWeapon`).
- Nothing in `IsoZombie` calls them; `resetForReuse` clears attached items.

### C3. Animations
Player `AnimSets/player/melee`. Selectors: `Weapon`, `AimFloorAnim`, `CriticalHit`, `AttackType`, `AttackFromBehind`; speed `CombatSpeed`.

| Weapon | Default | Crit | Overhead / uppercut | Floor |
| --- | --- | --- | --- | --- |
| 1handed | `Bob_Attack1Hand01_Hit`, `_HitB`, `_HitC` | `Bob_Attack1Hand01_CritHit` | `Bob_Attack1Hand02_Hit` / `03_Hit` | `Bob_AttackFloor1Hand` |
| 2handed | `Bob_AttackBat01_Hit`, `_HitB` | `Bob_AttackBat01_CritHit` | `Bob_AttackBat02_Hit` / `03_Hit` | `Bob_AttackFloorBat` |
| heavy | (open `HeavyDefault.xml`) | `Bob_Attack2H_Heavy01_CritHit` | `Bob_Attack2H_Heavy02_Hit` | `Bob_AttackFloor2H_Heavy` |
| knife | `Bob_AttackKnife01_Hit` | `Bob_AttackKnife01_CritHit...` | | `Bob_AttackFloorStab` |
| spear | (open `SpearDefault.xml`) | `Bob_AttackSpear02_CritHit` | `Bob_AttackSpear01_Hit` | `Bob_AttackFloorSpear` |

- Events on the default clips: `SetVariable ZombieHitReaction=...` at 10% (HeadLeft default, HeadTop overhead, Uppercut, Floor); `AttackCollisionCheck` at 25% (floor 35 to 40%); `SetMeleeDelay` at End; `PlaySwingSound` and `PlayerVoiceSound` (`MeleeAttack`, `MeleeStab`) at Start.
- Shove: `Bob_Shove` (speed 0.8), `Bob_Shove_Bat`, `Bob_Shove_2H_Heavy`; `AttackCollisionCheck` at 15%; `SetMeleeDelay` 8.
- Stomp: `Bob_AttackFloorStamp` (speed 1.28), variants `_Bat`, `_2Hheavy`; `ZombieHitReaction=Floor` at 10%; `AttackCollisionCheck` at 33%; `SetMeleeDelay` 5.
- A player being hit: `Bob_BiteReact_*`, `Bob_BiteReactBehind_*`, `Bob_BiteDefend*`, `Bob_BiteCrawlerReact`, `Bob_EndDeath`; from a person: `Bob_HitReact_01`, `Bob_HitReactBehind_01`, `Bob_HitReact2H_01`.
- Zombie hit and fall clips: `Zombie_StaggerBack`, `Zombie_ShoveStagger_2m` (+ Left, Right, Small), `Zombie_PushedFwd_FromBehind`, `Zombie_HitReact_HeadLeft/HeadRight/HeadTop/Uppercut` (+ Behind), `Zombie_Bite_Defended`, `Zombie_HitDeath_*`, `Zombie_Death`, `Zombie_GetUp`, `Zombie_GetUpFront`.

### C4. Settings that touch fighting
- `SandboxOptions`: `MultiHitZombies`, `RearVulnerability`, `InjurySeverity`, `BoneFracture`, `MuscleStrainFactor`, `WoundInfectionFactor`, `AttackBlockMovements`, `EnduranceRegen`.
- `ZombieLore`: `Speed`, `SprinterPercentage`, `Strength`, `Toughness`, `Transmission`, `Mortality`, `Reanimate`, `ZombiesDragDown`, `ZombiesCrawlersDragDown`, `ZombiesFenceLunge`, `ZombiesArmorFactor`, `ZombiesMaxDefense`.
- Server: `PVP`, `PVPMeleeDamageModifier`, `PVPFirearmDamageModifier`, `KnockedDownAllowed`.

## D. A player hit by a person's weapon (`BodyDamage.DamageFromWeapon(weapon, -1)`)
Built in v0.1.133 for survivors (`Health.weaponWound`); confirmed again here.
- Part: any of the 17, evenly.
- Clothes: blunt uses scratch defence, other melee bite defence, firearms bullet defence. Stopped if `Rand.Next(100) < defence`.
- Blade: 1 in 6 a deep wound, else 1 in 3 a laceration, else a scratch (pain 18 x the part's weight). Blunt: 1 in 4 a laceration, else a scratch (pain 14 x). Firearm: a lodged bullet (pain 25 x). Never the zombie infection.
- Part damage: `Rand(MinDamage, MaxDamage) x 15`; head x4, neck x4, upper torso x2.
- Knock-down: on the wielder's critical hit.
- A shove on a player: no damage, force capped at 0.5, the `HitReaction` flinch.

## E. Walking backwards (read 2026-12-20 for combat-plan.md piece 11; read again 2026-12-21 after Joe's Backstep test)

- `IsoGameCharacter` has a private `isAnimatingBackwards`, with `isAnimatingBackwards()` and `setAnimatingBackwards(boolean)`, and it is registered as an animation variable of that name with a getter and a setter. An animation rule sets it for as long as the rule plays with the event `FlagWhileAlive`, time `Start`, parameter `isAnimatingBackwards`. The game's own use: the player's drag-a-body-backwards walk (`AnimSets/player/draggingBody-HeadEnd-onBack/GrappleBwdDragOnBackWalk.xml`, clip `Bob_WalkBwdDrag_Person`).
- `PathFindBehavior2.update`, where it turns the walker: if `chr.isAiming()` it does not turn them at all; else if `chr.isAnimatingBackwards()` it sets the forward direction from (their place minus the next path point), so they face away from where they are going, and calls `AnimationPlayer.updateForwardDirection`; else `faceLocationF(pathNextX, pathNextY)`.
- `PathFindBehavior2.moveToPoint` (the step mover a zombie body goes through): moves toward the point by the length of the animation's own motion (`getDeferredMovement`, then `moveUnmodded`), then returns early on a local flag, else `faceLocation` and `setForwardDirection` toward the point. Read 2026-12-21: that flag is true only for a remote zombie on a multiplayer client in its network lunge state, so in single player the turn always happens. But `moveToPoint` is called from one place only, `updateWhileRunningPathfind`, which `update` calls while a route request is still being worked out (progress `notrunning` or `notyetfound`) and only if `pathNextIsSet` is left true from the walk before; with no animation motion (standing) it returns before the turn. So it bites only when a new walk order is given to a body that is already walking: for those few frames the body is turned toward its old next step, aiming or not. `pathNextIsSet` is set false only when a walk ends by itself (`Succeeded`).
- (Read 2026-12-21.) `IsoGameCharacter.isAiming()`: for an NPC-component character it reads the AI's control values; else true while `isPerformingHostileAnimation()`; else false while `isIgnoringAimingInput()`; else the plain field set by the public `setIsAiming(boolean)`. Who reads it: `PathFindBehavior2.update` (no turning at all), `isStrafing` and `isPerformingNoAimShortStrafe`, `updateInternal` (only with an aimed firearm in hand: ballistics), `updateMovementMomentum` (only while `isPlayerMoving()`), `calculateWalkSpeed`, `updateAimingDelay`, `autoDrink`, `getShoulderTwistWeight`, `getAimingMode`. `IsoZombie` reads it only on other characters (is the player aiming at me). So on a zombie body with a melee weapon, setting it changes one thing: the path walker stops turning the body. `PathFindBehavior2.isStrafing()` is false for any zombie.
- (Read 2026-12-21.) Facing: `setForwardDirection(x, y)` sets the wanted direction at once; what is seen is the animation player's angle, which turns toward it over time. `getDotWithForwardDirection` and `getLookVector` read the seen angle (the animation player's, when it is ready). `faceLocationF` is `setForwardDirection` toward the point and nothing else. Nothing in `IsoZombie` turns a body in single player outside its states.
- **Joe's Backstep test, 2026-12-21, v0.2.15 (flag only):** the `FlagWhileAlive` flag does come on for a zombie body and both clips play; `Bob_WalkBwdAimBat` at speed 0.8 carried the body 1.17 tiles a second. Three walks: one never turned, one turned right round (flag on in 4 of 5 looks), one side-on (flag on in 5 of 5). Most likely cause, not proven: the flag is set by the rule's own start event, so for the first frames of a walk `update` takes its last branch and faces the body toward its step; the seen angle starts round and has to come back. v0.2.16 sets aiming for the whole backwards walk instead, which takes `update` out of the turning altogether.
- The player's backwards aiming walks (`AnimSets/player/strafe`): `Bob_WalkBwdAim1Hand` (`strafeDefault.xml`), `Bob_WalkBwdAimBat` (`strafe2handed.xml`), `Bob_WalkBwdAim2H_Heavy` (`strafeHeavy.xml`), `Bob_WalkBwdAimSpear` (`strafeSpear.xml`), each with `_DiagL` and `_DiagR`; the knife's file was not read. Slow versions when `SlowingMovement` is set (`Bob_WalkBwdAim1HandSlow`). The node's speed is the variable `StrafeSpeed` times 0.80 a clip. Standing: `Bob_IdleAim1Hand`, `Bob_IdleAimBat`.
- `IsoGameCharacter.calculateWalkSpeed` sets `StrafeSpeed` and `WalkSpeed`. Seen in it: `isAiming()` beside a 0.9, a term from a skill level over 10 capped at 1.5, a cap of 2.5 and a floor of 0.48, and `StrafeSpeed` given 0.8 in one branch. The whole sum was not worked through: read it properly before the fighting walk's pace is tuned.
- A player's aiming walk uses `DeltaX` and `DeltaY` to blend eight directions. A body on a path only goes "forward" along the path, so we would use the straight-back clip and let the path walker turn the body.

## F. People against people (read in the 42.23 jar 2026-12-22, for stage 9; nothing of it run in game yet)

### F1. A body hits the player
- **The call:** `player:Hit(weapon, body, damage, false, modDelta)`, the same 5-argument call a player's own swing ends in. `IsoPlayer` overrides only `hitConsequences`.
- **What the damage number does on a player: nothing to their health.** `IsoPlayer.hitConsequences` never reads it. Everything comes from the wound roll, `BodyDamage.DamageFromWeapon(weapon, -1)` (section D). The number only feeds the two events and the return value.
- Order inside `Hit`: events `OnWeaponHitCharacter` and `OnPlayerGetDamage`; the target's `avoidDamage` (returns 0) and `noDamage` (push only) flags; a world sound of 5 from the wielder; `setAttackedBy(wielder)`; then the consequences.
- Consequences with a zombie body as wielder: `setKnockedDown(wielder.isCriticalHit())`; the wound roll; then, if not knocked down, `setHitReaction("HitReaction")`.
- **The flinch is harsher than in PvP.** A player wielder gives an upper-body overlay you can still move in; any other wielder gives the full `hitreaction` state: movement off, the timed action stopped, aiming off, for a clip of about 1.5 s (1.7 s from behind; set `player:setHitFromBehind(...)` first, the game does not on this path).
- Knock-down: about 3 s without control (a fall of 0.9 to 1.3 s, then a get-up of 2.1 to 2.3 s). No damage from the fall itself.
- **No PVP, safehouse, ghost or sandbox setting is read on this path** in single player. God mode: the player is wounded, then healed on the next update.
- Nothing the path reads off the wielder is missing on a zombie body, with one exception below. `setZombiesDontAttack` is not read here.
- **Would break:** (1) `ignoreDamage = true`, or `player:setNoDamage(true)` armed beforehand: the shove branch gives the wielder Strength XP with no null check, and a zombie has no XP: an exception. (2) The body's `ZombieHitReaction` set to `"Bite"`: the player plays the bite clips, whose events stagger or kill whoever is in `attackedBy`. (3) Anything added to the hook `WeaponHitCharacter`: every hit in the game then returns 0.
- Other entries: `player:hitConsequences(weapon, body, false, 0, false)` (the same without events, sound and `attackedBy`); `player:getBodyDamage():DamageFromWeapon(weapon, -1)` (the wound alone, what two other mods use).

**Proven in game, Dec 22 (v0.2.48):** `player:Hit(weapon, body, damage, false, 1)` from a zombie body works: wound, flinch ("HitReaction"), and a knock-down on the body's critical hit.

**The wound roll by weapon** (`BodyDamage.DamageFromWeapon`): blunt or small blunt: a cut 1 in 4, else a scratch (no bruise exists). Anything else not an aimed firearm: a deep wound 1 in 6, else a cut 1 in 3, else a scratch. Clothing defence on the part can stop it. Damage = a roll between the weapon's min and max x 15 (more on head and neck). `BodyPart.setCut(false)` and `setScratched(false, x)` clear the flag and stop the part's bleeding, nothing else. `applyDamageFromWeapon(part, damage, type, pain)` with a type outside 1 to 6 gives damage and pain with no wound (not used yet).

**The flinch needs `hitpvp` false (v0.2.50).** Every standing state's way into "hitreaction" asks `hashitreaction` true and `hitpvp` false (`actiongroups/player/*/to_hitreaction.xml`). A variable that was never set resolves to nothing, and `CharacterVariableCondition.passes` returns false when either side is nothing: so "is false" fails on an unset switch. `BodyDamage` sets `hitpvp` false on a zombie's attack; `IsoPlayer.hitConsequences` sets it true for a player wielder and leaves it alone for any other. A hit reaction that starts no state is wiped at the end of that frame (`IsoPlayer.postupdateInternal`). So set `player:setVariable("hitpvp", false)` before the hit. To see what a player is doing: `getCurrentActionContextStateName()`.

**Weapon sounds** are made by the attacker's side only: `IsoLivingCharacter` plays `weapon.getSwingSound()` from the attacker's emitter at the start of a swing; `CombatManager.playHitSound` stops it by name and plays `weapon.getZombieHitSound()` (the script's HitSound, the same for a hit on a person) with `playSoundImpl(name, null)`. `IsoZombie.Hit` and `IsoPlayer.Hit` play neither. The player's side plays a sound only when armour stops the blow.

### F2. Making the player flinch, stagger or fall without a wound (a shove from a person)
- Flinch: `player:setHitReaction("HitReaction")`. Fall: `player:setKnockedDown(true)`.
- Stagger: `setBumpType("stagger")`, variables `BumpDone` false, `BumpFall` false, `BumpFallType` `"pushedFront"` or `"pushedBehind"` (the game's own recipe): a clip of 1.5 to 1.7 s, movement back at three quarters of it.
- `BumpFall` true is NOT harmless: at its end the game may knock the helmet off, drop what is in the hands and scratch a random part.

### F3. The player hits a body
- `OnHitZombie` fires first, then inside the same call `OnWeaponHitCharacter`, both before any health loss, stagger, target change or death.
- **Lua can stop the game's part from inside `OnWeaponHitCharacter`:** `target:setAvoidDamage(true)` makes that same hit return 0 a few instructions later (no health loss, stagger, reaction, target, knock-down or crawler roll) and clears itself. `target:setNoDamage(true)` turns it into a push only.
- If not stopped, on a body that takes no damage the game still: plays its hit reaction, makes the player the body's target, knocks it down on the player's critical hit, and **rolls 1 in 30 for the body to become a crawler** (1 in 15 on a stomp, 1 in 7 on a leg). That roll has no check for bodies that take no damage.
- A shove is the same event with bare hands. A stomp is a real hit.
- **Before the event (v0.2.52):** the player's swing calls `CombatManager.getHitDamage`, which calls `processHit`: it resolves a zombie hit reaction and does `target.setHitReaction(value)`, or `setStaggerBack(true)` and an empty reaction when it resolves none. This is before `Hit`, so before `OnWeaponHitCharacter`, and `avoidDamage` does not undo it. Clear both inside the event (`setHitReaction("")`, `setStaggerBack(false)`).
- **Correction (v0.2.55):** for a melee hit `processHit` is called from `IsoZombie.hitConsequences` (after `reportEvent("wasHit")`), which is inside the part `avoidDamage` stops; only firearms reach it early through `getHitDamage`. So stopping the hit also removes the zombie's stagger and knock-back, and they must be started by us: `getHitDir():set(x, y)` (away from the attacker), `setHitForce(0..1)`, `setPlayerAttackPosition("FRONT" | "BEHIND")`, `setHitReaction("")`, `setStaggerBack(true)`. The game's force for a hit is damage x the range share x the wielder's `getShovingMod()`, 1 at most (`IsoGameCharacter.processHitDamage`). Weapons carry `PushBackMod` (0.01 to 1) and `KnockBackOnNoDeath`.
- **How far a stagger goes (v0.2.57):** `StaggerBackState` moves the body by the animation's own movement for as long as the state lasts: `setStateEventDelayTimer(units)`, 30 units a second; the game's own length is 35 x hitForce x the stagger-time modifier, kept between 20 and 30. The hit force does nothing else there. The human clip (Bob_StaggerBack_3m) is 58 units and about three tiles.
- Still done even when stopped: the hit sound, the vanilla wound texture and clothing holes for slashing weapons, the knife jaw-stab flags.

### F4. Other attackers the game already has
- Animals call `player.hitConsequences(null, animal, false, damage, false)` at their attack's clip event, after skipping invisible and ghost players: the game's own example of something that is neither player nor zombie hitting a player.
- Firearms end in the same `Hit` call; on a player the wound roll takes the bullet branch. Hit chance and ballistics would be ours.

### F5. Not confirmed
- F1 is proven in game (Dec 22). F3's stop is built (v0.2.51) and waits for the Struck test. The rest of F in game.
- A PvP-style light flinch from Lua (the states exist; the timing was not traced).
- What a jaw-stab's flags do to a body that takes no damage.
- The player's death flow when `attackedBy` is a body, and the game's "dragged down" death picking any standing zombie nearby as the eater (it could pick a body).

## G. Guns (read from the jar and vanilla Lua, 2026-12-23, game 42.23; "read" unless marked)

Dumps: scratch `jpg/` (SwipeStatePlayer, BallisticsController, CombatConfigKey, WorldSoundManager and others; `exposed.lst` = every class Lua can reach).

### G0. What Lua can and cannot reach
- NOT exposed to Lua: `CombatManager`, `BallisticsController`, `BallisticsTarget`, `HitInfo`, `EffectsManager`, `IsoBulletTracerEffects`. So the game's hit chance, damage and bullet physics cannot be called. Their constants can be read with `getCombatConfig():get(CombatConfigKey.X)`.
- Exposed: `HandWeapon`, `LosUtil`, `WorldSoundManager`, `IsoLightSource`, `IsoCell`, `IsoWindow`, `AmmoType`.
- Ballistics is not needed for a hit: `Hit` and `hitConsequences` never touch it. Lua can roll and call `target:Hit(...)`.

### G1. The hit roll (`CombatManager.calculateHitChanceData`, one roll per target: `Rand.Next(100) <= chance`)
- chance = min(weapon HitChance, 95) + AimingPerkHitChanceModifier x Aiming level + bonus - penalties; Marksman +20; kept between 5 and 100.
- bonus = the larger of (sightless distance term - sightless aim-delay term) and (sighted distance term - sighted aim-delay term). PB = 3.5 tiles (point blank), D = aiming delay left (0 or more).
  - sightless distance: beyond PB: -(d-PB) x (15 + 0.7 x (d-PB)); inside PB: (PB-d)/PB x 40 (x2 if the target is prone).
  - sightless delay: inside PB: D x d/PB; beyond: D x (1 + d - PB x 0.1) as the bytecode has it.
  - sighted distance (min/max = the weapon's sight range for this shooter): under min and beyond PB: -(min-d) x (4 + 0.3 x (min-d)); beyond max: -(d-max) x (4 + 0.3 x (d-max)); inside: 15 x exp(-(d-mid)^2 / (2 x (max-min)/7)^2).
  - sighted delay: inside the sight range: D x (1 - 0.25 x (1 - |d-mid|/half)); beyond max: D x (1 + 0.1 x (d-max)); then x d/PB inside PB.
- Sight range: min = script MinSightRange x (1 - Aiming/30); max = MaxSightRange x (1 + Aiming/30) (x1.2 Eagle Eyed). Max range = MaxRange + AimingPerkRangeModifier x Aiming/2.
- Penalties (summed): moving: beenMovingFor (0 to 70) x (1 - (Aiming+Nimble)/40) x (d/10 under 10 tiles, else 1 + 0.07 x (d-10)); arm pain: the pain of hands to upper arms x 0.1; moodles: (Panic x (4 + 0.5d) + Stress x (4 + 0.5d) + Tired x 2.5 + Endurance x 2.5 + Drunk x (4 + 0.5d)) x the sandbox moodle multiplier; weather, outdoors only: wind x (6 - 0.2 x Aiming) x d + rain x d x 0.5, + fog x 10 x d, x min(d/3.5, 1); darkness, anywhere: if the TARGET's square light is under 0.75: + 50 x (1 - light/0.75) - the weapon's low-light bonus.
- Inside PB: penalties x (d/3.5)/5, and chance / ((d/3.5) x 1.1).
- The target's movement counts only when the target is a player: sprinting -25, running -15, moving -5. A zombie target never costs anything for moving.
- Aiming delay: starts at the weapon's AimingTime (x0.8 Dextrous, x1.2 All Thumbs); while aiming it falls 0.625 x the game-time multiplier x (1 + 0.05 x Aiming) each update; after each shot + RecoilDelay x 0.25 + AimingTime x 0.05, never over AimingTime.
- Who can be a target: shootable, alive, in range, within 3.3 floors... and `LosUtil.lineClear` neither "Blocked" nor "ClearThroughClosedDoor". Open doors and windows pass.
- Shotguns (RangeFalloff, ProjectileCount 9, MaxHitCount 9, HitChance 65 to 70): each pellet that strikes is its own roll and its own damage roll; range share 2.0 where other guns have 1.0. Pistols and rifles: HitChance 50, MaxHitCount 1. Piercing rifles: later targets within 1 degree of the first, at a fifth of the damage.

### G2. Damage to a zombie
- A roll between MinDamage and MaxDamage. For a firearm none of the melee scaling applies (strength, tiredness, panic, the 0.15 reduction).
- Where it lands: head x3; arm or leg x0.05; then less the clothing's bullet defence. `IsoZombie.Hit` picks its own part: 1 in 7 the head, 1 in 3 on a critical hit.
- Inside `Hit`: x1.5 for a non-player target (x0.4 for a player); x (0.3 + 0.1 x the wielder's weapon level); x max(2, the weapon's critical multiplier) if the wielder's critical flag is set. **A body has no perk levels, so the game takes x0.3: the same thing we already put right for melee.**
- Critical chance (player-only method): CriticalChance + AimingPerkCritModifier x Aiming + the same distance and aim bonus as the hit roll - the same penalties; between 10 and 90. Nothing sets it for a body unless Lua does.
- The Aiming skill touches hit chance, critical chance, ranges, recoil and aim recovery. Not the damage roll.

### G3. What stops a bullet
- The game's own test is `LosUtil.lineClear(cell, x0,y0,z0, x1,y1,z1, false)` between the two squares. We already read its answer with `tostring`.
- A closed, intact window on the line is smashed (`IsoWindow:smashWindow()`), and the shot carries on. A barricade that cannot be bypassed takes the hit (`IsoBarricade:WeaponHit(chr, weapon)`) and the shot stops.
- Other people in the way are only known to the bullet physics, which we cannot reach.

### G4. Ammo, reloading, jams, wear
- On the item, callable from Lua: `getCurrentAmmoCount` / `setCurrentAmmoCount`, `getMaxAmmo`, `getAmmoType():getItemKey()`, `getMagazineType`, `isContainsClip` / `setContainsClip`, `haveChamber`, `isRoundChambered` / `setRoundChambered`, `isSpentRoundChambered` / `setSpentRoundChambered`, `getAmmoPerShoot`, `isRackAfterShoot`, `isJammed` / `setJammed`, `getJamGunChance`, `getWeaponReloadType`, `isInsertAllBulletsReload`, `getClipSize`, `getAimingTime`, `getRecoilDelay`, and every sound getter. `checkJam` and `checkUnJam` want an IsoPlayer.
- Can it fire: not jammed, and a round chambered (guns with a chamber) or ammo above 0 (revolvers, double barrels).
- Per shot: the chambered round is spent; unless the gun needs racking after each shot, the next round chambers and ammo falls by AmmoPerShoot, the shell-fall sound plays, and the jam check runs. Pump, bolt and lever guns must be racked before the next shot.
- Racking: clears a jam (if the unjam check passes), puts a live chambered round back in the pocket, chambers the next.
- Reloading. Magazine guns: eject the magazine, insert the best one carried; an empty magazine is filled round by round first. Others: one round per loop of the load move (all at once for double barrels), then rack if the chamber is empty.
- Times, each divided by ReloadSpeed: insert magazine 1500 ms; eject 1200; one loose round: shotgun 833, revolver 950, bolt rifle without magazine 590, double barrel 2500, others 1000; rack 600 (shotgun) or 1200; filling a magazine 500 ms a round. ReloadSpeed = 0.8 + 0.10 x Reloading - 0.05 x Panic level; racking 0.8 + 0.04 x Reloading.
- Jam on a shot: chance = (JamGunChance x the sandbox jam multiplier + 0.5 if clumsy + (conditionMax - condition)/k) / 100, k = 8 x condition/conditionMax; clumsy = (Aiming under 3 and Strength under 5) or (Aiming under 5 and Strength under 3), never for revolvers. JamGunChance is 1 or 2; 0 for revolvers and double barrels.
- Unjam on racking: d = max(1, 8 - 0.5 x Aiming + 3 x (Panic + Stress + Drunk levels)); chance = 1 - (d + (conditionMax - condition)/k)/100.
- Wear: every real shot, 1 in ConditionLowerChance (200) the condition falls by 1 of 10.

### G5. Noise
- Made in vanilla Lua, not Java: radius = the weapon's SoundRadius x the sandbox firearm-noise multiplier, x0.5 when the shooter is not outside; volume = SoundVolume. The call: `getWorldSoundManager():addSound(source, x, y, z, radius, volume, true)`.
- A sound whose source is a zombie attracts no zombies (already in session-notes/sound.md): pass nil as the source for a survivor's shot.
- Radius / volume: pistols 70 to 120 / 30 to 75; revolvers 60 to 120; shotguns 200 / 200; hunting rifle 170 / 200; assault rifles 150 to 170 / 30 to 35. No suppressors in vanilla.

### G6. How a shot looks and sounds, from a body
- Shot: `weapon:getSwingSound()` on the body's emitter (the call we already use for melee swings). Dry: `getClickSound()`. Casing: `getShellFallSound()`. Rack: `getRackSound()`. Reload: `getInsertAmmoSound()`, `getEjectAmmoSound()` and their start and stop sounds.
- Flash: the character flash is not reachable. A light is: `IsoLightSource.new(x, y, z, r, g, b, 18, 6)` then `getCell():addLamppost(light)`; the game's own colour is 0.8, 0.8, 0.6 of a brightness that is higher in the dark.
- Tracers: not reachable for certain. Not planned.

### G7. Clips (`AnimSets/player`; the variable `Weapon` is "handgun" or "firearm")
- Aim: `Bob_IdleAimHandgun`, `Bob_IdleAimRifle`. Aimed walk: `Bob_WalkAimHandgun`, `Bob_WalkBwdAimHandgun`, `Bob_WalkAimRifle`, `Bob_WalkBwdAimRifle`.
- Fire: `Bob_AttackHandgun`, `Bob_AttackRifle` (shotguns use the rifle's). The player's rule fires the shot at 0.001 of the clip and marks it done at 0.9.
- Reload: `Bob_Reload_Handgun_Load`, `Bob_Reload_Revolver_Load`, `Bob_Reload_Shotgun_Load`, `Bob_Reload_Rifle_Load`, `Bob_Reload_Lever_Load`, `Bob_Reload_DBShotgun_Load`. Rack: `Bob_Reload_Handgun_Rack`, `Bob_Reload_Revolver_Rack`, `Bob_Reload_Shotgun_Rack`, `Bob_Reload_Bolt_Rack`.

### G8. A bullet on the player, and your bullet on a body
- On the player (`BodyDamage.DamageFromWeapon`, the bullet branch for an aimed firearm): a random part; clothing bullet defence can stop it outright; otherwise a lodged bullet, pain, and damage = a roll between Min and MaxDamage x 15, x4 head and neck, x2 upper torso. The number passed to `Hit` is not what wounds a player. Knock-down on the wielder's critical flag.
- Your bullet on a body, before our hit event: the game has already chosen a shot reaction ("ShotBelly", "ShotChestL" ...) or a stagger and put it on the body, set the physics-reaction flag, added blood, maybe knocked a hat off and broken a window. v0.2.52 already takes the reaction and stagger off. Not yet taken off: the physics-reaction flag (`setUsePhysicHitReaction`).
- The body must be `isShootable()` for your gun to pick it at all.

### G9. Trip hazards
- Passing a body where the game wants an IsoPlayer (`checkJam`, `checkUnJam`, `syncHandWeaponFields`): expect an error. The sums are rewritten in Lua instead.
- Weapon getters that take a character (`getMaxRange(chr)`, `getRecoilDelay(chr)`, sight ranges) read perks and traits off it: use the no-argument forms and add the skill terms ourselves.
- Setting a body's use-weapon to a firearm together with the game's own aiming flag may start the game's bullet physics for it every update: not confirmed either way. We already set that flag for the melee stance.
- No XP, kill counts or shot statistics come from a Lua roll and a hit.

## Not yet proven (settle each when its stage is built)
1. Clip lengths in seconds. Only the event points (percent of the clip) are confirmed.
2. What a zombie does once its target is one of our bodies with `setZombiesDontAttack(true)`: does it stand and lunge quietly? One in-game test (the first build of stage 1).
3. Whether a held weapon model shows on a zombie body and survives a model reset. (v0.2.10 sets it; in Joe's Weapon test the game reported the hand item and the two-handed swing played and landed on its own hit event; whether the model is seen is his to say. Found while building it: `setPrimaryHandItem` fires `OnEquipPrimary` with the body, and the game's `Fishing.Handler.onEquipPrimary` calls `player:isLocal()`, which a zombie body lacks. That listener is wrapped in `HN_Fight.lua`.)
4. Whether the body's `Stats` endurance and `CharacterTraits` can be set from Lua so the hit reads a survivor's real numbers, or whether we correct the number we pass instead.
5. The names and defaults of the `RearVulnerability`, `Strength`, `Toughness`, `Transmission`, `Mortality` and `Reanimate` values (read the sandbox translation files).
6. The +30 critical bonuses in `CombatManager.isCriticalHit` (from behind on a zombie with no target; a spear from over 1.25 tiles) read as applying only to an empty hand or a fake spear. That looks backwards; the game's combat debug log prints the chance and would settle it.
7. Whether a swing that hits nothing makes any world noise.
8. Whether zombies hurt a living player lying on the floor (`ZombieEatBodyState` was not read).
9. (Read for stage 5, v0.2.8.) How a dead body rises: `IsoDeadBody.reanimateLater()` sets `reanimateTime` = world age + `getReanimateDelay()` (Reanimate 1: 0; 2: 0 to 30 s; 3: 0 to 1 min; 4: 0 to 12 h; 5: 48 to 72 h; 6: 168 to 336 h); `reanimateNow()` sets it to now. `IsoDeadBody.update` calls `reanimate()` once the world age passes it: a new `IsoZombie` with the corpse's visual, worn items, attached items, container and mod data. The corpse copies the dead character's mod data and outfit id. `OnDeadBodySpawn(corpse)` fires from the corpse's constructor, not on a server. Who rises (`IsoGameCharacter.shouldBecomeZombieAfterDeath`): Transmission 1 or 2: infected and not a fake infection; 3: always; 4: never. Proven in Joe's Turn test (2026-12-20, v0.2.11): a zombie body's corpse keeps the human skin name we set, and the risen zombie keeps the outfit id.
10. (v0.2.13) Whether `corpse:getHumanVisual():getHairModel()` on a zombie body's corpse gives the hair model we set on the body. `HumanVisual.getHairModel()` exists (javap); the corpse's visual did keep the skin name. Used only to tip the choice between two deaths, and read through its own guard. Also read and not used: the corpse's constructor copies the dead character's mod data (`LuaManager.copyTable`) before `OnDeadBodySpawn` fires, and keeps the outfit id in a private field with no getter.
11. (v0.2.15; answered in part by Joe's Backstep test, 2026-12-21: section E.) The flag does come on for a zombie body, and the bat clip carries it 1.17 tiles a second; the flag alone did not hold the facing (two walks in three turned). **Proven in Joe's Backstep test, 2026-12-21, v0.2.17:** a zombie body set aiming (`setIsAiming(true)`) keeps its facing along a whole path (three walks, every look read exactly as at the start) and nothing in the game switches aiming back off (it read true in every look). `Bob_WalkBwdAimBat` carried the body 1.13 tiles a second. Never settled: what exactly set the turn off in v0.2.15 (it no longer matters). Not measured: `Bob_WalkBwdAim1Hand`'s pace.
12. (v0.2.17. **Answered by Joe's Stomp test, 2026-12-21:** the hit works on a floored zombie from a body, and the health lost matched our sum, 0.867 for 0.867, hit count included; the stomp move plays and its 33% event came at 326 ms; `knockDown(false)` floors a zombie made a moment ago; the shoes were read from the looks, "Sneakers", stomp power 1.8; she stamped from within a tile of its place and it looked right enough to kill it in three. Still open: whether a floored zombie keeps its target by itself.) The questions were: whether `IsoZombie.Hit` from a zombie-body wielder works on a zombie that is on the floor (it does for one on its feet: the Hit and Weapon tests). Whether `Bob_AttackFloorStamp` plays on a zombie body and its 33% event comes. Whether a floored zombie's `getX/getY` is near the middle of where it lies (the stomp starts within 1.0 tile of it). Whether `knockDown(false)` on a zombie made a moment ago puts it on the floor, and how long before `isOnFloor()` reads true. Whether a floored zombie keeps its target, so "after them" still holds (the test also notes it as theirs, so this does not decide the test). Whether `ItemVisual.getItemType()` gives a type `instanceItem` can make (the test prints the shoes it found).
13. Not read: `BodyPart.AddDamage` to overall health, `Thermoregulator.getCombatModifier`, `getArmsInjurySpeedModifier`, `helmetFall`, the multiplayer hit classes.
