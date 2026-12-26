-- HN_Envoy.lua (groups-plan.md G4): one group deals with another. Diplomacy.
--
-- Everything here is carried by real people who walk there. An errand (Envoy.start) is one or two
-- members who leave their house, are on the road as long as walking takes (Paper.walkMinutes),
-- stand at the other side's door, and walk home. While they are out they are out: not at home, not
-- at the stores, and anybody may meet them on the way (HN_FarFolk). What they carry is in their
-- own pockets. If they do not come back, their group never hears how it went.
--
-- Who goes: whoever would (Envoy.willing). The hurt stay home, and so do those who are afraid of
-- the people they would have to face. For talking, whoever has the most say goes first; for
-- carrying, whoever can carry most. Somebody always stays home. One errand at a time for a group.
--
-- What a group does, once a game day (Envoy.think), the first of these that applies:
--   pay     it owes something, the time is near, and it has it to spare: it takes it back
--   warn    somebody of another side did something to one of them, and it thinks little enough of
--           that side: "stay away from us". Said once in a while, not for every slight
--   ask     it is short of something, and knows a side it is on good terms with: it asks
--   gift    it is afraid of a side, or at odds with one and kind at heart: it brings something
-- (HN_Barter adds trading, HN_War demands and raids; both use the errands of this file.)
--
-- What the other side says:
--   asked   they weigh what they think of the askers, how kind whoever speaks for them is, how
--           plainly it is needed, what is owed between the two, whether the askers keep their word,
--           against how short they are themselves (Envoy.wouldGive). Yes: real things out of their
--           stores into the envoys' pockets. Between friends, or to somebody in real trouble from
--           somebody kind, it is a gift; otherwise a debt, due in a week
--   warned  they are more afraid, by how strong the others looked. The proud and the stronger hold
--           it against them. Many say it will not happen again: a promise
--   truce   both must want it (HN_War says how tired of it each is)
--
-- What is kept between two sides (Envoy.pacts, saved): debts, promises, truces. And per side
-- (Group.slot): when it was last asked or warned, how often it kept or broke its word, what it
-- is known to want and to have.
--   a debt     paid: it counts for them, and their word is worth more. A week late: held against
--              them, and a little more each week. A kind creditor lets a small one go
--   a promise  to keep away. Something done to the others within two weeks of a warning counts
--              double (Envoy.DOUBLE), and breaks the promise if one was given
--   a truce    holds ten days, then it is just peace. A blow under a truce breaks it and is one of
--              the worst things one side can do to another (Envoy.BROKE)
--
-- You. Nothing is ever sent to you or decided for you far away (Envoy.start refuses). A group
-- that means to ask, warn, make a demand of you or ask you for peace keeps that as what it has in
-- mind (Envoy.intents), for one of them to bring up when they next meet you in person: that part
-- needs words and a window and is not in this file. Nothing counts until it has been said to you
-- (Envoy.told: now you are warned, now the demand stands) and until you have answered
-- (Envoy.refused). Your own people go on an errand only when you send them (Envoy.send).
--
-- Ground you are near: an errand never starts from, or arrives on, loaded ground (as with
-- HN_Paper's own trips, nobody appears where you could see it). The envoys wait, and after half a
-- day give it up. Envoy.inPerson (fn(trip) -> true when it took it over) is the hook for playing
-- an arrival near you.
--
-- Saved: Store.houses("grpTrip")[id] = { id, k, from, to, who = { ids }, at, arrive, back, stage =
-- "out" or "back", x, y, z, fx, fy, fz, walk, d = { ... } }; what it carries: e.cg = its id, on each thing; Store.houses("grpPact")[id] = { id, k =
-- "debt" | "promise" | "truce", from, to, at, due or til, kind, v }; g.intent. On a carrier:
-- rec.pp = { til, trip } (HN_Paper leaves them alone while it stands).
--
-- All numbers are Joe's to change. Hooks: Envoy.inPerson; Envoy.acts[kind] = { arrive, home }
-- (a new kind of errand); Envoy.truceHook (fn(gid, side, now) -> points for a truce).
--
-- Call rate: Envoy.hour once a game hour (Group.onHour): one pass over the errands under way,
-- nearly always none. Envoy.think once a game day per group: one pass over what it owes and the
-- sides it knows (its members' faces). Envoy.weigh on each reason a group notes: two table reads.
-- No game calls but HN_Paper's (walking time, is the ground loaded).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Carry = require "HumanNature/HN_Carry"
local Meet = require "HumanNature/HN_Meet"
local Paper = require "HumanNature/HN_Paper"
local Far = require "HumanNature/HN_FarFolk"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"

local Envoy = {}
HN.Envoy = Envoy

Envoy.ON = true
Envoy.REACH = 600             -- tiles: nobody is sent further
Envoy.HP = 60                 -- less healthy than this: they stay home
Envoy.GO = { base = 10, nerve = 0.2, like = 0.3, fear = 0.5, hurt = 10, loyal = 0.1 } -- would they go
Envoy.TALK_MIN = 20           -- game minutes at the other side's door
Envoy.OFF = { 90, 140, 200 }  -- coming home to a house you are at: they stop this far off (the first that is out of your sight)
Envoy.WAIT_H = 4              -- nobody in: they wait at the door this many hours
Envoy.HOLD_MIN = 12 * 60      -- an end on loaded ground: they wait this long, then give it up
Envoy.LOST_MIN = 3 * 1440     -- an errand that is still out after this: nobody is coming back
Envoy.ASK = 0.7               -- this short of something: they ask somebody ...
Envoy.ASK_AGAIN = 3 * 1440    -- ... the same side not more often than this
Envoy.KNOWN_MIN = 7 * 1440    -- what they know another side has, or has not: good for this long
Envoy.SPARE = 0.4             -- less short than this themselves: they have some to spare
Envoy.GIVE = 10               -- they give when the sum is over this
Envoy.GIVE_W = { kind = 0.3, need = 15, own = 40, owed = 15, owes = 10, word = 3 }
Envoy.MOST = 6                -- things handed over at once
Envoy.DUE = 7 * 1440          -- a debt is due after this
Envoy.GIFT = 20               -- regard from which it is a gift, not a debt
Envoy.GIFT_KIND, Envoy.GIFT_NEED = 70, 0.9 -- ... or somebody this kind, to somebody this short
Envoy.THANKS = { 4, 8 }       -- what being given something counts: this, and up to this much more by need
Envoy.REFUSED = { 2, 4 }      -- ... and being turned away
Envoy.KEPT = 6                -- a debt paid, a promise kept
Envoy.LATE, Envoy.LATE_WEEK = 3, 1.5 -- a debt not paid: when due, and each week after
Envoy.FORGIVE_KIND, Envoy.FORGIVE = 70, 0.6 -- somebody this kind lets a debt this small go (stomachs, litres, things)
Envoy.WARN = -4               -- regard under which they say so
Envoy.WARN_FRESH = 2 * 1440   -- ... about something not older than this
Envoy.WARN_AGAIN = 5 * 1440
Envoy.WARNED_MIN = 14 * 1440  -- how long a warning stands
Envoy.DOUBLE = 2              -- the same again after a warning counts this many times
Envoy.WARN_FEAR, Envoy.WARN_FEAR_MOST = 4, 12 -- a warning frightens: by how much stronger they looked
Envoy.PROUD, Envoy.PROUD_V = 65, 3 -- the proud, when they are the stronger, hold a warning against them
Envoy.TRUCE_MIN = 10 * 1440
Envoy.BREAKS = 6              -- what breaks a truce: a reason this heavy (a blow, a theft; not hard words)
Envoy.BROKE = 20              -- a blow under a truce, on top of the blow
Envoy.PEACE = 4               -- what making peace counts
Envoy.GIFT_V = { 3, 2 }       -- a gift brought: this, and this for each thing
Envoy.INTENT_MIN = 3 * 1440   -- what they mean to say to you: let go after this
Envoy.inPerson, Envoy.truceHook = nil, nil
Envoy.last = nil              -- the last thing that happened, for tests: { k, from, to, res }
Envoy.acts = {}

local KIND_WORD = { food = "food", water = "water", care = "something for wounds", arms = "a weapon", rounds = "rounds", stuff = "things they need" }
Envoy.KIND_WORD = KIND_WORD

local function isPerson(s) return type(s) == "string" and string.find(s, "^n%d+$") ~= nil end
-- Is this side you: a group with a player in it, or a player alone?
local function isYou(side) return (Group.isId(side) and Group.isYours(side)) or (not Group.isId(side) and not isPerson(side)) end
Envoy.isYou = isYou
local function loaded(x, y) return getCell():getGridSquare(x, y, 0) ~= nil end
local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function did(t, res) Envoy.last = { k = t.k, from = t.from, to = t.to, res = res, id = t.id } end
local function nextId(what)
    local t = Store.houses("grpN")
    t[what] = math.floor((t[what] or 0) + 1)
    return what .. tostring(t[what])
end

---------------------------------------------------------------------------
-- What stands between two sides
---------------------------------------------------------------------------

function Envoy.all() return Store.houses("grpPact") end
-- The pacts of kind k that "from" has with "to" (a debt: from owes to): { pacts }, the oldest first.
function Envoy.pacts(from, to, k)
    local out = {}
    for _, p in pairs(Envoy.all()) do
        if p.k == k and (from == nil or p.from == from) and (to == nil or p.to == to) then out[#out + 1] = p end
    end
    table.sort(out, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.id < b.id end)
    return out
end
function Envoy.pact(k, from, to, more, now)
    local p = { id = nextId("p"), k = k, from = from, to = to, at = now or Group.now() }
    for key, v in pairs(more or {}) do p[key] = v end
    Envoy.all()[p.id] = p
    return p
end
function Envoy.drop(p) Envoy.all()[p.id] = nil end
-- Two groups become one: what the one that is no more owed or was owed, the other does now.
Group.onChange(function(what, gid, other)
    if what ~= "merged" or other == nil then return end
    for _, p in pairs(Envoy.all()) do
        if p.k == "debt" then
            if p.from == other then p.from = gid end
            if p.to == other then p.to = gid end
            if p.from == p.to then Envoy.drop(p) end
        end
    end
end)
-- Is there a truce between the two now?
function Envoy.truce(a, b, now)
    now = now or Group.now()
    for _, p in pairs(Envoy.all()) do
        if p.k == "truce" and now < p.til and ((p.from == a and p.to == b) or (p.from == b and p.to == a)) then return p end
    end
    return nil
end
-- How far a side's word has held with this group: kept less broken.
function Envoy.word(gid, side)
    local g = Group.get(gid)
    local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
    if m == nil then return 0 end
    return (m.kept or 0) - (m.broke or 0)
end
local function kept(gid, side, ok)
    local m = Group.slot(gid, side)
    if m == nil then return end
    if ok then m.kept = (m.kept or 0) + 1 else m.broke = (m.broke or 0) + 1 end
end

-- When a group notes something done to it (Group.weighHook): after a warning it counts double,
-- and under a truce it breaks the truce.
function Envoy.weigh(gid, side, r, now)
    if (r.v or 0) >= 0 or r.by == nil or r.own then return end
    local g = Group.get(gid)
    local m = g ~= nil and g.mem ~= nil and g.mem[side] or nil
    if m ~= nil and m.warned ~= nil and now - m.warned <= Envoy.WARNED_MIN and now > m.warned then
        r.v = r.v * Envoy.DOUBLE
        r.what = (r.what ~= nil and (tostring(r.what) .. ", ") or "") .. "after being warned"
        local ps = Envoy.pacts(side, gid, "promise")
        for i = 1, #ps do
            Envoy.drop(ps[i])
            kept(gid, side, false)
            r.v = r.v - Envoy.KEPT
            r.what = tostring(r.what) .. ", and against their word"
            HN.log(Group.sideName(side) .. " have broken their word to " .. Group.name(gid))
        end
    end
    if Envoy.truce(gid, side, now) ~= nil and r.v <= -Envoy.BREAKS then
        if r.told then Envoy.breakTruce(gid, side, r, now) else r.tb = true end -- (not before the others know of it)
    end
end
-- A truce is broken by what one side did: it is over both ways, and it is one of the worst things.
function Envoy.breakTruce(gid, side, r, now)
    r.tb = nil
    if Envoy.truce(gid, side, now) == nil then return end
    for _, p in pairs(Envoy.all()) do
        if p.k == "truce" and ((p.from == gid and p.to == side) or (p.from == side and p.to == gid)) then Envoy.drop(p) end
    end
    r.v = r.v - Envoy.BROKE
    r.top = math.abs(r.v)
    r.what = (r.what ~= nil and (tostring(r.what) .. ", ") or "") .. "under a truce"
    kept(gid, side, false)
    HN.log(Group.sideName(side) .. " have broken the truce with " .. Group.name(gid))
    if Envoy.truceBroken ~= nil then HN.tryOnce("envoy.truceBroken", Envoy.truceBroken, gid, side, now) end
end
local toldHook = Group.toldHook
Group.toldHook = function(gid, side, r, now)
    if toldHook ~= nil then toldHook(gid, side, r, now) end
    if Envoy.ON and r.tb then Envoy.breakTruce(gid, side, r, now) end
end
Envoy.truceBroken = nil -- fn(gid, side, now): HN_War listens
local weighHook = Group.weighHook
Group.weighHook = function(gid, side, r, now)
    if weighHook ~= nil then weighHook(gid, side, r, now) end
    if Envoy.ON then Envoy.weigh(gid, side, r, now) end
end

-- Once a day for a group: what is owed to it and late; what was promised to it and kept.
function Envoy.dues(gid, now)
    local kind = pe(Store.get(Group.voice(gid) or ""), "kindness")
    for _, p in pairs(Envoy.all()) do
        if p.to == gid and p.k == "debt" and now >= p.due then
            if kind >= Envoy.FORGIVE_KIND and p.v <= Envoy.FORGIVE then
                Envoy.drop(p)
                HN.log(Group.name(gid) .. " let it go: what " .. Group.sideName(p.from) .. " owed them was not much")
            elseif p.late == nil or now - p.late >= 7 * 1440 then
                Group.note(gid, p.from, { k = "owes", v = -(p.late == nil and Envoy.LATE or Envoy.LATE_WEEK), what = "has not paid back the " .. (KIND_WORD[p.kind] or "things") .. " they were lent", own = true }, now)
                if p.late == nil then kept(gid, p.from, false) end
                p.late = now
            end
        elseif p.to == gid and p.k == "promise" and now >= p.til then
            Envoy.drop(p)
            kept(gid, p.from, true)
            Group.note(gid, p.from, { k = "keptword", v = Envoy.KEPT, what = "kept their word and stayed away" }, now)
        elseif p.k == "truce" and now >= p.til and (p.to == gid or p.from == gid) then
            Envoy.drop(p)
        end
    end
end

---------------------------------------------------------------------------
-- Who goes, and who is there
---------------------------------------------------------------------------

-- Where a side can be found: its house, or where somebody alone lives. nil: nowhere (you).
function Envoy.place(side)
    if Group.isId(side) then return Group.home(side) end
    local r = Store.get(side)
    return r ~= nil and r.home or nil
end
-- Is this one at home, awake and free, far from you?
function Envoy.atHome(rec)
    if rec == nil or rec.home == nil or rec.pp ~= nil or Paper.bodies[rec.id] ~= nil or Needs.asleep(rec) then return false end
    return Paper.atHome(rec)
end
-- Those of a side who are in when somebody comes to the door.
function Envoy.hosts(side)
    local out = {}
    local home = Envoy.place(side)
    if home == nil then return out end
    for _, id in ipairs(Group.people(side)) do
        local r = Store.get(id)
        if r ~= nil and r.home ~= nil and r.home.b == home.b and Envoy.atHome(r) then out[#out + 1] = r end
    end
    return out
end

-- Would this one go to that side? Over 0: yes. (The scared and the hurt stay home.)
function Envoy.willing(rec, side, now)
    local G = Envoy.GO
    local like, fear = Group.view(rec, side, now)
    local v = G.base + (pe(rec, "nerve") - 50) * G.nerve + like * G.like - fear * G.fear + (pe(rec, "loyalty") - 50) * G.loyal
    if Health.overall(rec) < 80 then v = v - G.hurt end
    if Envoy.goHook ~= nil then v = v + (HN.tryOnce("envoy.goHook", Envoy.goHook, rec, side, now) or 0) end
    return v
end
Envoy.goHook = nil -- fn(rec, side, now) -> points (HN_War: their own grudge)
-- Up to n of gid who would go, the one with the most say first (carry: who can carry most).
-- Never everybody. nil when nobody would.
function Envoy.pick(gid, n, side, now, carry)
    local says = Group.says(gid, now)
    local list = {}
    local l = Group.members(gid)
    for i = 1, #l do
        local r = Store.get(l[i])
        if r ~= nil and Envoy.atHome(r) and Health.overall(r) >= Envoy.HP
            and Group.over(gid, "envoy.go|" .. r.id, side, Envoy.willing(r, side, now), now) then
            list[#list + 1] = { r = r, s = carry and (Carry.limit(r) - Carry.load(r)) or (says.v[r.id] or 0) }
        end
    end
    table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.r.id < b.r.id end)
    local most = math.min(n, Group.size(gid) - 1)
    if most < 1 or #list == 0 then return nil end
    local out = {}
    for i = 1, math.min(most, #list) do out[i] = list[i].r end
    return out
end

---------------------------------------------------------------------------
-- An errand
---------------------------------------------------------------------------

function Envoy.trips() return Store.houses("grpTrip") end
-- The errand a group has under way, or nil.
function Envoy.busy(gid)
    for _, t in pairs(Envoy.trips()) do if t.from == gid then return t end end
    return nil
end
local function carriers(t)
    local out = {}
    for i = 1, #t.who do
        local r = Store.get(t.who[i])
        if r ~= nil and Paper.bodies[r.id] == nil and r.pp ~= nil and r.pp.trip == t.id then out[#out + 1] = r end
    end
    return out
end
Envoy.carriers = carriers
-- What an errand carries is marked on the things themselves (e.cg = the errand's id), and looked
-- for in the carriers' packs when it is needed. (Not kept as a list on the errand: the save would
-- write the same thing down twice, and after a reload they would be two things.)
function Envoy.mark(t, list)
    for i = 1, #list do list[i].cg = t.id end
    t.d.cargo = #list
    return list
end
function Envoy.cargo(t, who)
    local out = {}
    who = who or carriers(t)
    for j = 1, #who do
        Carry.best(who[j], function(x) if x.cg == t.id then out[#out + 1] = x end return nil end)
    end
    return out
end
Envoy.finished = nil -- (v0.3.40) fn(t, res): it is over; what they carry still has its mark (HN_Deal)
local function finish(t, res)
    if Envoy.finished ~= nil then Envoy.finished(t, res or t.res) end
    for i = 1, #t.who do
        local r = Store.get(t.who[i])
        if r ~= nil then Carry.best(r, function(x) if x.cg == t.id then x.cg = nil end return nil end) end
        if r ~= nil and r.pp ~= nil and r.pp.trip == t.id then r.pp = nil end
    end
    Envoy.trips()[t.id] = nil
    did(t, res or t.res)
end

Envoy.finish = finish
-- Send people. who: records. data: what the errand is about. Returns the trip, or nil and why:
-- "home" (no house to set out from), "where" (nowhere to go), "far", "near" (an end is on loaded
-- ground), "busy".
-- from: { x, y } they are on their way already, from there (HN_Deal: sent off from a base you stand in).
function Envoy.start(gid, kind, to, who, data, now, from)
    now = now or Group.now()
    local home, dest = Group.home(gid), Envoy.place(to)
    to = Group.side(to) -- (where those people are now)
    if isYou(to) then return nil, "you" end -- (nothing is ever sent to you far away: Envoy.intend)
    if home == nil then return nil, "home" end
    if dest == nil then return nil, "where" end
    if Envoy.busy(gid) ~= nil then return nil, "busy" end
    local d = math.sqrt(HN.dist2(from ~= nil and from.x or home.x, from ~= nil and from.y or home.y, dest.x, dest.y))
    if d > Envoy.REACH then return nil, "far" end
    if from == nil and loaded(home.x, home.y) or loaded(dest.x, dest.y) then return nil, "near" end
    local walk = Paper.walkMinutes(d)
    local t = { id = nextId("t"), k = kind, from = gid, to = to, who = {}, at = now, arrive = now + walk, stage = "out", walk = walk,
        x = dest.x, y = dest.y, z = dest.z or 0, fx = home.x, fy = home.y, fz = home.z or 0, d = data or {} }
    for i = 1, #who do
        t.who[i] = who[i].id
        who[i].pp = { til = now + Envoy.LOST_MIN + 60, trip = t.id }
    end
    Envoy.trips()[t.id] = t
    local names = {}
    for i = 1, #who do names[i] = Store.fullName(who[i]) end
    HN.log(table.concat(names, " and ") .. " of " .. Group.name(gid) .. " set out for " .. Group.sideName(to) .. " (" .. kind .. ")")
    return t
end

-- Each of these has seen each of those, at their house: so they know where they live.
local function faces(guests, hosts, b, now)
    local nowMin = math.floor(now + 0.5)
    for i = 1, #guests do
        for j = 1, #hosts do
            Meet.face(guests[i], hosts[j].id, nowMin).h = b
            Meet.face(hosts[j], guests[i].id, nowMin)
        end
    end
end

-- Once a game hour: the errands under way.
function Envoy.hour(now)
    for id, p in pairs(Envoy.all()) do -- (a debt or a promise ends with either side)
        if (Group.isId(p.from) and Group.get(p.from) == nil) or (Group.isId(p.to) and Group.get(p.to) == nil) then Envoy.all()[id] = nil end
    end
    local ids = {}
    for id in pairs(Envoy.trips()) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local t = Envoy.trips()[id]
        local who = carriers(t)
        -- (on the road they see to hunger and thirst as they would at home: HN_Paper leaves them alone meanwhile)
        for i = 1, #who do
            if Needs.level(who[i], "hunger") >= 3 or Needs.level(who[i], "thirst") >= 3 then
                HN.tryOnce("envoy.eat", function() Paper.drink(who[i], now) Paper.eat(who[i], now) end)
            end
        end
        if #who == 0 or Group.get(t.from) == nil then
            local alive = false
            for i = 1, #t.who do if Store.get(t.who[i]) ~= nil then alive = true end end
            finish(t, alive and "off" or "lost") -- ("off": you came by, and they are where you see them)
            if not alive then HN.log("Nobody comes back from the errand to " .. Group.sideName(t.to)) end
        elseif now - t.at > Envoy.LOST_MIN then
            finish(t, "lost")
        elseif t.stage == "out" and now >= t.arrive and (isYou(t.to) or (Group.isId(t.to) and Group.get(t.to) == nil) or (not Group.isId(t.to) and Store.get(t.to) == nil)) then
            t.stage, t.back, t.res = "back", now + t.walk, "gone" -- (those people are no more, or are with you now: they turn round)
            did(t, t.res)
        elseif t.stage == "out" and now >= t.arrive then
            if loaded(t.x, t.y) and not (Envoy.inPerson ~= nil and HN.tryOnce("envoy.inPerson", Envoy.inPerson, t) == true) then
                t.held = t.held or now -- (you are there: they wait out of sight)
                if now - t.held >= Envoy.HOLD_MIN then
                    t.stage, t.back, t.res = "back", now + t.walk, "held"
                end
            elseif Envoy.trips()[id] ~= nil then
                for i = 1, #who do Store.setPos(who[i], t.x, t.y, t.z) end
                local act = Envoy.acts[t.k]
                local hosts = Envoy.hosts(t.to)
                local wait = false
                if #hosts == 0 and not (act ~= nil and act.empty) then
                    t.waited = (t.waited or 0) + 1
                    if t.waited <= Envoy.WAIT_H then
                        wait = true -- (nobody in: they wait at the door a while)
                        t.arrive = now + 60
                    else
                        t.res = "nobody"
                        HN.log("Nobody is in at " .. Group.sideName(t.to) .. "'s")
                    end
                else
                    local dest = Envoy.place(t.to)
                    if dest ~= nil then faces(who, hosts, dest.b, now) end
                    if act ~= nil and act.arrive ~= nil then t.res = HN.tryOnce("envoy.arrive." .. t.k, act.arrive, t, who, hosts, now) or t.res end
                end
                if not wait then
                    did(t, t.res)
                    t.stage, t.back = "back", now + Envoy.TALK_MIN + t.walk
                end
            end
        elseif t.stage == "back" and now >= t.back then
            for i = 1, #who do -- (each to their own house: friends who came along live elsewhere)
                local h = who[i].home
                local hx, hy, hz = t.fx, t.fy, t.fz
                if h ~= nil then hx, hy, hz = h.x, h.y, h.z or 0 end
                if not loaded(hx, hy) then
                    Store.setPos(who[i], hx, hy, hz)
                else -- (you are there: they stop a way off, and HN_Paper walks them in when nobody is looking)
                    local dx, dy = t.x - hx, t.y - hy
                    local d = math.sqrt(dx * dx + dy * dy)
                    for _, far in ipairs(Envoy.OFF) do
                        if d > far then
                            local x, y = math.floor(hx + dx / d * far), math.floor(hy + dy / d * far)
                            if not loaded(x, y) then
                                Store.setPos(who[i], x, y, 0)
                                break
                            end
                        end
                    end
                end
            end
            local act = Envoy.acts[t.k]
            if act ~= nil and act.home ~= nil then HN.tryOnce("envoy.home." .. t.k, act.home, t, who, now) end
            finish(t, t.res)
        end
    end
end
Group.onHour(function(now) if Envoy.ON then Envoy.hour(now) end end)

---------------------------------------------------------------------------
-- Asking, and what the others say
---------------------------------------------------------------------------

-- Would gid give those of "from" something of this kind? Returns the sum over the line (over 0:
-- yes), and whether it would be a gift.
function Envoy.wouldGive(gid, from, kind, now)
    local W = Envoy.GIVE_W
    local s = Group.standing(gid, from, now)
    local voice = Store.get(Group.voice(gid, now) or "")
    local mine, theirs = Commons.short(gid, kind, now), Group.isId(from) and Commons.short(from, kind, now) or 0.5
    local v = s.like + (pe(voice, "kindness") - 50) * W.kind + theirs * W.need - mine * W.own + Envoy.word(gid, from) * W.word
    if #Envoy.pacts(from, gid, "debt") > 0 then v = v - W.owed end -- (they owe already)
    if #Envoy.pacts(gid, from, "debt") > 0 then v = v + W.owes end
    local gift = s.like >= Envoy.GIFT or (pe(voice, "kindness") >= Envoy.GIFT_KIND and theirs >= Envoy.GIFT_NEED)
    return v - Envoy.GIVE, gift
end

-- The things of a kind that gid would part with now: up to a third of what it has of it, the
-- most of each first, and no more than the others can carry.
local function handOver(gid, kind, who, now)
    local g = Group.get(gid)
    local ammo = Commons.ammoOf(g, Group.members(gid))
    local from = Group.get(who[1].grp or "")
    if from ~= nil then for k in pairs(Commons.ammoOf(from, Group.members(from.id))) do ammo[k] = true end end
    local list = {}
    for _, e in ipairs(Commons.of(gid)) do
        if Commons.kind(e, ammo) == kind and Commons.amount(e, kind, now) > 0 then list[#list + 1] = e end
    end
    table.sort(list, function(a, b) return Commons.amount(a, kind, now) > Commons.amount(b, kind, now) end)
    local n = math.min(Envoy.MOST, math.max(1, math.ceil(#list / 3)))
    local out, sum = {}, 0
    for i = 1, #list do
        if #out >= n then break end
        for j = 1, #who do
            if Carry.fits(who[j], list[i]) and Commons.take(gid, list[i]) then
                Carry.put(who[j], list[i])
                out[#out + 1], sum = list[i], sum + Commons.amount(list[i], kind, now)
                break
            end
        end
    end
    return out, sum
end

Envoy.acts.ask = { arrive = function(t, who, hosts, now)
    local kind = t.d.kind
    local a, b = t.from, t.to
    local short = Commons.short(a, kind, now)
    local m = Group.slot(b, a)
    if m ~= nil then m.wants, m.wantsAt = kind, now end -- (they know what the askers are short of now)
    local v, gift = Envoy.wouldGive(b, a, kind, now)
    local list, sum = {}, 0
    if Group.over(b, "envoy.give", a, v, now) then list, sum = handOver(b, kind, who, now) end
    -- (what lies in their real cupboard cannot change hands far away: only what is on their list)
    local ma = Group.slot(a, b)
    ma.has = ma.has or {}
    local would = Group.over(b, "envoy.give", a, v, now)
    if #list == 0 then
        if would or Commons.short(b, kind, now) >= Envoy.SPARE then -- (they have none to spare, or none to hand: nobody holds that against them)
            ma.has[kind], ma.hasAt = false, now
            HN.log(Group.name(b) .. " have no " .. KIND_WORD[kind] .. " to spare for " .. Group.name(a))
            return "none"
        end
        Group.note(a, b, { k = "refused", v = -(Envoy.REFUSED[1] + Envoy.REFUSED[2] * short), by = hosts[1].id, src = who[1].id, what = "turned them away when they asked for " .. KIND_WORD[kind], own = true }, now)
        HN.log(Group.name(b) .. " turn " .. Group.name(a) .. " away: no " .. KIND_WORD[kind] .. " for them")
        return "no"
    end
    ma.has[kind], ma.hasAt = true, now
    Group.note(a, b, { k = gift and "gift" or "lent", v = Envoy.THANKS[1] + Envoy.THANKS[2] * short, by = hosts[1].id, src = who[1].id, what = (gift and "gave them " or "lent them ") .. KIND_WORD[kind] .. " when they asked" }, now)
    if not gift then Envoy.pact("debt", a, b, { kind = kind, v = sum, n = #list, due = now + Envoy.DUE }, now) end
    HN.log(Group.name(b) .. (gift and " give " or " lend ") .. Group.name(a) .. " " .. #list .. " thing(s): " .. KIND_WORD[kind])
    return gift and "gift" or "lent"
end }

-- Paying back: the things travel in the carriers' pockets (t.d.cargo), and go into the others' stores.
local function deliver(t, who, now)
    local n, sum = 0, 0
    for _, e in ipairs(Envoy.cargo(t, who)) do
        for j = 1, #who do
            if Carry.drop(who[j], e) then
                e.cg = nil
                if Commons.put(t.to, e) then n, sum = n + 1, sum + Commons.amount(e, t.d.kind or "stuff", now) else Carry.put(who[j], e) end
                break
            end
        end
    end
    t.d.cargo = nil
    return n, sum
end
Envoy.deliver = deliver
-- Take things of a kind out of gid's stores into the carriers' pockets, worth about v. Returns them.
local function loadUp(gid, kind, v, who, now)
    local g = Group.get(gid)
    local ammo = Commons.ammoOf(g, Group.members(gid))
    local out, sum = {}, 0
    local list = {}
    for _, e in ipairs(Commons.of(gid)) do if Commons.kind(e, ammo) == kind and Commons.amount(e, kind, now) > 0 then list[#list + 1] = e end end
    table.sort(list, function(a, b) return Commons.amount(a, kind, now) > Commons.amount(b, kind, now) end)
    for i = 1, #list do
        if sum >= v or #out >= Envoy.MOST then break end
        for j = 1, #who do
            if Carry.fits(who[j], list[i]) and Commons.take(gid, list[i]) then
                Carry.put(who[j], list[i])
                out[#out + 1], sum = list[i], sum + Commons.amount(list[i], kind, now)
                break
            end
        end
    end
    return out, sum
end
Envoy.loadUp = loadUp

Envoy.acts.pay = { arrive = function(t, who, hosts, now)
    local n, sum = deliver(t, who, now)
    local p = Envoy.all()[t.d.pact or ""]
    if n == 0 then return "nothing" end
    if p ~= nil then
        p.v = p.v - sum
        if p.v <= 0.1 * (t.d.owed or 1) or p.v <= 0.05 then
            Envoy.drop(p)
            kept(t.to, t.from, true)
            Group.note(t.to, t.from, { k = "paid", v = Envoy.KEPT, by = who[1].id, src = hosts[1].id, what = "paid back what they owed" }, now)
            HN.log(Group.name(t.from) .. " have paid " .. Group.sideName(t.to) .. " back")
            return "paid"
        end
    end
    return "part"
end }

Envoy.acts.gift = { arrive = function(t, who, hosts, now)
    local n, sum = deliver(t, who, now)
    if n == 0 then return "nothing" end
    for _, p in ipairs(Envoy.pacts(t.from, t.to, "debt")) do -- (brought to somebody they owe the same: it is paid off)
        if p.kind == t.d.kind then
            p.first = p.first or p.v
            p.v, sum = p.v - sum, math.max(0, sum - p.v)
            if p.v <= 0.1 * p.first or p.v <= 0.05 then
                Envoy.drop(p)
                kept(t.to, t.from, true)
                Group.note(t.to, t.from, { k = "paid", v = Envoy.KEPT, by = who[1].id, src = hosts[1].id, what = "paid back what they owed" }, now)
                return "given"
            end
        end
    end
    Group.note(t.to, t.from, { k = "gift", v = Envoy.GIFT_V[1] + Envoy.GIFT_V[2] * n, by = who[1].id, src = hosts[1].id, what = "brought them " .. KIND_WORD[t.d.kind or "stuff"] .. " unasked" }, now)
    HN.log(Group.name(t.from) .. " bring " .. Group.sideName(t.to) .. " " .. n .. " thing(s), unasked")
    return "given"
end }

---------------------------------------------------------------------------
-- A warning, and a truce
---------------------------------------------------------------------------

Envoy.acts.warn = { arrive = function(t, who, hosts, now)
    local a, b = t.from, t.to
    local ma = Group.slot(a, b)
    ma.warned = now
    local res = "warned"
    if Group.isId(b) then
        local mine, seen = Group.strength(a, b), Group.strength(b)
        local ratio = seen > 0 and mine / seen or 1
        local voice = Store.get(Group.voice(b, now) or "")
        local r = { k = "warned", v = 0, f = math.min(Envoy.WARN_FEAR_MOST, Envoy.WARN_FEAR * ratio), by = who[1].id, src = hosts[1].id, what = "came to their door with a warning", own = true }
        if pe(voice, "pride") >= Envoy.PROUD and ratio < 1 then r.v = -Envoy.PROUD_V end
        Group.note(b, a, r, now)
        local s = Group.standing(b, a, now)
        if s.word == "afraid" or s.word == "good" or s.word == "friends" or (pe(voice, "honesty") >= 55 and ratio >= 0.8 and r.v == 0) then
            Envoy.pact("promise", b, a, { til = now + Envoy.WARNED_MIN }, now)
            res = "promised"
        end
    else
        local r = Store.get(b)
        if r ~= nil then HN.Grudge.scare(r, who[1].id, Envoy.WARN_FEAR) end
    end
    HN.log(Group.name(a) .. " warn " .. Group.sideName(b) .. " to keep away" .. (res == "promised" and ": they say it will not happen again" or ""))
    return res
end }

-- What a truce is worth to gid just now: over 0 they want one.
function Envoy.wantsTruce(gid, side, now)
    local s = Group.standing(gid, side, now)
    local v = s.like * 0.5 + s.fear * 0.5 + Envoy.word(gid, side) * 2
    if Envoy.truceHook ~= nil then v = v + (HN.tryOnce("envoy.truceHook", Envoy.truceHook, gid, side, now) or 0) end
    return v
end
-- Peace between the two for a while. Both remember it.
function Envoy.makeTruce(a, b, now)
    Envoy.pact("truce", a, b, { til = now + Envoy.TRUCE_MIN }, now)
    for _, x in ipairs({ { a, b }, { b, a } }) do
        if Group.isId(x[1]) then Group.note(x[1], x[2], { k = "peace", v = Envoy.PEACE, what = "made peace with them" }, now) end
    end
    HN.log(Group.sideName(a) .. " and " .. Group.sideName(b) .. " make peace")
    if Envoy.onTruce ~= nil then HN.tryOnce("envoy.onTruce", Envoy.onTruce, a, b, now) end
end
Envoy.onTruce = nil -- fn(a, b, now): HN_War listens
Envoy.acts.truce = { arrive = function(t, who, hosts, now)
    if not Group.isId(t.to) then return "no" end
    local n = deliver(t, who, now) -- (something brought with the asking: it counts)
    if n > 0 then Group.note(t.to, t.from, { k = "gift", v = Envoy.GIFT_V[1] + Envoy.GIFT_V[2] * n, by = who[1].id, src = hosts[1].id, what = "brought something with their offer of peace" }, now) end
    if Group.over(t.to, "envoy.truce", t.from, Envoy.wantsTruce(t.to, t.from, now), now) then
        Envoy.makeTruce(t.from, t.to, now)
        return "truce"
    end
    HN.log(Group.name(t.to) .. " will not make peace with " .. Group.name(t.from))
    return "no"
end }

---------------------------------------------------------------------------
-- What a group does about it, once a day
---------------------------------------------------------------------------

-- The sides gid knows of: those it remembers something about, and those whose faces its members
-- know. { [side] = true }.
function Envoy.known(gid)
    local out = {}
    local g = Group.get(gid)
    for side in pairs(g ~= nil and g.mem or {}) do
        local s = Group.side(side) -- (where those people are now: somebody who was alone may be with you today)
        if s ~= gid and (Group.isId(s) and Group.get(s) ~= nil or Store.get(s) ~= nil or not isPerson(s)) then out[s] = true end
    end
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        for key in pairs(r ~= nil and r.met or {}) do
            local s = Group.side(key)
            if s ~= gid and (Store.get(key) ~= nil or not isPerson(key)) then out[s] = true end
        end
    end
    return out
end
local function sorted(set)
    local l = {}
    for k in pairs(set) do l[#l + 1] = k end
    table.sort(l)
    return l
end
-- What they have in mind for you: kept until one of them brings it up, or it is let go.
-- Nothing comes of it until one of them has said it to you (Envoy.told). The heavier thing stays:
-- a demand is not put aside for a question. Returns true when it is new.
Envoy.WEIGHT = { ask = 1, pay = 1, gift = 1, truce = 2, warn = 3, demand = 4 }
function Envoy.intend(gid, kind, side, data, now)
    local g = Group.get(gid)
    if g == nil then return false end
    local old = g.intent
    if old ~= nil and now - old.at <= Envoy.INTENT_MIN and (Envoy.WEIGHT[old.k] or 0) >= (Envoy.WEIGHT[kind] or 0) then return false end
    g.intent = { k = kind, to = side, at = now, d = data }
    Envoy.last = { k = kind, from = gid, to = side, res = "intent" }
    return true
end
-- One of them has said it to you (for whoever plays that: a talk, a walk-up). Now it counts: you
-- are warned; a demand stands, and what you answer is Envoy.answered. Returns what was said.
function Envoy.told(gid, now)
    local g = Group.get(gid)
    local i = g ~= nil and g.intent or nil
    if i == nil then return nil end
    now = now or Group.now()
    g.intent = nil
    if i.k == "warn" then Group.slot(gid, i.to).warned = now end
    if i.k == "demand" and HN.War ~= nil then
        local w = HN.War.of(gid, i.to, true)
        w.asked, w.at, w.kind = now, now, i.d ~= nil and i.d.kind or "food"
    end
    return i
end
-- You have answered a demand of theirs: no. (Yes is the things you hand over, in person.)
function Envoy.refused(gid, side, now)
    if HN.War == nil then return end
    local w = HN.War.of(gid, side, true)
    w.step, w.at = "raid", now or Group.now()
end
-- All that groups have in mind for this player: { { gid, k, d, at } }.
function Envoy.intents(key, now)
    now = now or Group.now()
    local side, out = Group.side(key), {}
    for gid, g in pairs(Group.all()) do
        local i = g.intent
        if i ~= nil and now - i.at > Envoy.INTENT_MIN then g.intent, i = nil, nil end
        if i ~= nil and (i.to == side or i.to == key) then out[#out + 1] = { gid = gid, k = i.k, d = i.d, at = i.at } end
    end
    table.sort(out, function(a, b) return a.gid < b.gid end)
    return out
end

function Envoy.think(gid, g, now)
    if not Envoy.ON then return nil end
    Envoy.dues(gid, now)
    if Group.youLead(gid) or g.hh == nil or Envoy.busy(gid) ~= nil then return nil end
    if g.intent ~= nil and now - g.intent.at > Envoy.INTENT_MIN then g.intent = nil end
    local voice = Store.get(Group.voice(gid, now) or "")
    -- pay what is owed
    for _, p in ipairs(Envoy.pacts(gid, nil, "debt")) do
        local spare = Envoy.SPARE + (pe(voice, "honesty") - 50) / 100 * 0.4
        local listed = 0 -- (only what is on their list can be carried there: not what is in pockets or a real cupboard)
        local ammo = Commons.ammoOf(g, Group.members(gid))
        for _, e in ipairs(g.stock or {}) do if Commons.kind(e, ammo) == p.kind and Commons.amount(e, p.kind, now) > 0 then listed = listed + 1 end end
        if listed > 0 and not isYou(p.to) and Commons.short(gid, p.kind, now) < spare and Group.knowsHome(gid, p.to) ~= nil then
            local who = Envoy.pick(gid, 1, p.to, now, true)
            if who ~= nil then
                local t, why = Envoy.start(gid, "pay", p.to, who, { kind = p.kind, pact = p.id, owed = p.v }, now)
                if t ~= nil then
                    if #Envoy.mark(t, loadUp(gid, p.kind, p.v, who, now)) > 0 then return "pay" end
                    finish(t, "nothing") -- (they could not carry any of it: nobody goes with empty hands)
                end
            end
        end
    end
    local sides = sorted(Envoy.known(gid))
    -- a warning
    for _, side in ipairs(sides) do
        local m = g.mem ~= nil and g.mem[side] or nil
        if m ~= nil and (m.warned == nil or now - m.warned >= Envoy.WARN_AGAIN) and Envoy.truce(gid, side, now) == nil then
            local fresh = false
            for i = 1, #m.l do
                local r = m.l[i]
                if r.v < -1 and r.by ~= nil and not r.own and r.told and now - r.at <= Envoy.WARN_FRESH then fresh = true end
            end
            if fresh then
                local s = Group.standing(gid, side, now)
                if s.word ~= "afraid" and not Group.over(gid, "envoy.warn", side, s.like - Envoy.WARN, now) then
                    if isYou(side) then -- (you are warned when one of them has told you: Envoy.told)
                        if (m.meant == nil or now - m.meant >= Envoy.WARN_AGAIN) and Envoy.intend(gid, "warn", side, nil, now) then
                            m.meant = now
                            return "warn"
                        end
                    elseif Group.knowsHome(gid, side) ~= nil then
                        local who = Envoy.pick(gid, 2, side, now)
                        if who ~= nil and Envoy.start(gid, "warn", side, who, nil, now) ~= nil then return "warn" end
                    end
                end
            end
        end
    end
    -- asking
    local kind, short = Commons.worst(gid, now)
    if kind ~= nil and kind ~= "stuff" and short >= Envoy.ASK then
        local best, bv = nil, nil
        for _, side in ipairs(sides) do
            local m = g.mem ~= nil and g.mem[side] or nil
            local none = m ~= nil and m.has ~= nil and m.has[kind] == false and now - (m.hasAt or 0) < Envoy.KNOWN_MIN -- (they are known to have none)
            if (m == nil or m.asked == nil or now - m.asked >= Envoy.ASK_AGAIN) and (Group.isId(side) or isYou(side)) and not none then
                local s = Group.standing(gid, side, now)
                if (s.word == "good" or s.word == "friends") and (isYou(side) or Group.knowsHome(gid, side) ~= nil) and (bv == nil or s.like > bv) then best, bv = side, s.like end
            end
        end
        if best ~= nil then
            Group.slot(gid, best).asked = now
            if isYou(best) then
                if Envoy.intend(gid, "ask", best, { kind = kind }, now) then return "ask" end
                return nil
            end
            local who = Envoy.pick(gid, 2, best, now, true)
            if who ~= nil and Envoy.start(gid, "ask", best, who, { kind = kind }, now) ~= nil then return "ask" end
        end
    end
    -- something brought, to somebody they are afraid of, or at odds with when whoever speaks is kind
    for _, side in ipairs(sides) do
        local m = g.mem ~= nil and g.mem[side] or nil
        if Group.isId(side) and not isYou(side) and (m == nil or m.gave == nil or now - m.gave >= Envoy.ASK_AGAIN * 2) and Group.knowsHome(gid, side) ~= nil then
            local s = Group.standing(gid, side, now)
            if (s.word == "afraid" or (s.word == "odds" and pe(voice, "kindness") >= 60 and pe(voice, "pride") < Envoy.PROUD)) and Commons.short(gid, "food", now) < Envoy.SPARE then
                local who = Envoy.pick(gid, 1, side, now, true)
                if who ~= nil then
                    local t = Envoy.start(gid, "gift", side, who, { kind = "food" }, now)
                    if t ~= nil then
                        Group.slot(gid, side).gave = now
                        if #Envoy.mark(t, loadUp(gid, "food", 1.2, who, now)) > 0 then return "gift" end
                        finish(t, "nothing")
                    end
                end
            end
        end
    end
    return nil
end
-- What a group may do in a day, in this order; the first that does something is the day's one
-- thing. (HN_War puts its own first, HN_Barter last.)
Envoy.thinkers = { Envoy.think }
Group.onThink(function(gid, g, now)
    for i = 1, #Envoy.thinkers do
        local did = HN.tryOnce("envoy.think" .. i, Envoy.thinkers[i], gid, g, now)
        if did ~= nil then
            Envoy.thought = { gid = gid, what = did }
            return
        end
    end
end)
Envoy.thought = nil -- the last thing a group set about, for tests

-- You send your own people (for a window to call). who: records of yours. Returns the trip, or nil
-- and why ("unwilling" when none of them would go).
function Envoy.send(gid, kind, to, who, data, now)
    now = now or Group.now()
    local go = {}
    for i = 1, #who do
        if Envoy.atHome(who[i]) and Health.overall(who[i]) >= Envoy.HP and Envoy.willing(who[i], to, now) > 0 then go[#go + 1] = who[i] end
    end
    if #go == 0 then return nil, "unwilling" end
    local t, why = Envoy.start(gid, kind, to, go, data, now)
    if t ~= nil and data ~= nil and data.kind ~= nil and (kind == "pay" or kind == "gift" or kind == "truce") then Envoy.mark(t, loadUp(gid, data.kind, data.v or 1, go, now)) end
    return t, why
end

---------------------------------------------------------------------------
-- A meeting on the road
---------------------------------------------------------------------------

-- Two of different sides meet far away and it goes well (HN_FarFolk): they tell each other where
-- they live and what their people are short of.
local well = Far.well
Far.well = function(a, b)
    well(a, b)
    if not Envoy.ON then return end
    local now = Group.now()
    for _, x in ipairs({ { a, b }, { b, a } }) do
        local me, o = x[1], x[2]
        local mine, theirs = Group.of(me), Group.side(o.id)
        if mine ~= nil and theirs ~= mine then
            local home = Envoy.place(theirs)
            if home ~= nil then Meet.face(me, o.id, math.floor(now + 0.5)).h = home.b end
            if Group.isId(theirs) then
                local m = Group.slot(mine, theirs)
                local kind, short = Commons.worst(theirs, now)
                if kind ~= nil and short >= 0.5 then m.wants, m.wantsAt = kind, now end
                m.has, m.hasAt = {}, now
                for _, k in ipairs(Commons.KINDS) do if k ~= "stuff" then m.has[k] = Commons.short(theirs, k, now) < Envoy.SPARE end end
            end
        end
    end
end

-- For "Show them": what stands between this one's group and you.
function Envoy.describe(rec, me)
    local gid = Group.of(rec)
    if gid == nil then return nil end
    local side, out = Group.side(me), {}
    for _, p in pairs(Envoy.all()) do
        if p.k == "debt" and p.from == gid and p.to == side then out[#out + 1] = "They owe you " .. (KIND_WORD[p.kind] or "things")
        elseif p.k == "debt" and p.to == gid and p.from == side then out[#out + 1] = "You owe them " .. (KIND_WORD[p.kind] or "things")
        elseif p.k == "truce" and ((p.from == gid and p.to == side) or (p.to == gid and p.from == side)) then out[#out + 1] = "There is a truce between you"
        elseif p.k == "promise" and p.from == gid and p.to == side then out[#out + 1] = "They said they would keep away" end
    end
    local t = Envoy.busy(gid)
    if t ~= nil then out[#out + 1] = "Some of them are away, to " .. Group.sideName(t.to) end
    local g = Group.get(gid)
    if g.intent ~= nil and (g.intent.to == side or g.intent.to == me) then out[#out + 1] = "They mean to " .. g.intent.k .. " you" end
    table.sort(out)
    return out
end

return Envoy
