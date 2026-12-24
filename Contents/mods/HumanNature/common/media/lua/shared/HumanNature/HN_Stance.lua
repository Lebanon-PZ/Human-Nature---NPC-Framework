-- HN_Stance.lua (v0.2.107, interaction-plan.md P2): sizing someone up.
--
-- What somebody makes of a person in front of them, from what shows and from who they are.
-- One number, how uneasy that person makes them (0 not at all, 60 and over: alarm), and the
-- stance it comes to:
--   "ease"    under Stance.EASE. They carry on, and greet you, once per meeting. The whispered
--             "hey" everybody gave whenever you came into view is gone (Joe, 2026-12-23): a
--             greeting is words of their own, by who they are, the hour, and whether they
--             have met you (Stance.greet).
--   "wary"    they stop and watch you come, for a while, and keep a few tiles. Come nearer
--             than that and they step back; one who can't (a wall behind them), won't (steady
--             and armed) or is at home tells you to stop there, and to put a weapon away.
--   "shun"    from Stance.SHUN: they want nothing to do with you. "Keep walking", and they
--             move off. They will not talk.
--   "afraid", "against"   from Stance.ALARM: the weighing of a fight (Defend.weigh) says which.
--             Afraid: they get away. Against: they tell you to stop, gun up if they have one.
--             Nobody attacks for this alone (that is the hostile nature's, HN_Defend, and later
--             P8's).
--
-- What is weighed (Stance.weigh), each a number of its own, all Joe's to change:
--   who they are      Stance.base: 25 for the middle of the road, less for the trusting and
--                     kind, more for the cautious and the loners; kept between 0 and 50
--   what shows        a weapon in the hand, a gun more, held up much more; blood; running at
--                     them; creeping; being right on top of them; badly hurt (less)
--   where and how     in their home; at night; they are frightened, hurt or armed themselves
--   between the two   what they hold against you (HN_Grudge); how often they have met
--                     (HN_Meet); that you did as they asked not long ago; that you did not
--   Stance.addHook    anything a later stage or an add-on puts on top (P3's trust)
-- The lines are blurred per person and moment (HN_Grey).
--
-- The mix of people (Joe, 2026-12-23: "make it a natural balance of who youd expect in a world
-- setting like TWD", and he chose the plan's shares): nobody is given a label; the numbers they
-- are born with come out as, of 30 strangers, about 5 open, 14 wary but civil, 7 who want
-- nothing to do with you, and 4 hostile (HN_Defend.hostile), of whom 1 kills on sight.
-- Stance.nature says which, for the tests and the list.
--
-- A challenge, and how it ends. Told to stop, you have Stance.CHAL_MS. Step back out of their
-- room, or put the weapon away if that is what they asked, and they say so and are easier with
-- you for a day (rec.met[you].calm). Stay, and each time counts Stance.PUSHED more, until they
-- back off themselves. Nothing here starts a fight.
--
-- The same toward each other, by what survivors see of one another (HN_Meet): greet, step
-- aside, tell somebody in their home to go. Fighting between them is P8.
--
-- Call rates. Toward you: once a second per survivor who sees you within Stance.LOOK_R tiles
-- (the flee job's rate, so that they answer as you walk up), about twenty compares; what shows
-- of you is read once for all of them, at most twice a second (nine game calls). Toward each
-- other: when a pair within Stance.PAIR_R tiles is looked at anyway (every 2 s). Words are only
-- made when the stance changes. For everybody else: two compares.
--
-- Data: st.stance[who] = { k, v, at, greeted, pushed, moveAt }; st.wary = { who, till, back }
-- while they stand and watch (their goal waits: Goals.busy); st.chal = { who, at, weapon,
-- gun } while a challenge stands. Saved: rec.met[who].calm.
--
-- Game calls (javap, 42.23): IsoPlayer getPrimaryHandItem, isAiming, isSneaking, isRunning,
-- isSprinting, getHumanVisual():getTotalBlood(), getBodyDamage():getOverallBodyHealth(),
-- getCurrentSquare; HandWeapon.isRanged, getType, getDisplayName.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Sense = require "HumanNature/HN_Sense"
local Traits = require "HumanNature/HN_Traits"
local Health = require "HumanNature/HN_Health"
local Panic = require "HumanNature/HN_Panic"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Fight = require "HumanNature/HN_Fight"
local Grey = require "HumanNature/HN_Grey"
local Grudge = require "HumanNature/HN_Grudge"
local Defend = require "HumanNature/HN_Defend"
local Meet = require "HumanNature/HN_Meet"
local Talk = require "HumanNature/HN_Talk"

local Stance = {}
HN.Stance = Stance

Stance.ON = true
-- who they are
Stance.MID = 25                      -- how uneasy the middle of the road is about a stranger
Stance.SCALE = 0.65                  -- per point of warmth
Stance.LEAST, Stance.MOST = 0, 50
Stance.WARMTH = { trust = 1, kindness = 0.6, caution = -0.6, loner = -0.8 } -- per point over 50
-- the lines
Stance.EASE, Stance.SHUN, Stance.ALARM = 10.5, 35, 60
Stance.GREY = 4
-- what shows
Stance.MELEE, Stance.GUN, Stance.RAISED = 8, 14, 20
Stance.BLOOD, Stance.BLOOD_FULL = 10, 5 -- so much for this much blood or more (the game's sum over the body)
Stance.RUSH, Stance.CREEP, Stance.TOP = 8, 8, 4
Stance.WEAK, Stance.WEAK_HP = -8, 60
Stance.HOME, Stance.NIGHT = 30, 5
Stance.SCARED, Stance.HURT, Stance.ARMED = 6, 6, -4
Stance.HELD, Stance.HELD_MOST = 0.8, 40 -- per point held against you
Stance.KNOWN, Stance.KNOWN_MOST = -2, -10 -- per meeting after the first
Stance.CALM, Stance.CALM_MIN = -12, 24 * 60
Stance.PUSHED = 10
Stance.HANDS = -15                   -- (v0.2.111) hands up
Stance.OWN_WEAPON = 4                -- a survivor's weapon in the hand: everybody has one there
-- what they do
Stance.LOOK_R = 20
Stance.PAIR_R = 6
Stance.ROOM, Stance.ROOM_PER = 1.2, 1 / 12 -- the room they want: tiles, and more per point
Stance.WATCH = 4                     -- they start to watch this far outside it
Stance.WATCH_MS, Stance.WATCH_REST = 8000, 30000
Stance.CHAL_MS = 5000
Stance.GREET_R = 10
Stance.OFF = 10                      -- moving off: this far
Stance.OFF_MS = 15000                -- and again no sooner than this
Stance.STEADY = 60                   -- nerve from which an armed one stands their ground
Stance.addHook = nil                 -- fn(rec, st, who) -> points on top, words
Stance.test = nil                    -- a test's stand-in stance for you
Stance.testYou = nil                 -- a test's stand-in for what shows of you (fields of "you")
Stance.last = nil                    -- the last thing done about anybody, for tests: { id, who, did }

---------------------------------------------------------------------------
-- Who they are
---------------------------------------------------------------------------

function Stance.warmth(rec)
    local w = 0
    for what, by in pairs(Stance.WARMTH) do w = w + (Traits.personality(rec, what) - 50) * by end
    return w
end
-- How uneasy any stranger makes them. The hook for traits.
function Stance.base(rec)
    local v = Stance.MID - Stance.warmth(rec) * Stance.SCALE
    if v < Stance.LEAST then return Stance.LEAST end
    if v > Stance.MOST then return Stance.MOST end
    return v
end
-- What a stranger would call them: "kills", "takes", "open", "wary" or "shuns".
function Stance.nature(rec)
    if Defend.hostile(rec) then return Defend.kills(rec) and "kills" or "takes" end
    local v = Stance.base(rec)
    if v < Stance.EASE then return "open" end
    if v >= Stance.SHUN then return "shuns" end
    return "wary"
end
Stance.NATURES = { open = "open with strangers", wary = "wary of strangers, but civil", shuns = "wants nothing to do with strangers",
    takes = "takes what they can from those weaker", kills = "kills on sight, if they think they would win" }

---------------------------------------------------------------------------
-- What shows
---------------------------------------------------------------------------

local you = { at = nil }
local function readYou(player, now)
    if you.at ~= nil and now - you.at < 500 and you.p == player then return you end
    you.at, you.p = now, player
    local w = player:getPrimaryHandItem()
    you.weapon, you.name = nil, nil
    if w ~= nil and instanceof(w, "HandWeapon") and w:getType() ~= "BareHands" then
        you.weapon = w:isRanged() and "gun" or "melee"
        you.name = w
    end
    you.raised = you.weapon ~= nil and player:isAiming() == true
    you.fast = player:isRunning() == true or player:isSprinting() == true
    you.creep = player:isSneaking() == true
    you.hands = HN.Signs ~= nil and HN.Signs.handsUp(player, now) -- (v0.2.111: up: no weapon in them that counts)
    if you.hands then you.weapon, you.name, you.raised, you.fast = nil, nil, false, false end
    you.blood = HN.tryOnce("stance.blood", function() return player:getHumanVisual():getTotalBlood() end) or 0
    you.hp = HN.tryOnce("stance.health", function() return player:getBodyDamage():getOverallBodyHealth() end) or 100
    local _, b = Places.buildingOf(player:getCurrentSquare())
    you.b = b
    return you
end
Stance.you = readYou

-- The sum. "s" is what shows of the other: weapon, raised, fast, creep, blood, hp, b. d: how far
-- off. closing: coming nearer. Fills parts (reused) and returns the number and the weapon's share.
local pv, pw, pn = {}, {}, 0
local function add(v, words)
    if v == 0 then return 0 end
    pn = pn + 1
    pv[pn], pw[pn] = v, words
    return v
end
function Stance.weigh(body, rec, st, who, s, d, closing, other)
    pn = 0
    local v = Stance.base(rec)
    local w = 0
    if s.weapon == "gun" then w = add(Stance.GUN, "a gun in the hand")
    elseif s.weapon ~= nil then w = add(other and Stance.OWN_WEAPON or Stance.MELEE, "a weapon in the hand") end
    if s.raised then w = w + add(Stance.RAISED, "held up") end
    v = v + w
    if (s.blood or 0) > 0 then v = v + add(Stance.BLOOD * math.min(1, s.blood / Stance.BLOOD_FULL), "covered in blood") end
    if s.fast and closing then v = v + add(Stance.RUSH, "running at them") end
    if s.hands then v = v + add(Stance.HANDS, "with their hands up") end
    if s.creep then v = v + add(Stance.CREEP, "creeping about") end
    if d < 2 then v = v + add(Stance.TOP, "right on top of them") end
    if (s.hp or 100) < Stance.WEAK_HP then v = v + add(Stance.WEAK, "badly hurt") end
    if s.b ~= nil and rec.home ~= nil and rec.home.b == s.b then v = v + add(Stance.HOME, "in their home") end
    if Sense.day < 0.3 then v = v + add(Stance.NIGHT, "at night") end
    if Panic.scared(st) then v = v + add(Stance.SCARED, "frightened already") end
    if rec.hp ~= nil and Health.overall(rec) < 70 then v = v + add(Stance.HURT, "hurt themselves") end
    if Fight.weapon(rec.id, body) ~= nil then v = v + add(Stance.ARMED, "armed themselves") end
    local held = Grudge.level(rec, who)
    if held > 0 then v = v + add(math.min(Stance.HELD_MOST, held * Stance.HELD), "what was done to them") end
    local m = Meet.met(rec, who)
    if m ~= nil then
        if (m.n or 1) > 1 then v = v + add(math.max(Stance.KNOWN_MOST, (m.n - 1) * Stance.KNOWN), "a face they know") end
        if m.calm ~= nil and Places.now() - m.calm < Stance.CALM_MIN then v = v + add(Stance.CALM, "did as they asked before") end
    end
    local e = st.stance ~= nil and st.stance[who] or nil
    if e ~= nil and e.eased ~= nil then v = v + add(-e.eased, "who waved") end -- (v0.2.111)
    if e ~= nil and (e.pushed or 0) > 0 then v = v + add(e.pushed * Stance.PUSHED, "would not listen") end
    if Stance.addHook ~= nil then
        local n, words = Stance.addHook(rec, st, who)
        if n ~= nil then v = v + add(n, words or "something else") end
    end
    return v, w
end
-- The reasons of the sum just made, the two that weighed most.
function Stance.reason()
    local a, b
    for i = 1, pn do
        if a == nil or math.abs(pv[i]) > math.abs(pv[a]) then b = a; a = i
        elseif b == nil or math.abs(pv[i]) > math.abs(pv[b]) then b = i end
    end
    if a == nil then return "a stranger" end
    if b == nil then return "a stranger, " .. pw[a] end
    return "a stranger, " .. pw[a] .. ", " .. pw[b]
end

-- The stance for this number, their own lines blurred.
function Stance.kind(body, rec, st, v, player, now)
    local g = Grey.line(rec, st, "stance", Stance.GREY, now)
    if v < Stance.EASE + g then return "ease" end
    if v < Stance.SHUN + g then return "wary" end
    if v < Stance.ALARM + g then return "shun" end
    if player == nil then return "afraid" end
    return Defend.choose(body, rec, st, player, now) == "fight" and "against" or "afraid"
end

local function entry(st, who)
    if st.stance == nil then st.stance = {} end
    local e = st.stance[who]
    if e == nil then
        e = { pushed = 0 }
        st.stance[who] = e
    end
    return e
end

Stance.entry = entry

local function room(v)
    if v < Stance.EASE then return 0 end
    return Stance.ROOM + v * Stance.ROOM_PER
end
Stance.room = room

---------------------------------------------------------------------------
-- What they do
---------------------------------------------------------------------------

local function did(rec, who, what) Stance.last = { id = rec.id, who = who, did = what, at = HN.now() } end

local function say(rec, st, body, thought)
    Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st)))
end

-- A greeting: what they say depends on the hour and on whether they know the face. Said over
-- their head, and heard no further than a quiet word (the noise a whisper made before).
function Stance.greet(body, rec, st, who)
    if HN.Signs ~= nil and HN.tryOnce("signs.greet", HN.Signs.greet, body, rec, st, who) == true then -- (v0.2.111)
        did(rec, who, "greet")
        HN.dlog(Store.fullName(rec) .. " waves")
        return
    end
    local can = { "greet" }
    local m = Meet.met(rec, who)
    if m ~= nil and (m.n or 1) > 1 then can = { "again", "again" } end
    local h = HN.hourOfDay()
    if h >= 5 and h < 11 then can[#can + 1] = "morning" elseif h >= 18 and h < 23 then can[#can + 1] = "evening" end
    say(rec, st, body, can[ZombRand(#can) + 1])
    HN.Sound.make(body, rec, st, "whisper", HN.now(), body:getX(), body:getY(), math.floor(body:getZ()), false)
    did(rec, who, "greet")
    HN.dlog(Store.fullName(rec) .. " says hello")
end

-- Stop and watch. What they were doing waits (Goals.busy), a walk they were sent on is kept.
local function watch(body, rec, st, who, now)
    local w = st.wary
    if w == nil then
        w = { who = who, till = now + Stance.WATCH_MS }
        local g = st.goal
        if g ~= nil then
            g.paused = true
            Goals.stopUse(g)
        elseif rec.goalX ~= nil then w.back = { x = rec.goalX, y = rec.goalY, z = rec.goalZ } end
        st.wary = w
        if rec.goalX ~= nil then
            Walk.halt(body, rec)
            HN.tryOnce("stance.stop", function() body:setMoving(false) end)
        end
    end
    return w
end

Stance.watch = watch

-- They stop watching, and go on. keep = true: no walk is given (somebody else takes over);
-- the walk that waited is returned.
function Stance.release(body, rec, st, now, keep)
    local w = st.wary
    if w == nil then return nil end
    st.wary = nil
    st.waryRest = (now or HN.now()) + Stance.WATCH_REST
    if keep then return w.back end
    if w.back ~= nil and rec.goalX == nil and st.goal == nil and st.down == nil and not Goals.urgent(st) then
        Walk.go(body, rec, st, w.back.x, w.back.y, w.back.z, nil, nil, "on after watching you")
    end
    return nil
end

local function face(body, x, y)
    if HN.dist2(body:getX(), body:getY(), x, y) > 0.01 then HN.tryOnce("stance.face", function() body:faceLocationF(x, y) end) end
end

-- Walk to a free spot further from (px, py), about "by" tiles on. False: nowhere to go.
local function stepOff(body, rec, st, px, py, by, why)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local dx, dy = x - px, y - py
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.01 then dx, dy, d = 1, 0, 1 end
    dx, dy = dx / d, dy / d
    for i = 0, 2 do -- straight away, then to either side
        local a = i == 0 and 0 or (i == 1 and 0.9 or -0.9)
        local c, s = math.cos(a), math.sin(a)
        local sq = Body.findFreeSquare(math.floor(x + (dx * c - dy * s) * by), math.floor(y + (dx * s + dy * c) * by), z, 0, 1)
        if sq ~= nil then
            local far = math.sqrt(HN.dist2(sq:getX() + 0.5, sq:getY() + 0.5, px, py))
            if far > d + by * 0.4 and HN.Outside.line(z, math.floor(x), math.floor(y), sq:getX(), sq:getY()) ~= 2 then
                Walk.go(body, rec, st, sq:getX(), sq:getY(), z, nil, nil, why)
                return true
            end
        end
    end
    return false
end

local function unchallenge(body, rec, st)
    local c = st.chal
    st.chal = nil
    if c ~= nil and c.gun and Defend.gunThreat ~= nil then HN.tryOnce("stance.gunAway", Defend.gunThreat, body, rec, st, false) end
end

-- Whatever they were doing about you is over (a talk starts). Returns the walk that waited.
function Stance.drop(body, rec, st, now)
    if st.chal ~= nil then unchallenge(body, rec, st) end
    return Stance.release(body, rec, st, now, true)
end

-- Picked for a one-press test: no more watching you for three minutes, or every test would
-- find them busy with that.
function Stance.standBy(body, rec, st)
    local now = HN.now()
    if st.wary ~= nil or st.chal ~= nil then
        Stance.drop(body, rec, st, now)
        if body ~= nil and rec.goalX ~= nil then Walk.halt(body, rec) end
    end
    st.offUntil = now + 180000
end

local function atHome(body, rec)
    if rec.home == nil then return false end
    local _, b = Places.buildingOf(body:getCurrentSquare())
    return b == rec.home.b
end

-- Somebody inside the room they want: step back, or tell them to stop there.
local function tooNear(body, rec, st, who, s, e, px, py, r, k, now)
    local w = watch(body, rec, st, who, now)
    w.till = now + Stance.WATCH_MS
    if e.calmAt ~= nil and now - e.calmAt < Stance.WATCH_REST then return face(body, px, py) end -- (you have just done as they asked)
    if st.chal ~= nil then return end -- (told already: Stance.update sees what comes of it)
    if rec.goalX ~= nil then return end -- (on the way back a step)
    local stands = k == "against" or atHome(body, rec)
        or (Fight.weapon(rec.id, body) ~= nil and Traits.personality(rec, "nerve") >= Stance.STEADY + Grey.own(rec, st, "stance.stands") * 10)
    if not stands and stepOff(body, rec, st, px, py, r + 1.5 - math.sqrt(HN.dist2(body:getX(), body:getY(), px, py)) + 1, "gives you room") then
        did(rec, who, "room")
        HN.dlog(Store.fullName(rec) .. " keeps a few tiles off")
        return
    end
    face(body, px, py)
    st.chal = { who = who, at = now, weapon = s.weapon ~= nil, r = r }
    if k == "against" and Defend.gunThreat ~= nil then
        st.chal.gun = true
        HN.tryOnce("stance.gunUp", Defend.gunThreat, body, rec, st, true)
    end
    say(rec, st, body, st.chal.weapon and "putaway" or "keepoff")
    if HN.Signs ~= nil then HN.Signs.show(body, rec, st, "stop") end -- (v0.2.111: with a hand up)
    did(rec, who, "challenge")
    HN.log(Store.fullName(rec) .. " tells you to " .. (st.chal.weapon and "put that away" or "stop there") .. ": " .. Stance.reason())
end

-- A challenge stands: did you do as told?
local function answered(body, rec, st, e, s, d, now)
    local c = st.chal
    local gone = d > c.r + 1
    if gone or s.hands or (c.weapon and s.weapon == nil) then
        unchallenge(body, rec, st)
        e.pushed, e.calmAt = 0, now
        local m = Meet.face(rec, c.who, Places.now())
        m.calm = Places.now()
        say(rec, st, body, "easier")
        did(rec, c.who, "calm")
        HN.log(Store.fullName(rec) .. " is easier with you: you " .. (gone and "backed off" or s.hands and "put your hands up" or "put it away") .. " when asked")
        return true
    end
    if now - c.at >= Stance.CHAL_MS then
        unchallenge(body, rec, st)
        e.pushed = math.min(4, (e.pushed or 0) + 1)
        if e.pushed >= 2 and s.b ~= nil and rec.home ~= nil and rec.home.b == s.b and st.warn == nil and st.foe == nil and st.away == nil then
            -- (v0.2.114) in their home, told twice: they face you over it (HN_Defend has the rest)
            st.warn = { who = c.who, at = now, home = true }
            say(rec, st, body, "getout")
            if Defend.gunThreat ~= nil then HN.tryOnce("stance.gunUp", Defend.gunThreat, body, rec, st, true) end
            HN.log(Store.fullName(rec) .. " faces you: you were told twice to get out of their home")
        end
        HN.dlog(Store.fullName(rec) .. " asked and you did not listen (" .. e.pushed .. ")")
        return true
    end
    return false
end

-- The one-press tests are about other things: while one runs they take no notice of anybody.
-- Not so this file's own tests, and those that watch ordinary life (RT.inPlay).
function Stance.quiet()
    return Stance.test == nil and Stance.testYou == nil and not HN.RT.inPlay and HN.RT.testBusy()
end

-- Toward you. Once a second for a survivor who sees you (HN_Runtime, after the flee job).
function Stance.update(body, rec, st, now)
    if not st.seesPlayer and st.wary == nil and st.chal == nil then return end
    if not Stance.ON or st.talk ~= nil then return end
    local RT = HN.RT
    if st.offUntil ~= nil and now < st.offUntil and Stance.testYou == nil and not HN.RT.inPlay then return end
    if Stance.quiet() then -- (the other tests are about other things)
        if st.wary ~= nil then Stance.release(body, rec, st, now) end
        if st.chal ~= nil then unchallenge(body, rec, st) end
        return
    end
    local player = getSpecificPlayer(0)
    if player == nil or player:isDead() then return end
    if Goals.urgent(st) or st.asleep or st.swinging or st.treat ~= nil or st.meal ~= nil or st.help ~= nil or st.tended ~= nil then
        -- (something that comes first has them)
        if st.wary ~= nil then Stance.release(body, rec, st, now) end
        if st.chal ~= nil then unchallenge(body, rec, st) end
        return
    end
    local px, py = player:getX(), player:getY()
    local x, y = body:getX(), body:getY()
    local d = math.sqrt(HN.dist2(x, y, px, py))
    if not st.seesPlayer or d > Stance.LOOK_R or math.floor(player:getZ()) ~= math.floor(body:getZ()) then
        if st.chal ~= nil then unchallenge(body, rec, st) end
        if st.wary ~= nil and rec.goalX == nil then Stance.release(body, rec, st, now) end
        return
    end
    local who = Grudge.key(player)
    if HN.Party ~= nil and HN.Party.with(rec, who) then -- (v0.2.113: you are together: nothing to size up)
        if st.chal ~= nil then unchallenge(body, rec, st) end
        if st.wary ~= nil and now >= st.wary.till then Stance.release(body, rec, st, now) end
        local e = entry(st, who)
        e.k, e.greeted = "ease", true
        return
    end
    local s = Stance.testYou or readYou(player, now)
    local e = entry(st, who)
    local closing = e.d ~= nil and e.d - d > 0.4
    e.d = d
    local v = Stance.weigh(body, rec, st, who, s, d, closing)
    local k = Stance.test or Stance.kind(body, rec, st, v, player, now)
    if k ~= e.k then
        e.why = Stance.reason()
        HN.dlog(Store.fullName(rec) .. " is " .. (k == "ease" and "at ease with you" or k == "shun" and "set on keeping away from you" or k .. (k == "against" and " you" or k == "afraid" and " of you" or " of you")) .. ": " .. e.why .. " (" .. HN.round(v) .. ")")
        e.k = k
    end
    e.v, e.at = v, now
    if st.chal ~= nil and not answered(body, rec, st, e, s, d, now) then
        face(body, px, py)
        return
    end
    if k == "ease" then
        if st.wary ~= nil and (st.wary.hold == nil or now >= st.wary.hold) then Stance.release(body, rec, st, now) end -- (hold: they were asked to stay, HN_Signs)
        if not e.greeted and d <= Stance.GREET_R then
            e.greeted = true
            Stance.greet(body, rec, st, who)
        end
        return
    end
    if (k == "afraid") and d <= Stance.LOOK_R * 0.6 then
        Stance.release(body, rec, st, now, true)
        st.away = { who = who, at = now, legAt = now }
        Defend.startAway(body, rec, st, px, py, now, d < Defend.NEAR and 1 or 0)
        did(rec, who, "away")
        HN.log(Store.fullName(rec) .. " gets away from you: " .. Stance.reason())
        return
    end
    if Goals.fixed(st) or (st.goal ~= nil and (st.goal.useAt ~= nil or st.goal.lying ~= nil)) then return end -- (at a tap, in bed: they finish)
    local r = room(v)
    if k == "shun" and d <= r + Stance.WATCH and (e.moveAt == nil or now - e.moveAt >= Stance.OFF_MS) and not atHome(body, rec) then
        e.moveAt = now
        watch(body, rec, st, who, now)
        if not e.told then
            e.told = true
            say(rec, st, body, "walkon")
        end
        if stepOff(body, rec, st, px, py, Stance.OFF, "moves off from you") or stepOff(body, rec, st, px, py, Stance.OFF / 2, "moves off from you") then
            did(rec, who, "off")
            HN.log(Store.fullName(rec) .. " wants nothing to do with you and moves off: " .. Stance.reason())
            return
        end
    end
    if d < r then return tooNear(body, rec, st, who, s, e, px, py, r, k, now) end
    if st.wary ~= nil then
        if rec.goalX ~= nil then return end -- (still on the step back)
        if now >= st.wary.till then return Stance.release(body, rec, st, now) end
        face(body, px, py)
        return
    end
    -- you are coming: they stop and look
    if d <= r + Stance.WATCH and (closing or d < r + 1) and (st.waryRest == nil or now >= st.waryRest) and st.fetch == nil then
        watch(body, rec, st, who, now)
        face(body, px, py)
        did(rec, who, "watch")
        HN.dlog(Store.fullName(rec) .. " stops and watches you")
    end
end

-- Will they talk to you? nil: yes. "wont", or "weapon": not with that in your hand.
function Stance.refuses(body, rec, st, player)
    if not Stance.ON or Stance.test == "ease" or Stance.quiet() then return nil end
    if HN.Party ~= nil and HN.Party.with(rec, Grudge.key(player)) then return nil end
    local s = Stance.testYou or readYou(player, HN.now())
    local v, w = Stance.weigh(body, rec, st, Grudge.key(player), s, 3, false)
    local line = Stance.SHUN + Grey.line(rec, st, "stance", Stance.GREY, HN.now())
    if v < line then return nil end
    if v - w < line then return "weapon" end
    return "wont"
end

---------------------------------------------------------------------------
-- Toward each other
---------------------------------------------------------------------------

local them = {}
function Stance.meets(body, rec, st, oid, obody, ost, d, ob)
    if not Stance.ON or st.talk ~= nil or st.wary ~= nil or Goals.busy(st) or st.asleep or ost.asleep or st.swinging or st.meal ~= nil then return end
    if Stance.quiet() then return end
    if HN.Party ~= nil and HN.Party.with(rec, oid) then -- (v0.2.113)
        local e = entry(st, oid)
        e.k, e.greeted = "ease", true
        return
    end
    local h = Fight.held[oid]
    them.weapon = h ~= nil and (h.gun and "gun" or "melee") or nil
    them.raised = HN.Gun ~= nil and HN.Gun.out[oid] == true and (ost.foe ~= nil or ost.feud ~= nil)
    them.b = ob
    local e = entry(st, oid)
    local closing = e.d ~= nil and e.d - d > 0.5
    e.d = d
    local v = Stance.weigh(body, rec, st, oid, them, d, closing, true)
    local k = Stance.kind(body, rec, st, v, nil, HN.now())
    if k ~= e.k then
        e.k, e.why = k, Stance.reason()
        HN.dlog(Store.fullName(rec) .. " is " .. (k == "ease" and "at ease with " or k == "afraid" and "afraid of " or k == "shun" and "set on keeping away from " or "wary of ") .. Store.fullName(Store.get(oid)) .. ": " .. e.why .. " (" .. HN.round(v) .. ")")
    end
    e.v, e.at = v, HN.now()
    if k == "ease" then
        if not e.greeted then
            e.greeted = true
            Stance.greet(body, rec, st, oid)
        end
        return
    end
    local now = HN.now()
    if them.b ~= nil and rec.home ~= nil and rec.home.b == them.b and atHome(body, rec) then
        if e.toldAt == nil or now - e.toldAt >= Stance.OFF_MS then
            e.toldAt = now
            face(body, obody:getX(), obody:getY())
            say(rec, st, body, "keepoff")
            did(rec, oid, "challenge")
            HN.log(Store.fullName(rec) .. " tells " .. Store.fullName(Store.get(oid)) .. " to get out of their home")
        end
        return
    end
    -- standing about with nothing to do: they give each other room
    if d < room(v) and rec.goalX == nil and st.goal == nil and (e.moveAt == nil or now - e.moveAt >= Stance.OFF_MS) then
        e.moveAt = now
        if stepOff(body, rec, st, obody:getX(), obody:getY(), k == "wary" and 3 or 6, "keeps clear of somebody") then did(rec, oid, "room") end
    end
end
Meet.nearHook = Stance.meets
Meet.NEAR_HOOK_R = Stance.PAIR_R

---------------------------------------------------------------------------
-- For the list, the tests
---------------------------------------------------------------------------

function Stance.toward(st, who)
    local e = st.stance ~= nil and st.stance[who] or nil
    return e ~= nil and e.k or nil, e
end

function Stance.describe(rec, st, who)
    local out = {}
    local k, e = Stance.toward(st or {}, who)
    if k ~= nil then out[1] = "Toward you: " .. (k == "ease" and "at ease" or k == "shun" and "keeps away" or k) .. ": " .. tostring(e.why) end
    return out
end

-- A new meeting: they may greet again (HN_Sense: you come into view after an hour or more).
Meet.againHook = function(rec, key)
    local st = HN.RT.walk[rec.id]
    local e = st ~= nil and st.stance ~= nil and st.stance[key] or nil
    if e ~= nil then e.greeted, e.told, e.pushed, e.waved, e.eased = nil, nil, 0, nil, nil end
end
-- (the whispered "hey" used to come every time you came into view: nothing says it any more)
Sense.onNotice = nil

function Stance.reset() you.at = nil end

return Stance
