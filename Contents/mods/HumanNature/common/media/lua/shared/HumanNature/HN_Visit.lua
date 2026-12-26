-- HN_Visit.lua (groups-near-plan.md, stage 1): they come to your door.
--
-- A group that has something in mind for you (HN_Envoy: an asking, a warning, a demand, an offer of
-- peace; here also: paying you back, trading) and knows where you live sends people. They walk the
-- whole way: far off on paper, by the clock, along a line; from where the ground near you begins,
-- in person, by the goal "caller". The change is where the loaded ground begins, never in your
-- sight. Going home is the same backwards.
--
--   before the house   they stop outside, on the side they come from, and wait for each other
--   you are in         whoever speaks walks up to you (HN_WalkUp shows it: "Got a minute?"). Press
--                      Talk: they say why they came, and you answer (HN_Parley, writing/groups.txt)
--   you are out, or    they call. Somebody who lives with you comes to the door, hears them out,
--   asleep             and tells you later. Nobody comes: they leave a note at the door, and go
--   a demand           two to four, armed. As above, but there is no note, and what you answer is
--                      weighed against what they see: they leave, or take it now, or come back
--   a raid             they gather, and go for whoever of the house is nearest, you too. The
--                      fighting is the fighting of any quarrel (HN_Feud, HN_Defend, and the squad
--                      work on top of those). One in three of them out of it: they run. The house
--                      beaten, or nobody there: they go to the food store, take what each can
--                      carry, and go home
--   you far away       it is worked out at the door on paper: your people at home hear them out,
--                      or fight; with nobody in, raiders are owed what they could carry, and it
--                      is gone from your store when you next stand before it
--
-- Do they know where you live? One of them has seen you at home (Visit.learn), or has been there.
--
-- Saved: Store.houses("grpVisit")[id] = { id, k, from = group, to = your key, who = { ids }, at,
-- d = { kind, ... }, leg = "in" | "door" | "loot" | "out", x, y, z (your home), hx, hy, hz (theirs),
-- said, ans, res, waitAt }; on each of them rec.vis = { id, fx, fy, t } (where they are on paper,
-- to a fraction); in a group's memory of you (Group.slot): yh = { x, y, z, at }, calledAt.
-- Not saved: how far a talk or a fight at the door has got (they begin again before the house).
--
-- All numbers are Joe's to change. Hooks: Visit.doneHook, fn(v, res): a visit is over.
--
-- Call rate: Visit.step once a game second, once for all: one compare while nobody is on their way
-- (nearly always); for each who is, one sum far away, and near you the goal has them (once a
-- second, a dozen compares; a walk order only when the last walk is over). A raid being fought:
-- one pass over those in it, once a second. Visit.learn once a game minute: one compare for each
-- survivor near you who is of a group. Visit.think once a game day for each group.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Body = require "HumanNature/HN_Body"
local Carry = require "HumanNature/HN_Carry"
local Walk = require "HumanNature/HN_Walk"
local Goals = require "HumanNature/HN_Goals"
local Talk = require "HumanNature/HN_Talk"
local Paper = require "HumanNature/HN_Paper"
local Grudge = require "HumanNature/HN_Grudge"
local Party = require "HumanNature/HN_Party"
local Feud = require "HumanNature/HN_Feud"
local Defend = require "HumanNature/HN_Defend"
local Larder = require "HumanNature/HN_Larder"
local Base = require "HumanNature/HN_Base"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local Barter = require "HumanNature/HN_Barter"
local War = require "HumanNature/HN_War"

local Visit = {}
HN.Visit = Visit

Visit.ON = true
Visit.AWAY = true            -- raiders come when you are out as well
Visit.REACH = 600            -- tiles: nobody walks further to you
Visit.HOME_R = 15            -- seen this near your home: they know where you live
Visit.THERE = 6              -- this near, on paper, they are there
Visit.LEG = 38               -- a walk at a time, near you
Visit.TRIES = 5              -- walks that led nowhere
Visit.SCORE = 58             -- as a goal (hunger 30 to 92, HN_Goals)
Visit.LONG = 2 * 1440        -- game minutes: on the road for so long, they give it up
Visit.WAIT = 60              -- game minutes they wait at a door on paper
Visit.R = 40                 -- you are in when you are this near your home
Visit.NEAR_YOU = 8           -- whoever speaks comes this near before walking up to you
Visit.GATHER_MS = 25000      -- the first waits so long for the others
Visit.CALL_MS = 12000        -- between two calls at the door
Visit.CALL_R = 30            -- somebody of yours this near hears them
Visit.UP_MS = 30000          -- between two tries to speak to you
Visit.UPS = 3                -- tries
Visit.STAY_MS = 150000       -- at a door nobody comes to (about an hour of the game)
Visit.TALK_MS = 3500         -- between one line and the next, with somebody of yours
Visit.NEAR = 2.4
Visit.FIGHT_MS = 120000      -- a raid is no siege
Visit.LOST = 3               -- one in so many out of it: that side has lost
Visit.GONE_MS = 20000        -- you are away from the fight for so long: you have left the house to them
Visit.BAGS = 4               -- things each takes out of the food store
Visit.LOOT_MS = 45000
Visit.AGAIN = 2 * 1440       -- a group does not send to you again within this
Visit.DEMAND = 3             -- so many go with a demand, at most (HN_War: never more than half)
Visit.POLITE = { ask = true, trade = true, gift = true, pay = true, warn = true, truce = true }
Visit.CARGO = { trade = true, gift = true, pay = true }
Visit.ASKS = { food = true, water = true, care = true } -- what they ask you for, or come to trade for
Visit.TOLL = { food = true, water = true }   -- what they demand of you (anything else: food)
Visit.LINE = { ask = "groups.doorask", trade = "grouptrade", gift = "groups.doorgift", pay = "groups.doorpay", warn = "groups.doorwarn", truce = "grouppeace", demand = "groups.doordemand" }
Visit.doneHook = nil
Visit.testHome, Visit.testStore = nil, nil -- (the one-press tests say where you live)
Visit.takeHook = nil         -- fn(v) -> true: a demand was turned down and they take it now (HN_Parley)
Visit.STOP = 12              -- on paper they stop this far before your home: outside it
Visit.WORSE = 3              -- hunger or thirst of this level on the road: they see to it first
Visit.last = nil             -- for tests: { id, k, from, res }
Paper.WORD.visit = "luck"    -- (should a walk be lost: HN_Paper has a word for it)
local live = {}              -- visit id -> what is going on at the door just now (this session)
Visit.live = live

local function all() return Store.houses("grpVisit") end
Visit.all = all
local function name(rec) return Store.fullName(rec) end
local function body_(id) local b = HN.RT.bodies[id] if b ~= nil and Body.isAlive(b) then return b end return nil end
local function say(rec, st, body, thought) HN.tryOnce("visit.say", Talk.say, rec.id, body, Talk.wording(thought, Talk.manner(rec, st))) end
local function nextId()
    local t = Store.houses("grpN")
    t.v = math.floor((t.v or 0) + 1)
    return "v" .. tostring(t.v)
end
local function now_(v) if live[v.id] == nil then live[v.id] = {} end return live[v.id] end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end

-- Those of a visit who are still on it: records.
local function members(v)
    local out = {}
    for i = 1, #v.who do
        local r = Store.get(v.who[i])
        if r ~= nil and r.vis ~= nil and r.vis.id == v.id then out[#out + 1] = r end
    end
    return out
end
Visit.members = members
-- ... and those of them who are here in person and can do something: { rec, body, st }.
local function down(q) return q.st.down ~= nil or (q.st.feud ~= nil and q.st.feud.mode == "away") or q.st.away ~= nil or Health.overall(q.rec) < 25 end
local function able(v)
    local l = {}
    for _, r in ipairs(members(v)) do
        local b = body_(r.id)
        if b ~= nil then l[#l + 1] = { rec = r, body = b, st = HN.RT.walkState(r.id) } end
    end
    return l
end
-- The visit a group has under way, or nil.
function Visit.from(gid)
    if Store.houseCount("grpVisit") == 0 then return nil end
    local now = Group.now()
    for _, v in pairs(all()) do if v.from == gid and now - v.at <= Visit.LONG * 1.5 then return v end end
    return nil
end
-- The visit this one is on, and whether they are the one who speaks.
function Visit.of(rec)
    if rec == nil or rec.vis == nil then return nil end
    local v = all()[rec.vis.id]
    if v == nil then return nil end
    local l = members(v)
    return v, l[1] == rec
end
-- (a group that has people out to you sends nobody else anywhere)
local busy = Envoy.busy
Envoy.busy = function(gid) return busy(gid) or Visit.from(gid) end

---------------------------------------------------------------------------
-- Where you live, and whether they know
---------------------------------------------------------------------------

-- Your home as others would find it: { x, y, z, b }, or nil. The house you share with others
-- first, then a base you have claimed, then a house that is yours alone.
function Visit.yourHome(key)
    if Visit.testHome ~= nil then return Visit.testHome end -- (the one-press tests: HN_VisitTest)
    local gid = Group.of(key)
    local h = gid ~= nil and Group.home(gid) or nil
    if h ~= nil then return { x = h.x, y = h.y, z = h.z or 0, b = h.b } end
    local ids = Base.of(key)
    local base = ids[1] ~= nil and Base.get(ids[1]) or nil
    if base ~= nil and base.x ~= nil then return { x = base.x, y = base.y, z = 0, base = ids[1] } end
    for _, hh in pairs(Store.houses("hh")) do
        if hh.you ~= nil and hh.you[key] and hh.x ~= nil then return { x = hh.x, y = hh.y, z = hh.z or 0, b = hh.b } end
    end
    return nil
end
-- Your food store: { x, y, z }, or nil.
function Visit.yourStore(key)
    if Visit.testHome ~= nil then return Visit.testStore end
    local gid = Group.of(key)
    local h = gid ~= nil and Group.home(gid) or nil
    local ids = Base.of(key)
    for i = 1, #ids do
        local base = Base.get(ids[i])
        local part = base ~= nil and Base.parts(base, "store")[1] or nil
        -- (a base's store counts when the base is where you live: not when you live with others elsewhere)
        if part ~= nil and (h == nil or Base.at(h.x, h.y) == ids[i]) then return { x = part.x, y = part.y, z = part.z or 0 } end
    end
    for _, id in ipairs(gid ~= nil and Group.members(gid) or {}) do
        local r = Store.get(id)
        if r ~= nil and r.home ~= nil and r.home.box ~= nil and (h == nil or r.home.b == h.b) then return { x = r.home.box.x, y = r.home.box.y, z = r.home.box.z or 0 } end
    end
    return nil
end
-- What this group knows of where you live: { x, y, z, at }, or nil. It is no good to them any
-- more when you have moved.
-- What a group keeps about you as a caller: where you live, when it last sent somebody. Kept
-- by your key: your side changes when somebody moves in with you, and this must not be lost then.
function Visit.memo(gid, key)
    local t = Store.houses("grpYouMemo")
    if t[key] == nil then t[key] = {} end
    if t[key][gid] == nil then t[key][gid] = {} end
    return t[key][gid]
end
function Visit.knowsYou(gid, key)
    if Group.get(gid) == nil then return nil end
    local home = Visit.yourHome(key)
    if home == nil then return nil end
    local m = Visit.memo(gid, key)
    if m.yh ~= nil and m.yh.x == home.x and m.yh.y == home.y then return home end
    return nil
end
function Visit.know(gid, key, home, now)
    if Group.get(gid) == nil or home == nil then return end
    Visit.memo(gid, key).yh = { x = home.x, y = home.y, z = home.z or 0, at = now or Group.now() }
end
Group.onChange(function(what, gid, other)
    for _, t in pairs(Store.houses("grpYouMemo")) do
        if what == "merged" and other ~= nil and t[other] ~= nil then
            if t[gid] == nil then t[gid] = t[other] end
            t[other] = nil
        elseif what == "gone" then t[gid] = nil end
    end
end)
-- Once a game minute: whoever of a group sees you at home knows where you live from then on.
function Visit.learn()
    local p = player()
    if p == nil or not Visit.ON then return end
    local key = Grudge.key(p)
    local home = Visit.yourHome(key)
    if home == nil or HN.dist2(p:getX(), p:getY(), home.x, home.y) > Visit.HOME_R * Visit.HOME_R then return end
    local mine = Group.of(key)
    for id in pairs(HN.RT.bodies) do
        local st = HN.RT.walk[id]
        local r = st ~= nil and st.seesPlayer and Store.get(id) or nil
        if r ~= nil and r.grp ~= nil and r.grp ~= mine and Group.get(r.grp) ~= nil and Visit.knowsYou(r.grp, key) == nil then
            Visit.know(r.grp, key, home)
            HN.log(name(r) .. " has seen where you live")
        end
    end
end

---------------------------------------------------------------------------
-- Setting out
---------------------------------------------------------------------------

-- Is this one at home and free to go: far away or in person?
function Visit.free(rec)
    if rec.home == nil or rec.pp ~= nil or rec.vis ~= nil or rec.come ~= nil then return false end
    local b = body_(rec.id)
    if b == nil then return HN.RT.bodies[rec.id] == nil and not Needs.asleep(rec) and Paper.atHome(rec) end
    local st = HN.RT.walkState(rec.id)
    if st.asleep or st.feud ~= nil or st.foe ~= nil or st.down ~= nil or st.talk ~= nil then return false end
    return HN.dist2(b:getX(), b:getY(), rec.home.x, rec.home.y) <= 400
end
-- Up to n of gid who would go to you, whoever has the most say first. hard: a demand or a raid
-- (HN_War's weighing; need: how short they are). Never everybody. nil: nobody would.
function Visit.pick(gid, n, key, now, hard, need)
    local side = Group.side(key)
    local says = Group.says(gid, now)
    local list = {}
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil and Visit.free(r) and Health.overall(r) >= Envoy.HP then
            local x = hard and (War.wouldGo(r, side, now, need or 0) + (hard == "demand" and 5 or 0) - War.GO) or Envoy.willing(r, side, now)
            if Group.over(gid, "visit.go|" .. r.id, side, x, now) then list[#list + 1] = { r = r, s = hard and Group.might(r) or (says.v[r.id] or 0) } end
        end
    end
    table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.r.id < b.r.id end)
    local most = math.min(n, #Group.members(gid) - 1)
    if hard then most = math.min(most, math.max(1, math.floor(#Group.members(gid) / 2))) end
    if most < 1 or #list == 0 then return nil end
    local out = {}
    for i = 1, math.min(most, #list) do out[i] = list[i].r end
    return out
end

-- Send people to you. who: records. Returns the visit, or nil and why: "home" (they have no house),
-- "where" (you have none), "busy", "far".
function Visit.start(gid, kind, key, who, data, now)
    now = now or Group.now()
    local home, dest = Group.home(gid), Visit.yourHome(key)
    if home == nil then return nil, "home" end
    if dest == nil then return nil, "where" end
    if Envoy.busy(gid) ~= nil then return nil, "busy" end
    local d = math.sqrt(HN.dist2(home.x, home.y, dest.x, dest.y))
    if d > Visit.REACH then return nil, "far" end
    local v = { id = nextId(), k = kind, from = gid, to = key, who = {}, at = now, d = data or {}, leg = "in",
        x = dest.x, y = dest.y, z = dest.z or 0, hx = home.x, hy = home.y, hz = home.z or 0 }
    for i = 1, #who do
        local r = who[i]
        v.who[i] = r.id
        r.vis = { id = v.id }
        if body_(r.id) == nil then
            if Needs.asleep(r) then Needs.wake(r, Needs.now()) end
            r.pp = { k = "visit", til = now + Visit.LONG * 2 }
        else Goals.news(r.id) end
    end
    Store.markHouse("grpVisit", v.id, v) -- (the store keeps count of them: it has to be told)
    Visit.memo(gid, key).calledAt = now
    local names = {}
    for i = 1, #who do names[i] = name(who[i]) end
    HN.log(table.concat(names, " and ") .. " of " .. Group.name(gid) .. " set out for your place (" .. kind .. ", " .. HN.round(d) .. " tiles)")
    return v
end

-- What a visit carries is marked on the things themselves, as with any errand (HN_Envoy).
function Visit.cargo(v)
    local out = {}
    for _, r in ipairs(members(v)) do
        Carry.best(r, function(x) if x.cg == v.id then out[#out + 1] = { e = x, rec = r } end return nil end)
    end
    return out
end
local function unmark(v)
    for i = 1, #v.who do
        local r = Store.get(v.who[i])
        if r ~= nil then Carry.best(r, function(x) if x.cg == v.id then x.cg = nil end return nil end) end
    end
end

-- A group has something in mind for you (HN_Envoy.intend): if it knows where you live, somebody
-- goes. Returns the visit, or nil and why.
function Visit.plan(gid, now)
    local g = Group.get(gid)
    local i = g ~= nil and g.intent or nil
    if not Visit.ON or i == nil or g.hh == nil then return nil, "nothing" end
    local p = player()
    if p == nil then return nil, "you" end
    local key = Grudge.key(p)
    if i.to ~= key and i.to ~= Group.side(key) then return nil, "you" end
    if Visit.knowsYou(gid, key) == nil then return nil, "where" end
    local m = Visit.memo(gid, key)
    if m.calledAt ~= nil and now - m.calledAt < Visit.AGAIN then return nil, "again" end
    local hard = i.k == "demand" and "demand" or nil
    local data = {}
    for k2, x in pairs(i.d or {}) do data[k2] = x end
    data.kind = data.kind or "food"
    if i.k == "ask" and not Visit.ASKS[data.kind] then return nil, "kind" end -- (weapons and such they do not come asking you for)
    if hard and not Visit.TOLL[data.kind] then data.kind = "food" end
    -- (they said they would keep away from you: nobody comes calling in peace while that stands)
    if not hard and i.k ~= "truce" and i.k ~= "warn" and #Envoy.pacts(gid, Group.side(key), "promise") > 0 then return nil, "promised" end
    local need = hard and data.why == "need" and Commons.short(gid, data.kind, now) or 0
    local who = Visit.pick(gid, hard and Visit.DEMAND or 1, key, now, hard, need)
    if who == nil then return nil, "nobody" end
    if hard and #who < 2 and Group.size(gid) >= 4 then return nil, "few" end -- (a demand is a show of strength)
    local v, why = Visit.start(gid, i.k, key, who, data, now)
    if v == nil then return nil, why end
    -- (an offer of peace is easier to take with something in hand)
    if i.k == "truce" and Commons.short(gid, "food", now) < Envoy.ASK then
        local l = Envoy.loadUp(gid, "food", 1, who, now)
        for j = 1, #l do l[j].cg = v.id end
    end
    return v
end
local intend = Envoy.intend
Envoy.intend = function(gid, kind, side, data, now)
    local new = intend(gid, kind, side, data, now)
    if new then HN.tryOnce("visit.plan", Visit.plan, gid, now) end
    return new
end

-- Once a game day for each group, after everything else it might do: pay you back what it owes;
-- bring things to trade.
function Visit.think(gid, g, now)
    if not Visit.ON or Group.youLead(gid) or g.hh == nil or Envoy.busy(gid) ~= nil then return nil end
    local p = player()
    if p == nil then return nil end
    local key = Grudge.key(p)
    local side = Group.side(key)
    if side == gid then return nil end -- (you live with them: nobody calls at their own door)
    if g.intent ~= nil then -- (something they have had in mind since before they knew where you live)
        return Visit.plan(gid, now) ~= nil and g.intent.k or nil
    end
    if Visit.knowsYou(gid, key) == nil then return nil end
    local m = Visit.memo(gid, key)
    if m.calledAt ~= nil and now - m.calledAt < Visit.AGAIN then return nil end
    for _, pc in ipairs(Envoy.pacts(gid, nil, "debt")) do
        if (pc.to == side or pc.to == key) and Commons.short(gid, pc.kind, now) < Envoy.SPARE then
            local who = Visit.pick(gid, 1, key, now)
            local v = who ~= nil and Visit.start(gid, "pay", key, who, { kind = pc.kind, pact = pc.id, owed = pc.v }, now) or nil
            if v ~= nil then
                local l = Envoy.loadUp(gid, pc.kind, pc.v, who, now)
                for j = 1, #l do l[j].cg = v.id end
                if #l > 0 then return "pay" end
                Visit.over(v, "nothing") -- (nobody goes with empty hands)
            end
        end
    end
    -- afraid of you, or at odds with you and kind at heart: something to make it better
    local s0 = Group.standing(gid, side, now)
    local voice = Store.get(Group.voice(gid, now) or "")
    if (s0.word == "afraid" or (s0.word == "odds" and voice ~= nil and HN.Traits.personality(voice, "kindness") >= 60)) and Commons.short(gid, "food", now) < Envoy.SPARE
        and (m.giftAt == nil or now - m.giftAt >= Envoy.ASK_AGAIN) then
        local who = Visit.pick(gid, 1, key, now)
        local v = who ~= nil and Visit.start(gid, "gift", key, who, { kind = "food" }, now) or nil
        if v ~= nil then
            m.giftAt = now
            local l = Envoy.loadUp(gid, "food", 2, who, now)
            for j = 1, #l do l[j].cg = v.id end
            if #l > 0 then return "gift" end
            Visit.over(v, "nothing")
        end
    end
    local have, want = Barter.wares(gid, now)
    if have ~= nil and Visit.ASKS[want] and #Envoy.pacts(gid, side, "promise") == 0 and not Barter.shut(gid, side, now) and (m.tried == nil or now - m.tried >= Barter.AGAIN) then
        local s = Group.standing(gid, side, now)
        if s.word == "friends" or s.word == "good" or s.word == "nothing" then
            local who = Visit.pick(gid, 2, key, now)
            local v = who ~= nil and Visit.start(gid, "trade", key, who, { kind = have, want = want }, now) or nil
            if v ~= nil then
                m.tried = now
                local l = Envoy.loadUp(gid, have, 99, who, now)
                for j = 1, #l do l[j].cg = v.id end
                return "trade"
            end
        end
    end
    return nil
end
Envoy.thinkers[#Envoy.thinkers + 1] = Visit.think

-- They would come at you (HN_War asks). True: they are on their way.
War.onRaid = function(gid, side, ids)
    if not Visit.ON then return false end
    local p = player()
    if p == nil then return false end
    local key = Grudge.key(p)
    if Visit.knowsYou(gid, key) == nil then return false end
    local now = Group.now()
    local w = War.of(gid, side)
    local who = Visit.pick(gid, War.MOST, key, now, "raid", 0)
    if who == nil then return false end
    local v = Visit.start(gid, "raid", key, who, { kind = w ~= nil and w.kind or "food", why = w ~= nil and w.why or "grudge" }, now)
    return v ~= nil
end

---------------------------------------------------------------------------
-- The end of it
---------------------------------------------------------------------------

function Visit.over(v, res)
    for i = 1, #v.who do
        local r = Store.get(v.who[i])
        if r ~= nil and r.vis ~= nil and r.vis.id == v.id then
            r.vis = nil
            if r.pp ~= nil and r.pp.k == "visit" then r.pp = nil end
            Goals.news(r.id)
        end
    end
    unmark(v)
    Store.markHouse("grpVisit", v.id, nil)
    live[v.id] = nil
    Visit.last = { id = v.id, k = v.k, from = v.from, res = res or v.res }
    HN.log("The visit of " .. Group.name(v.from) .. " is over (" .. v.k .. ": " .. tostring(res or v.res) .. ")")
    if Visit.doneHook ~= nil then HN.tryOnce("visit.done", Visit.doneHook, v, res or v.res) end
end
-- They turn for home.
local function leave(v, res)
    if v.leg == "out" then return end
    v.leg, v.res = "out", res or v.res
    live[v.id] = nil
    HN.log("They go home: " .. tostring(v.res))
    for _, r in ipairs(members(v)) do
        r.vis.fx, r.vis.fy, r.vis.t = nil, nil, nil
        Goals.news(r.id)
    end
end
Visit.leave = leave
-- Peace is made while they are on the road to you with a demand or worse: they turn round.
local peace = Envoy.onTruce
Envoy.onTruce = function(a, b, now)
    if peace ~= nil then peace(a, b, now) end
    for _, v in pairs(all()) do
        local side = Group.side(v.to)
        if (v.k == "raid" or v.k == "demand") and v.leg == "in" and (v.from == a and (b == side or b == v.to) or v.from == b and (a == side or a == v.to)) then leave(v, "truce") end
    end
end

---------------------------------------------------------------------------
-- Far away: along a line, by the clock
---------------------------------------------------------------------------

local function ground(x, y) return HN.RT.edgeDist(x, y) >= HN.RT.EDGE_BUILD and getCell():getGridSquare(math.floor(x), math.floor(y), 0) ~= nil end

-- One of them, on paper. Returns "there" when they stand where they were going.
local function walkPaper(v, rec, nowMin)
    local c = rec.vis
    if rec.pp == nil or rec.pp.k ~= "visit" then rec.pp = { k = "visit", til = nowMin + Visit.LONG * 2 } end
    local tx, ty, tz = v.x, v.y, v.z
    if v.leg == "out" then
        local h = rec.home
        tx, ty, tz = v.hx, v.hy, v.hz
        if h ~= nil then tx, ty, tz = h.x, h.y, h.z or 0 end
    end
    local dt = nowMin - (c.t or nowMin)
    c.t = nowMin
    c.fx, c.fy = c.fx or rec.x, c.fy or rec.y
    local dx, dy = tx - c.fx, ty - c.fy
    local d = math.sqrt(dx * dx + dy * dy)
    if d <= (v.leg == "out" and Visit.THERE or Visit.STOP) then
        if v.leg == "out" then Store.setPos(rec, tx, ty, tz) end
        return "there"
    end
    if Needs.level(rec, "hunger") >= Visit.WORSE or Needs.level(rec, "thirst") >= Visit.WORSE then
        HN.tryOnce("visit.eat", function() Paper.drink(rec, nowMin) Paper.eat(rec, nowMin) end)
    end
    if dt <= 0 then return nil end
    local step = math.min(d, dt / math.max(0.0001, Paper.walkMinutes(1)))
    c.fx, c.fy = c.fx + dx / d * step, c.fy + dy / d * step
    local x, y, z = c.fx, c.fy, 0
    if ground(x, y) then -- (here they are seen: on a spot where somebody can stand)
        local sq = Body.findFreeSquare(math.floor(x), math.floor(y), 0, 0, 4)
        if sq == nil then return nil end
        x, y, z = sq:getX(), sq:getY(), sq:getZ()
        c.fx, c.fy = x, y
    end
    Store.setPos(rec, x, y, z)
    return nil
end

-- Your people who are at home, far from you, awake: records.
local function yoursAtHome(v)
    local out = {}
    local gid = Group.of(v.to)
    for _, id in ipairs(gid ~= nil and Group.members(gid) or {}) do
        local r = Store.get(id)
        if r ~= nil and Envoy.atHome(r) and HN.dist2(r.x, r.y, v.x, v.y) <= 900 then out[#out + 1] = r end
    end
    return out
end

-- They have stood at your door, and you were far away. What comes of it.
function Visit.absent(v, now)
    local P = HN.Parley
    if v.ans ~= nil and v.k ~= "raid" then return leave(v, v.res or "said") end -- (they have had their answer)
    local who, hosts = members(v), yoursAtHome(v)
    Visit.know(v.from, v.to, { x = v.x, y = v.y, z = v.z }, now)
    if v.k == "raid" then
        if not Visit.AWAY then return leave(v, "nobody") end
        local mine = Group.of(v.to)
        local won, hurt = true, 0
        if #hosts > 0 then
            local res = War.fight(who, hosts, true, Group.voice(v.from, now), mine ~= nil and Group.voice(mine, now) or hosts[1].id, now)
            won, hurt = res.won == "att", res.hurtD
            War.addCost(v.from, Group.side(v.to), War.COST.wound * res.hurtA + (won and 0 or War.COST.lost), now) -- (setting out was booked by HN_War)
        end
        local n = 0
        if won then for _, r in ipairs(who) do if Health.overall(r) >= 50 then n = n + Visit.BAGS end end end
        local sign = { k = "raid", from = v.from, by = hosts[1] ~= nil and hosts[1].id or nil, owe = n, who = v.who, hurt = hurt, won = won, at = now }
        if P ~= nil then P.sign(v.to, sign) end
        -- (your second says it into their set there and then: HN_Lead)
        if P ~= nil and HN.Lead ~= nil and #hosts > 0 then HN.tryOnce("lead.raided", HN.Lead.raided, v, hosts, won, sign, now) end
        if won then Group.note(v.from, Group.side(v.to), { k = "settled", v = War.SETTLED.won, src = who[1].id, what = "took what they felt they were owed" }, now) end
        HN.log(Group.name(v.from) .. " raid your place while you are away: " .. (won and "they go through the food store" or "your people beat them off"))
        return leave(v, won and "won" or "lost")
    end
    if #hosts > 0 then
        -- (somebody who may answer for the house does: your second, or whoever leads it. HN_Lead)
        local res, host = nil, nil
        if P ~= nil and HN.Lead ~= nil then res, host = HN.tryOnce("lead.door", HN.Lead.door, v, hosts, now, true) end
        if res == nil and P ~= nil then P.sign(v.to, { k = "told", from = v.from, by = hosts[1].id, what = v.k, d = v.d, at = now }) end
        HN.log(name(host or hosts[1]) .. " hears out " .. Group.name(v.from) .. " at your door while you are away (" .. v.k .. ": " .. tostring(res or "heard") .. ")")
        return leave(v, res or "heard")
    end
    if Visit.POLITE[v.k] and P ~= nil then P.sign(v.to, { k = "note", from = v.from, by = who[1].id, what = v.k, d = v.d, x = v.x, y = v.y, z = v.z, at = now }) end
    HN.log(Group.name(v.from) .. " find nobody at your place (" .. v.k .. ")")
    leave(v, "nobody")
end

-- One visit, once a game second.
local function one(v, nowMin, now)
    local l = members(v)
    if #l == 0 or Group.get(v.from) == nil then return Visit.over(v, "lost") end
    if nowMin - v.at > Visit.LONG then return Visit.over(v, "too long") end
    local bodies, home, atDoor = 0, 0, 0
    for _, r in ipairs(l) do
        if HN.RT.bodies[r.id] ~= nil then
            bodies = bodies + 1
            r.vis.t, r.vis.fx, r.vis.fy = nil, nil, nil
        elseif v.leg == "door" or v.leg == "loot" then
            atDoor = atDoor + 1 -- (their body was put away where it stood: you have gone, or the game was loaded)
        else
            local how = walkPaper(v, r, nowMin)
            if how == "there" then if v.leg == "out" then home = home + 1 else atDoor = atDoor + 1 end end
        end
    end
    if v.leg == "out" then
        if home == #l then
            for _, r in ipairs(l) do Store.setPos(r, (r.home or {}).x or v.hx, (r.home or {}).y or v.hy, (r.home or {}).z or v.hz) end
            Visit.over(v, v.res)
        end
        return
    end
    if bodies > 0 then
        v.waitAt = nil
        local L = live[v.id]
        if v.leg == "door" and L ~= nil and L.fight ~= nil then HN.tryOnce("visit.watch", Visit.watch, v, L, now) end
        if v.leg == "loot" then HN.tryOnce("visit.looted", Visit.looted, v, now) end
        return
    end
    if atDoor == 0 then return end
    if v.leg == "loot" then -- (the house was theirs, and you are far away now: what they could carry is owed to them)
        local n = 0
        for _, r in ipairs(l) do if Health.overall(r) >= 50 then n = n + Visit.BAGS end end
        if HN.Parley ~= nil then HN.Parley.sign(v.to, { k = "raid", from = v.from, owe = n, who = v.who, at = nowMin }) end
        return leave(v, v.res or "won")
    end
    if v.leg == "door" then -- (they were before your house in person, and are not any more: they begin again, as after a load)
        if v.said then return leave(v, v.res or "said") end
        v.leg, v.waitAt = "in", nil
        live[v.id] = nil
        for _, r in ipairs(l) do r.vis.fx, r.vis.fy, r.vis.t = nil, nil, nil end
        return
    end
    -- (they stand at your door, and nobody is to be seen)
    v.waitAt = v.waitAt or nowMin
    if nowMin - v.waitAt >= Visit.WAIT then Visit.absent(v, nowMin) end
end
Visit.one = one

function Visit.step(now)
    if Store.houseCount("grpVisit") == 0 then return end
    local nowMin = Group.now()
    local ids = {}
    for id in pairs(all()) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local v = all()[id]
        if v ~= nil then HN.tryOnce("visit.one", one, v, nowMin, now) end
    end
    for id in pairs(live) do if all()[id] == nil then live[id] = nil break end end
end

---------------------------------------------------------------------------
-- Near you: walking
---------------------------------------------------------------------------

-- To this square, a leg at a time: "there", "way" or "no".
local function to(body, rec, st, g, tx, ty, tz, r, now)
    local x, y = body:getX(), body:getY()
    local d = math.sqrt(HN.dist2(x, y, tx + 0.5, ty + 0.5))
    if d <= r and (math.floor(body:getZ()) == tz or d > 3) then
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        g.tries, g.best, g.goAt = 0, nil, nil
        return "there"
    end
    if rec.goalX ~= nil or (g.goAt ~= nil and now - g.goAt < 2500) then return "way" end
    g.goAt = now
    -- (no nearer than before the last walk: another try, and then no more)
    if g.best ~= nil and d > g.best - 2 then
        g.tries = (g.tries or 0) + 1
        if g.tries > Visit.TRIES then g.tries, g.best = 0, nil return "no" end
    else g.tries = 0 end
    g.best = math.min(g.best or d, d)
    local sq = nil
    if d <= Visit.LEG then sq = Body.findFreeSquare(tx, ty, tz, 0, 2) end
    -- (a long way: a leg of it; shorter and shorter where the ground ahead is not loaded, so that
    -- they get to its edge and go on from there on paper)
    local leg = Visit.LEG
    while sq == nil and leg >= 4 do
        if leg < d then sq = Body.findFreeSquare(math.floor(x + (tx - x) / d * leg), math.floor(y + (ty - y) / d * leg), 0, 0, leg > 12 and 5 or 2) end
        leg = leg - 7
    end
    if sq ~= nil and Goals.go(body, rec, st, g, sq:getX(), sq:getY(), sq:getZ()) == true and d <= r + 2 then return "there" end
    return "way"
end

-- Where they stop: before the house, on the side they come from.
function Visit.spot(v, x, y)
    local x1, y1, x2, y2 = v.x, v.y, v.x, v.y
    local sq0 = getCell():getGridSquare(v.x, v.y, v.z)
    local def = sq0 ~= nil and Places.buildingOf(sq0) or nil
    if def ~= nil then x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2() end
    local mx, my = math.floor((x1 + x2) / 2), math.floor((y1 + y2) / 2)
    local best, bestD = nil, nil
    for _, q in ipairs({ { mx, y1 - 3 }, { mx, y2 + 2 }, { x1 - 3, my }, { x2 + 2, my } }) do
        local sq = getCell():getGridSquare(q[1], q[2], 0)
        local f = sq ~= nil and Body.freeNear(q[1], q[2], 0) or nil
        if f ~= nil and f:getRoom() == nil then
            local d = HN.dist2(x, y, f:getX(), f:getY())
            if bestD == nil or d < bestD then best, bestD = f, d end
        end
    end
    if best == nil then return v.x, v.y end
    return best:getX(), best:getY()
end

-- You, when you are in: near your home, alive.
local function youIn(v)
    local p = player()
    if p == nil or Grudge.key(p) ~= v.to then return nil end
    if HN.dist2(p:getX(), p:getY(), v.x, v.y) > Visit.R * Visit.R then return nil end
    return p
end
Visit.youIn = youIn
-- Those who live or go with you and are about: near (x, y), in person. { rec, body, st }
local function yours(v, x, y, r)
    local l = {}
    for id, b in pairs(HN.RT.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and rec.vis == nil and rec.ride == nil and Body.isAlive(b) and Party.kin(rec, v.to) and HN.dist2(b:getX(), b:getY(), x, y) <= r * r then
            l[#l + 1] = { rec = rec, body = b, st = HN.RT.walkState(id) }
        end
    end
    table.sort(l, function(a, b) return a.rec.id < b.rec.id end)
    return l
end
Visit.yours = yours
local function nearest(l, x, y, awake)
    local best, bestD = nil, nil
    for i = 1, #l do
        local q = l[i]
        if not down(q) and not (awake and (q.st.asleep or q.st.talk ~= nil or q.st.feud ~= nil)) then
            local d = HN.dist2(x, y, q.body:getX(), q.body:getY())
            if bestD == nil or d < bestD then best, bestD = q, d end
        end
    end
    return best, bestD
end

---------------------------------------------------------------------------
-- At the door, in peace (and with a demand)
---------------------------------------------------------------------------

-- Those of the house who are in and up: records.
local function inOf(l)
    local out = {}
    for i = 1, #l do
        local st = l[i].st
        if not down(l[i]) and not st.asleep and st.talk == nil and st.feud == nil and st.foe == nil then out[#out + 1] = l[i].rec end
    end
    return out
end

-- A note at the door (a real thing: Base.Note with what it says as its name).
function Visit.note(x, y, z, text)
    local sq = getCell():getGridSquare(x, y, z or 0)
    if sq == nil then return false end
    local it = sq:AddWorldInventoryItem("Base.Note", 0.5, 0.5, 0)
    if it == nil then return false end
    it:setName(text)
    it:setCustomName(true)
    return true
end

-- Whoever speaks, once a second while they stand before your house.
local function door(v, L, body, rec, st, g, now)
    local P = HN.Parley
    local hard = v.k == "demand"
    -- (a talk with you has been held, or they tried to get one)
    if L.up ~= nil and st.toYou == nil and st.talk == nil then L.up = nil end
    if v.k == "raid" then return end -- (they have had their answer, and take it now)
    if v.ans ~= nil then
        if Visit.takeHook ~= nil and Visit.takeHook(v) then return Visit.attack(v, now) end
        return leave(v, v.res or "said")
    end
    -- (said, and the talk ended with no answer, whoever ended it: a demand is put to you again for
    -- as often as they try, and only then is it a no; anything else is left there)
    if v.said and (v.k ~= "demand" or (L.ups or 0) >= Visit.UPS) then
        if P ~= nil then HN.tryOnce("parley.unanswered", P.unanswered, v, rec, now) end
        if v.k == "raid" then return end
        return leave(v, v.res or "said")
    end
    local p = youIn(v)
    local LD = P ~= nil and HN.Lead or nil
    -- (a house somebody else leads: it is not you they have come to see)
    if p ~= nil and LD ~= nil and LD.theirs(v.to) then p = nil end
    local x, y = body:getX(), body:getY()
    if p ~= nil and p:isAsleep() then
        -- (somebody calls before your house: you wake)
        if L.callAt == nil or now - L.callAt > Visit.CALL_MS then
            L.callAt = now
            say(rec, st, body, "groupcall")
            if HN.dist2(x, y, p:getX(), p:getY()) <= Visit.CALL_R * Visit.CALL_R then HN.tryOnce("visit.wake", function() p:forceAwake() end) end
        end
        return
    end
    if p ~= nil then
        if (L.ups or 0) >= Visit.UPS then
            if P ~= nil then HN.tryOnce("parley.unanswered", P.unanswered, v, rec, now) end
            if v.k == "raid" then return end
            return leave(v, v.res or "no answer")
        end
        local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        if HN.dist2(x, y, p:getX(), p:getY()) > Visit.NEAR_YOU * Visit.NEAR_YOU then
            if to(body, rec, st, g, px, py, pz, Visit.NEAR_YOU - 1, now) == "no" then L.ups = (L.ups or 0) + 1 end
            return
        end
        if L.upAt ~= nil and now - L.upAt < Visit.UP_MS then return end
        L.upAt, L.up, L.ups = now, true, (L.ups or 0) + 1
        if rec.goalX ~= nil then Walk.halt(body, rec) end
        st.toYou = { thread = "groups." .. v.k, at = now, player = p } -- (HN_WalkUp walks them over and says so)
        if HN.WalkUp ~= nil then HN.WalkUp.last = { id = rec.id, thread = "groups." .. v.k, how = "comes" } end -- (it writes to this as they arrive)
        HN.log(name(rec) .. " of " .. Group.name(v.from) .. " has come to see you (" .. v.k .. ")")
        return
    end
    -- (you are not there: they call, and somebody of yours may come)
    local all2 = yours(v, v.x, v.y, Visit.CALL_R)
    local o = nil
    for i = 1, #all2 do if all2[i].rec.id == L.host and not down(all2[i]) then o = all2[i] end end
    if o == nil then
        L.host = nil
        if now - L.at > Visit.STAY_MS then
            if Visit.POLITE[v.k] and P ~= nil then
                P.sign(v.to, { k = "note", from = v.from, by = rec.id, what = v.k, d = v.d, x = math.floor(x), y = math.floor(y), z = math.floor(body:getZ()), at = Group.now() })
            end
            return leave(v, "nobody")
        end
        if L.callAt ~= nil and now - L.callAt < Visit.CALL_MS then return end
        L.callAt = now
        say(rec, st, body, "groupcall")
        o = nearest(all2, x, y, true)
        -- (whoever may answer for the house comes, if they are in: HN_Lead)
        local may = LD ~= nil and LD.host(v.to, inOf(all2), Group.now()) or nil
        for i = 1, #all2 do if may ~= nil and all2[i].rec == may then o = all2[i] end end
        if o ~= nil then
            L.host, L.hostAt, L.line = o.rec.id, now, 0
            Goals.news(o.rec.id)
        end
        return
    end
    if HN.dist2(x, y, o.body:getX(), o.body:getY()) > Visit.NEAR * Visit.NEAR then
        if now - L.hostAt > Visit.STAY_MS then L.host = nil end
        return
    end
    if L.line == 0 then
        HN.tryOnce("visit.face", function() body:faceLocationF(o.body:getX(), o.body:getY()) o.body:faceLocationF(x, y) end)
        say(rec, st, body, Visit.LINE[v.k] or "groupcall")
        L.line, L.lineAt = 1, now
        return
    end
    if now - L.lineAt < Visit.TALK_MS then return end
    if L.line == 1 then
        local res = nil
        if LD ~= nil then
            local ins = inOf(all2)
            if LD.host(v.to, ins, Group.now()) == o.rec then res = HN.tryOnce("lead.door", LD.door, v, ins, Group.now(), youIn(v) == nil) end
        end
        if res ~= nil then
            say(o.rec, o.st, o.body, LD.SAID[res] or "groups.doortell")
            L.res = res
        else
            say(o.rec, o.st, o.body, hard and "groups.doornotmine" or "groups.doortell")
            if P ~= nil then P.sign(v.to, { k = "told", from = v.from, by = o.rec.id, what = v.k, d = v.d, at = Group.now() }) end
        end
        L.line, L.lineAt = 2, now
        return
    end
    leave(v, L.res or "heard")
end

---------------------------------------------------------------------------
-- A raid
---------------------------------------------------------------------------

-- Are you down: on the ground, or knocked over? (As HN_Defend asks it: the two must agree, or
-- they would let you lie and come at you again by turns.)
local function youDown(p)
    local down = false
    pcall(function() down = p:isOnFloor() or p:isKnockedDown() end)
    return down == true
end
Visit.youDown = youDown
-- This one goes for you.
local function atYou(q, p, now)
    if q.st.foe ~= nil then return end
    if q.st.goal ~= nil then
        q.st.goal.paused = true
        Goals.stopUse(q.st.goal)
    end
    q.st.warn, q.st.away = nil, nil
    q.st.foe = { who = Grudge.key(p), at = now, hostile = true, armed = true, raid = true }
    if Defend.startHook ~= nil then HN.tryOnce("visit.foe", Defend.startHook, q.rec.id) end
    HN.log(name(q.rec) .. " comes at you: a raid on your place")
end
-- Go for whoever of the house is nearest: one of yours, or you.
local function goFor(v, q, house, now, began)
    local t, d2 = nearest(house, q.body:getX(), q.body:getY(), false)
    local p = youIn(v)
    if p ~= nil and youDown(p) then p = nil end
    local dy = p ~= nil and HN.dist2(q.body:getX(), q.body:getY(), p:getX(), p:getY()) or nil
    if p ~= nil and (t == nil or dy < d2) then return atYou(q, p, now) end
    if t ~= nil then HN.tryOnce("visit.fight", Feud.fightOn, q.body, q.rec, q.st, t.rec.id, "a raid on their house", now, { hostile = true, began = began, kind = "raid" }) end
end

-- They begin. (Also when a demand was turned down and they will not have it.)
function Visit.attack(v, now)
    local L = now_(v)
    local as = able(v)
    if #as == 0 or L.fight ~= nil then return end
    local house = yours(v, v.x, v.y, Visit.R)
    local p = youIn(v)
    if v.k ~= "raid" then v.was = v.k end
    v.k, v.leg = "raid", "door"
    L.fight, L.n, L.m, L.you = now, #as, #house + (p ~= nil and 1 or 0), p ~= nil
    L.awayAt = nil
    say(as[1].rec, as[1].st, as[1].body, "groupraid")
    if p ~= nil and p:isAsleep() then HN.tryOnce("visit.wake", function() p:forceAwake() end) end
    if L.m == 0 then return end -- (nobody there: the store)
    for i = 1, #as do
        if not down(as[i]) then HN.tryOnce("visit.goFor", goFor, v, as[i], house, now, i == 1) end
    end
    local w = War.of(v.from, Group.side(v.to), true)
    w.n = (w.n or 0) + 1
end

-- A raid, once a second: is it over?
function Visit.watch(v, L, now)
    if v.leg ~= "door" then return end
    local as, house = able(v), yours(v, v.x, v.y, Visit.R)
    local p = youIn(v)
    if p ~= nil then L.you = true end -- (you came home in the middle of it: you are of the house)
    local a, b = (L.n or #as) - #as, 0 -- (whoever of them is not there any more is out of it)
    for i = 1, #as do if down(as[i]) then a = a + 1 end end
    local up = 0
    for i = 1, #house do if down(house[i]) then b = b + 1 else up = up + 1 end end
    -- (you: on the ground, or gone from the house for a while, and you are out of it)
    local youUp = false
    if L.you then
        if p == nil then
            L.awayAt = L.awayAt or now
            if now - L.awayAt < Visit.GONE_MS then youUp = true else b = b + 1 end
        else
            L.awayAt = nil
            if youDown(p) then b = b + 1 else youUp = true end
        end
    end
    local m = math.max(L.m or 0, #house + (L.you and 1 or 0))
    local lost = a >= math.ceil((L.n or 1) / Visit.LOST)
    local won = up == 0 and not youUp -- (nobody of the house stands against them any more)
    -- (nobody goes on at you while you lie on the ground)
    if p ~= nil and youDown(p) then
        for _, q in ipairs(as) do if q.st.foe ~= nil then HN.tryOnce("visit.yield", Defend.yield, q.body, q.rec, q.st, "you are down") end end
    end
    if not lost and not won then
        for _, q in ipairs(as) do -- (whoever has nobody left goes for the next)
            if q.st.feud == nil and q.st.foe == nil and not down(q) then HN.tryOnce("visit.goFor", goFor, v, q, house, now, nil) end
        end
        if now - L.fight < Visit.FIGHT_MS then return end
        -- (a raid is no siege. Hurt, they give it up; with nobody of theirs out of it and nobody to
        -- be found to fight, the house is theirs)
        if a > 0 then lost = true else won = true end
    end
    -- it is over: everybody lets go
    for _, q in ipairs(as) do
        if q.st.foe ~= nil then HN.tryOnce("visit.yield", Defend.yield, q.body, q.rec, q.st, lost and "their side has lost it" or "it is won") end
        if q.st.feud ~= nil and q.st.feud.mode == "fight" then
            if lost then HN.tryOnce("visit.break", Feud.away, q.body, q.rec, q.st, q.st.feud.w, "their side has lost it", now)
            else HN.tryOnce("visit.end", Feud.finish, q.body, q.rec, q.st, "it is won") end
        end
    end
    for _, q in ipairs(house) do
        if q.st.feud ~= nil and q.st.feud.mode == "fight" and not lost then HN.tryOnce("visit.break", Feud.away, q.body, q.rec, q.st, q.st.feud.w, "their side has lost it", now) end
    end
    local nowMin = Group.now()
    local side = Group.side(v.to)
    War.addCost(v.from, side, War.COST.wound * a + (lost and War.COST.lost or 0), nowMin) -- (setting out was booked by HN_War)
    local w = War.of(v.from, side, true)
    w.raidAt, w.at = nowMin, nowMin
    if not lost then
        w.step = nil
        Group.note(v.from, side, { k = "settled", v = War.SETTLED.won, src = as[1] ~= nil and as[1].rec.id or nil, what = "took what they felt they were owed" }, nowMin)
    end
    HN.log("The raid on your place is " .. (lost and "beaten off" or "won") .. ": out of it " .. a .. " of " .. tostring(L.n) .. " of them, " .. b .. " of " .. m .. " of the house")
    if HN.Parley ~= nil then
        if L.you then HN.Parley.mark(v.to, v.from, "raid", lost and "beaten" or "won", "in", nowMin)
        else
            -- (you were not there: you know of it once you are told, or stand before what is left)
            local ins = {}
            for _, q in ipairs(house) do if not down(q) then ins[#ins + 1] = q.rec end end
            local sign = { k = "raid", from = v.from, by = ins[1] ~= nil and ins[1].id or nil, owe = 0, who = v.who, won = not lost, at = nowMin }
            HN.Parley.sign(v.to, sign)
            if HN.Lead ~= nil and #ins > 0 then HN.tryOnce("lead.raided", HN.Lead.raided, v, ins, not lost, sign, nowMin) end
        end
    end
    L.fight = nil
    if lost then return leave(v, "lost") end
    v.leg, v.res, L.lootAt, L.looted = "loot", "won", now, 0
    for _, q in ipairs(as) do Goals.news(q.rec.id) end
end

-- At the store, once a second: is everybody who can be done? Then home.
function Visit.looted(v, now)
    local L = now_(v)
    L.lootAt, L.did, L.got = L.lootAt or now, L.did or {}, L.got or {}
    local left = 0
    for _, q in ipairs(able(v)) do if not L.did[q.rec.id] and not down(q) then left = left + 1 end end
    if left > 0 and now - L.lootAt <= Visit.LOOT_MS then return end
    local took = 0
    for _, n in pairs(L.got) do took = took + n end
    -- (you did not see it: the gap in the store is what you find)
    if took > 0 and v.res == "empty" and HN.Parley ~= nil then HN.Parley.sign(v.to, { k = "raid", from = v.from, owe = 0, took = took, at = Group.now() }) end
    leave(v, v.res or "won")
end

-- Your food store: each takes what they can carry of it. True when this one is done.
local function loot(v, body, rec, st, g, now)
    local box = Visit.yourStore(v.to)
    local sq = box ~= nil and getCell():getGridSquare(box.x, box.y, box.z) or nil
    local obj = sq ~= nil and Places.onSquare(sq, "larder", rec) or nil
    local c = obj ~= nil and Larder.container(obj) or nil
    if c == nil or g.got >= Visit.BAGS then return true end
    if g.bx == nil then g.bx, g.by = Places.standBeside(box.x, box.y, box.z, body:getX(), body:getY()) end
    if g.bx == nil then return true end
    local how = to(body, rec, st, g, g.bx, g.by, box.z, 1.6, now)
    if how == "no" then return true end
    if how == "way" then return false end
    HN.tryOnce("visit.face", function() body:faceLocationF(box.x + 0.5, box.y + 0.5) end)
    if g.takeAt ~= nil and now - g.takeAt < 900 then return false end
    g.takeAt = now
    local items = c:getItems()
    for i = items:size() - 1, 0, -1 do
        local it = items:get(i)
        local e = Carry.read(it)
        if e ~= nil and Commons.kind(e) == "food" and Carry.fits(rec, e) then
            c:DoRemoveItem(it)
            c:setDrawDirty(true)
            Carry.put(rec, e)
            Carry.mood(rec, st)
            g.got = g.got + 1
            return false
        end
    end
    return true
end

---------------------------------------------------------------------------
-- The goal
---------------------------------------------------------------------------

function Visit.score(rec, st)
    if rec.vis == nil or st == nil or st.asleep then return 0 end
    return all()[rec.vis.id] ~= nil and Visit.SCORE or 0
end
function Visit.own(body, rec, st, g, now)
    local v, first = Visit.of(rec)
    if v == nil then
        rec.vis = nil
        return "is back from it"
    end
    local x, y = body:getX(), body:getY()
    local L = now_(v)
    if v.leg == "in" then
        if L.sx == nil then
            if HN.dist2(x, y, v.x, v.y) <= 60 * 60 and getCell():getGridSquare(v.x, v.y, v.z) ~= nil then L.sx, L.sy = Visit.spot(v, x, y) end
        end
        local tx, ty = L.sx or v.x, L.sy or v.y
        if g.sx == nil and L.sx ~= nil then
            local at = 0
            local with = members(v)
            for i = 1, #with do if with[i] == rec then at = i - 1 end end
            local f = at > 0 and Body.freeNear(L.sx + (at > 2 and -1 or 1), L.sy + HN.mod(at, 2), 0) or nil
            g.sx, g.sy = f ~= nil and f:getX() or L.sx, f ~= nil and f:getY() or L.sy
        end
        local how = to(body, rec, st, g, g.sx or tx, g.sy or ty, 0, 2, now)
        if how == "no" and first then leave(v, "no way there") return nil end
        if how ~= "there" or L.sx == nil then return nil end
        if not first then return nil end
        L.first = L.first or now
        local with, near = able(v), 0
        for i = 1, #with do if HN.dist2(L.sx, L.sy, with[i].body:getX(), with[i].body:getY()) <= 49 then near = near + 1 end end
        if near < #members(v) and now - L.first < Visit.GATHER_MS then return nil end
        v.leg, L.at = "door", now
        Visit.know(v.from, v.to, { x = v.x, y = v.y, z = v.z })
        HN.log(name(rec) .. " of " .. Group.name(v.from) .. " is before your house (" .. v.k .. ")")
        return nil
    end
    if v.leg == "door" then
        L.at = L.at or now
        if v.k == "raid" then
            if L.fight == nil and first then Visit.attack(v, now) end
            if L.fight ~= nil and L.m == 0 then -- (nobody there at all: the store)
                v.leg, v.res, L.lootAt, L.looted, L.fight = "loot", "empty", now, 0, nil
            end
            return nil
        end
        if first then door(v, L, body, rec, st, g, now)
        elseif v.k == "demand" then -- (the others keep behind whoever speaks)
            local with = able(v)
            if with[1] ~= nil and with[1].rec ~= rec and HN.dist2(x, y, with[1].body:getX(), with[1].body:getY()) > 16 then
                to(body, rec, st, g, math.floor(with[1].body:getX()), math.floor(with[1].body:getY()), math.floor(with[1].body:getZ()), 3, now)
            end
        end
        return nil
    end
    if v.leg == "loot" then
        L.did = L.did or {}
        if L.did[rec.id] or down({ rec = rec, st = st }) then return nil end
        g.got = g.got or L.got and L.got[rec.id] or 0
        if loot(v, body, rec, st, g, now) then
            L.did[rec.id] = true
            if (g.got or 0) > 0 then HN.log(name(rec) .. " takes " .. g.got .. " things out of your food store") end
        end
        L.got = L.got or {}
        L.got[rec.id] = g.got
        return nil
    end
    -- home again
    local h = rec.home
    local tx, ty, tz = v.hx, v.hy, v.hz
    if h ~= nil then tx, ty, tz = h.x, h.y, h.z or 0 end
    local how = to(body, rec, st, g, tx, ty, tz, 4, now)
    if how ~= "there" then return nil end -- (no way just now: again; after two days they are let go where they stand)
    -- (they are home, in person)
    rec.vis = nil
    if #members(v) == 0 then Visit.over(v, v.res) end
    return "is home from your place"
end
Goals.add({
    name = "caller", kind = "caller", word = "your place", keep = 8, -- (not "visit": that is HN_Mood's, going to see somebody for company)
    score = Visit.score, own = Visit.own, ownStop = function() end,
    setOut = function() return "is on the way to your place" end,
})

-- Somebody calls at your door, and it is this one of yours who goes to see.
local function caller(rec)
    if Store.houseCount("grpVisit") == 0 then return nil end
    for id, L in pairs(live) do
        if L.host == rec.id then
            local v = all()[id]
            if v ~= nil and v.leg == "door" then return members(v)[1] end
        end
    end
    return nil
end
Goals.add({
    name = "door", kind = "door", word = "the door", keep = 6,
    score = function(rec, st) if st ~= nil and (st.asleep or st.feud ~= nil) then return 0 end return caller(rec) ~= nil and 42 or 0 end,
    own = function(body, rec, st, g, now)
        local w = caller(rec)
        local b = w ~= nil and body_(w.id) or nil
        if b == nil then return "has seen to the door" end
        if HN.dist2(body:getX(), body:getY(), b:getX(), b:getY()) <= Visit.NEAR * Visit.NEAR * 0.8 then
            if rec.goalX ~= nil then Walk.halt(body, rec) end
            return nil
        end
        if g.fx == nil then
            local f = Body.freeNear(math.floor(b:getX()), math.floor(b:getY()) + 1, math.floor(b:getZ()))
            if f == nil then return "can't get to the door" end
            g.fx, g.fy = f:getX(), f:getY()
        end
        if to(body, rec, st, g, g.fx, g.fy, math.floor(b:getZ()), 1, now) == "no" then
            g.fx = nil
            return "can't get to the door"
        end
        return nil
    end,
    ownStop = function() end,
    setOut = function() return "goes to see who is at the door" end,
})

-- Somebody on watch sees people come who mean no good (HN_Watch asks once a second).
function Visit.coming(body, base)
    if Store.houseCount("grpVisit") == 0 then return false end
    for id, v in pairs(all()) do
        if v.to == base.who and (v.k == "raid" or v.k == "demand") and (v.leg == "in" or v.leg == "door") then
            for _, w in ipairs(v.who) do
                local b = HN.RT.bodies[w]
                if b ~= nil and HN.dist2(body:getX(), body:getY(), b:getX(), b:getY()) <= 625 and body:CanSee(b) then return true, id end
            end
        end
    end
    return false
end

-- A world is loaded: nothing is going on at any door yet.
function Visit.reset()
    for id in pairs(live) do live[id] = nil end
    if not Store.ready() then return end
    for _, rec in pairs(Store.records()) do
        if rec.vis ~= nil then
            rec.vis.t = nil
            if all()[rec.vis.id] == nil then rec.vis = nil end
        end
    end
end
Events.OnGameStart.Add(function() HN.tryOnce("visit.reset", Visit.reset) end)
HN.Sched:add({ name = "visit.step", every = 1000, clock = "game", perNpc = false, fn = Visit.step, minRealMs = 100, why = "people on their way to your door" })
HN.Sched:add({ name = "visit.learn", every = 60000, clock = "game", perNpc = false, fn = function() HN.tryOnce("visit.learn", Visit.learn) end, minRealMs = 1000, why = "does somebody of a group see where you live" })

return Visit
