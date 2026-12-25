-- HN_Feud.lua (v0.2.114, interaction-plan.md P8): survivors falling out with each other.
--
-- People do not attack strangers for nothing. What can start it (Feud.think, over the people they
-- see near):
--   grudge   what they hold against that person (HN_Grudge, as they hold it against you), in steps:
--            from Feud.WORDS they say so; from Feud.FISTS they square up and shove; from
--            Feud.ARMS they use what they carry
--   need     starving or parched with nothing on them, and little enough kindness or honesty in
--            the way: a demand
--   home     somebody in their home who was told to go and did not
--   nature   one in ten takes what they can from those weaker: a demand, not a blow. The rare few
--            who kill on sight give no warning, and still weigh the odds
-- One gate before any first blow: a warning, Feud.WARN_MS to answer it (the rare few apart), and
-- the same weighing as when you strike them (Defend.weigh: temper, nerve, weapons, health, build,
-- anger), with who stands beside each of them on top. Losing odds: nothing starts.
--
-- What the one who is warned does (Feud.answer), a moment later, by the same weighing from their
-- side: a demand is met (they put down food and drink they carry, about half, and go) or refused;
-- told to leave a home, they leave; faced over a grudge, they stand up to it or get away.
--
-- The fight is the one people have with you, by the same rules and the same moves: a swing within
-- reach, a gun from further off, a shove with empty hands; hurt enough they think again and get
-- away; it ends when the other is down, gone, or has run. Blows wound by the rules a survivor
-- already has (HN_Health). A demand or a warning that is answered ends there.
--
-- Afterwards. The one struck holds it against the other, unless they began it (Bond.sawStart);
-- so does whoever saw it, by a share. And whoever saw it acts by their own nature and by what the
-- two are to them (Feud.sees): somebody they travel or live with, or are fond of, they stand by;
-- a kind and steady one may step in for a stranger; the timid leave; most keep out of it.
-- Those you travel with stand by you the same way when a survivor comes at you.
-- The hurt are seen to by whoever cares (HN_Tend).
--
-- Whose is it? (Feud.mayTake) A house nobody lives in is there to be searched. One they know is
-- somebody's home (HN_Meet: they have seen them in it) is left alone by all but the desperate and
-- the unkind. Seen at it by the one who lives there, it is held against them. The same for you,
-- both ways: a house they have seen you in time and again counts as yours; and what you take from
-- somebody's home while they watch (HN_TheftWatch) they tell you to put back, hold against you,
-- and the second time face you over.
--
-- State, for the session: st.feud = { w = who, mode = "warn" | "fight" | "away", kind = "demand",
-- "home", "grudge", "off", "struck", "side", at, why, hostile, fists }. Goals.urgent asks for it.
--
-- All numbers are Joe's to change. Hooks: Feud.reason (fn(rec, st, o, ost, d) -> kind, points: a
-- reason of an add-on's own).
--
-- Call rate: Feud.think every Feud.THINK_MS per survivor who sees somebody, over those within
-- Feud.LOOK_R: compares, and the weighing only where there is a reason. A fight: four times a
-- second, only for the two in it, as with you. Nobody with anything against anybody: one table
-- read. A blow: once, over the bodies about.
--
-- Game calls: those of HN_Fight, HN_Gun and HN_Bump; IsoGameCharacter.CanSee.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Panic = require "HumanNature/HN_Panic"
local Grey = require "HumanNature/HN_Grey"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Bag = require "HumanNature/HN_Bag"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Bump = require "HumanNature/HN_Bump"
local Fight = require "HumanNature/HN_Fight"
local Flee = require "HumanNature/HN_Flee"
local Grudge = require "HumanNature/HN_Grudge"
local Defend = require "HumanNature/HN_Defend"
local Gun = require "HumanNature/HN_Gun"
local Meet = require "HumanNature/HN_Meet"
local Talk = require "HumanNature/HN_Talk"
local Stance = require "HumanNature/HN_Stance"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"

local Feud = {}
HN.Feud = Feud

Feud.ON = true
Feud.THINK_MS = 2500
Feud.LOOK_R = 9
Feud.WORDS, Feud.FISTS, Feud.ARMS = 8, 20, 40 -- held against somebody: what it comes to
Feud.WORDS_MIN = 360                    -- game minutes between tellings-off
Feud.COOL_MIN = 12 * 60                 -- ... and between one falling out and the next with the same person
Feud.GREY = 10
Feud.SIDE = 8                           -- the weighing: each one who would stand beside them
Feud.DEMAND = 14                        -- a demand out of need: over this
Feud.NEEDY, Feud.UNKIND, Feud.UNTRUE = 12, 0.5, 0.3 -- for it: each level of hunger or thirst over 2; each point of kindness and of honesty under 50
Feud.FOLD = 4                           -- they give in when their own weighing is under this
Feud.SHARE = 0.5                        -- ... and put down this much of their food and drink
Feud.WARN_MS = 6000
Feud.ANSWER_MS = 1800
Feud.LEAVE_MS = 9000                    -- told to go out of a home: this long, then a warning
Feud.OFF_R = 7                          -- this far off: they went
Feud.BACK_R, Feud.BACK_MS = 7, 3000
Feud.AWAY_R, Feud.LEG_MS = 15, 4000
Feud.LOST_MS = 9000
Feud.SLOW_R = 2.6                       -- the last steps at a walk
Feud.STEP_IN = 12                       -- standing by somebody: harder than one's own fight by this ...
Feud.LIKE = 0.8                         -- ... easier by each point they think more of the one than of the other
Feud.STEAL_NEED = 3                     -- hunger or thirst from which anybody takes from a home
Feud.STEAL_KIND = 25                    -- kindness under which they do anyway
Feud.STOLEN = 6                         -- held against somebody seen taking from a home
-- (v0.3.5; suggested, for Joe to change) friends do not go through the cupboards of your base,
-- asked to look around or not. false: they may, as before.
Feud.BASE_OFF = true
Feud.BASE_HOURS = 6                      -- so many hours spent in a house: your base, whoever is with you is told
Feud.LIVES_N, Feud.LIVES_MIN = 4, 180   -- seen in a house so often over so many game minutes: they live there
Feud.reason = nil
Feud.tactic = nil                       -- (T7, HN_Skirmish) fn(body, rec, st, target, f, key, d, sees, now) -> true: that was this look of the fight
Feud.testing = nil                      -- a test: only these take part { id = true }
Feud.last = nil                         -- the last thing that happened, for tests: { id, w, what, why }
Feud.log = nil                          -- (a test's list of them)

local function nm(id) local r = Store.get(id) return r ~= nil and Store.fullName(r) or "somebody" end
local function did(id, w, what, why)
    Feud.last = { id = id, w = w, what = what, why = why, at = HN.now() }
    if Feud.log ~= nil then Feud.log[#Feud.log + 1] = Feud.last end
end
local function face(body, x, y)
    if HN.dist2(body:getX(), body:getY(), x, y) > 0.01 then HN.tryOnce("feud.face", function() body:faceLocationF(x, y) end) end
end
local function say(rec, st, body, thought) Talk.say(rec.id, body, Talk.wording(thought, Talk.manner(rec, st))) end
local function halt(body, rec)
    if rec.goalX == nil then return end
    Walk.halt(body, rec)
    HN.tryOnce("feud.halt", function() body:setMoving(false) end)
    HN.tryOnce("feud.pace", Body.setPace, body, 0)
end

-- The one it is with: body, record, state; nil when they are gone.
function Feud.other(w)
    local b, r = HN.RT.bodies[w], Store.get(w)
    if b == nil or r == nil or not Body.isAlive(b) then return nil end
    return b, r, HN.RT.walkState(w)
end

-- Together: they travel, or live, with each other.
function Feud.together(a, bid)
    return Party.kin(a, bid)
end

-- Do they see the other? Asked of the game at most twice a second while it lasts; what the shared
-- look round knows counts too.
local function eye(body, st, w, ob, now)
    if st.ppl == nil then st.ppl = {} end
    local e = st.ppl[w]
    if e == nil then
        e = { at = now, since = now, x = ob:getX(), y = ob:getY(), z = math.floor(ob:getZ()) }
        st.ppl[w] = e
    end
    if e.eyeAt == nil or now - e.eyeAt >= 500 then
        e.eyeAt = now
        local d2 = HN.dist2(body:getX(), body:getY(), ob:getX(), ob:getY())
        if d2 < 9 or (d2 < 625 and body:CanSee(ob) == true) then
            e.at, e.x, e.y, e.z = now, ob:getX(), ob:getY(), math.floor(ob:getZ())
        end
    end
    return now - e.at <= 1200, e
end

---------------------------------------------------------------------------
-- The weighing
---------------------------------------------------------------------------

local function beside(rec, st, foe, now)
    local n, body = 0, HN.RT.bodies[rec.id]
    if st.ppl == nil or body == nil then return 0 end
    local x, y = body:getX(), body:getY()
    for id, e in pairs(st.ppl) do
        if id ~= foe and now - e.at <= Meet.FORGET_MS and HN.dist2(e.x, e.y, x, y) < 225 and (Feud.together(rec, id) or Bond.friend(rec, id)) then n = n + 1 end
    end
    return n
end

function Feud.read(body, rec, st, o, ost)
    local inp = {
        temper = Traits.personality(rec, "temper"), nerve = Traits.personality(rec, "nerve"), kindness = Traits.personality(rec, "kindness"),
        armed = false, theirWd = 0, yourWd = 0, theirHp = Health.overall(rec), yourHp = Health.overall(o),
        theirBody = (Skills.level(rec, "Strength") or 5) + (Skills.level(rec, "Fitness") or 5) / 2,
        yourBody = (Skills.level(o, "Strength") or 5) + (Skills.level(o, "Fitness") or 5) / 2,
        anger = Grudge.level(rec, o.id), scared = Panic.scared(st),
    }
    local h = Fight.held[rec.id]
    if h ~= nil and h.item ~= nil then
        inp.armed = true
        pcall(function() inp.theirWd = h.item:getMaxDamage() end)
    end
    local wd = Defend.gunArms ~= nil and Defend.gunArms(rec) or nil
    if wd ~= nil and wd > inp.theirWd then inp.armed, inp.theirWd = true, wd end
    -- (what shows of the other: what is in their hand)
    local oh = Fight.held[o.id]
    if oh ~= nil and oh.item ~= nil then
        if oh.gun then inp.yourWd = Defend.GUN_WD else pcall(function() inp.yourWd = oh.item:getMaxDamage() end) end
    end
    return inp
end

-- "fight" or "away", why, and the score. more: points on top.
function Feud.choose(body, rec, st, o, ost, now, more)
    local score, parts = Defend.weigh(Feud.read(body, rec, st, o, ost))
    local mine, theirs = beside(rec, st, o.id, now), beside(o, ost, rec.id, now)
    if mine ~= theirs then
        local v = (mine - theirs) * Feud.SIDE
        parts[#parts + 1] = { v = v, fight = "somebody beside them", away = "outnumbered" }
        score = score + v
    end
    score = score + (more or 0)
    local fight = Grey.over(rec, st, "feud", score, Feud.GREY, now)
    return fight and "fight" or "away", string.gsub(Defend.reason(parts, fight), "than you", "than them"), score
end

---------------------------------------------------------------------------
-- Beginning, and ending
---------------------------------------------------------------------------

-- Whatever they were at waits.
local function drop(body, rec, st)
    if st.wary ~= nil or st.chal ~= nil then Stance.drop(body, rec, st, HN.now()) end
    if st.goal ~= nil then
        st.goal.paused = true
        Goals.stopUse(st.goal)
    end
end

local function warn(body, rec, st, w, kind, why, now, line, more)
    drop(body, rec, st)
    halt(body, rec)
    st.feud = { w = w, mode = "warn", kind = kind, at = now, why = why, hostile = more ~= nil and more.hostile or nil, fists = more ~= nil and more.fists or nil }
    local ob = HN.RT.bodies[w]
    if ob ~= nil then face(body, ob:getX(), ob:getY()) end
    say(rec, st, body, line)
    if HN.Signs ~= nil and kind ~= "grudge" then HN.Signs.show(body, rec, st, "stop") end
    if Defend.gunThreat ~= nil and (kind == "demand" or kind == "off") then HN.tryOnce("feud.gunThreat", Defend.gunThreat, body, rec, st, true) end
    did(rec.id, w, "warns", kind)
    HN.log(Store.fullName(rec) .. " faces " .. nm(w) .. " (" .. kind .. "): " .. why)
    -- the other answers, if they notice
    HN.RT.after(Feud.ANSWER_MS / 1000, function()
        local b, r, s = Feud.other(w)
        if b ~= nil and st.feud ~= nil and st.feud.w == w and st.feud.mode == "warn" then HN.tryOnce("feud.answer", Feud.answer, b, r, s, rec, body, st, kind, HN.now()) end
    end)
end
Feud.warn = warn

local function noted(rec, w)
    rec.fell = rec.fell or {}
    rec.fell[w] = Places.now()
end

-- It is over for this one.
function Feud.finish(body, rec, st, why)
    local f = st.feud
    if f == nil then return end
    st.feud = nil
    if f.hostile then rec.hosAt = Grudge.now() end
    noted(rec, f.w)
    if body ~= nil and body:getCurrentSquare() ~= nil then
        if Defend.gunEnd ~= nil and why ~= "zombies are a worse trouble" then -- (T7: then the gun stays where it is: HN_Gun has its own mind about those)
            HN.tryOnce("feud.gunEnd", Defend.gunEnd, body, rec, st) end
        if not st.swinging then halt(body, rec) end
        HN.tryOnce("feud.pace", Body.setPace, body, 0)
    end
    Goals.news(rec.id)
    did(rec.id, f.w, "ends", why)
    HN.log(Store.fullName(rec) .. " leaves " .. nm(f.w) .. " be: " .. why)
end

function Feud.away(body, rec, st, w, why, now)
    local ob = HN.RT.bodies[w]
    if Defend.gunEnd ~= nil then HN.tryOnce("feud.gunEnd", Defend.gunEnd, body, rec, st) end
    drop(body, rec, st)
    st.feud = { w = w, mode = "away", at = now, legAt = now, why = why }
    if st.down == nil and ob ~= nil then Defend.startAway(body, rec, st, ob:getX(), ob:getY(), now, 1) end
    did(rec.id, w, "away", why)
    HN.log(Store.fullName(rec) .. " gets away from " .. nm(w) .. ": " .. why)
end

function Feud.fightOn(body, rec, st, w, why, now, more)
    more = more or {}
    drop(body, rec, st)
    local first = st.feud == nil or st.feud.mode ~= "fight"
    st.feud = { w = w, mode = "fight", kind = more.kind or st.feud ~= nil and st.feud.kind or "struck", at = now, why = why, hostile = more.hostile, fists = more.fists, armed = Fight.weapon(rec.id, body) ~= nil }
    if more.began then Bond.started(rec.id) end
    if first then
        did(rec.id, w, "fights", why)
        HN.log(Store.fullName(rec) .. " comes at " .. nm(w) .. ": " .. why)
        if more.began then HN.tryOnce("feud.rally", Feud.rally, rec.id, w, now) end
    end
end

-- One begins it: those who are with the other, and see it, do not wait for a blow.
function Feud.rally(aid, vid, now)
    local ab, arec, ast = Feud.other(aid)
    local victim = Store.get(vid)
    if ab == nil or victim == nil then return end
    for oid, ob in pairs(HN.RT.bodies) do
        local r, s = Store.get(oid), HN.RT.walkState(oid)
        if oid ~= aid and oid ~= vid and r ~= nil and not s.asleep and Meet.sees(s, aid, now) and not Feud.together(r, aid)
            and (Feud.together(r, vid) or Bond.friend(r, vid)) and (Feud.testing == nil or Feud.testing[oid]) then
            HN.tryOnce("feud.sees", Feud.sees, ob, r, s, victim, ab, arec, ast, now, true, false)
        end
    end
end

---------------------------------------------------------------------------
-- The one who is warned
---------------------------------------------------------------------------

-- What they put down to be left alone: about half of what they have to eat and drink.
function Feud.toll(rec)
    local now, list = Needs.now(), {}
    local op = Pack.opener(rec)
    Carry.best(rec, function(x)
        if Pack.fill(x, now, op) ~= nil or x.cn ~= nil or (x.fp ~= nil and (x.fl or 0) > 0.05) then list[#list + 1] = x end
        return nil
    end)
    local out = {}
    for i = 1, math.ceil(#list * Feud.SHARE) do out[i] = list[i] end
    return out
end

-- rec is the one spoken to; o the one who faces them.
function Feud.answer(body, rec, st, o, obody, ost, kind, now)
    if st.asleep or st.down ~= nil or st.fleeing or st.feud ~= nil and st.feud.w ~= o.id then return nil end
    if st.talk ~= nil then Talk.finish(rec.id, "danger") end
    face(body, obody:getX(), obody:getY())
    local how, why, score = Feud.choose(body, rec, st, o, ost, now)
    Grudge.scare(rec, o.id, 8)
    if kind == "home" then
        Feud.away(body, rec, st, o.id, "told to get out of their home", now)
        return "leaves"
    end
    if kind == "demand" then
        local toll = Feud.toll(rec)
        if #toll > 0 and Grey.under(rec, st, "feud.fold", score - Feud.FOLD, Feud.GREY, now) then
            say(rec, st, body, "takeit")
            if HN.Signs ~= nil then HN.Signs.show(body, rec, st, "up") end
            for i = 1, #toll do Carry.drop(rec, toll[i]) end
            local n = Bag.leave(body, toll)
            Grudge.add(rec, o.id, 18, nil, { k = "struck", what = "robbing them" })
            Grudge.scare(rec, o.id, 15)
            HN.log(Store.fullName(rec) .. " puts down " .. n .. " thing(s) for " .. nm(o.id) .. " (" .. HN.round(score) .. ")")
            did(rec.id, o.id, "folds", why)
            local sq = body:getCurrentSquare()
            Feud.away(body, rec, st, o.id, "robbed", now)
            -- the other has what they wanted
            if ost.feud ~= nil and ost.feud.w == rec.id then
                Feud.finish(obody, o, ost, "they got what they asked for")
                Feud.collect(obody, o, ost, sq)
            end
            return "folds"
        end
        Grudge.add(rec, o.id, 12, nil, { k = "struck", what = "trying to rob them" })
        if how == "fight" then
            say(rec, st, body, "nochance")
            Feud.fightOn(body, rec, st, o.id, "they won't be robbed; " .. why, now)
            return "fights"
        end
        Feud.away(body, rec, st, o.id, "they won't be robbed, and won't stay", now)
        return "leaves"
    end
    if how == "fight" then
        say(rec, st, body, "comeon")
        Feud.fightOn(body, rec, st, o.id, "faced by them; " .. why, now)
        return "fights"
    end
    Feud.away(body, rec, st, o.id, "faced by them; " .. why, now)
    return "leaves"
end

-- What was put down is picked up (HN_Carry's errand, thing by thing).
function Feud.collect(body, rec, st, sq)
    if sq == nil then return end
    st.loot = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), till = HN.now() + 25000 }
end
local function collecting(body, rec, st, now)
    local l = st.loot
    if now > l.till or Goals.busy(st) and st.fetch == nil then st.loot = nil return end
    if st.fetch ~= nil then return end
    local sq = getCell():getGridSquare(l.x, l.y, l.z)
    local list = sq ~= nil and sq:getWorldObjects() or nil
    for i = 0, list ~= nil and list:size() - 1 or -1 do
        local wio = list:get(i)
        local item = wio:getItem()
        if item ~= nil and not Carry.claimed(wio, rec.id) and (instanceof(item, "Food") or item:getFluidContainer() ~= nil) and Carry.fits(rec, Carry.read(item)) then
            if Carry.fetch(body, rec, st, wio) then return end
        end
    end
    st.loot = nil
end

---------------------------------------------------------------------------
-- Is there a reason?
---------------------------------------------------------------------------

local function atHome(rec, body, e)
    if rec.home == nil or e.b ~= rec.home.b then return false end
    local _, b = Places.buildingOf(body:getCurrentSquare())
    return b == rec.home.b
end

-- Why rec would have it out with o now: the kind, words, and more ({ hostile, fists, kills }); nil.
function Feud.why(body, rec, st, o, ost, d, e, now)
    local cool = rec.fell ~= nil and rec.fell[o.id] or nil
    if cool ~= nil and Places.now() - cool < Feud.COOL_MIN then return nil end
    -- in their home, told to go, and still there
    local s = st.stance ~= nil and st.stance[o.id] or nil
    if atHome(rec, body, e) then
        if s ~= nil and s.toldAt ~= nil and s.homeAt == nil then s.homeAt = s.toldAt end
        if s ~= nil and s.homeAt ~= nil and now - s.homeAt >= Feud.LEAVE_MS then return "home", "in their home, and would not go" end
    elseif s ~= nil then s.homeAt = nil end
    -- their nature
    if Defend.isHostile(rec, st) and Fight.weapon(rec.id, body) ~= nil and not Bond.friend(rec, o.id) and (rec.hosAt == nil or Grudge.now() - rec.hosAt >= Defend.COOL_MIN) then
        if Defend.kills(rec) then return "kill", "they kill on sight", { hostile = true, kills = true } end
        if d <= Defend.HOSTILE_R then return "demand", "takes what they can", { hostile = true } end
    end
    -- need
    local lv = math.max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst"))
    if lv >= 3 and d <= 7 and not Bond.friend(rec, o.id) and Pack.food(rec) == nil then
        local v = (lv - 2) * Feud.NEEDY + (50 - Traits.personality(rec, "kindness")) * Feud.UNKIND + (50 - Traits.personality(rec, "honesty")) * Feud.UNTRUE
        if Grey.over(rec, st, "feud.need", v - Feud.DEMAND, 5, now) then return "demand", "desperate" end
    end
    -- what they hold against them
    local held = Grudge.level(rec, o.id) - Grudge.goodLevel(rec, o.id)
    if held >= Feud.ARMS then return "grudge", tostring(rec.gr[o.id].what) end
    if held >= Feud.FISTS then return "grudge", tostring(rec.gr[o.id].what), { fists = true } end
    if held >= Feud.WORDS then return "words", tostring(rec.gr[o.id].what) end
    if Feud.reason ~= nil then return HN.tryOnce("feud.reason", Feud.reason, rec, st, o, ost, d) end
    return nil
end

function Feud.think(body, rec, st, now)
    if st.ppl == nil or st.feud ~= nil or st.asleep or st.swinging or st.meal ~= nil or st.talk ~= nil or st.help ~= nil or st.tend ~= nil or st.tended ~= nil or Goals.urgent(st) then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    for id, e in pairs(st.ppl) do
        local d2 = HN.dist2(x, y, e.x, e.y)
        local far = Feud.LOOK_R
        if d2 <= Defend.KILLS_R * Defend.KILLS_R and now - e.at <= Meet.NEAR_MS * 2 and e.z == z and not Feud.together(rec, id) then
            local ob, o, ost = Feud.other(id)
            if ob ~= nil and ost.feud == nil and ost.down == nil and not Goals.zombieNear(st, now, x, y, Defend.ZOMBIE_R) then
                local kind, why, more = Feud.why(body, rec, st, o, ost, math.sqrt(d2), e, now)
                if kind ~= nil and (kind == "kill" or d2 <= far * far) then
                    if kind == "words" then
                        local said = rec.fell ~= nil and rec.fell["said" .. id] or nil
                        if said == nil or Places.now() - said >= Feud.WORDS_MIN then
                            rec.fell = rec.fell or {}
                            rec.fell["said" .. id] = Places.now()
                            face(body, e.x, e.y)
                            say(rec, st, body, "tellsoff")
                            did(rec.id, id, "words", why)
                            HN.log(Store.fullName(rec) .. " tells " .. nm(id) .. " what they think of them: " .. why)
                            return "words"
                        end
                    else
                        local how, by, score = Feud.choose(body, rec, st, o, ost, now, kind == "home" and 15 or 0)
                        if how == "fight" then
                            if kind == "kill" then
                                Feud.fightOn(body, rec, st, id, why .. "; " .. by, now, { hostile = true, began = true, kind = "kill" })
                                return "fights"
                            end
                            warn(body, rec, st, id, kind, why .. "; " .. by .. " (" .. HN.round(score) .. ")", now, kind == "demand" and "handover" or kind == "home" and "getout" or "squareup", more)
                            return "warns"
                        end
                        -- (they would lose: they leave it, and do not think of it again for a while)
                        if kind == "home" then Feud.away(body, rec, st, id, "somebody in their home who would not go; " .. by, now) return "away" end
                        noted(rec, id)
                    end
                end
            end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- While it lasts
---------------------------------------------------------------------------

local function warning(body, rec, st, f, ob, o, ost, d, sees, now)
    face(body, ob:getX(), ob:getY())
    if not sees or d > Feud.OFF_R or (f.kind == "home" and not atHome(rec, body, { b = select(2, Places.buildingOf(ob:getCurrentSquare())) })) then return Feud.finish(body, rec, st, "they went") end
    if ost.feud ~= nil and ost.feud.w == rec.id and ost.feud.mode == "fight" then return Feud.fightOn(body, rec, st, f.w, "it has come to that", now, { hostile = f.hostile, fists = f.fists, began = true, kind = f.kind }) end
    if now - f.at < Feud.WARN_MS then return end
    if ost.feud ~= nil and ost.feud.mode == "away" then
        if now - f.at < Feud.WARN_MS * 2 then return end -- (they are going)
        return Feud.finish(body, rec, st, "they are going")
    end
    local how, why = Feud.choose(body, rec, st, o, ost, now)
    if how ~= "fight" then return Feud.finish(body, rec, st, "thinks better of it: " .. why) end
    Feud.fightOn(body, rec, st, f.w, "they were warned; " .. why, now, { hostile = f.hostile, fists = f.fists, began = true, kind = f.kind })
end

local function fighting(body, rec, st, f, ob, o, ost, d, sees, now)
    if ost.down ~= nil and not (f.hostile and Traits.personality(rec, "kindness") < Defend.KIND_STOP) then return Feud.finish(body, rec, st, "they are down") end
    local gone = not sees and not (HN.Skirmish ~= nil and HN.Skirmish.stillOn(st, f, now)) or (d > Feud.BACK_R and ost.feud ~= nil and ost.feud.mode == "away")
    if gone then
        if f.farAt == nil then f.farAt = now end
        if now - f.farAt >= (sees and Feud.BACK_MS or Feud.LOST_MS) then return Feud.finish(body, rec, st, sees and "they ran" or "they lost them") end
    else f.farAt = nil end
    if st.swinging then return end
    local hp = Health.overall(rec)
    local h = Fight.weapon(rec.id, body)
    if f.hpAsk == nil then f.hpAsk = hp end
    if f.hpAsk - hp >= Defend.HURT_ASK or (h == nil and f.armed) then
        f.hpAsk, f.armed = hp, h ~= nil
        local how, why = Feud.choose(body, rec, st, o, ost, now)
        if how ~= "fight" then return Feud.away(body, rec, st, f.w, "breaks off; " .. why, now) end
    end
    if math.floor(ob:getZ()) ~= math.floor(body:getZ()) then return end
    if Feud.tactic ~= nil and HN.tryOnce("skirmish.look", Feud.tactic, body, rec, st, ob, f, f.w, d, sees, now) == true then return end -- (T7: cover, distance, not all at once)
    if st.feud ~= f then return end
    local d2 = d * d
    if not f.fists and Defend.gunHook ~= nil then
        f.sees = sees
        if HN.tryOnce("feud.gun", Defend.gunHook, body, rec, st, ob, f, d2, now) == true then return end
        h = Fight.weapon(rec.id, body)
    end
    local gunUp = h ~= nil and h.gun == true
    local shove = h == nil or f.fists or gunUp or d < Defend.CROWD
    local reach = Fight.REACH
    if h ~= nil and not gunUp and not f.fists then reach = math.max(Fight.REACH, Fight.reach(rec, h)) end
    if d <= reach then
        halt(body, rec)
        face(body, ob:getX(), ob:getY())
        if st.fightRestAt ~= nil and now < st.fightRestAt then return end
        if sees then
            if shove then HN.tryOnce("feud.shove", Fight.shoveAt, body, rec, st, ob) else HN.tryOnce("feud.strike", Fight.strike, body, rec, st, ob) end
        end
        return
    end
    local e = st.ppl[f.w]
    if d < Feud.SLOW_R and (Body.paces[body] or 0) >= 1 then HN.tryOnce("feud.pace", Body.setPace, body, 0) end -- (or they run into them, and trip)
    if rec.goalX == nil or f.gx == nil or HN.dist2(e.x, e.y, f.gx, f.gy) > 1 then
        f.gx, f.gy = e.x, e.y
        Walk.go(body, rec, st, math.floor(e.x), math.floor(e.y), math.floor(body:getZ()), nil, nil, "at them")
        HN.tryOnce("feud.pace", Body.setPace, body, d > Defend.CLOSE_RUN and 1 or 0)
    end
end

local function going(body, rec, st, f, ob, d, sees, now)
    if d >= Feud.AWAY_R or (not sees and now - st.ppl[f.w].at > Feud.LOST_MS) then return Feud.finish(body, rec, st, "far enough off") end
    if rec.goalX == nil or now - (f.legAt or 0) > Feud.LEG_MS then
        f.legAt = now
        Defend.startAway(body, rec, st, ob:getX(), ob:getY(), now, 1)
    end
end

-- Four times a second per survivor (the fight job).
function Feud.step(body, rec, st, now)
    local f = st.feud
    if f == nil then
        if st.loot ~= nil then HN.tryOnce("feud.collect", collecting, body, rec, st, now) end
        if st.ppl == nil or not Feud.ON or (st.feudAt ~= nil and now < st.feudAt) then return end
        st.feudAt = now + Feud.THINK_MS
        if Feud.testing ~= nil then if not Feud.testing[rec.id] then return end elseif Stance.quiet() then return end
        HN.tryOnce("feud.think", Feud.think, body, rec, st, now)
        return
    end
    if st.fleeing or st.down ~= nil or st.asleep then return end -- (zombies, the floor and sleep come first)
    local ob, o, ost = Feud.other(f.w)
    if ob == nil then return Feud.finish(body, rec, st, Store.get(f.w) == nil and "they are dead" or "they are gone") end
    if Goals.zombieNear(st, now, body:getX(), body:getY(), 5) and f.mode ~= "away" then return Feud.finish(body, rec, st, "zombies are a worse trouble") end
    local sees = eye(body, st, f.w, ob, now)
    local d = math.sqrt(HN.dist2(body:getX(), body:getY(), ob:getX(), ob:getY()))
    if f.mode == "warn" then return warning(body, rec, st, f, ob, o, ost, d, sees, now) end
    if f.mode == "fight" then return fighting(body, rec, st, f, ob, o, ost, d, sees, now) end
    return going(body, rec, st, f, ob, d, sees, now)
end

---------------------------------------------------------------------------
-- A blow has landed
---------------------------------------------------------------------------

-- By another survivor on one of ours (HN_Runtime, as for a blow of yours). w, dmg, part: the wound.
function Feud.struckBy(id, rec, body, aid, w, dmg, part, fell, killed, words)
    local now, nowG = HN.now(), Grudge.now()
    local victim, aname = Store.fullName(rec), nm(aid)
    local ab, arec, ast = Feud.other(aid)
    local what = words or "a blow their clothes stopped"
    if w ~= nil then what = tostring(Health.WOUND_WORDS[w]) .. " on the " .. tostring(part) end
    local harm = Grudge.harm(w, dmg, fell)
    did(aid, id, killed and "kills" or "hits", what)
    if killed and arec ~= nil and HN.Moment ~= nil then HN.Moment.note(arec, "murder") end -- (v0.2.120)
    local function tell(r, k, amount, text)
        local s = HN.RT.walk[r.id]
        Grudge.scare(r, aid, amount * (k == "saw" and 0.8 or 1), nowG)
        if Bond.sawStart(s, id) then return false, true end
        local v = Grudge.add(r, aid, amount * Bond.forgive(r, aid, nowG), nowG, { k = k, what = text })
        HN.log(Store.fullName(r) .. (k == "saw" and " saw it and" or "") .. " holds it against " .. aname .. ": " .. Grudge.word(v) .. " (" .. HN.round(v) .. ")")
        return true
    end
    if not killed then
        tell(rec, "struck", harm, what)
        local st = HN.RT.walkState(id)
        if ab ~= nil and st.down == nil and not st.fleeing and not st.asleep and (st.feud == nil or st.feud.w ~= aid or st.feud.mode == "warn") then
            local how, why = Feud.choose(body, rec, st, arec, ast, now)
            if how == "fight" then Feud.fightOn(body, rec, st, aid, "struck; " .. why, now) else Feud.away(body, rec, st, aid, "struck; " .. why, now) end
        elseif ab ~= nil and st.feud == nil then st.feud = { w = aid, mode = "away", at = now, why = "struck down" } end
    end
    if ab == nil then return end
    for oid, ob in pairs(HN.RT.bodies) do
        if oid ~= id and oid ~= aid then
            local r, s = Store.get(oid), HN.RT.walkState(oid)
            if r ~= nil and not s.asleep and Meet.sees(s, aid, now) then
                if killed and HN.Folk ~= nil then HN.Folk.saw(r, aid, "killed") end
                local held = tell(r, "saw", killed and Grudge.KILL or harm * Grudge.WITNESS, killed and "killing " .. victim or victim .. ", " .. what)
                HN.tryOnce("feud.sees", Feud.sees, ob, r, s, rec, ab, arec, ast, now, held, killed)
            end
        end
    end
end

-- One who saw it: on whose side, if any? victim: a record, or nil and your key (a survivor struck
-- you). Returns "fights", "leaves", "helps the other" or "keeps out".
function Feud.sees(body, rec, st, victim, ab, arec, ast, now, held, killed, you)
    if st.feud ~= nil or Goals.urgent(st) or st.swinging or st.fleeing then return nil end
    local vkey = you or victim.id
    if Feud.together(rec, arec.id) then
        -- (they travel with the one who struck: against whoever it was, unless that one is dead)
        if not killed and victim ~= nil and not Feud.together(rec, victim.id) then
            local vb, v, vst = Feud.other(victim.id)
            if vb ~= nil and vst.feud ~= nil and vst.feud.mode == "fight" then
                local how, why = Feud.choose(body, rec, st, v, vst, now, -Feud.STEP_IN + Feud.LIKE * math.max(0, Bond.trust(rec, arec.id)))
                if how == "fight" then
                    Feud.fightOn(body, rec, st, victim.id, "stands by " .. Store.fullName(arec) .. "; " .. why, now, { kind = "side" })
                    return "helps the other"
                end
            end
        end
        return "keeps out"
    end
    local like = Bond.trust(rec, vkey) - Bond.trust(rec, arec.id)
    local mine = you ~= nil and Party.with(rec, you) or victim ~= nil and Feud.together(rec, victim.id)
    local more = -Feud.STEP_IN + math.max(-20, math.min(30, like * Feud.LIKE)) + (mine and 25 or 0) + (Traits.personality(rec, "kindness") - 50) * Defend.KIND * 0.6
    local how, why, score = Feud.choose(body, rec, st, arec, ast, now, more)
    if how == "fight" and (mine or Fight.weapon(rec.id, body) ~= nil) then
        say(rec, st, body, "leavethem")
        Feud.fightOn(body, rec, st, arec.id, "stands by " .. (you ~= nil and "you" or Store.fullName(victim)) .. "; " .. why, now, { kind = "side" })
        return "fights"
    end
    local fear = (50 - Traits.personality(rec, "nerve")) * Defend.NERVE + (killed and Defend.SEEN_KILL or 6) - Defend.LEAVE_BAR
    if not mine and Grey.over(rec, st, "feud.leave", fear, Feud.GREY, now) then
        Feud.away(body, rec, st, arec.id, "wants no part of it", now)
        return "leaves"
    end
    return "keeps out"
end

-- A survivor's blow has landed on you: those you travel with, and those fond of you, see it.
function Feud.struckYou(aid, player)
    local ab, arec, ast = Feud.other(aid)
    if ab == nil then return end
    local now, key = HN.now(), Grudge.key(player)
    if HN.Word ~= nil then HN.Word.mark(arec, key, "hit") end -- (v0.2.118)
    for oid, ob in pairs(HN.RT.bodies) do
        if oid ~= aid then
            local r, s = Store.get(oid), HN.RT.walkState(oid)
            if r ~= nil and not s.asleep and Meet.sees(s, aid, now) then
                if (s.sawYou == nil or now - s.sawYou > 5000) then
                    s.sawYou = now
                    if not Bond.sawStart(s, aid) and Bond.trust(r, key) > 5 then Grudge.add(r, aid, 6, nil, { k = "saw", what = "coming at somebody they know" }) end
                    HN.tryOnce("feud.seesYou", Feud.sees, ob, r, s, nil, ab, arec, ast, now, true, false, key)
                end
            end
        end
    end
end
Fight.struckYouHook = Feud.struckYou

---------------------------------------------------------------------------
-- What belongs to somebody
---------------------------------------------------------------------------

-- A house they have seen you in, again and again: yours, as far as they know.
function Feud.seenIn(rec, key, b, nowMin)
    if b == nil then return end
    local m = Meet.met(rec, key)
    if m == nil then return end
    if m.ib ~= b then m.ib, m.inN, m.inAt = b, 1, nowMin m.inLast = nowMin return end
    if nowMin - (m.inLast or 0) < 15 then return end
    m.inLast, m.inN = nowMin, m.inN + 1
    if m.h ~= b and m.inN >= Feud.LIVES_N and nowMin - m.inAt >= Feud.LIVES_MIN then
        m.h = b
        HN.dlog(Store.fullName(rec) .. " takes it that you live here")
    end
end

-- Is it somebody's, as far as they know? The one who lives there: an id, your key, or nil.
function Feud.whose(rec, b)
    if rec.met == nil or b == nil or rec.home ~= nil and rec.home.b == b then return nil end
    for key, m in pairs(rec.met) do
        if m.h == b then
            local o = Store.get(key)
            if o == nil then if Party.isYou(key) then return key end
            elseif o.home ~= nil and o.home.b == b then return key end
        end
    end
    return nil
end
-- (v0.3.5) Your base. Once a game hour (HN_Runtime): the house you are in has one hour more.
function Feud.yourHour(player)
    if player == nil or player:isDead() then return end
    local _, b = Places.buildingOf(player:getCurrentSquare())
    if b == nil then return end
    local all, key = Store.houses("yb"), Grudge.key(player)
    all[key] = all[key] or {}
    all[key][b] = math.min((all[key][b] or 0) + 1, 1000)
end
-- For somebody who goes with you or lives with you: is this house your base? You live there
-- together, or they have seen you live there, or you have been there for hours (you told them).
-- Only asked of a house they are about to go through for supplies: eating at home is as it was.
function Feud.yourBase(rec, b)
    local player = Feud.BASE_OFF and b ~= nil and getSpecificPlayer(0) or nil
    if player == nil then return false end
    local key = Grudge.key(player)
    if not Feud.together(rec, key) then return false end
    if HN.House ~= nil and HN.House.yours(b, key) ~= nil or Feud.whose(rec, b) == key then return true end
    local mine = Store.houses("yb")[key]
    return mine ~= nil and (mine[b] or 0) >= Feud.BASE_HOURS
end
-- Would they take from it?
function Feud.mayTake(rec, st, b)
    local w = Feud.whose(rec, b)
    if w == nil or Feud.together(rec, w) then return true end
    if math.max(Needs.level(rec, "hunger"), Needs.level(rec, "thirst")) >= Feud.STEAL_NEED then return true end
    if Grudge.level(rec, w) - Grudge.goodLevel(rec, w) >= Feud.FISTS then return true end -- (resentment)
    -- (v0.3.1: somebody put it into their head, or talked them out of it)
    return Traits.personality(rec, "kindness") + Grey.own(rec, st, "feud.steal") * 8 - (HN.Gab ~= nil and HN.Gab.tempted(rec, w) or 0) < Feud.STEAL_KIND
end

-- They have taken something out of a home. Whoever lives there and sees it holds it against them.
function Feud.took(rec, b, what)
    if b == nil or rec.home ~= nil and rec.home.b == b then return nil end
    -- (v0.2.120: out of a house of yours: they know what they did)
    if HN.Word ~= nil then
        for _, h in pairs(Store.houses("hh")) do
            if h.b == b and h.you ~= nil then
                for key in pairs(h.you) do
                    if not Feud.together(rec, key) then
                        local w = HN.Word.of(rec, key, true)
                        w.tookYou, w.tookWhat = Places.now(), { d = what }
                    end
                end
            end
        end
    end
    for oid, ob in pairs(HN.RT.bodies) do
        local o, ost = Store.get(oid), HN.RT.walkState(oid)
        if oid ~= rec.id and o ~= nil and o.home ~= nil and o.home.b == b and not ost.asleep and Meet.sees(ost, rec.id) and not Feud.together(o, rec.id) then
            Grudge.add(o, rec.id, Feud.STOLEN, nil, { k = "struck", what = "taking " .. what .. " from their home" })
            HN.log(Store.fullName(o) .. " sees " .. Store.fullName(rec) .. " take " .. what .. " from their home")
            local s = ost.stance ~= nil and Stance.entry(ost, rec.id) or Stance.entry(ost, rec.id)
            if s.toldAt == nil then
                s.toldAt = HN.now()
                local b2 = ob
                if not Goals.urgent(ost) then face(b2, HN.RT.bodies[rec.id]:getX(), HN.RT.bodies[rec.id]:getY()) say(o, ost, b2, "thief") end
            end
            did(oid, rec.id, "sees theft", what)
            if HN.Folk ~= nil then HN.Folk.saw(o, rec.id, "stole") end -- (v0.2.120)
            return oid
        end
    end
    return nil
end

-- You took something out of building b (n: how many so far; back: you put one back).
function Feud.youTook(player, b, what, back)
    local key, now = Grudge.key(player), HN.now()
    local out = nil
    for oid, ob in pairs(HN.RT.bodies) do
        local o, ost = Store.get(oid), HN.RT.walkState(oid)
        if o ~= nil and o.home ~= nil and o.home.b == b and ost.seesPlayer == true and not ost.asleep and not Feud.together(o, key) then
            local t = ost.theft
            if back then
                if t ~= nil and t.n > 0 then
                    t.n = t.n - 1
                    Grudge.mend(o, key, Feud.STOLEN * 0.7)
                    if t.n == 0 then
                        if ost.warn ~= nil and ost.warn.home then ost.warn = nil end
                        say(o, ost, ob, "putback")
                        HN.log(Store.fullName(o) .. " is easier: you put it back")
                    end
                    out = "back"
                end
            else
                if t == nil or now - t.at > 600000 then
                    t = { n = 0, times = 0 }
                    ost.theft = t
                end
                t.n = t.n + 1
                if HN.Word ~= nil then local w = HN.Word.of(o, key, true) w.stole, w.stoleWhat = Places.now(), { d = what } end -- (v0.2.118)
                if t.n <= 4 then Grudge.add(o, key, Feud.STOLEN * (t.n == 1 and 1 or 0.4), nil, { k = "struck", what = "taking " .. what .. " from their home" }) end
                if t.at == nil or now - t.at > 8000 then
                    t.times = t.times + 1
                    face(ob, player:getX(), player:getY())
                    if t.times == 1 then
                        say(o, ost, ob, "thief")
                        HN.log(Store.fullName(o) .. " sees you take " .. what .. " from their home, and tells you to put it back")
                        out = "told"
                    elseif ost.foe == nil and ost.warn == nil and ost.away == nil then
                        ost.warn = { who = key, at = now, home = true }
                        say(o, ost, ob, "getout")
                        if Defend.gunThreat ~= nil then HN.tryOnce("feud.gunThreat", Defend.gunThreat, ob, o, ost, true) end
                        HN.log(Store.fullName(o) .. " faces you over what you took from their home")
                        out = "faced"
                    end
                end
                t.at = now
            end
            did(oid, key, out or "sees theft", what)
        end
    end
    return out
end

-- (HN_Goals asks before a house or a cupboard is gone to, and tells when something was taken)
Goals.livedHook = function(rec, st, b)
    if st ~= nil and st.goal ~= nil and st.goal.name == "stock" and Feud.yourBase(rec, b) then return true end
    return not Feud.mayTake(rec, st, b)
end
Goals.tookHook = function(rec, b, what) return Feud.took(rec, b, what) end
local ate = Goals.ateHook
Goals.ateHook = function(rec, obj)
    if ate ~= nil then ate(rec, obj) end
    local body = HN.RT.bodies[rec.id] -- (they stand in the house it is in)
    if body == nil then return end
    local _, b = Places.buildingOf(body:getCurrentSquare())
    Feud.took(rec, b, "food")
end

function Feud.reset(st) st.feud, st.loot, st.feudAt = nil, nil, nil end

function Feud.describe(rec, st)
    local f = st ~= nil and st.feud or nil
    if f == nil then return nil end
    return (f.mode == "fight" and "Fighting " or f.mode == "warn" and "Facing " or "Getting away from ") .. nm(f.w) .. " now: " .. tostring(f.why)
end

return Feud
