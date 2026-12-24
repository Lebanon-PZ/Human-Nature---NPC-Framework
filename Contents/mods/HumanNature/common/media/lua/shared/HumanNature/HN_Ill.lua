-- HN_Ill.lua (v0.2.102, living-plan.md L7): being ill.
--
-- What a survivor does with it:
--  * Bad water (a river, a lake, a puddle, a rain barrel) and bad food (gone rotten, or raw
--    meat) are left alone, until they are Parched or starving and have found nothing better.
--    Then they take it, as people do, and it can make them ill (Joe's call 6 of
--    living-plan.md: "only when badly thirsty"; built that way when he said to go on with L7;
--    his to change: Ill.LINE).
--  * Ill, they hold their stomach, cough and throw up, stay in, and lie down: in a bed they
--    know, else one they can find near, else, when it is bad, where they are. They fall asleep
--    once they are tired, and get up when it has passed (HN_Goals, the "rest" goal).
--
-- The game's rules for a player, read from the 42.23 jar (BodyDamage.JustAteFood, Update,
-- UpdateIllness, UpdateStrength; IsoGameCharacter.DrinkFluid; Moodle; defines.lua). Two
-- numbers, 0 to 100: poison, what is in them, and food sickness, what it has done.
--  * Going in. Bad water: 14 of poison a litre (the fluid's "Medium", 2 x 7) x 0.75 for
--    tainted; Iron Gut none, Weak Stomach x1.2. Raw meat and eggs: 15, always; Iron Gut
--    still 15, but none from an egg. Rotten food: with h the hunger it would have filled
--    (0.2 = 20 points), 50 x h if they are unlucky and 20 x h if not. Unlucky: the days
--    past rotten (1 to 5) over the days between "off" and "rotten", as a share of 100; Iron
--    Gut half that, Weak Stomach double. Somebody with the zombie infection takes no harm
--    from raw or rotten food.
--  * What it does, by the game's wound clock (Health.units). While there is poison it goes
--    down 0.001 a unit and the sickness goes up 0.001 x (2 + poison / 10, rounded). When it
--    is gone the sickness goes down 0.0015 a unit. With one-hour days a bellyful of river
--    water is Queasy for a few game hours; three portions of raw meat are a Fever.
--  * The Sick moodle: Queasy over 25, Nauseous 50, Sick 75, Fever 90, of whichever is the
--    worse: the sickness, or how far the zombie infection has got (so somebody bitten feels
--    it from a quarter of the way on).
--  * Health: Queasy or worse with over 10 of poison in them takes 0.0035 a unit x poison / 10
--    (3 at most). A Fever takes 0.0165 (not one that is the zombie infection's). Nauseous and
--    Sick heal more slowly, as with hunger. Asleep a body mends ten times as fast, which
--    makes up for the poison when there is not much of it, and for half of it when there is.
--  * Strength: Nauseous 1, Sick 2, Fever 3 less they can carry.
--  * Seen: standing about, one time in seven, a player who is ill holds their stomach (three
--    in four) or coughs (Bob_EmotePainStomach, PainStomach02, EmoteCough).
-- Ours, not the game's:
--  * It throws them up: when it turns to Nauseous or worse, once, with the game's own move
--    and voice (it has both and never uses them). Nothing else comes of it.
--  * Their cough and their being sick can be heard by zombies like a muffled cough (20
--    tiles). A player's makes no noise.
--  * When they would rather be ill than go without (Ill.dares).
--
-- What the game does NOT do, so neither do we: a wound gone bad makes nobody ill (it hurts;
-- the world's "wound infection factor" adds to a Fever they already have, and is 0 unless
-- somebody sets it).
-- Not yet: a cold (it comes from being wet and cold: with the weather), the stench of many
-- corpses (the game keeps that count to itself), lemon grass and ginger (they shorten it),
-- antibiotics for a bad wound.
--
-- Where it lives: rec.il = { at = game minute, p = poison, f = sickness }, gone when both are
-- 0. Worked out from the time gone by, like needs and wounds: right far away and across saves.
--
-- Call rate: nothing of its own. Once a game minute, only for somebody ill or infected, on
-- the needs' own walk (Needs.minuteHook): a few sums, and news when a line is crossed. What
-- it takes from their health: a few sums in the step their wounds take anyway. Once a game
-- second, only for somebody ill, standing, with nothing in hand: one compare; a roll once a
-- game minute. Whether they dare: asked only at the sight of bad food or water.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Sound = require "HumanNature/HN_Sound"
local Walk = require "HumanNature/HN_Walk"

local Ill = {}
HN.Ill = Ill

Moods.LINES.Sick = { 25, 50, 75, 90 }
Moods.EN.Sick = { "Queasy", "Nauseous", "Sick", "Fever" }

Ill.ON = true
-- a unit of the wound clock
Ill.FALLS = 0.001         -- poison goes down
Ill.GROWS = 0.001         -- sickness goes up, x (2 + poison / 10)
Ill.EASES = 0.0015        -- sickness goes down, once the poison is gone
Ill.TAKES = 0.0035        -- health poison takes, x poison / 10, 3 at most, over 10
Ill.FEVER = 0.0165        -- health a Fever takes
Ill.WATER = 14 * 0.75     -- poison in a litre of bad water
Ill.RAW = 15              -- ... in raw meat or an egg
Ill.UNLUCKY, Ill.LUCKY = 50, 20 -- ... in rotten food, x the hunger it filled
Ill.CARRY = { 0, 1, 2, 3 } -- kilos less they can carry, by level
-- How bad it has to be before they take what is bad for them (hunger and thirst, 0 to 1).
Ill.LINE = { thirst = 0.70, hunger = 0.70 }
Ill.CARE = 0.1            -- the most careful person waits this much longer than the most careless
Ill.GUT = { 0.25, 0.05 }  -- Iron Gut sooner, Weak Stomach later
-- shown
Ill.VAR = "HNSick"
Ill.PLAYED_VAR = "HNSickPlayed"
Ill.SHOW_MS = 60000       -- game time between two rolls
Ill.SHOW_N = 7            -- one in this many
Ill.MS = { vomit = 2700, stomach = 4000, stomach2 = 3400, cough = 2900 } -- the clips' lengths
Ill.seen = nil            -- a test's list: { id, move, played }

Ill.roll = function(n) return ZombRand(n) end -- tests put their own in

local levels = {}         -- session: record id -> the level last told

local function name(rec) return Store.fullName(rec) end

---------------------------------------------------------------------------
-- The sums
---------------------------------------------------------------------------

-- Poison p and sickness f, u units on.
function Ill.run(p, f, u)
    while u > 0 and p > 0 do
        local k = math.floor(p / 10 + 0.5) -- (the game's rounding: 2.5 is 3)
        local edge = k * 10 - 5            -- under this the next lower k holds
        if edge < 0 then edge = 0 end
        if p <= edge then
            k = k - 1
            edge = math.max(0, k * 10 - 5)
        end
        local d = (p - edge) / Ill.FALLS
        if d >= u then
            p, d = p - Ill.FALLS * u, u
        else
            p = edge
        end
        f = math.min(100, f + Ill.GROWS * (2 + k) * d)
        u = u - d
    end
    if u > 0 then f = math.max(0, f - Ill.EASES * u) end
    return p, f
end

-- Poison and sickness at game minute now.
function Ill.value(rec, now)
    local il = rec.il
    if il == nil then return 0, 0 end
    local dt = now - il.at
    if dt <= 0 then return il.p, il.f end
    return Ill.run(il.p, il.f, dt * Health.units())
end

-- How ill they feel, 0 to 100, and the moodle's level. Nobody ill or infected: two compares.
function Ill.how(rec, now)
    if rec.il == nil and rec.inf == nil then return 0, 0 end
    now = now or Needs.now()
    local _, f = Ill.value(rec, now)
    local z = (Health.sick(rec, now) or 0) * 100
    if z > f then f = z end
    return f, Moods.level("Sick", f)
end
function Ill.level(rec, now)
    local _, lv = Ill.how(rec, now)
    return lv
end

-- What it takes from their health a unit at game minute t, and the level (HN_Health asks, a
-- step at a time).
Health.illHook = function(rec, t)
    local p, f = Ill.value(rec, t)
    local z = (Health.sick(rec, t) or 0) * 100
    local lv = Moods.level("Sick", math.max(f, z))
    local loss = 0
    if p > 10 and lv >= 1 then loss = Ill.TAKES * math.min(p / 10, 3) end
    if lv >= 4 and f > z then loss = loss + Ill.FEVER end
    return loss, lv
end

---------------------------------------------------------------------------
-- What goes in
---------------------------------------------------------------------------

-- What there is to know of a real piece of food: { hung, age, of, om, raw, egg }.
function Ill.read(item)
    return { hung = item:getHungChange(), age = item:getAge(), of = item:getOffAge(), om = item:getOffAgeMax(),
             raw = item:isbDangerousUncooked() and not item:isCooked() and not item:isBurnt(), egg = item:hasTag(ItemTag.EGG) }
end

-- The chance in 100 that this rotten food is one of the bad ones (nil: it is not rotten).
function Ill.odds(rec, b)
    if b.om == nil or b.age == nil or b.age < b.om then return nil end
    local days = b.age - b.om
    if days == 0 then days = 1 end
    if days > 5 then days = 5 end
    local n = 100
    if b.om > b.of then n = math.floor(days / (b.om - b.of) * 100) end
    if Traits.has(rec, "base:irongut") then n = math.floor(n / 2) end
    if Traits.has(rec, "base:weakstomach") then n = n * 2 end
    return n
end

-- The poison in it for this person. luck: 0 to 99, the game's roll; nil = what to expect.
function Ill.inFood(rec, b, luck)
    if rec.inf ~= nil then return 0 end
    local v = 0
    if b.raw and not (b.egg and Traits.has(rec, "base:irongut")) then v = Ill.RAW end
    local odds = Ill.odds(rec, b)
    if odds ~= nil then
        local h = math.abs(b.hung or 0)
        if luck == nil then
            local o = math.min(100, odds) / 100
            v = v + h * (Ill.UNLUCKY * o + Ill.LUCKY * (1 - o))
        elseif luck < odds then v = v + h * Ill.UNLUCKY
        else v = v + h * Ill.LUCKY end
    end
    return v
end

function Ill.inWater(rec, litres)
    if Traits.has(rec, "base:irongut") then return 0 end
    local v = Ill.WATER * litres
    if Traits.has(rec, "base:weakstomach") then v = v * 1.2 end
    return v
end

-- So much poison more in them.
function Ill.poison(rec, n, now)
    if n <= 0 or not Ill.ON then return end
    now = now or Needs.now()
    if rec.il ~= nil then Health.advance(rec, now) end -- (up to now by what was in them before)
    if levels[rec.id] == nil then levels[rec.id] = Ill.level(rec, now) end -- (how they felt before it: Ill.tick)
    local p, f = Ill.value(rec, now)
    rec.il = { at = now, p = math.min(100, p + n), f = f }
end

-- They ate it: the roll is made now. Returns the poison there was in it.
function Ill.eat(rec, b, now)
    local n = Ill.inFood(rec, b, Ill.odds(rec, b) ~= nil and Ill.roll(100) or 0)
    Ill.poison(rec, n, now)
    HN.dlog(name(rec) .. " has " .. HN.round(n) .. " more poison in them")
    return n
end
function Ill.drink(rec, litres, now)
    local n = Ill.inWater(rec, litres)
    Ill.poison(rec, n, now)
    HN.dlog(name(rec) .. " has " .. HN.round(n) .. " more poison in them")
    return n
end

-- Better ill than dead? kind = "thirst" or "hunger". The hook for what a person is like: the
-- careful hold out longer, and those with a strong stomach know it.
function Ill.dares(rec, kind, now)
    if not Ill.ON or rec == nil or rec.nd == nil then return false end
    local line = Ill.LINE[kind] + Ill.CARE * (Traits.personality(rec, "caution") - 50) / 100
    if Traits.has(rec, "base:irongut") then line = line - Ill.GUT[1] end
    if Traits.has(rec, "base:weakstomach") then line = line + Ill.GUT[2] end
    return Needs.value(rec, kind, now or Needs.now()) >= line
end
Places.daresHook = function(rec, k) return Ill.dares(rec, k == "water" and "thirst" or "hunger") end
Places.riskHook = function(rec, item) return Ill.inFood(rec, Ill.read(item)) end

---------------------------------------------------------------------------
-- Once a game minute (on the needs' walk): news
---------------------------------------------------------------------------

Ill.sudden = {}           -- record id -> true: it has just got worse (they throw up)

function Ill.tick(rec, now)
    local _, lv = Ill.how(rec, now)
    local old = levels[rec.id]
    levels[rec.id] = lv
    if rec.il ~= nil then
        local p, f = Ill.value(rec, now)
        if p <= 0 and f <= 0 then rec.il = nil else rec.il = { at = now, p = p, f = f } end
    end
    if old == nil or lv == old then return end -- (nil: the first look since the game was loaded, not news)
    HN.log(name(rec) .. (lv > 0 and " is " .. Moods.name("Sick", lv) or " is no longer " .. Moods.name("Sick", old)))
    if lv > old and lv >= 2 and HN.RT.bodies[rec.id] ~= nil then Ill.sudden[rec.id] = true end -- (far away nobody sees it, and it is over when you come)
    Moods.tell(rec, "Sick", lv, old)
end
Health.illTick = function(rec, now) Ill.tick(rec, now) end

function Ill.describe(rec, now)
    now = now or Needs.now()
    local f, lv = Ill.how(rec, now)
    if f <= 0 and rec.il == nil then return nil end
    local p = Ill.value(rec, now)
    return (lv > 0 and Moods.name("Sick", lv) or "a little unwell") .. " (sickness " .. HN.round(f) .. ", poison " .. HN.round(p) .. ")"
end

---------------------------------------------------------------------------
-- Shown (HN_Goals asks once a game second)
---------------------------------------------------------------------------

function Ill.stopShow(st)
    local s = st.ill
    if s == nil or s.till == nil then return end
    s.till = nil
    if s.body:getCurrentSquare() == nil then return end
    HN.tryOnce("ill.stop", function()
        if Ill.seen ~= nil then Ill.seen[#Ill.seen + 1] = { id = s.id, move = s.move, played = s.body:getVariableBoolean(Ill.PLAYED_VAR) == true } end
        s.body:setVariable(Ill.VAR, "")
    end)
end

function Ill.start(body, rec, st, move, now)
    local s = st.ill
    s.body, s.id, s.move = body, rec.id, move
    local ok = HN.tryOnce("ill.show", function()
        body:setVariable(Ill.PLAYED_VAR, false)
        body:setVariable(Ill.VAR, move)
        return true
    end)
    if ok ~= true then return false end
    s.till = now + Ill.MS[move]
    if move == "vomit" then
        Sound.make(body, rec, st, "muffled", now, body:getX(), body:getY(), math.floor(body:getZ()), false)
        HN.tryOnce("ill.sound", function() body:getEmitter():playSound((rec.female and "VoiceFemale" or "VoiceMale") .. "Vomit") end)
        HN.log(name(rec) .. " throws up")
    elseif move == "cough" then
        Sound.coughNow(body, rec, st, now, "muffled")
    end
    return true
end

-- True while they are at it: nothing else then.
function Ill.show(body, rec, st, now)
    local s = st.ill
    if s ~= nil and s.till ~= nil then
        if now < s.till then return true end
        Ill.stopShow(st)
        return false
    end
    if rec.il == nil and rec.inf == nil then return false end
    if s == nil or s.at == nil then
        s = { at = now + Ill.SHOW_MS }
        st.ill = s
    end
    local bad = Ill.sudden[rec.id] == true
    if now < s.at and not bad then return false end
    local g = st.goal
    -- not in the middle of a meal, nor lying down
    if st.asleep or st.meal ~= nil or (g ~= nil and (g.lying ~= nil or g.useAt ~= nil)) then
        Ill.sudden[rec.id] = nil
        return false
    end
    if rec.goalX ~= nil and not bad then return false end
    s.at = now + Ill.SHOW_MS
    Ill.sudden[rec.id] = nil
    if Ill.level(rec) <= 0 then return false end
    if HN.Goals.zombieNear(st, now, body:getX(), body:getY()) then return false end
    local move = "vomit"
    if not bad then
        if Ill.roll(Ill.SHOW_N) ~= 0 then return false end
        move = Ill.roll(4) == 0 and "cough" or (Ill.roll(2) == 0 and "stomach" or "stomach2")
    end
    if rec.goalX ~= nil then -- (they stop for it, and go on after)
        if g == nil or not g.walking or rec.goalX ~= g.tx or rec.goalY ~= g.ty then return false end
        g.paused = true
        Walk.halt(body, rec)
    end
    return Ill.start(body, rec, st, move, now)
end

function Ill.reset()
    levels, Ill.sudden = {}, {}
end

return Ill
