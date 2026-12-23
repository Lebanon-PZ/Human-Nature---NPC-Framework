-- Human Nature: pressure (combat-plan.md piece 11: the number v0.2.14, making the
-- choice v0.2.26).
--
-- Joe (2026-12-20): "i want npc's to have a sort of pressure system when fighting. as
-- they are fighting, pressure rises depending on the situation. more zombies after
-- them, more pressure. they kill zombies, relieves some pressure. negative moodles
-- adds pressure." And (2026-12-21): "NPCs should have unique pressure signatures.
-- Either having more or less, and/or losing or gaining at different rates."
--
-- One number per survivor, 0 to 100: how badly this fight is going for them right now.
-- It is ours, not the game's (a player has no such number, they decide for
-- themselves), so every number in this file is a starting guess, and each sits in one
-- function a trait can change later.
--
-- IT MAKES THE CHOICE (v0.2.26, stage P3). For someone armed, Pressure.judge answers
-- "do they stand their ground" in place of the count rule of v0.2.12 (which is still
-- there, and used if this ever fails):
--  * Before it starts they weigh it (v0.2.28, Joe: "there shouldn't be a max limit. it
--    should be a balance of how much do i need to fight them to be safe and get my
--    needs met"). There is no highest number of zombies.
--      What it could cost: every zombie after them within 8 tiles, what is around them
--      and how hurt they are, less what they can carry.
--      What they need from it (Pressure.need): their own nerve (Pressure.DARE, x their
--      "takes", less when shaken: a zombie that follows you is only gone when it is
--      dead); and on top of that, few ways out or none; no outrunning them (hurt legs,
--      out of breath, runners); water, food or a bed they are badly in need of, most
--      when the zombies stand between; something they were picking up; people they
--      trust beside them.
--    More need than cost: they stand. Else they leave by the ordinary rules. In the
--    open with nothing at stake most people try about six; dying of thirst with ten
--    between them and the only sink, they go for it.
--  * The more they need it, the further their lines move up: they hold on longer too.
--  * Holding: they stand, whatever the count is by now. Pressure watches from here on.
--  * Making distance: they turn and go, at a walk or a run by how close it is, until
--    the nearest one after them is Pressure.GAP_TO tiles off (v0.2.30: 8; it was 6, and
--    by the time they had turned it was 5); then they turn, weapon up, and face them
--    again. If pressure is still up when one is within Pressure.GAP_IN,
--    they go again.
--  * Broken: they leave by the ordinary rules and do not turn back to fight until they
--    are calm.
--
-- How it moves, once a second for a survivor who knows of a zombie:
--  * The weight on them: each zombie they know of within Pressure.FAR tiles that is
--    after them counts 1 within Pressure.NEAR tiles and a half further off; one that
--    has not noticed them a quarter. (v0.2.36) Each one times what this survivor makes of
--    it (HN_SizeUp: a runner half as much again, one that takes twice the killing too, by
--    what they have seen and learned, never by the game's own label). A crawler
--    half. Their own state weighs too: health under half, bleeding, a fresh bite.
--  * What they can carry: bare hands half a zombie, a weapon in hand one and a half,
--    a little more with skill in it and with a long one.
--  * More weight than they can carry: it rises, Pressure.RISE a second for each zombie
--    over. Otherwise it falls: Pressure.FALL a second, twice that once the nearest one
--    they know of is Pressure.GAP tiles off, and Pressure.CLEAR a second when they
--    know of no live zombie at all.
--  * Rising is made faster by panic, the strongest of these (Joe: "a panicked person
--    gets pressure fast which makes them want to leave the fight"), and by each level
--    of another bad moodle. Brave, Cowardly, nerve and Desensitized count through
--    panic only, or they would count twice. Falling is never changed by these.
--  * Things that happen land at once (Pressure.EVENTS): a bite 30, a kill 15 off.
--    Each is told from the one place it happens (HN.news), so nothing counts twice.
--    The number is kept between 0 and 100 and the band looked at there and then.
--
-- Their own make-up (Joe's "unique pressure signatures"): three hidden numbers rolled
-- once per person and saved with them, most people near the middle:
--  * takes: where their lines sit (x0.7 to x1.3). Someone who takes a lot breaks at
--    91, someone who takes little at 49.
--  * builds: how fast it goes up for them (x0.5 to x1.5), every second and every
--    thing that happens.
--  * sheds: how fast it comes off them (x0.5 to x1.5), the same.
--  So two people with the same traits in the same fight give up at different moments.
--
-- The bands (what stage P3 will act on). The line going up is higher than the line
-- coming back down, so nobody flickers between two (Joe's ask):
--    holding; making distance from 40, back under 30; broken from 70, back under 50
--    and only with nothing after them.
--  Coming down, a band is kept at least Pressure.HOLD_MS; going up is never held
--  back. Someone who broke does not come back to holding until the flee rules also
--  call them calm.
--
-- Shaken (v0.2.27, Joe: "yes, shaken"). A bad fight leaves something behind. When it is
-- over, how far it went past their first line, and whether it broke them, is written on
-- the person (rec.shk: up to Pressure.SHAKE_MAX, and the game minute). Until it has
-- faded, at Pressure.SHAKE_FADE a game hour:
--  * their pressure in a fight never sits under it, so they are nearer their lines from
--    the first second. (Kept a little under the line back to holding, or they could
--    never settle again.)
--  * they take on fewer zombies, sizing a fight up.
--  Someone it builds fast on is shaken more, someone it comes off fast gets over it
--  sooner. A second bad fight adds to the first. A fight that stayed under their first
--  line leaves nothing; nor does any fight on someone Desensitized.
--
-- The number itself is not saved (the make-up and being shaken are): it changes in seconds and is 0 again by the time anyone
-- loads.
--
-- What else is on the scales (v0.2.26, Joe: "brainstorm all the ways pressure can be
-- affected. it can be any combination of things"). Pressure.around adds to the weight
-- whatever is true at once, so two small things together can tip it:
--    zombies on two sides, on three; more than one within arm's reach; one behind
--    them; nothing but wall behind them; lying on the ground; in the dark; an alarm or
--    gunfire just now; a crowd heard and not seen.
-- Pressure.carries: skill, a long weapon, zombies killed in their life; a weapon about
-- to break carries less. Pressure.speed: hurt arms or legs, and being alone in the
-- dark, make it build faster; months survived and people they trust close by, slower.
-- In one go: surprised by one right beside them, hurt from behind, their back suddenly
-- to the wall, a gunshot. The whole list, with what waits for later stages, is in
-- combat-plan.md, piece 11.
--
-- Call rate: Pressure.update rides the "flee.update" job, once a game second per
-- survivor with a body, straight after the look for zombies they already take.
--  * Pressure 0 and no zombie seen or felt in the last 20 s: six compares, no game
--    calls. That is nearly everybody, nearly always.
--  * Otherwise: plain math over the shared zombie scan; for each zombie they know of
--    within 20 tiles 2 game calls (is it dead, is it in the world), and for each within
--    8 tiles 3 or 4 more (is it after them, a crawler, on the floor) and what they make
--    of it (HN_SizeUp.of: two table reads for most). Then
--    which way they face, the light where they stand, their weapon's reach and wear,
--    and their health: 7 game calls at most.
-- Pressure.need: at most every 2 s, only with zombies after them within 8 tiles: up to 40
-- squares read (is it free, is the way there open) and plain math. A way out does not
-- come and go faster than that.
-- Pressure.judge rides the look Fight.stands already takes, once a second for someone
-- armed with zombies after them: a few compares; the weighing above once more only in
-- the seconds before they first stand.
-- Pressure.add runs once per thing that happens (a bite, a kill): a few compares.
-- Once a second is enough: it is a mood, not a motion, and takes seconds to cross a line.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Panic = require "HumanNature/HN_Panic"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Carry = require "HumanNature/HN_Carry"
local Flee = require "HumanNature/HN_Flee"
local Fight = require "HumanNature/HN_Fight"
local Traits = require "HumanNature/HN_Traits"
local Breath = require "HumanNature/HN_Breath"
local SizeUp = require "HumanNature/HN_SizeUp" -- (v0.2.35: what they make of one zombie)
local Grey = require "HumanNature/HN_Grey" -- (v0.2.39: blurred lines)

local Pressure = {}
HN.Pressure = Pressure

Pressure.NEAR = 3          -- a zombie after them this close counts in full
Pressure.FAR = 8           -- ... and out to here, a half
Pressure.KNOWN_R = 20      -- "do they know of any live zombie at all" looks this far
Pressure.W_NEAR = 1
Pressure.W_FAR = 0.5
Pressure.MID = 6.5         -- (v0.2.30) further off than this it counts for only ...
Pressure.W_OFF = 0.25      -- ... this: a gap is a relief, however many are coming
Pressure.W_UNAWARE = 0.25  -- one that has not noticed them
Pressure.CRAWLER = 0.5
Pressure.HURT = 0.5        -- health under half
Pressure.BLEED = 0.25      -- a wound that bleeds
Pressure.BITE = 1          -- a fresh bite (Fight.BITE_FRESH_MIN)
Pressure.HANDS = 0.5       -- what bare hands can carry, in zombies
Pressure.ARMED = 1.5       -- a weapon in hand
Pressure.SKILL = 0.05      -- more for each weapon level
Pressure.LONG_REACH = 1.3  -- a weapon that reaches this far (tiles) keeps them further off
Pressure.LONG = 0.25
-- (v0.2.26) what is around them, in zombies (Pressure.around)
Pressure.FLOORED = 0.25    -- one that is lying on the floor counts this much
Pressure.CLOSE_R = 1.5     -- arm's reach
Pressure.CLOSE = 0.5       -- each one after the first within arm's reach
Pressure.SIDES = { 0, 0.5, 1, 1 } -- after them from this many sides
Pressure.BEHIND = 0.25     -- one of them behind them
Pressure.WALLED = 0.5      -- nowhere to step back to
Pressure.LYING = 1         -- on the ground
Pressure.DARK = 0.25       -- too dark to see well where they stand
Pressure.DARK_LEVEL = 0.25 -- ... the light there (0 to 1) under this
Pressure.LOUD = 0.5        -- an alarm or gunfire in the last ...
Pressure.LOUD_MS = 10000
Pressure.CROWD = 0.25      -- several zombies heard, not seen (many: twice that)
Pressure.WORN = 0.25       -- a weapon about to break carries this much less ...
Pressure.WORN_AT = 0.2     -- ... from this share of its condition down
Pressure.KILLS = 0.01      -- each zombie killed in their life ...
Pressure.KILLS_MAX = 0.25  -- ... up to this
Pressure.LIMB = 0.1        -- faster with hurt arms, and again with hurt legs
Pressure.LIMB_AT = 60      -- a part under this health is hurt
Pressure.NIGHT_ALONE = 1.1 -- faster alone in the dark
Pressure.MONTH = 0.05      -- slower for each month survived ...
Pressure.MONTHS_MAX = 5
Pressure.FRIEND = 0.25     -- slower for each person they trust within ...
Pressure.FRIEND_R = 10
Pressure.FRIEND_MIN = 0.5  -- ... to this at most
Pressure.SPEED_TOP = 5     -- never faster than this, whatever comes together
-- (v0.2.27) shaken after a bad fight
Pressure.SHAKE = 0.35      -- for each point the fight went past their first line
Pressure.SHAKE_BROKE = 6   -- and this if it broke them
Pressure.SHAKE_MIN = 3     -- less than this is nothing
Pressure.SHAKE_MAX = 25
Pressure.SHAKE_FADE = 2    -- a game hour
Pressure.SHAKE_ROOM = 2    -- kept this far under the line back to holding
Pressure.SHAKE_DARE = 0.08 -- zombies fewer they take on, for each point
-- (v0.2.26) the choice (Pressure.judge)
Pressure.DARE = 5          -- their nerve, in zombies: what they need no other reason for (x takes)
-- (v0.2.28) reasons to fight, in zombies (Pressure.need)
Pressure.NEED_MS = 2000    -- weighed again this often
Pressure.WAYS = { [0] = 8, 4, 2 } -- by how many of the 8 ways out are open (3 or more: nothing)
Pressure.WAY_TILES = 5     -- a way out is this many open squares in a row
Pressure.WAY_COS = 0.7     -- a zombie within this of it (about 45 degrees) shuts it
Pressure.STUCK = 2         -- each reason they could not outrun them
Pressure.FUTILE = 2        -- (v0.2.42) the cost of one that will not go down, for each ordinary one's worth it takes beyond the first
Pressure.WANT = { 1, 2, 5, 10 } -- by moodle level of thirst, hunger, tiredness
Pressure.WANT_OFF = 0.5    -- they are after it, but the zombies are not in the way
Pressure.WANT_LATER = 0.25 -- they will need it soon, but are not after it now
Pressure.WANT_THING = 1    -- something they were on their way to pick up
Pressure.WANT_NEAR = 4     -- a zombie this near the place is in the way
Pressure.WITH = 1.5        -- each person they trust close by
Pressure.STAKE = 0.04      -- each point of these moves their lines up this share
Pressure.GAP_TO = 8        -- (v0.2.30) how far they get
Pressure.GAP_IN = 4.5      -- a gap once made is held until one after them is this near
-- (v0.2.32, stage P4) getting their breath back
Pressure.REST_LV = 2       -- this out of breath (the game's High Exertion: a player's blows are down to a fifth) ...
Pressure.REST_TO = 10      -- ... they get this far from the nearest one after them, and stand
Pressure.REST_IN = 3       -- one this near before their breath is back: that rest is over
Pressure.REST_WORTH = 0.5  -- (v0.2.34) a rest cut short was worth it if, making room and all, it gave this share of what standing in peace would have
-- (v0.2.39) the grey either side of each line a choice turns on (HN_Grey): each person's
-- own line sits somewhere inside it, and moves from time to time
Pressure.STAND_GREY = 0.75 -- "is this fight worth it": this many zombies' worth
Pressure.GAP_GREY = 1      -- how far they get before turning: tiles
Pressure.REST_TO_GREY = 1.5 -- how far they get before stopping to rest: tiles
Pressure.REST_GREY = 0.15  -- "was that rest worth it": a share of a quiet rest
Pressure.LINES_GREY = 0.1  -- where their two lines sit: a share of them
Pressure.RISE = 6          -- a second, for each zombie over
Pressure.FALL = 4          -- a second
Pressure.GAP = 6           -- the nearest one they know of this far off: it falls faster
Pressure.GAP_MULT = 2
Pressure.CLEAR = 10        -- a second, when they know of no live zombie
Pressure.PANIC = { [0] = 1, 1.25, 1.5, 2, 3 } -- by Panic moodle level
Pressure.MOOD = 0.1        -- faster for each level of: out of breath, Tired, Heavy Load
Pressure.MOOD_HALF = 0.05  -- ... of: Hungry, Thirsty
Pressure.UP = { 40, 70 }   -- making distance, broken: going up
Pressure.DOWN = { 30, 50 } -- ... and coming back down
Pressure.TOP = 95          -- no line sits higher than this, or nothing could reach it
Pressure.HOLD_MS = 1500    -- coming down, a band is kept at least this long
Pressure.MAX_GAP_S = 15    -- a longer gap between updates counts as this (fast-forward)
Pressure.BANDS = { [0] = "holding", "making distance", "broken" }

-- Things that happen, in one go (HN.news tells them; see the header).
Pressure.EVENTS = { bitten = 30, cut = 20, scratched = 12, beatenOff = 5, weaponBroke = 20, down = 40,
    surprised = 10, behind = 10, cornered = 10, shot = 10, norest = 15,
    kill = -15, floored = -6, bandaged = -5,
    -- (v0.2.87) the gun: the last round gone, a jam, nothing left to load, loaded again
    dry = 8, jammed = 10, noRounds = 15, reloaded = -8 }
Pressure.WORDS = { bitten = "bitten", cut = "cut", scratched = "scratched", beatenOff = "beat a bite off",
    weaponBroke = "their weapon broke", down = "knocked down", kill = "a kill", floored = "put one on the floor",
    bandaged = "a wound bandaged", surprised = "one right beside them, unseen", behind = "hurt from behind",
    cornered = "their back to the wall", shot = "a gunshot", norest = "no time to get their breath back",
    dry = "the gun ran dry", jammed = "the gun jammed", noRounds = "no rounds left for the gun", reloaded = "the gun loaded again" }
-- These count only while they know of a zombie (being tripped up alone is not a fight).
Pressure.FIGHT_ONLY = { down = true, shot = true }

-- Their own make-up: what the three rolls (0 to 100) become.
Pressure.TAKE = { 0.7, 1.3 }
Pressure.BUILD = { 0.5, 1.5 }
Pressure.SHED = { 0.5, 1.5 }

Pressure.quiet = false     -- the self-test's scratch copies tell no one

---------------------------------------------------------------------------
-- Their own make-up
---------------------------------------------------------------------------

-- 0 to 100, most people near 50: the mean of two rolls (wider than the three of
-- personality, so people differ enough to see).
local function rollOne(r)
    return math.floor((r(101) + r(101)) / 2 + 0.5)
end

-- Once per person, ever (the first time anything asks). Saved with them.
function Pressure.make(rec, r)
    local m = rec.pr
    if m ~= nil then return m end
    r = r or ZombRand
    m = { t = rollOne(r), b = rollOne(r), s = rollOne(r) }
    rec.pr = m
    return m
end

local function span(range, v)
    return range[1] + (range[2] - range[1]) * v / 100
end

-- The three hooks for traits: where their lines sit, how fast it builds, how fast it
-- comes off.
function Pressure.takes(rec) return span(Pressure.TAKE, Pressure.make(rec).t) end
function Pressure.builds(rec) return span(Pressure.BUILD, Pressure.make(rec).b) end
function Pressure.sheds(rec) return span(Pressure.SHED, Pressure.make(rec).s) end

-- Their lines: making distance and broken, going up; then coming back down.
function Pressure.lines(takes)
    local up1, up2 = Pressure.UP[1] * takes, Pressure.UP[2] * takes
    if up2 > Pressure.TOP then up2 = Pressure.TOP end
    if up1 > up2 then up1 = up2 end
    return up1, up2, Pressure.DOWN[1] * takes, Pressure.DOWN[2] * takes
end

---------------------------------------------------------------------------
-- The sums (plain math: the self-test runs these on made-up numbers)
---------------------------------------------------------------------------

-- How much faster it builds: panic, then a tenth for each level of the other bad
-- moodles (half for hunger and thirst), then company (stage P5: 1 for now).
function Pressure.speedOf(panicLv, moods, halfMoods, company)
    return (Pressure.PANIC[panicLv] or 1) * (1 + moods * Pressure.MOOD + halfMoods * Pressure.MOOD_HALF) * (company or 1)
end

-- How fast it moves, a second. over = the weight on them less what they can carry;
-- known = zombies they know of within FAR; best2 = squared distance to the nearest
-- live one they know of (nil: none); any = they know of a live zombie at all.
function Pressure.rate(over, known, best2, any, speed, builds, sheds)
    if known > 0 and over > 0 then return Pressure.RISE * over * speed * builds end
    local fall = Pressure.FALL
    if not any then
        fall = Pressure.CLEAR
    elseif best2 == nil or best2 >= Pressure.GAP * Pressure.GAP then
        fall = fall * Pressure.GAP_MULT
    end
    return -fall * sheds
end

-- Which band they are in now. band = the one they were in, heldMs = for how long,
-- after = zombies after them, calm = the flee rules call them calm, broke = they
-- broke in this fight.
function Pressure.bandFor(p, band, takes, heldMs, after, calm, broke)
    local up1, up2, down1, down2 = Pressure.lines(takes)
    if p >= up2 then return 2 end
    if band == 0 then
        if p >= up1 then return 1 end
        return 0
    end
    if heldMs < Pressure.HOLD_MS then return band end
    if band == 2 then
        if p < down2 and after == 0 then return 1 end
        return 2
    end
    if p < down1 and (not broke or calm) then return 0 end
    return 1
end

-- Seconds for pressure to go from 0 to a line at this rate (nil: it never does).
function Pressure.timeTo(line, rate)
    if rate <= 0 then return nil end
    return line / rate
end

---------------------------------------------------------------------------
-- Reading the survivor and the world
---------------------------------------------------------------------------

-- How much one zombie counts for what it is, and how fast they hold it to be (a level,
-- HN_SizeUp). The hook for traits. (v0.2.36) One on its feet counts what this survivor
-- makes of it: nobody reads the game's own "sprinter" label any more.
function Pressure.kind(zom, rec, st, now)
    if zom:isCrawling() then return Pressure.CRAWLER, 0 end
    if zom:isOnFloor() then return Pressure.FLOORED, 0 end
    local w, f, t = SizeUp.of(rec, st, zom, now)
    return w, f, t
end

-- The zombies on them. Returns the weight, how many they know of within FAR, how many
-- of those are after them, the squared distance to the nearest live one they know of
-- (nil: none within KNOWN_R), and whether they know of any live one at all.
-- (v0.2.26) What else the same look shows is left in Pressure.seen: full = those after
-- them within FAR, all counted as if close; close = within arm's reach; sides; behind.
-- (v0.2.28) fast = one of them is a runner; n, x, y = where those after them stand.
-- (v0.2.38) fastMax = the fast level of the fastest one after them (0: none, or all slow);
-- fast = no pace they can keep up gets them away from that one.
-- (v0.2.42) toughMax = what the toughest one on its feet after them takes, as they hold
-- it (1: an ordinary one).
Pressure.seen = { full = 0, close = 0, sides = 0, behind = false, fast = false, fastMax = 0, toughMax = 1, n = 0, x = {}, y = {} }
function Pressure.weigh(body, rec, st, now)
    local seen = Pressure.seen
    seen.full, seen.close, seen.sides, seen.behind, seen.fast, seen.n = 0, 0, 0, false, false, 0
    seen.fastMax, seen.toughMax = 0, 1
    local n, zx, zy, zz, zo = Flee.zombies()
    if n == nil or n == 0 then return 0, 0, 0, nil, false end
    local close2, fx, fy = Pressure.CLOSE_R * Pressure.CLOSE_R, nil, nil
    local mid2, front, back = Pressure.MID * Pressure.MID, false, false
    local qe, qw, qs, qn = 0, 0, 0, 0
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local near2, far2, all2 = Pressure.NEAR * Pressure.NEAR, Pressure.FAR * Pressure.FAR, Pressure.KNOWN_R * Pressure.KNOWN_R
    local w, known, after, best, any = 0, 0, 0, nil, false
    for i = 1, n do
        if zz[i] == z then
            local d2 = HN.dist2(x, y, zx[i], zy[i])
            if d2 <= all2 and Flee.knows(st, now, zx[i], zy[i], d2, Flee.MEMORY_MS) then
                local zom = zo[i]
                if not zom:isDead() and zom:getCurrentSquare() ~= nil then
                    any = true
                    if best == nil or d2 < best then best = d2 end
                    if d2 <= far2 then
                        known = known + 1
                        local one, mine = Pressure.W_UNAWARE, false
                        if Fight.after(zom, body, rec.id) then
                            after = after + 1
                            one = Pressure.W_FAR
                            if d2 <= near2 then one = Pressure.W_NEAR elseif d2 > mid2 then one = Pressure.W_OFF end
                            mine = true
                        end
                        local kind, fast, tough = Pressure.kind(zom, rec, st, now)
                        w = w + one * kind
                        if mine and kind ~= Pressure.FLOORED then
                            seen.full = seen.full + kind
                            if fast > seen.fastMax then seen.fastMax = fast end
                            if tough ~= nil and tough > seen.toughMax then seen.toughMax = tough end
                            seen.n = seen.n + 1
                            seen.x[seen.n], seen.y[seen.n] = zx[i], zy[i]
                            if d2 <= close2 then seen.close = seen.close + 1 end
                            local dx, dy = zx[i] - x, zy[i] - y
                            if dx * dx >= dy * dy then
                                if dx > 0 then qe = 1 else qw = 1 end
                            elseif dy > 0 then qs = 1 else qn = 1 end
                            if fx == nil then
                                fx, fy = body:getDotWithForwardDirection(x + 1, y), body:getDotWithForwardDirection(x, y + 1)
                            end
                            if dx * fx + dy * fy < 0 then back = true else front = true end
                        end
                    end
                end
            end
        end
    end
    seen.sides = qe + qw + qs + qn
    -- (v0.2.30) behind them while others are in front: between two lots. All of them behind
    -- is only somebody walking away, and it used to weigh on them for that.
    seen.behind = back and front
    -- (v0.2.38) "they are faster": getting away from the fastest one takes a pace they
    -- cannot keep up. A run is the most anyone keeps up for long; out of breath, less.
    -- (v0.2.36 asked only "is one of them as fast as a person runs".)
    if seen.fastMax > 0 then
        local keep = Breath.maxPace(st)
        if keep > 1 then keep = 1 end
        seen.fast = SizeUp.paceFor(seen.fastMax, SizeUp.margin(rec, st, now)) > keep
    end
    return w, known, after, best, any
end

-- (v0.2.26) Is it too dark to see well where they stand? 2 game calls.
function Pressure.dark(body)
    local sq = body:getCurrentSquare()
    return sq ~= nil and sq:getLightLevel(0) < Pressure.DARK_LEVEL
end

-- (v0.2.26) What is around them adds to the weight, whatever is true at once (see the
-- header). After Pressure.weigh, whose look it reads. The names go in st.prWhy, for the
-- console. The hook for traits.
function Pressure.around(body, rec, st, now)
    local seen, w = Pressure.seen, 0
    local why = st.prWhy
    if why == nil then why = {} st.prWhy = why end
    for i = #why, 1, -1 do why[i] = nil end
    local function on(amount, word)
        w = w + amount
        why[#why + 1] = word
    end
    if seen.sides >= 2 then on(Pressure.SIDES[seen.sides], "from " .. seen.sides .. " sides") end
    if seen.close >= 2 then on(Pressure.CLOSE * (seen.close - 1), seen.close .. " within reach") end
    if seen.behind then on(Pressure.BEHIND, "one behind them") end
    if st.walled then on(Pressure.WALLED, "back to the wall") end
    if st.down ~= nil then on(Pressure.LYING, "on the ground") end
    st.prDark = Pressure.dark(body)
    if st.prDark then on(Pressure.DARK, "in the dark") end
    if st.loudAt ~= nil and now - st.loudAt < Pressure.LOUD_MS then on(Pressure.LOUD, "a loud noise close by")
    -- (v0.2.87) their own shots are not "heard" (HN_Sound), but they know what a shot
    -- brings: the same weight, once, not on top of another loud noise
    elseif st.shotAt ~= nil and now - st.shotAt < Pressure.LOUD_MS then on(Pressure.LOUD, "their own gunfire") end
    if (st.hCrowd or 0) > 0 and st.hAt ~= nil and now - st.hAt < Pressure.LOUD_MS then on(Pressure.CROWD * st.hCrowd, "a crowd they can hear") end
    return w
end

-- What their own state adds to the weight. The hook for traits.
function Pressure.hurt(rec)
    local w = 0
    if Health.overall(rec) < 50 then w = w + Pressure.HURT end
    local hp = rec.hp
    if hp ~= nil then
        for i = 1, Health.N do
            local p = hp[i]
            if p ~= nil and p.bl ~= nil and p.ba == nil then
                w = w + Pressure.BLEED
                break
            end
        end
        if Fight.freshBite(rec) then w = w + Pressure.BITE end
    end
    return w
end

-- What they can carry, in zombies. The hook for traits.
Pressure.carryHook = nil -- (v0.2.71) fn(rec, body, h) -> what a gun in hand carries, or nil for the sum below (HN_Gun)
function Pressure.carries(rec, body)
    local h = Fight.weapon(rec.id, body)
    if h == nil then return Pressure.HANDS end
    if h.gun and Pressure.carryHook ~= nil then
        local c = HN.tryOnce("pressure.carryHook", Pressure.carryHook, rec, body, h)
        if c ~= nil then return c end
    end
    local c = Pressure.ARMED + Fight.weaponLevel(rec) * Pressure.SKILL
    if Fight.reach(rec, h) >= Pressure.LONG_REACH then c = c + Pressure.LONG end
    -- (v0.2.26) the ones they have killed before; and a weapon that won't last
    c = c + math.min((rec.kills or 0) * Pressure.KILLS, Pressure.KILLS_MAX)
    if h.item:getCondition() <= h.item:getConditionMax() * Pressure.WORN_AT then c = c - Pressure.WORN end
    return c
end

---------------------------------------------------------------------------
-- Shaken (v0.2.27, see the header)
---------------------------------------------------------------------------

-- How shaken they are now: 0 (not) to SHAKE_MAX. 1 game call, only for someone who is.
function Pressure.shaken(rec)
    local s = rec.shk
    if s == nil then return 0 end
    local v = s.v - (Flee.worldMinutes() - s.at) / 60 * Pressure.SHAKE_FADE * Pressure.sheds(rec)
    if v < 1 then
        rec.shk = nil
        return 0
    end
    return math.min(v, Pressure.SHAKE_MAX)
end

-- What a fight that went as high as peak leaves. The hook for traits.
function Pressure.shakeFrom(rec, peak, broke)
    if Traits.has(rec, "base:desensitized") then return 0 end
    local past = peak - (Pressure.lines(Pressure.takes(rec)))
    if past <= 0 then return 0 end
    return (past * Pressure.SHAKE + (broke and Pressure.SHAKE_BROKE or 0)) * Pressure.builds(rec)
end

-- The fight is over (pressure back at nothing): once per fight.
local function settle(rec, st)
    local left = Pressure.shakeFrom(rec, st.prPeak, st.prPeakBroke)
    st.prPeak, st.prPeakBroke = nil, nil
    if left < Pressure.SHAKE_MIN then return end
    local v = math.min(Pressure.shaken(rec) + left, Pressure.SHAKE_MAX)
    rec.shk = { v = HN.round(v * 10) / 10, at = Flee.worldMinutes() }
    if not Pressure.quiet then HN.log(Store.fullName(rec) .. " is " .. Pressure.shakenText(rec)) end
end

-- "shaken by the last fight (18 of 25, about 9 game hours)", or nil.
function Pressure.shakenText(rec)
    local v = Pressure.shaken(rec)
    if v <= 0 then return nil end
    return "shaken by a bad fight (" .. HN.round(v) .. " of " .. Pressure.SHAKE_MAX .. ", gone in about " ..
        HN.round(v / (Pressure.SHAKE_FADE * Pressure.sheds(rec))) .. " game hours)"
end

-- Under what their pressure does not fall while a zombie is near.
function Pressure.floor(rec)
    local v = Pressure.shaken(rec)
    if v <= 0 then return 0 end
    local _, _, down = Pressure.lines(Pressure.takes(rec))
    return math.max(0, math.min(v, down - Pressure.SHAKE_ROOM))
end

---------------------------------------------------------------------------
-- How much they need this fight (v0.2.28, see the header)
---------------------------------------------------------------------------

-- How many of the 8 ways out are open: Pressure.WAY_TILES free squares in a row (a fence
-- they can climb is open), and none of the zombies after them that way. Indoors there is
-- always at least one, the way they came in. After Pressure.weigh.
function Pressure.ways(body)
    local here = body:getCurrentSquare()
    if here == nil then return 8 end
    local x, y, z = body:getX(), body:getY(), here:getZ()
    local seen, cell, open = Pressure.seen, getCell(), 0
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local len = math.sqrt(dx * dx + dy * dy)
                local ok = true
                for i = 1, seen.n do
                    local zx, zy = seen.x[i] - x, seen.y[i] - y
                    if (zx * dx + zy * dy) / len > Pressure.WAY_COS * math.sqrt(zx * zx + zy * zy) then ok = false end
                end
                local from = here
                for i = 1, ok and Pressure.WAY_TILES or 0 do
                    local sq = cell:getGridSquare(here:getX() + dx * i, here:getY() + dy * i, z)
                    if sq == nil or not sq:isFree(false) or (from:isBlockedTo(sq) and not from:isHoppableTo(sq)) then
                        ok = false
                        break
                    end
                    from = sq
                end
                if ok then open = open + 1 end
            end
        end
    end
    if open == 0 and here:getRoom() ~= nil then open = 1 end
    return open
end

-- Do the zombies after them stand in the way of this place? Plain math.
function Pressure.inTheWay(body, tx, ty)
    local seen, x, y = Pressure.seen, body:getX(), body:getY()
    local gx, gy = tx + 0.5 - x, ty + 0.5 - y
    local g = math.sqrt(gx * gx + gy * gy)
    for i = 1, seen.n do
        local zx, zy = seen.x[i] - x, seen.y[i] - y
        local d = math.sqrt(zx * zx + zy * zy)
        if HN.dist2(seen.x[i], seen.y[i], tx + 0.5, ty + 0.5) <= Pressure.WANT_NEAR * Pressure.WANT_NEAR then return true end
        if d <= g and zx * gx + zy * gy >= Pressure.WAY_COS * d * g then return true end
    end
    return false
end

-- The reasons beyond their own nerve. Returns the sum; the names go in st.prFor. The
-- hook for traits (kindness: people; ambition: the thing; caution: less of all).
function Pressure.reasons(body, rec, st, now)
    local why, n = st.prFor, 0
    if why == nil then why = {} st.prFor = why end
    for i = #why, 1, -1 do why[i] = nil end
    local function on(amount, word)
        n = n + amount
        why[#why + 1] = word
    end
    st.prWays = Pressure.ways(body)
    if Pressure.WAYS[st.prWays] ~= nil then
        on(Pressure.WAYS[st.prWays], st.prWays == 0 and "no way out" or ("only " .. st.prWays .. (st.prWays == 1 and " way out" or " ways out")))
    end
    local _, legs = Pressure.limbs(rec)
    if legs > 0 then on(Pressure.STUCK, "hurt legs, no running") end
    if (st.breathLv or 0) >= 3 then on(Pressure.STUCK, "too winded to run") end
    if Pressure.seen.fast then on(Pressure.STUCK, "they are faster") end
    for i = 1, #Pressure.WANTS do
        local w = Pressure.WANTS[i]
        local pts = Pressure.WANT[Needs.level(rec, w.need)]
        if pts ~= nil then
            local g = st.goal
            if g == nil or g.goal == nil or g.goal.need ~= w.need then
                on(pts * Pressure.WANT_LATER, w.word .. " soon")
            elseif g.tx ~= nil and Pressure.inTheWay(body, g.tx, g.ty) then
                on(pts, w.word .. " beyond them")
            else
                on(pts * Pressure.WANT_OFF, w.word)
            end
        end
    end
    if st.fetch ~= nil then on(Pressure.WANT_THING, "a thing they want") end
    local _, with = Pressure.company(rec, st, body, now)
    if with > 0 then on(Pressure.WITH * with, "not alone") end
    for i = 1, #Pressure.more do HN.tryOnce("pressure.more" .. i, Pressure.more[i], body, rec, st, now, on) end
    return n
end
Pressure.WANTS = { { need = "thirst", word = "water" }, { need = "hunger", word = "food" }, { need = "fatigue", word = "a place to sleep" } }

-- Reasons that come with later systems (Joe, 2026-12-21: "eventually it's going to be
-- other things. like pressure from other npcs, or needing shelter, or trying to keep
-- their base clear of zombies, you know shit people do irl"). Each system adds its own:
-- fn(body, rec, st, now, on), calling on(zombies, "words for the console") for what is
-- true now; a minus is a reason not to. One that fails is switched off by itself. Asked
-- at most every Pressure.NEED_MS, like the rest. The list is in combat-plan.md, piece 11.
Pressure.more = {}

-- How much they need this fight, in zombies. Weighed at most every Pressure.NEED_MS.
function Pressure.need(body, rec, st, now)
    if st.prNeed ~= nil and now - st.prNeedAt < Pressure.NEED_MS then return st.prNeed end
    local more = Pressure.reasons(body, rec, st, now)
    st.prNeedAt, st.prStake = now, 1 + more * Pressure.STAKE
    st.prNeed = Pressure.DARE * Pressure.takes(rec) - Pressure.shaken(rec) * Pressure.SHAKE_DARE + more
    return st.prNeed
end

-- What this fight could cost them, in zombies more than they can carry. After
-- Pressure.weigh; every zombie after them counted as if it were close already.
-- (v0.2.42, piece 12 stage Z4) One that will not go down costs more than its weight: every
-- blow at it is breath spent for nothing. Pressure.FUTILE for each ordinary zombie's
-- worth the toughest one after them takes beyond the first, as they hold it (learned
-- from their own blows, or expected of its kind). An ordinary person with a bat and no
-- other reason to fight gives one up at a little over three times what puts most down;
-- someone cornered or starving goes on. The hook for traits.
function Pressure.futile(rec, st)
    local t = Pressure.seen.toughMax
    if t <= 1 then return 0 end
    return Pressure.FUTILE * (t - 1)
end

function Pressure.cost(body, rec, st, now)
    return Pressure.seen.full + Pressure.hurt(rec) + Pressure.around(body, rec, st, now) - Pressure.carries(rec, body)
        + Pressure.futile(rec, st)
end

-- Who stands with them (v0.2.26): slower for each person they trust close by, where they
-- last saw them; 1 = nobody. Today nobody trusts anyone but through the Ally test
-- (Flee.trustPlayer); groups plug in through Flee.alliesHook, as for running to them.
local friends, fromX, fromY = 0, 0, 0
local function addFriend(x, y)
    if HN.dist2(fromX, fromY, x, y) <= Pressure.FRIEND_R * Pressure.FRIEND_R then friends = friends + 1 end
end
function Pressure.company(rec, st, body, now)
    if body == nil then return 1, 0 end
    friends, fromX, fromY = 0, body:getX(), body:getY()
    if Flee.trustPlayer[rec.id] and st.seesPlayer and st.seenX ~= nil then addFriend(st.seenX, st.seenY) end
    if Flee.alliesHook ~= nil then HN.tryOnce("pressure.allies", Flee.alliesHook, rec, st, now, addFriend) end
    return math.max(1 - friends * Pressure.FRIEND, Pressure.FRIEND_MIN), friends
end

-- (v0.2.26) Hurt arms (a weaker swing) and hurt legs (no getting away): 0, 1 or 2.
-- Parts 1 to 6 are the hands and arms, 12 to 17 the legs and feet (HN_Health).
function Pressure.limbs(rec)
    local hp, arms, legs = rec.hp, 0, 0
    if hp == nil then return 0, 0 end
    for i = 1, Health.N do
        local p = hp[i]
        if p ~= nil and (p.h or 100) < Pressure.LIMB_AT then
            if i <= 6 then arms = 1 elseif i >= 12 then legs = 1 end
        end
    end
    return arms + legs, legs
end

-- How much faster it builds for them now.
function Pressure.speed(rec, st, body, now)
    local moods = (st.breathLv or 0) + Needs.level(rec, "fatigue") + Carry.level(rec)
    local half = Needs.level(rec, "hunger") + Needs.level(rec, "thirst")
    local company = Pressure.company(rec, st, body, now)
    local k = Pressure.speedOf(Panic.level(st), moods, half, company)
    k = k * (1 + (Pressure.limbs(rec)) * Pressure.LIMB) * (1 - math.min(st.panicMonths or 0, Pressure.MONTHS_MAX) * Pressure.MONTH)
    if st.prDark and company >= 1 then k = k * Pressure.NIGHT_ALONE end
    if k > Pressure.SPEED_TOP then k = Pressure.SPEED_TOP end
    return k
end

---------------------------------------------------------------------------
-- Keeping the number
---------------------------------------------------------------------------

function Pressure.reset(st)
    st.pr, st.prAt, st.prBand, st.prBandAt, st.prBroke = 0, nil, 0, nil, nil
    st.prW, st.prC, st.prK, st.prRate, st.prAfter, st.prKnown = nil, nil, nil, nil, nil, nil
    st.prWhy, st.prDark, st.prGap, st.gapping, st.loudAt = nil, nil, nil, nil, nil
    st.prRest, st.prRestN, st.prRestOff, st.prRestB, st.prRestT = nil, nil, nil, nil, nil
    st.prPeak, st.prPeakBroke = nil, nil
    st.prNeed, st.prNeedAt, st.prStake, st.prFor, st.prWays, st.prCost = nil, nil, nil, nil, nil, nil
end

function Pressure.value(st) return st.pr or 0 end
function Pressure.band(st) return st.prBand or 0 end

-- Look at the band again; a console line (debug) when it changes.
local function setBand(rec, st, now)
    if (st.pr or 0) > (st.prPeak or 0) then st.prPeak = st.pr end -- (v0.2.27: the worst of this fight)
    local band = st.prBand or 0
    local held = Pressure.HOLD_MS
    if st.prBandAt ~= nil then held = now - st.prBandAt end
    local takes = Pressure.takes(rec) * (st.prStake or 1) -- (v0.2.28: they hold on longer for what they need)
    -- (v0.2.39) their lines sit a little higher or lower from one time to the next. The
    -- gap between going up and coming down (10 points and more) is wider than this moves
    -- them, so nobody flickers.
    takes = takes * (1 + Grey.line(rec, st, "fight.lines", Pressure.LINES_GREY, now))
    local nb = Pressure.bandFor(st.pr or 0, band, takes, held, st.prAfter or 0, not st.fleeing, st.prBroke == true)
    -- (v0.2.31) on their way to make room, they finish making it: it easing off half way
    -- there is the room working, not a reason to stop short. In Joe's fourth Gap test at
    -- v0.2.30 it eased under the line at 5.7 tiles, and he turned round there.
    if band == 1 and nb == 0 and st.gapping and not st.prGap then return end
    if nb == band then return end
    st.prBand, st.prBandAt = nb, now
    if nb == 2 then st.prBroke, st.prPeakBroke = true, true elseif nb == 0 then st.prBroke = nil end
    if Pressure.quiet then return end
    local up1, up2 = Pressure.lines(takes)
    local name = Store.fullName(rec)
    if nb > band then
        local line = up1
        if nb == 2 then line = up2 end
        HN.dlog(name .. "'s pressure is " .. HN.round(st.pr) .. ", past their line of " .. HN.round(line) .. ": " .. Pressure.BANDS[nb] ..
            " (" .. Pressure.whyText(st) .. ")")
    else
        HN.dlog(name .. "'s pressure is down to " .. HN.round(st.pr) .. ": " .. Pressure.BANDS[nb])
    end
end

-- (v0.2.33, stage P5: "a door shut between them: falls 10 a second") Are they behind a
-- door they shut, or indoors with every outside door near them shut (what the hiding
-- rules in HN_Flee already keep: st.shelter)? Two table reads. The hook for traits.
function Pressure.shut(rec, st)
    local sh = st.shelter
    return sh ~= nil and sh.stage ~= "going" and (sh.shut == true or sh.inside == true)
end

-- Once a game second per survivor with a body (see the header).
function Pressure.update(body, rec, st, now)
    -- (v0.2.35) zombies they sized up and that are gone: one compare for nearly everybody
    if st.sz ~= nil then HN.tryOnce("sizeup.sweep", SizeUp.sweep, st, now) end
    local p = st.pr or 0
    if p <= 0 and (st.prBand or 0) == 0 then
        if st.prPeak ~= nil then settle(rec, st) end -- (v0.2.27) the fight is over
        local last = Flee.newestSpot(st, now)
        if last == 0 or now - last > Flee.MEMORY_MS then
            st.prAt, st.prNeed, st.prStake = nil, nil, nil
            st.prRest, st.prRestN, st.prRestOff = nil, nil, nil -- (v0.2.32) the fight is long over
            st.zFast = nil
            return
        end
    end
    local dt = 0
    if st.prAt ~= nil then dt = (now - st.prAt) / 1000 end
    if dt < 0 then dt = 0 elseif dt > Pressure.MAX_GAP_S then dt = Pressure.MAX_GAP_S end
    st.prAt = now
    local w, known, after, best, any = Pressure.weigh(body, rec, st, now)
    -- (v0.2.38) for the flight: how fast the fastest one after them is, as far as they know
    st.zFast = nil
    if after > 0 and Pressure.seen.fastMax > 0 then st.zFast = Pressure.seen.fastMax end
    local carry, speed = 0, 1
    if known > 0 then
        w = w + Pressure.hurt(rec) + Pressure.around(body, rec, st, now)
        carry = Pressure.carries(rec, body)
        if w > carry then speed = Pressure.speed(rec, st, body, now) end
        if after > 0 then Pressure.need(body, rec, st, now) end
    elseif st.prWhy ~= nil then
        for i = #st.prWhy, 1, -1 do st.prWhy[i] = nil end
    end
    -- (v0.2.33) a door shut between them and the zombies: nothing is on them, and it comes
    -- off as fast as when none is left. Not with one within 3 tiles: that one is in with
    -- them, or at the window.
    if (best == nil or best > Pressure.NEAR * Pressure.NEAR) and Pressure.shut(rec, st) then
        w, any = 0, false
        if st.prWhy ~= nil and known > 0 then st.prWhy[#st.prWhy + 1] = "a door shut between them" end
    end
    local rate = Pressure.rate(w - carry, known, best, any, speed, Pressure.builds(rec), Pressure.sheds(rec))
    p = p + rate * dt
    if p < 0 then p = 0 elseif p > 100 then p = 100 end
    if known > 0 and rec.shk ~= nil then -- (v0.2.27) still shaken from the last one
        local low = Pressure.floor(rec)
        if low > 0 and st.prWhy ~= nil then st.prWhy[#st.prWhy + 1] = "still shaken" end
        if p < low then p = low end
    end
    st.pr, st.prW, st.prC, st.prK, st.prRate, st.prAfter, st.prKnown = p, w, carry, speed, rate, after, known
    setBand(rec, st, now)
end

-- A thing happened to them (see Pressure.EVENTS). Lands at once.
function Pressure.add(rec, st, what, now)
    local amt = Pressure.EVENTS[what]
    if amt == nil then return end
    now = now or HN.now()
    if Pressure.FIGHT_ONLY[what] then
        local last = Flee.newestSpot(st, now)
        if last == 0 or now - last > Flee.MEMORY_MS then return end
    end
    if amt > 0 then amt = amt * Pressure.builds(rec) else amt = amt * Pressure.sheds(rec) end
    local old = st.pr or 0
    local p = old + amt
    if p < 0 then p = 0 elseif p > 100 then p = 100 end
    if p == old then return end
    st.pr = p
    if not Pressure.quiet then
        local sign = ""
        if amt > 0 then sign = "+" end
        HN.dlog(Store.fullName(rec) .. ": pressure " .. sign .. HN.round(amt) .. " (" .. (Pressure.WORDS[what] or what) .. "), now " .. HN.round(p))
    end
    setBand(rec, st, now)
end

-- Everything that happens in a fight is told through HN.news (HN_Core.lua).
HN.fightNews = function(rec, st, what)
    if what == "kill" then rec.kills = (rec.kills or 0) + 1 end -- (v0.2.26: in their whole life; saved)
    Pressure.add(rec, st, what)
end

---------------------------------------------------------------------------
-- The choice (v0.2.26, stage P3): see the header
---------------------------------------------------------------------------

-- "needs it 9 (only 1 way out, water beyond them) against a cost of 4.5"
function Pressure.worthText(st)
    local t = "needs it " .. HN.round((st.prNeed or 0) * 10) / 10
    if st.prFor ~= nil and #st.prFor > 0 then t = t .. " (" .. table.concat(st.prFor, ", ") .. ")" end
    return t .. " against a cost of " .. HN.round((st.prCost or 0) * 10) / 10
end

-- (v0.2.32, stage P4, combat-plan.md piece 11: "Out of breath") Winded in a fight, they
-- stop fighting to get their breath back: turn, get Pressure.REST_TO tiles from the
-- nearest one after them, turn back and stand still. By the game's rule breath comes
-- back standing; walking still costs a little at that level. It ends when their breath
-- is back above the first line (no moodle), not sooner, so there is no turn, three
-- steps, one swing, winded again. One after them within Pressure.REST_IN tiles before
-- that (Pressure.GAP_IN when they are also making distance): that rest did nothing.
-- It puts "norest" on their pressure, and they weigh it (v0.2.34, Joe: "Weigh it";
-- v0.2.32 counted to two and stopped): how much breath did that rest give them, making
-- room and all, against what the same seconds standing in peace would have given
-- (their own recovery, Breath.perSecond)? Pressure.REST_WORTH of it or more (a slow
-- one, a crawler, plenty of room): it is working, they make room again, as often as it
-- goes on working. Less (a shambler is back on them in eight seconds, and the walk
-- there cost breath too): they stop trying, and the ordinary choice is theirs again:
-- fight on winded if they need this fight, or leave and rest where nothing follows.
-- Returns true (stand and rest), false and how far to get (make room), or nil (not
-- resting: the ordinary choice). Plain compares; asked inside Pressure.judge, so once a
-- second and only armed with a zombie after them.
-- The three hooks for traits: when they are winded enough, when they have rested
-- enough, and whether a rest that gave this share of a quiet one is worth another.
function Pressure.winded(rec, st) return (st.breathLv or 0) >= Pressure.REST_LV end
function Pressure.rested(rec, st) return (st.breathLv or 0) < 1 end
-- (v0.2.39) a line of their own: what one calls worth it another does not, quite
function Pressure.restWorth(rec, st, share, now)
    return share >= Pressure.REST_WORTH + Grey.line(rec, st, "fight.rest", Pressure.REST_GREY, now or HN.now())
end

-- What the rest just cut short gave them, as a share of what the same time standing in
-- peace would have: from when they set off to make room (st.prRestB, st.prRestT) to
-- now. 0 or less: they are worse off than when they started. Plain math.
function Pressure.restShare(rec, st, now)
    local secs = (now - (st.prRestT or now)) / 1000
    local quiet = Breath.perSecond(rec, st, nil, now)
    if secs <= 0 or quiet <= 0 then return 0 end
    return ((st.breath or 1) - (st.prRestB or 1)) / (quiet * secs)
end

local function restSay(rec, text)
    if not Pressure.quiet then HN.log(Store.fullName(rec) .. text) end
end

function Pressure.rest(body, rec, st, now, aft2)
    -- (v0.2.71) a shot costs no breath: with a gun up, being winded is no reason to back off
    local hg = Fight.weapon(rec.id)
    if hg ~= nil and hg.gun then
        st.prRest = nil
        return nil
    end
    if Pressure.rested(rec, st) then
        if st.prRest ~= nil then restSay(rec, " has their breath back and is ready to fight") end
        st.prRest, st.prRestN, st.prRestOff, st.prRestB, st.prRestT = nil, nil, nil, nil, nil
        return nil
    end
    if (st.prBand or 0) == 2 or st.prBroke then -- it broke them: they are leaving for good
        st.prRest = nil
        return nil
    end
    if st.prRestOff then return nil end
    if st.prRest == nil then
        if not Pressure.winded(rec, st) then return nil end
        st.prRest, st.prRestB, st.prRestT = "go", st.breath or 1, now
        restSay(rec, " is too out of breath to fight and backs off to get it back")
    end
    if st.prRest == "stand" then
        local inR = Pressure.REST_IN
        if (st.prBand or 0) == 1 and Pressure.GAP_IN > inR then inR = Pressure.GAP_IN end
        if aft2 >= inR * inR then return true end
        -- they are on them again, and the breath is not back
        st.prRestN = (st.prRestN or 0) + 1
        Pressure.add(rec, st, "norest", now)
        if (st.prBand or 0) == 2 then
            st.prRest = nil
            return nil
        end
        local share = Pressure.restShare(rec, st, now)
        local pct = HN.round(share * 100)
        if pct < 0 then pct = 0 end
        if not Pressure.restWorth(rec, st, share, now) then
            st.prRest, st.prRestOff = nil, true
            restSay(rec, " gets too little breath back for the trouble (" .. pct .. " in 100 of a quiet rest) and stops trying")
            return nil
        end
        st.prRest, st.prRestB, st.prRestT = "go", st.breath or 1, now
        restSay(rec, " has to make room again before their breath is back (that rest was worth " .. pct .. " in 100 of a quiet one)")
    end
    -- (v0.2.39) how far is far enough to stop: about REST_TO, by their own line
    local to = Pressure.REST_TO + Grey.line(rec, st, "fight.restTo", Pressure.REST_TO_GREY, now)
    if aft2 >= to * to then
        st.prRest = "stand"
        restSay(rec, " stops to get their breath back, " .. HN.round(math.sqrt(aft2)) .. " tiles from the nearest one")
        return true
    end
    return false, to + 0.5
end

-- Do they stand their ground? after = zombies after them within 8 tiles, aft2 = squared
-- distance to the nearest of those (nil: none). Returns true or false; how many it
-- would be worth to them; why not; and, while making distance, how far off to get.
function Pressure.judge(body, rec, st, now, after, aft2)
    -- (how many plain zombies it would be worth, for the console and the tests)
    local many = math.floor(Pressure.carries(rec, body) + (st.prNeed or Pressure.DARE * Pressure.takes(rec)))
    if after == 0 then return false, many, "none of them is after them" end
    -- (v0.2.32) out of breath comes first, whatever the pressure (unless it broke them)
    local resting, room = Pressure.rest(body, rec, st, now, aft2)
    if resting == true then return true, many end
    if resting == false then return false, many, "out of breath: making room to rest", room end
    local band = st.prBand or 0
    if band == 2 or st.prBroke then
        st.prGap = nil
        return false, many, "it is too much for them (pressure " .. HN.round(st.pr or 0) .. ")"
    end
    if band == 1 then
        -- (v0.2.39) how far is far enough to turn: about GAP_TO, by their own line
        local to = Pressure.GAP_TO + Grey.line(rec, st, "fight.gap", Pressure.GAP_GREY, now)
        if aft2 >= to * to then st.prGap = true
        elseif aft2 < Pressure.GAP_IN * Pressure.GAP_IN then st.prGap = nil end
        if st.prGap then return true, many end
        return false, many, "making distance (pressure " .. HN.round(st.pr or 0) .. ")", to + 0.5
    end
    st.prGap = nil
    -- (v0.2.42) standing, they do not weigh the fight again every second; but a blow that
    -- one of them took and stayed up for (HN_SizeUp sets st.prAgain) is a reason to look
    -- again: is this still worth it?
    if st.stand and not st.prAgain then return true, many end
    st.prAgain = nil
    -- (v0.2.28) is it worth it to them?
    Pressure.weigh(body, rec, st, now)
    local need, cost = Pressure.need(body, rec, st, now), Pressure.cost(body, rec, st, now)
    st.prCost = cost
    many = math.floor(Pressure.carries(rec, body) + need)
    -- (v0.2.39) near the line it is a close call: one person takes the fight another
    -- leaves, and the same person may choose differently another day
    local close = Grey.close(need - cost, Pressure.STAND_GREY) and not Grey.exact
    st.prClose = close or nil
    if Grey.under(rec, st, "fight.stand", need - cost, Pressure.STAND_GREY, now) then
        local wont = ""
        if Pressure.seen.toughMax >= 1 + SizeUp.NOTABLE then
            wont = " (one of them takes " .. HN.round(Pressure.seen.toughMax * 10) / 10 .. " times what puts most down)"
        end
        return false, many, "not worth it" .. (close and ", a close call: " or ": ") .. Pressure.worthText(st) .. wont
    end
    return true, many
end
Fight.judge = Pressure.judge

---------------------------------------------------------------------------
-- For people (on command only)
---------------------------------------------------------------------------

local function two(v) return HN.round(v * 100) / 100 end
local function one(v) return HN.round(v * 10) / 10 end

-- "pressure 41 (making distance)"
function Pressure.describe(st)
    local t = "pressure " .. HN.round(st.pr or 0)
    local band = st.prBand or 0
    if band > 0 then t = t .. " (" .. Pressure.BANDS[band] .. ")" end
    return t
end

-- "takes x1.12, builds x0.8, sheds x1.3 (lines at 45 and 78)"
function Pressure.makeText(rec)
    local takes = Pressure.takes(rec)
    local up1, up2 = Pressure.lines(takes)
    return "takes x" .. two(takes) .. ", builds x" .. two(Pressure.builds(rec)) .. ", sheds x" .. two(Pressure.sheds(rec)) ..
        " (lines at " .. HN.round(up1) .. " and " .. HN.round(up2) .. ")" ..
        (rec.shk ~= nil and Pressure.shakenText(rec) ~= nil and ("; " .. Pressure.shakenText(rec)) or "")
end

-- Why it last moved: "3 zombie(s) known, 2 after them: weight 2.5 against 1.5, x2 faster, +12 a second"
function Pressure.whyText(st)
    if st.prRate == nil then return "nothing weighed yet" end
    local t = (st.prKnown or 0) .. " zombie(s) known, " .. (st.prAfter or 0) .. " after them: weight " .. two(st.prW or 0) ..
        " against " .. two(st.prC or 0)
    if (st.prK or 1) ~= 1 then t = t .. ", x" .. two(st.prK) .. " faster" end
    local sign = ""
    if st.prRate > 0 then sign = "+" end
    t = t .. ", " .. sign .. one(st.prRate) .. " a second"
    if st.prWhy ~= nil and #st.prWhy > 0 then t = t .. "; " .. table.concat(st.prWhy, ", ") end
    return t
end

---------------------------------------------------------------------------
-- One-click self-test (on command only), on made-up numbers and scratch copies: the
-- real survivor's pressure is not changed. Returns lines; the last is the summary.
---------------------------------------------------------------------------
function Pressure.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        Pressure.quiet = true
        local good, res, detail = pcall(fn)
        Pressure.quiet = false
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "pressure test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "pressure test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "pressure test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local function near(a, b) return math.abs(a - b) < 0.001 end
    -- a scratch person: make-up in the middle unless given
    local function copy(t, b, s) return { id = "pressureTest", first = "Test", last = "Copy", pr = { t = t or 50, b = b or 50, s = s or 50 } } end
    local armed, hands = Pressure.ARMED, Pressure.HANDS
    local now = HN.now()
    step("one zombie close: it eases off for an armed person, and builds for bare hands", function()
        local a = Pressure.rate(1 - armed, 1, 1, true, 1, 1, 1)
        local b = Pressure.rate(1 - hands, 1, 1, true, 1, 1, 1)
        if not near(a, -Pressure.FALL) or not near(b, Pressure.RISE * 0.5) then return a .. ", " .. b end
        return true, "armed " .. a .. " a second, bare hands +" .. b
    end)
    step("more zombies, more pressure: two close build slowly, five close break them in seconds", function()
        local r2, r5 = Pressure.rate(2 - armed, 2, 1, true, 1, 1, 1), Pressure.rate(5 - armed, 5, 1, true, 1, 1, 1)
        local t2, t5 = Pressure.timeTo(Pressure.UP[1], r2), Pressure.timeTo(Pressure.UP[2], r5)
        if not near(r2, 3) or not near(r5, 21) or t5 >= 5 or t2 <= 10 then return r2 .. ", " .. r5 end
        return true, "two: the first line in " .. one(t2) .. " s; five: broken in " .. one(t5) .. " s"
    end)
    step("panic builds it fastest: Nervous x1.25, Alarmed x1.5, Frightened x2, Terrified x3", function()
        local S = Pressure.speedOf
        if not near(S(0, 0, 0), 1) or not near(S(1, 0, 0), 1.25) or not near(S(2, 0, 0), 1.5) or not near(S(3, 0, 0), 2) or not near(S(4, 0, 0), 3) then return "speeds" end
        local calm, terr = Pressure.rate(0.5, 2, 1, true, S(0, 0, 0), 1, 1), Pressure.rate(0.5, 2, 1, true, S(4, 0, 0), 1, 1)
        if not near(terr, calm * 3) then return calm .. ", " .. terr end
        -- falling is never changed by it
        if not near(Pressure.rate(-0.5, 1, 1, true, S(4, 0, 0), 1, 1), -Pressure.FALL) then return "falling changed" end
        return true, "two close: calm +" .. calm .. " a second, Terrified +" .. terr
    end)
    step("other bad moodles: a tenth faster for each level; hunger and thirst half that", function()
        local a, b = Pressure.speedOf(0, 3, 0), Pressure.speedOf(0, 0, 2)
        if not near(a, 1.3) or not near(b, 1.1) or not near(Pressure.speedOf(3, 2, 0), 2.4) then return a .. ", " .. b end
        return true
    end)
    step("things that happen land at once: bitten +30, a kill 15 off, kept between 0 and 100", function()
        local c, s = copy(), {}
        Pressure.reset(s)
        Pressure.add(c, s, "bitten", now)
        local a = s.pr
        Pressure.add(c, s, "kill", now)
        local b = s.pr
        Pressure.add(c, s, "kill", now); Pressure.add(c, s, "kill", now)
        local low = s.pr
        for i = 1, 5 do Pressure.add(c, s, "bitten", now) end
        if not near(a, 30) or not near(b, 15) or low ~= 0 or s.pr ~= 100 then return a .. ", " .. b .. ", " .. low .. ", " .. s.pr end
        return true
    end)
    step("the lines: up at 40 and 70, back down only under 30 and 50, so nobody flickers", function()
        local B = Pressure.bandFor
        local long = Pressure.HOLD_MS
        if B(39, 0, 1, long, 1, true, false) ~= 0 or B(40, 0, 1, long, 1, true, false) ~= 1 then return "up at 40" end
        if B(35, 1, 1, long, 1, true, false) ~= 1 or B(29, 1, 1, long, 1, true, false) ~= 0 then return "down under 30" end
        if B(70, 1, 1, 0, 1, true, false) ~= 2 then return "up at 70, never held back" end
        if B(60, 2, 1, long, 0, true, true) ~= 2 or B(49, 2, 1, long, 0, true, true) ~= 1 then return "down under 50" end
        if B(10, 2, 1, long, 1, true, true) ~= 2 then return "broken stays while one is after them" end
        return true
    end)
    step("coming down, a band is kept 1.5 seconds; one who broke holds again only once calm", function()
        local B = Pressure.bandFor
        if B(10, 1, 1, Pressure.HOLD_MS - 1, 0, true, false) ~= 1 or B(10, 1, 1, Pressure.HOLD_MS, 0, true, false) ~= 0 then return "kept" end
        if B(10, 1, 1, 99999, 0, false, true) ~= 1 or B(10, 1, 1, 99999, 0, true, true) ~= 0 then return "calm" end
        return true
    end)
    step("it falls 4 a second, 8 once they have a gap, 10 when they know of none", function()
        local a, b, c = Pressure.rate(-1, 1, 4, true, 1, 1, 1), Pressure.rate(-1, 1, Pressure.GAP * Pressure.GAP, true, 1, 1, 1), Pressure.rate(0, 0, nil, false, 1, 1, 1)
        if not near(a, -4) or not near(b, -8) or not near(c, -10) then return a .. ", " .. b .. ", " .. c end
        return true
    end)
    step("people differ: the same fight breaks one in seconds and another much later", function()
        local steady, jumpy = copy(100, 0, 100), copy(0, 100, 0)
        local _, upS = Pressure.lines(Pressure.takes(steady))
        local _, upJ = Pressure.lines(Pressure.takes(jumpy))
        local tS = Pressure.timeTo(upS, Pressure.rate(1.5, 3, 1, true, 1, Pressure.builds(steady), Pressure.sheds(steady)))
        local tJ = Pressure.timeTo(upJ, Pressure.rate(1.5, 3, 1, true, 1, Pressure.builds(jumpy), Pressure.sheds(jumpy)))
        if not near(upS, 91) or not near(upJ, 49) or not near(tS, 91 / 4.5) or not near(tJ, 49 / 13.5) then return upS .. ", " .. upJ .. ", " .. tS .. ", " .. tJ end
        -- a bite: 15 for one, 45 for the other
        local a, b = {}, {}
        Pressure.reset(a); Pressure.reset(b)
        Pressure.add(steady, a, "bitten", now); Pressure.add(jumpy, b, "bitten", now)
        if not near(a.pr, 15) or not near(b.pr, 45) then return a.pr .. ", " .. b.pr end
        return true, "three close: one breaks in " .. one(tJ) .. " s, the other in " .. one(tS) .. " s"
    end)
    step("a bad fight leaves them shaken: nearer their lines next time, and it fades", function()
        local c, s = copy(), {}
        Pressure.reset(s)
        s.pr = 60
        Pressure.add(c, s, "bitten", now) -- (90: broken)
        s.pr, s.prBand, s.prBroke = 0, 0, nil
        Pressure.update(body, c, s, now)
        local v = Pressure.shaken(c)
        if not near(v, 23.5) or not near(Pressure.floor(c), 23.5) then return "left " .. v end
        c.shk.at = c.shk.at - 5 * 60
        local later = Pressure.shaken(c)
        c.shk.at = c.shk.at - 10 * 60
        if not near(later, 13.5) or Pressure.shaken(c) ~= 0 then return "after 5 hours " .. later end
        local d, u = copy(), {}
        Pressure.reset(u)
        u.prPeak = 39
        Pressure.update(body, d, u, now)
        if d.shk ~= nil then return "a small fight left something" end
        return true, "broken at 90: " .. v .. ", 5 hours later " .. later
    end)
    step("a runner and a tough one in the crowd weigh more: the same three bring them to their line sooner", function()
        local T = SizeUp.threat
        local runner, tough = T(SizeUp.RUNNER, 1), T(0, 2)
        if not near(T(0, 1), 1) or not near(runner, 1.5) or not near(tough, 1.5) or not near(T(SizeUp.RUNNER, 2), 2.25) then return runner .. ", " .. tough end
        local plain = Pressure.timeTo(Pressure.UP[1], Pressure.rate(3 - armed, 3, 1, true, 1, 1, 1))
        local mixed = Pressure.timeTo(Pressure.UP[1], Pressure.rate(1 + runner + tough - armed, 3, 1, true, 1, 1, 1))
        if not near(plain, 40 / 9) or not near(mixed, 40 / 15) then return plain .. ", " .. mixed end
        return true, "three ordinary ones: the first line in " .. one(plain) .. " s; one of them a runner and one tough: " .. one(mixed) .. " s"
    end)
    step(Store.fullName(rec) .. "'s own make-up and fights can be read", function()
        local takes, builds = Pressure.takes(rec), Pressure.builds(rec)
        local up1, up2 = Pressure.lines(takes)
        local carry, speed = Pressure.HANDS, 1
        if body ~= nil then carry, speed = Pressure.carries(rec, body), Pressure.speed(rec, st) end
        local parts = {}
        for _, k in ipairs({ 1, 3, 5 }) do
            local rate = Pressure.rate(k - carry, k, 1, true, speed, builds, 1)
            if rate <= 0 then
                parts[#parts + 1] = k .. " close: it eases off"
            else
                parts[#parts + 1] = k .. " close: making distance in " .. one(Pressure.timeTo(up1, rate)) .. " s, broken in " .. one(Pressure.timeTo(up2, rate)) .. " s"
            end
        end
        return true, Pressure.describe(st) .. " now; " .. Pressure.makeText(rec) .. "; can carry " .. two(carry) .. "; " .. table.concat(parts, "; ")
    end)
    lines[#lines + 1] = "PRESSURE TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Pressure
