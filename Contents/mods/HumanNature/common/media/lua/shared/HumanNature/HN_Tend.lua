-- HN_Tend.lua (v0.2.112, interaction-plan.md P5): treating somebody else's wounds.
--
-- The game's rule: within 2 tiles, and the other must say yes. Then you treat their wounds as
-- your own: the same things needed, the same times, the same First Aid (HN_Treat has all of
-- that, and asks a pair of "hands"). This file has your hands (Tend.yours), who says yes, and
-- the doing of it by a survivor.
--
--   You treat them. The medical panel (HN_SidePanel) lists their wounds as far as your First Aid
--     shows them (Tend.wounds: the game's own health window's levels) and what you could do
--     (Tend.options); HN_Hands does it in the game's own time, with the game's own move.
--   They say yes (Tend.lets) when they trust you enough, or are hurt badly enough not to be
--     choosy: bleeding, health low, nothing of their own to treat it with. Else why not: "grudge",
--     "dontknow".
--   They treat you (Tend.would): when they trust you, or are kind and you look bad, by what they
--     have for it. Else why not: "nokit", "blood" (a Hemophobic one), "dontknow".
--   They treat each other. Somebody who has seen a person hurt, and nothing done about it for
--     Tend.WAIT_MS, goes over by the same weighing on both sides, and works till no more can be
--     done. One who saw them struck does so too: they see the wound. The one with more First Aid
--     sees better what is to be done; whoever is near and willing does it.
--   They give each other food and water the same way (HN_Give's weighing): friends tell each other
--     they are hungry, so it needs somebody at ease with them, near.
--
-- What it counts for: "treated" (Grudge.DEEDS), less for a scratch, more for what could have
-- killed them; once a day for the same wound and treatment, and little for each further step
-- (Tend.credit). It mends a grudge first, as every deed does (Joe's call of 2026-12-23).
--
-- State, for the session: st.help = { id, kind, e, at } on the way to somebody. st.tend = a
-- treatment in hand: { id or player, kind, i, ..., at, ms, n }. st.tended = { by, till, back }:
-- being helped: they stand still (Goals.busy), and it runs out by itself like the hold of a talk.
--
-- Call rate: in the "treat.step" job, four times a second per survivor with a body: four compares
-- for almost everybody. While helping: one distance and one clock. The look round for somebody
-- to help: every Tend.LOOK_MS for one with nothing pressing, over the people they see now
-- (sums; the weighing only for one who is hurt or hungry).
--
-- Game calls (javap, 42.23): BodyDamage.getBodyParts, SetBandaged(int, boolean, float, boolean,
-- String); BodyPart: the getters below, setAdditionalPain, setAlcoholLevel, setStitched,
-- setStitchTime, setHaveBullet(boolean, int), setHaveGlass, setSplint, setSplintItem,
-- setInfectedWound; InventoryItem.UseAndSync; FluidContainer.adjustAmount; Stats.add.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Health = require "HumanNature/HN_Health"
local Needs = require "HumanNature/HN_Needs"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Meal = require "HumanNature/HN_Meal"
local Treat = require "HumanNature/HN_Treat"
local Goals = require "HumanNature/HN_Goals"
local Grudge = require "HumanNature/HN_Grudge"
local Defend = require "HumanNature/HN_Defend"
local Meet = require "HumanNature/HN_Meet"
local Talk = require "HumanNature/HN_Talk"
local Stance = require "HumanNature/HN_Stance"
local Bond = require "HumanNature/HN_Bond"
local Give = require "HumanNature/HN_Give"

local Tend = {}
HN.Tend = Tend

Tend.ON = true
Tend.REACH = 2               -- the game's rule for one player treating another
Tend.LETS, Tend.LETS_GREY = 14, 4 -- they let somebody at their wounds: over this
Tend.HURT, Tend.BLEEDS, Tend.NOTHING = 0.45, 10, 8 -- each point of health gone; bleeding; nothing of their own for it
Tend.WOULD, Tend.WOULD_GREY = 14, 5 -- they treat somebody: over this
Tend.KIND, Tend.LOOKS = 0.5, 0.35 -- each point of kindness over 50; each point of health gone
Tend.BLOOD = 40              -- against it, for one who can't stand blood
Tend.CARE = { scratch = 0.35, plain = 0.8, bad = 1.3 } -- what a treatment counts for, x "treated"
Tend.STEP = 0.12             -- and each further step within the hour
Tend.HOUR = 60
Tend.LOOK_MS = 4000
Tend.HELP_R = 12
Tend.TELL_R = 6              -- hungry: told to a friend this near
Tend.WAIT_MS = 5000          -- hurt and nothing done about it for this long
Tend.GO_MS = 20000           -- on the way for this long at most
Tend.HOLD_MS = 1500
Tend.CALL_R = 5              -- they are asked to hold on from here
Tend.AGAIN_MS = 60000        -- turned down, or done: not again before this
Tend.GIVE_MS = 1000          -- handing a thing over
Tend.last = nil              -- the last treatment, for tests: { by, id, i, kind, ok, why }

-- Can one put a hand on the other? Nothing between them that stops a person: no wall, fence,
-- shut door or window (the game has a player walk up beside the other first). A step or two of
-- the game's own check (isBlockedTo).
function Tend.touch(a, b)
    local sa, sb = a:getCurrentSquare(), b:getCurrentSquare()
    if sa == nil or sb == nil then return false end
    return Tend.open(sa, sb)
end
function Tend.open(sa, sb)
    local x, y, z, tx, ty = sa:getX(), sa:getY(), sa:getZ(), sb:getX(), sb:getY()
    if z ~= sb:getZ() then return false end
    local from = sa
    for _ = 1, 4 do
        if x == tx and y == ty then return true end
        if x < tx then x = x + 1 elseif x > tx then x = x - 1 end
        if y < ty then y = y + 1 elseif y > ty then y = y - 1 end
        local to = getCell():getGridSquare(x, y, z)
        if to == nil or from:isBlockedTo(to) then return false end
        from = to
    end
    return x == tx and y == ty
end

---------------------------------------------------------------------------
-- What shows of somebody's wounds
---------------------------------------------------------------------------

-- Anything left undone that can be seen? nil, "hurt" or "bleeding"; and how much health is gone.
function Tend.shows(rec)
    if rec.hp == nil then return nil, 0 end
    local gone = 100 - Health.overall(rec)
    local k = nil
    for i = 1, Health.N do
        local p = rec.hp[i]
        if p ~= nil then
            local bound = p.ba ~= nil and p.ba.l > 0
            if p.bl ~= nil and not bound then return "bleeding", gone end
            if not bound and Health.open(p) ~= nil or p.bt ~= nil or p.gl ~= nil or (p.fr ~= nil and p.sp == nil) or (p.st ~= nil and p.st.t >= Health.STITCH_DONE) then k = "hurt" end
        end
    end
    return k, gone
end

-- What the health window says of part i to somebody with this much First Aid: the game's own
-- levels (ISHealthPanel). A list of { key, how = key of how bad or nil, good }.
function Tend.wounds(rec, i, doc)
    local p = rec.hp ~= nil and rec.hp[i] or nil
    local out = {}
    if p == nil then return out end
    local function put(key, how, good) out[#out + 1] = { key = "IGUI_health_" .. key, how = how ~= nil and "IGUI_health_" .. how or nil, good = good } end
    local function bad(w, severe, moderate, need)
        if doc <= need then return nil end
        return w.t > severe and "Severe" or w.t > moderate and "Moderate" or nil
    end
    if p.sc ~= nil then put("Scratched", bad(p.sc, 17, 14, 2)) end
    if p.cu ~= nil then put("Cut", bad(p.cu, 17, 14, 2)) end
    if p.dw ~= nil then put("DeepWound", bad(p.dw, 10, 8, 4)) end
    if p.bi ~= nil then put("Bitten") end
    if p.ap ~= nil and p.ap > 10 then put(p.ap > 50 and "HeavyPain" or "Pain") end
    if p.bl ~= nil then put("Bleeding") end
    if p.sp ~= nil then put("Splinted", nil, true) elseif p.fr ~= nil then put("Fracture", bad(p.fr, 50, 20, 6)) end
    if p.ba ~= nil then
        if p.ba.l > 0 then put("Bandaged", nil, true) else put("DirtyBandage") end
    else
        if p.wi ~= nil and (doc > 8 or p.wi * 10 >= 2.5 - doc) then put("Infected") end
        if p.bt ~= nil then put("LodgedBullet") end
        if p.bu ~= nil then put("Burned") end
        if p.gl ~= nil then put("LodgedGlassShards") end
    end
    if p.st ~= nil then put("Stitched", doc > 6 and (p.st.t > Health.STITCH_DONE and "Good" or "NeedTime") or nil, true) end
    return out
end

-- How they are as a whole, in the game's own words (its health window's).
Tend.STATUS = { { 90, "Slight_damage" }, { 80, "Very_Minor_damage" }, { 70, "Minor_damage" }, { 60, "Moderate_damage" }, { 50, "Severe_damage" },
    { 40, "Very_Severe_damage" }, { 20, "Crital_damage" }, { 10, "Highly_Crital_damage" }, { 0, "Terminal_damage" } }
function Tend.status(rec)
    local v = Health.overall(rec)
    if v >= 100 then return "IGUI_health_ok" end
    for i = 1, #Tend.STATUS do if v > Tend.STATUS[i][1] then return "IGUI_health_" .. Tend.STATUS[i][2] end end
    return "IGUI_health_Terminal_damage"
end

-- All that can be done to part i with these hands, as the game's own menu has it: a list of
-- { kind, e, e2, tool }, what a careful person would do next first.
function Tend.options(rec, i, H)
    local out = {}
    local p = rec.hp ~= nil and rec.hp[i] or nil
    if p == nil then return out end
    local function put(kind, e, tool, e2) out[#out + 1] = { kind = kind, i = i, e = e, tool = tool, e2 = e2 } end
    if p.ba ~= nil then
        put("unbandage")
        return out
    end
    local k = Treat.kit(H)
    local seen = {}
    local open = Health.open(p) ~= nil or p.st ~= nil
    if open then
        for _, dirty in ipairs({ false, true }) do
            H.best(function(e)
                if e.bp ~= nil and not seen[e.t] and (string.find(e.t, "Dirty", 1, true) ~= nil) == dirty then
                    seen[e.t] = true
                    put("bandage", e)
                end
                return nil
            end)
        end
    end
    H.best(function(e)
        if e.ma ~= nil and (e.fl == nil or e.fl > Treat.SPIRITS) and not seen[e.t] then
            seen[e.t] = true
            put("disinfect", e)
        end
        return nil
    end)
    if p.dw ~= nil and p.gl == nil and p.bt == nil then
        if k.suture ~= nil then put("stitch", k.suture) end
        if k.needle ~= nil and k.thread ~= nil then put("stitch", k.thread, k.needle) end
    end
    if p.st ~= nil then put("unstitch") end
    if p.gl ~= nil then
        if k.pick ~= nil then put("glass", nil, k.pick) end
        put("glass")
    end
    if p.bt ~= nil and k.pull ~= nil then put("bullet", nil, k.pull) end
    if p.fr ~= nil and p.sp == nil and not Treat.NO_SPLINT[i] then
        if k.splint ~= nil then put("splint", k.splint) elseif k.stick ~= nil and k.sheets ~= nil then put("splint", k.stick, nil, k.sheets) end
    end
    local a = Treat.forPart(rec, i, k, Health.overall(rec) < Treat.FAINT, H)
    if a ~= nil then
        for n = 2, #out do
            if out[n].kind == a.kind and out[n].e == a.e and out[n].tool == a.tool then
                table.insert(out, 1, table.remove(out, n))
                break
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Your hands, and your wounds
---------------------------------------------------------------------------

-- Everything on you to treat a wound with, bags and all, as entries with the real thing in
-- them (e.item). Read when it is asked for: once per look at the panel, not per frame.
function Tend.yourKit(player)
    local out = {}
    local function look(c, deep)
        local items = c:getItems()
        for n = 0, items:size() - 1 do
            local item = items:get(n)
            if item:IsInventoryContainer() then
                if deep > 0 then look(item:getInventory(), deep - 1) end
            else
                local e = { t = item:getFullType(), d = item:getDisplayName(), w = item:getActualWeight(), item = item }
                if item:isCanBandage() and item:getBandagePower() > 0 then
                    e.bp = item:getBandagePower()
                    if item:isAlcoholic() then e.al = true end
                end
                HN.tryOnce("tend.read", Treat.read, item, e)
                if e.ma ~= nil and item:getFluidContainer() ~= nil then e.fl = item:getFluidContainer():getAmount() end
                if e.bp ~= nil or e.mk or Treat.isTool(e) then out[#out + 1] = e end
            end
        end
    end
    look(player:getInventory(), 2)
    return out
end
function Tend.yours(player)
    local kit = Tend.yourKit(player)
    local function has(e) return e.item:getContainer() ~= nil and player:getInventory():containsRecursive(e.item) end
    return {
        doc = player:getPerkLevel(Perks.Doctor),
        kit = kit,
        best = function(score)
            local best, bestS = nil, nil
            for i = 1, #kit do
                local s = score(kit[i])
                if s ~= nil and (bestS == nil or s > bestS) then best, bestS = kit[i], s end
            end
            return best, bestS
        end,
        has = has,
        drop = function(e)
            if not has(e) then return false end
            e.item:getContainer():Remove(e.item)
            return true
        end,
        put = function(e)
            local item = instanceItem(e.t)
            if item ~= nil then player:getInventory():AddItem(item) end
        end,
        touch = function(e) e.item:getFluidContainer():adjustAmount(e.fl) end,
        useOne = function(e) e.item:UseAndSync() end,
        sick = function() if player:hasTrait(CharacterTrait.HEMOPHOBIC) then player:getStats():add(CharacterStat.PANIC, Treat.BLOOD_PANIC) end end,
        gain = function(xp) addXp(player, Perks.Doctor, xp) end,
    }
end

-- Your wounds in our words: enough of a record for HN_Treat to choose by. { hp = { ... } }.
function Tend.readYou(player)
    local rec = { hp = {} }
    local parts = player:getBodyDamage():getBodyParts()
    for i = 1, Health.N do
        local b = parts:get(i - 1)
        local p = {}
        local some = false
        local function put(k, v) p[k] = v; some = true end
        if b:getHealth() < 100 then put("h", b:getHealth()) end
        if b:scratched() then put("sc", { t = b:getScratchTime() }) end
        if b:isCut() then put("cu", { t = b:getCutTime() }) end
        if b:isDeepWounded() then put("dw", { t = b:getDeepWoundTime() }) end
        if b:bitten() then put("bi", { t = b:getBiteTime() }) end
        if b:getBurnTime() > 0 then put("bu", { t = b:getBurnTime() }) end
        if b:getFractureTime() > 0 then put("fr", { t = b:getFractureTime() }) end
        if b:haveGlass() then put("gl", { t = 1 }) end
        if b:haveBullet() then put("bt", { t = 1 }) end
        if b:bleeding() then put("bl", { t = b:getBleedingTime() }) end
        if b:stitched() then put("st", { t = b:getStitchTime() }) end
        if b:bandaged() then put("ba", { l = b:getBandageLife(), t = b:getBandageType() }) end
        if b:isInfectedWound() then put("wi", b:getWoundInfectionLevel()) end
        if b:getAlcoholLevel() > 0 then put("al", b:getAlcoholLevel()) end
        if b:getSplintFactor() > 0 then put("sp", { f = b:getSplintFactor() }) end
        if some then rec.hp[i] = p end
    end
    return rec
end
-- Are you hurt, for anybody to see? "bleeding", "hurt" or nil, and how much health is gone.
function Tend.youHurt(player)
    local rec = Tend.readYou(player)
    local k, gone = Tend.shows(rec)
    return k, gone, rec
end

-- A survivor's treatment of your part b, as the game's own actions end (ISApplyBandage and the
-- rest). H: their hands. Returns true, or nil and why not.
local ON = {}
Tend.ON_YOU = ON
local function hurts(b, pain) if pain > 0 then b:setAdditionalPain(b:getAdditionalPain() + pain) end end
function ON.bandage(player, b, H, a)
    if not H.drop(a.e) then return nil, "the bandage is gone" end
    if b:getBleedingTime() > 0 then H.sick() end
    local life = Treat.life(H, a.e)
    player:getBodyDamage():SetBandaged(b:getIndex(), true, life, a.e.al == true, a.e.t)
    if life > 0 then H.gain(Treat.XP, "bandaging") end
    return true
end
function ON.unbandage(player, b, H)
    local t, l = b:getBandageType(), b:getBandageLife()
    player:getBodyDamage():SetBandaged(b:getIndex(), false, 0, false, nil)
    local item = t ~= nil and l > 0 and instanceItem(t) or nil
    if item ~= nil then H.put(Carry.read(item)) end
    return true
end
function ON.disinfect(player, b, H, a)
    if not H.has(a.e) then return nil, "there is none left" end
    if a.e.fl ~= nil then
        a.e.fl = a.e.fl - Treat.SPIRITS
        H.touch(a.e)
    else H.useOne(a.e) end
    b:setAlcoholLevel(b:getAlcoholLevel() + a.e.ma)
    hurts(b, a.e.ma * 13 - H.doc / 2)
    return true
end
function ON.stitch(player, b, H, a)
    if not H.has(a.e) or (a.tool ~= nil and not H.has(a.tool)) then return nil, "the needle is gone" end
    H.useOne(a.e)
    H.sick()
    b:setStitched(true)
    hurts(b, (a.tool == nil and 10 or 20) - H.doc)
    b:setStitchTime((1 + H.doc) / 2 * (2 + 3 * Treat.roll()))
    if Treat.roll() * math.floor(5 + H.doc * 2.5) < 1 then b:setInfectedWound(true) end
    return true
end
function ON.unstitch(player, b, H)
    H.sick()
    b:setStitched(false)
    hurts(b, 5 - H.doc)
    return true
end
function ON.bullet(player, b, H)
    H.sick()
    hurts(b, 80 - H.doc)
    b:setHaveBullet(false, H.doc)
    return true
end
function ON.glass(player, b, H, a)
    H.sick()
    hurts(b, 30 - H.doc + (a.tool == nil and 30 or 0))
    b:setHaveGlass(false)
    return true
end
function ON.splint(player, b, H, a)
    if not H.drop(a.e) then return nil, "the splint is gone" end
    if a.e2 ~= nil then H.drop(a.e2) end
    b:setSplint(true, (H.doc + 1) / 2)
    b:setSplintItem(a.e.t)
    return true
end

---------------------------------------------------------------------------
-- Yes or no
---------------------------------------------------------------------------

-- Does this one let "who" see to their wounds? True, or false and why.
function Tend.lets(rec, st, who)
    local k, gone = Tend.shows(rec)
    if k == nil then return false, "fine" end
    local held = Grudge.level(rec, who) - Grudge.goodLevel(rec, who)
    local v = Bond.trust(rec, who) + gone * Tend.HURT
    if k == "bleeding" then v = v + Tend.BLEEDS end
    if Treat.choose(rec) == nil then v = v + Tend.NOTHING end
    if Grey.over(rec, st, "tend.lets", v - Tend.LETS, Tend.LETS_GREY, HN.now()) then return true end
    return false, held > 0 and "grudge" or "dontknow"
end

-- Would this one see to "who"? hurt: their wounds (a record). True, or false and why.
function Tend.would(rec, st, who, hurt)
    local k, gone = Tend.shows(hurt)
    if k == nil then return false, "fine" end
    local a = Treat.choose(hurt, Treat.hands(rec, st))
    if a == nil then return false, "nokit" end
    local v = Bond.trust(rec, who) + (Traits.personality(rec, "kindness") - 50) * Tend.KIND + gone * Tend.LOOKS
    if k == "bleeding" then v = v + Tend.BLEEDS end
    local faint = k == "bleeding" and Traits.has(rec, "base:hemophobic")
    if faint then v = v - Tend.BLOOD end
    if Grey.over(rec, st, "tend.would", v - Tend.WOULD, Tend.WOULD_GREY, HN.now()) then return true end
    return false, faint and v + Tend.BLOOD > Tend.WOULD and "blood" or "dontknow"
end

-- What a treatment counts for with the one it was done to: x the worth of "treated"; 0 for the
-- same thing again within a day. p: the part before it was seen to.
function Tend.credit(st, who, i, kind, p, now)
    st.care = st.care or {}
    local c = st.care[who]
    if c == nil then
        c = {}
        st.care[who] = c
    end
    if kind == "unbandage" then return 0 end
    local what = kind .. i
    if c[what] ~= nil and now - c[what] < 1440 then return 0 end
    c[what] = now
    if c.at ~= nil and now - c.at < Tend.HOUR then return Tend.STEP end
    c.at = now
    if p.bl ~= nil or p.dw ~= nil or p.bi ~= nil or p.bt ~= nil then return Tend.CARE.bad end
    if p.cu ~= nil or p.fr ~= nil or p.gl ~= nil or p.wi ~= nil then return Tend.CARE.plain end
    return Tend.CARE.scratch
end

-- One treatment of a survivor, done: by these hands, "who" (a name for the record), doctor (for
-- the console), whom ("you" or a name). Returns true, or false and why.
function Tend.done(id, a, H, who, doctor, whom)
    local rec, st, body = Store.get(id), HN.RT.walkState(id), HN.RT.bodies[id]
    if rec == nil or rec.hp == nil then return false, "gone" end
    Health.advance(rec, Health.now())
    local p = rec.hp ~= nil and rec.hp[a.i] or nil
    if p == nil then return false, "the wound closed first" end
    local was = { bl = p.bl, dw = p.dw, bi = p.bi, bt = p.bt, cu = p.cu, fr = p.fr, gl = p.gl, wi = p.wi }
    local text, why = Treat.apply(rec, st, a, H, doctor, Store.fullName(rec) .. "'s")
    Tend.last = { by = who, id = id, i = a.i, kind = a.kind, ok = text ~= nil, why = why }
    if text == nil then return false, why end
    local share = Tend.credit(st, who, a.i, a.kind, was, Health.now())
    if share > 0 then
        if whom == "you" and HN.Word ~= nil then HN.Word.mark(rec, who, "saw") HN.Word.turn(rec, who, nil, 8 * share) HN.Word.brought(rec, who, "care", body, st) end -- (v0.2.118; a bandage promised is a promise kept)
        Bond.deed(rec, who, "treated", whom, body, st, { v = Grudge.DEEDS.treated.v * share, needV = Grudge.DEEDS.treated.needV * share })
    end
    return true
end

---------------------------------------------------------------------------
-- A survivor does it
---------------------------------------------------------------------------

-- Held still while somebody sees to them. The walk they were on waits.
local function hold(id, st, body, rec, now, by)
    local h = st.tended
    if h == nil then
        h = { by = by }
        if st.goal ~= nil then
            st.goal.paused = true
            Goals.stopUse(st.goal)
        elseif rec.goalX ~= nil then h.back = { x = rec.goalX, y = rec.goalY, z = rec.goalZ } end
        st.tended = h
        if rec.goalX ~= nil then
            Walk.halt(body, rec)
            HN.tryOnce("tend.stop", function() body:setMoving(false) end)
        end
    end
    h.till = now + Tend.HOLD_MS
end
Tend.hold = hold
local function letGo(body, rec, st)
    local h = st.tended
    st.tended = nil
    if h ~= nil and h.back ~= nil and rec.goalX == nil and st.goal == nil and st.down == nil and not Goals.urgent(st) then
        Walk.go(body, rec, st, h.back.x, h.back.y, h.back.z, nil, nil, "on after being seen to")
    end
    Goals.news(rec.id)
end

local function face(body, x, y)
    if HN.dist2(body:getX(), body:getY(), x, y) > 0.01 then HN.tryOnce("tend.face", function() body:faceLocationF(x, y) end) end
end

-- The one being treated: their body, record (yours: read afresh) and place.
local function patient(t)
    if t.player ~= nil then
        if t.player:isDead() then return nil end
        return t.player, Tend.readYou(t.player)
    end
    local b, r = HN.RT.bodies[t.id], Store.get(t.id)
    if b == nil or r == nil or not Body.isAlive(b) then return nil end
    return b, r
end

-- The next treatment, or nil when nothing more can be done.
local function nextOne(body, rec, st, t, now)
    local pb, prec = patient(t)
    if pb == nil then return false end
    local a = Treat.choose(prec, Treat.hands(rec, st))
    if a == nil or (t.n or 0) >= 12 then return false end
    t.kind, t.i, t.e, t.e2, t.tool = a.kind, a.i, a.e, a.e2, a.tool
    local time = a.kind
    if time == "stitch" and a.tool == nil then time = "suture" elseif time == "glass" and a.tool == nil then time = "glasshand" end
    t.at, t.ms = now, Treat.time(rec, time)
    face(body, pb:getX(), pb:getY())
    Meal.start(body, rec, st, { move = "loot", keep = true }, now) -- (the game's own move for treating somebody)
    local snd = Treat.SOUNDS[a.kind]
    if a.kind == "disinfect" and a.e.mw then snd = "FirstAidApplyAlcoholWipes" end
    t.sound = HN.tryOnce("tend.sound", function() return body:getEmitter():playSound(snd) end)
    HN.dlog(Store.fullName(rec) .. " starts on " .. (t.player ~= nil and "your" or Store.fullName(prec) .. "'s") .. " " .. Health.PARTS[a.i].name .. " (" .. a.kind .. ")")
    return true
end

local function quiet(body, st, t)
    Meal.stop(st)
    if t.sound ~= nil and body:getCurrentSquare() ~= nil then
        local s = t.sound
        t.sound = nil
        HN.tryOnce("tend.soundStop", function() body:getEmitter():stopOrTriggerSound(s) end)
    end
end

-- Leave off (or done). why: nil when there was no more to do.
local function stop(body, rec, st, why)
    local t = st.tend
    st.tend = nil
    if t == nil then return end
    if body ~= nil then quiet(body, st, t) end
    HN.log(Store.fullName(rec) .. " is done seeing to " .. (t.player ~= nil and "you" or Store.fullName(Store.get(t.id) or rec)) .. (why ~= nil and " (" .. why .. ")" or "") .. ": " .. (t.done or 0) .. " treatment(s)")
    if t.player ~= nil and (t.done or 0) > 0 and HN.Word ~= nil then HN.Word.mark(rec, HN.Grudge.key(t.player), "sawYou") HN.Word.turn(rec, HN.Grudge.key(t.player), nil, 8, true) end -- (v0.2.118)
    if t.player ~= nil and Tend.doneHook ~= nil then HN.tryOnce("tend.doneHook", Tend.doneHook, rec.id, t.done or 0, why) end
end
Tend.stop = stop
Tend.doneHook = nil -- fn(id, treatments, why): they have finished with you (the talk window says so)

-- Begin. t: { player } or { id }. Returns true when there is something they can do.
function Tend.begin(body, rec, st, t, now)
    if st.tend ~= nil then return true end
    st.tend = t
    t.n, t.done = 0, 0
    if nextOne(body, rec, st, t, now) then return true end
    st.tend = nil
    return false
end

local function working(body, rec, st, now)
    local t = st.tend
    if Goals.urgent(st) or st.swinging or st.asleep then return stop(body, rec, st, "something else came first") end
    local pb, prec = patient(t)
    if pb == nil then return stop(body, rec, st, "they are gone") end
    if math.floor(pb:getZ()) ~= math.floor(body:getZ()) or HN.dist2(body:getX(), body:getY(), pb:getX(), pb:getY()) > (Tend.REACH + 0.5) * (Tend.REACH + 0.5) then
        return stop(body, rec, st, "they walked off")
    end
    if not Tend.touch(body, pb) then return stop(body, rec, st, "there is something between them") end
    if t.id ~= nil then
        local pst = HN.RT.walkState(t.id)
        if Goals.urgent(pst) then return stop(body, rec, st, "they had to run") end
        hold(t.id, pst, pb, prec, now, rec.id)
    end
    if now - t.at < t.ms then return end
    quiet(body, st, t)
    t.n = t.n + 1
    local H, ok, why = Treat.hands(rec, st), nil, nil
    if t.id ~= nil then
        ok, why = Tend.done(t.id, t, H, rec.id, Store.fullName(rec), Store.fullName(rec))
    else
        local b = t.player:getBodyDamage():getBodyParts():get(t.i - 1)
        ok, why = ON[t.kind](t.player, b, H, t)
        if ok and Treat.GAIN[t.kind] ~= nil then H.gain(Treat.GAIN[t.kind], "treating a wound") end
        Tend.last = { by = rec.id, id = "you", i = t.i, kind = t.kind, ok = ok == true, why = why }
        if ok then HN.log(Store.fullName(rec) .. " sees to your " .. Health.PARTS[t.i].name .. ": " .. t.kind) end
    end
    if ok then t.done = t.done + 1 end
    if not ok or not nextOne(body, rec, st, t, now) then stop(body, rec, st, why) end
end

---------------------------------------------------------------------------
-- Going to help
---------------------------------------------------------------------------

local function free(body, rec, st, now)
    local g = st.goal
    if Goals.busy(st) or st.asleep or st.swinging or st.meal ~= nil or st.climbing ~= nil or st.smash ~= nil then return false end
    if g ~= nil and (g.useAt ~= nil or g.lying ~= nil or g.stage == "pack") or Goals.fixed(st) then return false end
    if g == nil and rec.goalX ~= nil then return false end -- (sent somewhere)
    return not Goals.zombieNear(st, now, body:getX(), body:getY(), 15)
end

-- Is there anybody to help? The people they see now, the nearest first.
function Tend.look(body, rec, st, now)
    if st.ppl == nil or not free(body, rec, st, now) then return nil end
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local best, bestD, bestKind, bestE = nil, nil, nil, nil
    for id, e in pairs(st.ppl) do
        local d2 = HN.dist2(x, y, e.x, e.y)
        local o, ost, ob = Store.get(id), HN.RT.walk[id], HN.RT.bodies[id]
        if now - e.at <= Meet.FORGET_MS and e.z == z and d2 <= Tend.HELP_R * Tend.HELP_R and (bestD == nil or d2 < bestD)
            and o ~= nil and ost ~= nil and ob ~= nil and (e.noHelp == nil or now >= e.noHelp) then
            local hurt = Tend.shows(o)
            if hurt == nil or ost.treat ~= nil then e.hurtAt = nil elseif e.hurtAt == nil then e.hurtAt = now end
            local taken = ost.tended ~= nil or ost.talk ~= nil or Goals.urgent(ost) or ost.asleep
            if not taken and hurt ~= nil and e.hurtAt ~= nil and now - e.hurtAt >= HN.Role.aidWait(rec, Tend.WAIT_MS, id) then
                if Tend.would(rec, st, id, o) then
                    if Tend.lets(o, ost, rec.id) then best, bestD, bestKind, bestE = id, d2, "tend", nil else e.noHelp = now + Tend.AGAIN_MS end
                end
            elseif not taken and d2 <= Tend.TELL_R * Tend.TELL_R and Stance.toward(ost, rec.id) == "ease" then
                for _, k in ipairs({ "water", "food" }) do
                    local lv = Needs.level(o, k == "food" and "hunger" or "thirst")
                    local own = k == "food" and Pack.food(o) or k == "water" and Pack.drink(o, ost, Needs.now()) or nil
                    if lv >= 2 and own == nil then
                        local thing = Give.would(rec, st, id, k, math.min(1, lv * 0.35))
                        if thing ~= nil and Give.offer(o, ost, thing) then best, bestD, bestKind, bestE = id, d2, "give", thing break end
                        e.noHelp = now + Tend.AGAIN_MS
                    end
                end
            end
        end
    end
    if best == nil then return nil end
    if st.goal ~= nil then
        st.goal.paused = true
        Goals.stopUse(st.goal)
        if rec.goalX ~= nil then Walk.halt(body, rec) end
    end
    st.help = { id = best, kind = bestKind, e = bestE, at = now }
    HN.log(Store.fullName(rec) .. " goes to " .. (bestKind == "tend" and "see to " .. Store.fullName(Store.get(best)) .. "'s wounds" or "give " .. Store.fullName(Store.get(best)) .. " " .. tostring(bestE.d)))
    return best
end

local function endHelp(body, rec, st, now, why)
    local h = st.help
    st.help = nil
    if h == nil then return end
    if h.giveAt ~= nil then Meal.stop(st) end
    if h.kind == "load" then st.loadNo = now + (why ~= nil and Tend.AGAIN_MS or 0) end -- (v0.3.6: could not get there: not again at once)
    local e = st.ppl ~= nil and st.ppl[h.id] or nil
    if e ~= nil then e.noHelp = now + Tend.AGAIN_MS end
    if why ~= nil then HN.dlog(Store.fullName(rec) .. " gives up helping: " .. why) end
    Goals.news(rec.id)
end

local function helping(body, rec, st, now)
    local h = st.help
    local ob, o, ost = HN.RT.bodies[h.id], Store.get(h.id), HN.RT.walk[h.id]
    if Goals.urgent(st) or st.swinging then return endHelp(body, rec, st, now, "something else came first") end
    if ob == nil or o == nil or ost == nil or not Body.isAlive(ob) or Goals.urgent(ost) or math.floor(ob:getZ()) ~= math.floor(body:getZ()) then return endHelp(body, rec, st, now, "they are gone") end
    if h.kind == "tend" and st.tend == nil and h.begun then return endHelp(body, rec, st, now) end
    if st.tend ~= nil then return end
    local x, y, ox, oy = body:getX(), body:getY(), ob:getX(), ob:getY()
    local d2 = HN.dist2(x, y, ox, oy)
    if now - h.at > Tend.GO_MS and h.giveAt == nil then return endHelp(body, rec, st, now, "they could not get there") end
    if d2 <= Tend.CALL_R * Tend.CALL_R and (h.kind ~= "load" or Tend.touch(body, ob)) then
        if ost.tended == nil then
            hold(h.id, ost, ob, o, now, rec.id)
            Talk.say(rec.id, body, Talk.wording(h.kind == "tend" and "holdstill" or "hereyou", Talk.manner(rec, st)))
        end
        hold(h.id, ost, ob, o, now, rec.id)
    end
    if d2 > 1.6 * 1.6 or not Tend.touch(body, ob) then
        -- (they have moved, or the walk ended short of them)
        if (h.x == nil or HN.dist2(h.x, h.y, ox, oy) > 2.25 or rec.goalX == nil) and (h.goAt == nil or now - h.goAt > 1000) then
            local d = math.sqrt(d2)
            local sq, at = nil, ob:getCurrentSquare()
            if d < 0.1 then d = 1 end
            for n = 1, 8 do -- (a square on their side of the fence: at first on this side of them, then all round)
                local q
                if n <= 4 then q = Body.findFreeSquare(math.floor(ox + (x - ox) / d), math.floor(oy + (y - oy) / d), math.floor(ob:getZ()), 0, 1)
                else q = Body.findFreeSquare(math.floor(ox), math.floor(oy), math.floor(ob:getZ()), 1, 1) end
                if q ~= nil and at ~= nil and Tend.open(q, at) then sq = q break end
            end
            h.goAt = now
            if sq == nil then return end
            h.x, h.y = ox, oy
            Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "to help somebody")
        end
        return
    end
    if rec.goalX ~= nil then
        Walk.halt(body, rec)
        HN.tryOnce("tend.stop", function() body:setMoving(false) end)
    end
    if tostring(body:getCurrentStateName()) ~= "ZombieIdleState" then return end
    face(body, ox, oy)
    face(ob, x, y)
    if h.kind == "tend" then
        h.begun = true
        if not Tend.begin(body, rec, st, { id = h.id }, now) then endHelp(body, rec, st, now, "there is nothing to be done") end
        return
    end
    if h.giveAt == nil then
        h.giveAt = now
        Meal.start(body, rec, st, { move = "loot", keep = true }, now)
        return
    end
    if now - h.giveAt < Tend.GIVE_MS then return end
    if h.kind == "load" then -- (v0.3.6: too much for one, so the strong one takes it: HN_Role)
        if Carry.fits(o, h.e) and Carry.drop(rec, h.e) then
            Carry.put(o, h.e)
            Carry.touch(o)
            Give.last = { id = h.id, from = rec.id, kind = "load", d = h.e.d }
            HN.log(Store.fullName(o) .. " carries " .. tostring(h.e.d) .. " for " .. Store.fullName(rec) .. " now")
        end
        return endHelp(body, rec, st, now)
    end
    local ok, _, need, kind = Give.offer(o, ost, h.e)
    if ok and Carry.drop(rec, h.e) then
        Give.take(ob, o, ost, h.e, need, kind, rec.id, Store.fullName(rec))
        Give.last = { id = h.id, from = rec.id, kind = kind, need = need, d = h.e.d }
        Talk.say(h.id, ob, Talk.wording("thanks", Talk.manner(o, ost)))
    end
    endHelp(body, rec, st, now)
end

-- Four times a second per survivor (see the header).
function Tend.step(body, rec, st, now)
    if not Tend.ON then return end
    if st.tended ~= nil and now > st.tended.till then letGo(body, rec, st) end
    if st.tend ~= nil then return working(body, rec, st, now) end
    if st.help ~= nil then return helping(body, rec, st, now) end
    if st.ppl == nil or (st.helpAt ~= nil and now < st.helpAt) then return end
    st.helpAt = now + Tend.LOOK_MS
    if Stance.quiet() and not Tend.testing then return end -- (the one-press tests are about other things)
    Tend.look(body, rec, st, now)
end

-- Their body goes, or a fresh start.
function Tend.cancel(body, rec, st)
    if st == nil then return end
    if st.tend ~= nil then stop(body, rec, st, "their body went away") end
    st.help, st.tended = nil, nil
end

return Tend
