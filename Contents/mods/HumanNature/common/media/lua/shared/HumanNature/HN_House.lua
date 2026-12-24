-- HN_House.lua (v0.2.115, interaction-plan.md P9): people who share a home. The first groups.
--
-- A household is a house and those who live in it: asked, accepted, free to leave, no fixed size
-- (the game's own factions and safehouses are the model). Nobody is made as one and nobody has to
-- lead it. It starts when somebody with a home asks another in: one they travel with, or a
-- friend. The other weighs it (House.weigh): what they make of the one who asks, need, safety,
-- company, how good the house is and what is in its larder, against a home of their own and a
-- crowd. And everybody who lives there has a say (House.welcome): the wariest of them counts.
--
-- What it is to live together:
--   * one home: they come back to it at night, shut it up, keep their food in the one larder and
--     eat out of it (HN_Home and HN_Larder: the same home on each of their records);
--   * they tell each other what they know when they are in together (Party.share);
--   * they see to each other's wounds and share food (HN_Tend: they are at ease with each other);
--   * they stand by each other, against people and beside each other against the dead (HN_Feud,
--     Flee.alliesHook);
--   * what is in it is theirs together: nobody of the house is a thief there, or in the way.
-- A bed somebody is lying in is taken: they find another.
--
-- They leave (House.check, once a game hour, the sum of HN_Party with the roof over their head on
-- top) when none of fondness, need or fear holds them: sooner for some than for others (loyalty).
-- One left alone in it just has a home again.
--
-- You: ask somebody to live with you where you stand ("Stay here with me"), if nobody else lives
-- there, and that house is home to both. A friend in their own home may ask you in. In a house of
-- yours only you ask people in. They do their share: the food they find comes home, and the house
-- is shut up at night.
--
-- Saved: Store.houses("hh")[id] = { b = the house, x, y, z, at, you = { [your key] = true } };
-- on each who lives there: rec.hh = id, rec.hhAt, rec.hhWhy. rec.hhNo[who] = when last asked.
--
-- All numbers are Joe's to change. Hook: House.more (fn(rec, id) -> points).
--
-- Call rate: House.step once a second per survivor with a body: two table reads for one who lives
-- alone or away from home; every House.LOOK_MS for one at home, over the people they see. The
-- check once a game hour. No game calls but Talk's.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Flee = require "HumanNature/HN_Flee"
local Home = require "HumanNature/HN_Home"
local Larder = require "HumanNature/HN_Larder"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Talk = require "HumanNature/HN_Talk"
local Stance = require "HumanNature/HN_Stance"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"

local House = {}
HN.House = House

House.ON = true
House.JOIN, House.GREY = 32, 4
House.STAY, House.LOYAL = 5, 0.12
House.ROOF = 10              -- for it: no home of their own
House.OWN, House.OWN_Q = 8, 0.4 -- against: one of their own, and how good it is
House.Q, House.FOOD, House.FOOD_MOST = 0.25, 3, 6 -- for it: how good the house is; each day's food in its larder
House.CROWD = 2              -- against: each one who lives there already
House.LET = 12               -- everybody there must think this much of the newcomer ...
House.LET_KIND, House.LET_CROWD = 0.2, 2 -- ... kindness helps (a point over 50), a full house does not
House.KNOWN = 120            -- game minutes they have known each other, unless they came together
House.AGAIN_MIN = 12 * 60
House.LOOK_MS, House.LOOK_R = 9000, 8
House.SHARE_MIN = 60
House.FRIEND_IN = 25         -- trust from which they ask you in
House.more = nil
House.testing = false
House.last = nil             -- the last thing that happened, for tests: { id, hh, what, why }

local function all() return Store.houses("hh") end
local lists = nil
function House.touch() lists = nil end
function House.members(id)
    if lists == nil then
        lists = {}
        for rid, r in pairs(Store.records()) do
            if r.hh ~= nil then
                if lists[r.hh] == nil then lists[r.hh] = {} end
                lists[r.hh][#lists[r.hh] + 1] = rid
            end
        end
        for _, l in pairs(lists) do table.sort(l) end
    end
    return lists[id] or {}
end
function House.of(rec) return rec.hh ~= nil and all()[rec.hh] or nil end
function House.share(a, b) return a.hh ~= nil and a.hh == b.hh end
-- Do they live with this one? who: an id, or your key.
function House.with(rec, who)
    if rec.hh == nil then return false end
    local o = Store.get(who)
    if o ~= nil then return o.hh == rec.hh end
    local h = House.of(rec)
    return h ~= nil and h.you ~= nil and h.you[who] == true
end

local function did(rec, hh, what, why)
    House.last = { id = rec.id, hh = hh, what = what, why = why, at = HN.now() }
end
local function name(id) local r = Store.get(id) return r ~= nil and Store.fullName(r) or "you" end

---------------------------------------------------------------------------
-- The two sides of asking
---------------------------------------------------------------------------

-- What it would be to them to live in this house with who (an id, or your key). home: the home it
-- is ({ b, q, box }); id: the household, or nil. already: they live there. Returns the sum, the
-- reason, and what stands against it.
function House.weigh(rec, st, who, home, id, already)
    local v, why, a = Party.weigh(rec, st, who, true)
    local own = 0
    if not already then
        if rec.home == nil or rec.home.b == home.b then v = v + House.ROOF
        else own = House.OWN + (rec.home.q or 0) * House.OWN_Q end
        local n = id ~= nil and #House.members(id) or 0
        v = v - n * House.CROWD
    else v = v + House.ROOF * 0.5 end
    v = v + (home.q or 0) * House.Q + math.min(House.FOOD_MOST, (home.box ~= nil and home.box.food or 0) / 0.6 * House.FOOD) - own
    if House.more ~= nil then v = v + (HN.tryOnce("house.more", House.more, rec, id) or 0) end
    return v, why, { own = own, loner = a.loner, trust = a.trust }
end

-- Would they move in? True and what for, or false and why: "grudge", "home", "loner", "dontknow".
function House.would(rec, st, who, home, id)
    local v, why, a = House.weigh(rec, st, who, home, id)
    if Party.isYou(who) and HN.Defend.isHostile(rec, st) then return false, "dontknow" end
    if Grey.over(rec, st, "house.join", v - House.JOIN, House.GREY, HN.now()) then return true, why end
    if Grudge.level(rec, who) > Grudge.goodLevel(rec, who) then return false, "grudge" end
    if v + a.own >= House.JOIN and a.own >= a.loner then return false, "home" end
    if v + a.loner >= House.JOIN and a.loner > 0 then return false, "loner" end
    return false, "dontknow"
end

-- Would those who live there have them? The one who asks is host. False, and who is against it.
function House.welcome(id, host, guest)
    local l = id ~= nil and House.members(id) or { host.id }
    for i = 1, #l do
        local r = Store.get(l[i])
        if r == nil then return false, l[i] end
        local v = Bond.trust(r, guest.id) + (Traits.personality(r, "kindness") - 50) * House.LET_KIND - (#l - 1) * House.LET_CROWD
        if Bond.fear(r, host.id) >= Bond.line(r, "fear") then v = House.LET end -- (they do not dare say so)
        if v < House.LET then return false, r.id end
    end
    return true
end

---------------------------------------------------------------------------
-- Moving in, and out
---------------------------------------------------------------------------

local function sameHome(rec, h, box)
    local old = rec.home
    if old ~= nil and old.b == h.b then
        if old.box == nil then old.box = box end
        return
    end
    rec.home = { b = h.b, x = h.x, y = h.y, z = h.z, q = h.q, at = Places.now(), shut = h.shut }
    if box ~= nil then
        rec.home.box = {}
        for k, v in pairs(box) do rec.home.box[k] = v end
    end
    Larder.move(rec, old)
end

-- A household in this home. first: whoever lives there (a record), or nil.
function House.found(home, first)
    local n = 0
    for _ in pairs(all()) do n = n + 1 end
    local id = "h" .. (first ~= nil and first.id or "y") .. "_" .. math.floor(Places.now()) .. "_" .. n
    all()[id] = { b = home.b, x = home.x, y = home.y, z = home.z, q = home.q, at = Places.now() }
    if first ~= nil then
        first.hh, first.hhAt, first.hhWhy = id, Places.now(), "love"
        House.touch()
    end
    return id
end

function House.moveIn(rec, id, why, with)
    local h = all()[id]
    if h == nil then return end
    if rec.hh ~= nil and rec.hh ~= id then House.leave(rec, "moves in with " .. name(with), true) end
    local host = Store.get(with)
    sameHome(rec, host ~= nil and host.home or h, host ~= nil and host.home ~= nil and host.home.box or nil)
    rec.hh, rec.hhAt, rec.hhWhy = id, Places.now(), why
    House.touch()
    if rec.party ~= nil and (rec.party.w == with or House.with(rec, rec.party.w)) then -- (they have got where they were going)
        Party.leave(rec, "they live here now", true)
        rec.partyNo = nil
    end
    -- everybody there is known to live there
    local l = House.members(id)
    for i = 1, #l do
        local o = Store.get(l[i])
        if o ~= rec then
            Meet.face(o, rec.id, Places.now()).h = h.b
            Meet.face(rec, o.id, Places.now()).h = h.b
        end
    end
    Goals.news(rec.id)
    did(rec, id, "moves in", why)
    HN.log(Store.fullName(rec) .. " moves in with " .. name(with) .. " (" .. tostring(why) .. "): " .. #l .. (h.you ~= nil and " and you" or "") .. " in the house now")
end

-- quiet: nothing is said. They keep nothing of the house but what they carry.
function House.leave(rec, why, quiet)
    local id = rec.hh
    if id == nil then return end
    rec.hh, rec.hhAt, rec.hhWhy = nil, nil, nil
    House.touch()
    if rec.home ~= nil and all()[id] ~= nil and rec.home.b == all()[id].b and #House.members(id) > 0 or all()[id] ~= nil and all()[id].you ~= nil then rec.home = nil end
    rec.hhNo = rec.hhNo or {}
    local body, st = HN.RT.bodies[rec.id], HN.RT.walk[rec.id]
    if body ~= nil and st ~= nil and not quiet then Talk.say(rec.id, body, Talk.wording("moveout", Talk.manner(rec, st))) end
    for _, oid in ipairs(House.members(id)) do rec.hhNo[oid] = Places.now() end
    Goals.news(rec.id)
    did(rec, id, "leaves", why)
    HN.log(Store.fullName(rec) .. " moves out: " .. why)
    House.tidy(id)
end

-- Nobody left, or one alone: no household any more.
function House.tidy(id)
    local h, l = all()[id], House.members(id)
    if h == nil then return end
    if #l == 0 or (#l == 1 and h.you == nil) then
        for i = 1, #l do
            local r = Store.get(l[i])
            r.hh, r.hhAt, r.hhWhy = nil, nil, nil
        end
        all()[id] = nil
        House.touch()
    end
end

-- Once a game hour, for one who shares a home: does it hold? True when they left.
function House.check(rec, st)
    local h, id = House.of(rec), rec.hh
    if h == nil then
        rec.hh = nil
        House.touch()
        return false
    end
    -- (v0.2.124: driven out, or something better found: they live elsewhere now)
    if rec.home ~= nil and h.b ~= nil and rec.home.b ~= h.b then
        local mine = rec.home
        House.leave(rec, "found another place to live", true)
        rec.home = mine
        return true
    end
    -- (they go by whoever there means most to them)
    local best, why = nil, nil
    local function ask(who)
        local v, y = House.weigh(rec, st, who, rec.home or h, id, true)
        if best == nil or v > best then best, why = v, y end
    end
    for _, oid in ipairs(House.members(id)) do if oid ~= rec.id then ask(oid) end end
    for key in pairs(h.you or {}) do ask(key) end
    if best == nil then House.tidy(id) return false end
    rec.hhWhy = why
    if best >= House.STAY - (Traits.personality(rec, "loyalty") - 50) * House.LOYAL then return false end
    House.leave(rec, "it is no good to them any more", why == "fear")
    return true
end

---------------------------------------------------------------------------
-- Asking somebody in
---------------------------------------------------------------------------

function House.ask(body, rec, st, o, ost, now)
    local nowMin = Places.now()
    rec.hhNo = rec.hhNo or {}
    rec.hhNo[o.id] = nowMin
    local ok, against = House.welcome(rec.hh, rec, o)
    if not ok then
        did(rec, rec.hh, "refuses", against)
        HN.dlog("not everybody would have " .. Store.fullName(o) .. " in the house: " .. name(against))
        return "not wanted"
    end
    local yes, why = House.would(o, ost, rec.id, rec.home, rec.hh)
    Talk.say(rec.id, body, Talk.wording("stayhere", Talk.manner(rec, st)))
    if not yes then
        did(rec, rec.hh, "turned down", why)
        HN.log(Store.fullName(o) .. " is asked to stay with " .. Store.fullName(rec) .. " and would rather not (" .. why .. ")")
        return "turned down"
    end
    local id = rec.hh or House.found(rec.home, rec)
    House.moveIn(o, id, why, rec.id)
    return "moves in"
end

local function atHome(rec, body) return Home.inside(rec, body) end

function House.look(body, rec, st, now)
    if rec.home == nil or not atHome(rec, body) or Goals.busy(st) or st.asleep or not Home.usable(rec, st) then return nil end
    local h = House.of(rec)
    if h ~= nil and h.you ~= nil then return nil end -- (in a house of yours only you ask people in)
    local x, y = body:getX(), body:getY()
    for id, e in pairs(st.ppl) do
        local o, ost = Store.get(id), HN.RT.walk[id]
        if o ~= nil and ost ~= nil and HN.RT.bodies[id] ~= nil and now - e.at <= Meet.FORGET_MS and HN.dist2(x, y, e.x, e.y) <= House.LOOK_R * House.LOOK_R
            and not House.share(rec, o) and not (Goals.busy(ost) or ost.asleep) and (o.hh == nil or #House.members(o.hh) <= 1) then
            local no = rec.hhNo ~= nil and rec.hhNo[id] or nil
            local came = o.party ~= nil and o.party.w == rec.id
            local m = Meet.met(rec, id)
            local known = came or (Stance.toward(st, id) == "ease" and Bond.friend(rec, id) and m ~= nil and Places.now() - m.f >= House.KNOWN and o.party == nil)
            if known and (no == nil or Places.now() - no >= House.AGAIN_MIN) then return House.ask(body, rec, st, o, ost, now) end
        end
    end
    return nil
end

-- Once a second per survivor (HN_Runtime, before the goals).
function House.step(body, rec, st, now)
    if not House.ON then return end
    if rec.hh ~= nil then
        local nowMin = Places.now()
        if st.hhCheck == nil then st.hhCheck = nowMin elseif nowMin - st.hhCheck >= 60 then
            st.hhCheck = nowMin
            if HN.tryOnce("house.check", House.check, rec, st) then return end
        end
        if st.ppl ~= nil and (st.hhShare == nil or nowMin - st.hhShare >= House.SHARE_MIN) and atHome(rec, body) then
            for id, e in pairs(st.ppl) do
                local o = Store.get(id)
                if o ~= nil and House.share(rec, o) and now - e.at <= Meet.FORGET_MS and HN.RT.bodies[id] ~= nil and HN.dist2(body:getX(), body:getY(), e.x, e.y) <= 49 and not HN.RT.walkState(id).asleep and not st.asleep then
                    st.hhShare = nowMin
                    HN.tryOnce("house.share", Party.share, rec, st, o, HN.RT.walkState(id), nowMin)
                    break
                end
            end
        end
    end
    if rec.home == nil or st.ppl == nil or (st.hhLook ~= nil and now < st.hhLook) then return end
    st.hhLook = now + House.LOOK_MS
    if Stance.quiet() and not House.testing then return end
    HN.tryOnce("house.look", House.look, body, rec, st, now)
end

---------------------------------------------------------------------------
-- You
---------------------------------------------------------------------------

-- The house you are standing in, as a home, when nobody else lives there as far as rec knows; or
-- nil. One of theirs with you in it already counts.
function House.here(rec, player)
    local sq = player:getCurrentSquare()
    local _, b = Places.buildingOf(sq)
    if b == nil then return nil end
    local w = HN.Feud.whose(rec, b)
    if w ~= nil and w ~= Grudge.key(player) and not House.with(rec, w) then return nil end
    for id, r in pairs(Store.records()) do -- (somebody's: they would know best)
        if id ~= rec.id and r.home ~= nil and r.home.b == b and not (r.hh ~= nil and House.with(r, Grudge.key(player))) then return nil end
    end
    local q = 20
    if rec.home ~= nil and rec.home.b == b then return rec.home end
    return { b = b, x = math.floor(player:getX()), y = math.floor(player:getY()), z = math.floor(player:getZ()), q = q }
end
-- The household of yours in this house, or nil.
function House.yours(b, key)
    for id, h in pairs(all()) do if h.b == b and h.you ~= nil and h.you[key] then return id end end
    return nil
end
-- They live with you from now on. here: House.here.
function House.withYou(rec, player, here, why)
    local key = Grudge.key(player)
    local id = House.yours(here.b, key) or (rec.home ~= nil and rec.home.b == here.b and rec.hh) or House.found(here, rec.home ~= nil and rec.home.b == here.b and rec or nil)
    local h = all()[id]
    h.you = h.you or {}
    h.you[key] = true
    Talk.knowName(rec, player) -- (nobody lives with a stranger)
    House.moveIn(rec, id, why, key)
    return id
end

---------------------------------------------------------------------------
-- Who else asks
---------------------------------------------------------------------------

-- Those of the house are somebody to run to and to stand beside.
local allies = Flee.alliesHook
Flee.alliesHook = function(rec, st, now, add)
    if allies ~= nil then allies(rec, st, now, add) end
    if rec.hh == nil or st.ppl == nil then return end
    for id, e in pairs(st.ppl) do
        if now - e.at <= Flee.ALLY_SEEN_MS and House.with(rec, id) and not Bond.friend(rec, id) and not Party.with(rec, id) then add(e.x, e.y, e.z, name(id)) end
    end
end
-- One larder: what one of them chose is the larder of all.
local box = Larder.box
Larder.box = function(rec, nowMin)
    if rec.hh ~= nil and rec.home ~= nil and rec.home.box == nil then
        for _, oid in ipairs(House.members(rec.hh)) do
            local o = Store.get(oid)
            if o ~= nil and o ~= rec and o.home ~= nil and o.home.b == rec.home.b and o.home.box ~= nil then
                rec.home.box = {}
                for k, v in pairs(o.home.box) do rec.home.box[k] = v end
                return rec.home.box
            end
        end
    end
    return box(rec, nowMin)
end
-- A bed with somebody in it is taken.
Goals.bedHook = function(rec, x, y, z)
    for id, st in pairs(HN.RT.walk) do
        local g = st.goal
        if id ~= rec.id and g ~= nil and g.lying ~= nil and g.place ~= nil and g.place.z == z and HN.dist2(g.place.x, g.place.y, x, y) <= 1.1 then return id end
    end
    return nil
end
-- Somebody of the house is gone from the world.
local remove = Store.remove
Store.remove = function(id)
    local r = Store.get(id)
    local hh = r ~= nil and r.hh or nil
    remove(id)
    House.touch()
    if hh ~= nil then House.tidy(hh) end
end

function House.describe(rec, me)
    local h = House.of(rec)
    if h == nil then return nil end
    local n = {}
    for _, oid in ipairs(House.members(rec.hh)) do if oid ~= rec.id then n[#n + 1] = name(oid) end end
    if h.you ~= nil and h.you[me] then n[#n + 1] = "you" end
    return "Shares a home with " .. table.concat(n, ", ") .. " (" .. (rec.hhWhy == "love" and "out of fondness" or rec.hhWhy == "fear" and "out of fear" or "for what there is in it") .. ")"
end

function House.reset() lists = nil end

return House
