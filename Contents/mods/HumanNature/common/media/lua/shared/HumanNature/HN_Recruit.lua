-- HN_Recruit.lua (groups-near-plan.md, stage 2): groups look for people, people change sides,
-- whole groups join.
--
-- Nothing here makes anybody do anything. It adds motives to weighings that are already made,
-- and errands for asking:
--   wanting hands    a group with few people, or with enemies, wants more; mouths to feed and a
--                    voice who likes to be alone speak against it (Recruit.wants)
--   worth joining    what every survivor weighs when asked to move in, and when deciding whether
--                    to stay (HN_House), now counts the group too: fed and many pulls, hungry
--                    and beaten pushes (Recruit.pull, through House.more). So people walk out of
--                    a bad group by the rule they always left a bad house by
--   asking in        once a day a group that wants hands asks somebody it knows and thinks well
--                    of, who is alone: an errand like any (HN_Envoy), "invite". They weigh it
--                    (House.would), and everybody of the house must have them (House.welcome)
--   taken from us    somebody who leaves a group and within two days lives with another side:
--                    the group remembers who took them in, unless it had no use for them itself
--   a group joins    a small group in trouble, on good terms with another: everybody weighs what
--                    they think of the others, how badly off they are, what they leave; by how
--                    much each is listened to. Whoever has the say counts what becomes of it
--                    (pride, ambition). Those strongly against stay behind. The hosts weigh the
--                    newcomers and the crowd (Recruit.welcome). An errand: "join"
--   you              the same, said to your face (HN_Visit brings them, HN_Parley is the talk):
--                    "invite": come and live with us. "join": may we live with you. And you ask
--                    them, talking to any of them: come and live with us; let me live with you.
--                    In a group with you in it, you have the say (HN_Group's rule, Joe's to change)
--
-- Who leads is not decided here: among others it is whoever is listened to most in the new group
-- (Group.says), as in any group.
--
-- With a group but not of it (somebody held, a guest): room is left, nothing is built. Whoever
-- builds it: such a one has no rec.hh of that household, and so is no member (HN_Group.sync).
--
-- Saved: rec.leftGrp = { g, at } (the group they left, until they live somewhere again); in
-- HN_Visit's memo of a group about you: invitedAt, joinAt, askedCome, askedLive; on a household you
-- moved into: h.joined[your key]; in a group's memory of a
-- side (Group.slot): askedIn.
--
-- All numbers are Joe's to change.
-- Call rate: Recruit.think once a game day for each group: one pass over the faces its people
-- know. Recruit.pull whenever HN_House weighs a household (when somebody is asked, and once an
-- hour for each survivor who lives with others): a few table reads; which group a household is,
-- is looked up once a game hour for all.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Bond = require "HumanNature/HN_Bond"
local Grudge = require "HumanNature/HN_Grudge"
local House = require "HumanNature/HN_House"
local Thread = require "HumanNature/HN_Thread"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local War = require "HumanNature/HN_War"
local Visit = require "HumanNature/HN_Visit"
local Parley = require "HumanNature/HN_Parley"

local Recruit = {}
HN.Recruit = Recruit

Recruit.ON = true
Recruit.SIZE = 5             -- so many, and a group has hands enough
Recruit.WANT = { few = 0.6, foes = 0.3, food = 0.5, loner = 0.006 }
Recruit.LINE = 0.25          -- they go looking when they want hands more than this (two or three people do; four with enemies)
Recruit.LIKE = 6             -- somebody they think this well of is asked in ...
Recruit.ASKED = 12           -- ... and being asked by a whole house counts for something with the one asked
Recruit.ASK_LIKE = 10        -- a group asks to live only with people it thinks this well of
Recruit.AGAIN = 5 * 1440     -- the same one not more often than this
Recruit.PULL = { fed = 5, many = 1, most = 4, losing = 0.5 } -- (no push from hunger: alone they would eat no better. A long made-up run with one: three times the walk-outs, more than twice the dead)
Recruit.POACH = 5            -- held against whoever takes one of theirs in
Recruit.POACH_MIN = 2 * 1440 -- ... when it is within this of their leaving
Recruit.SMALL = 3            -- a group no bigger than this thinks of joining another
Recruit.PLIGHT = 0.35        -- ... when it is this badly off
Recruit.JOIN = { like = 1, plight = 30, home = 0.3, loner = 0.2, pride = 0.3, ambition = 0.2, base = -14 }
Recruit.STAY = -15           -- one of them this much against it stays behind
Recruit.LET = { like = 6, each = 1.5, food = 10 } -- the hosts: they must think this well of them; each newcomer and their own hunger speak against
Recruit.YOU = { like = 10, pride = 0.3 } -- you asking to live with them: the same, and what their voice makes of you having the say
Recruit.last = nil           -- for tests: { what, a, b, n }

local function pe(rec, k) return rec ~= nil and Traits.personality(rec, k) or 50 end
local function player() local p = getSpecificPlayer(0) if p ~= nil and not p:isDead() then return p end return nil end
local function did(what, a, b, n) Recruit.last = { what = what, a = a, b = b, n = n } end

---------------------------------------------------------------------------
-- Wanting hands, and being worth joining
---------------------------------------------------------------------------

-- Is there somebody they fear, or are at odds with? One pass over the sides they remember (the
-- dead are nobody's enemy), kept for the game minute: it is asked for by several weighings.
local foesOf, foesMin = {}, nil
local function foes(gid, now)
    local min = math.floor(now)
    if foesMin ~= min then foesOf, foesMin = {}, min end
    local f = foesOf[gid]
    if f ~= nil then return f end
    f = { fear = false, odds = false }
    local g = Group.get(gid)
    for side in pairs(g ~= nil and g.mem or {}) do
        local gone = not Group.isId(side) and string.find(side, "^n%d+$") ~= nil and Store.get(side) == nil
        if not gone and not (Group.isId(side) and Group.get(side) == nil) then
            local w = Group.standing(gid, side, now).word
            if w == "afraid" or w == "enemies" then f.fear, f.odds = true, true elseif w == "odds" then f.odds = true end
        end
    end
    foesOf[gid] = f
    return f
end
-- How badly off a group is, 0 to 1: hunger, few of them, somebody they fear.
function Recruit.plight(gid, now)
    if Group.get(gid) == nil then return 0 end
    local v = Commons.short(gid, "food", now) * 0.5
    if Group.size(gid) <= 2 then v = v + 0.2 end
    if foes(gid, now).fear then v = v + 0.3 end
    return math.min(1, v)
end
-- How much a group wants more people. Over Recruit.LINE: they look for some.
function Recruit.wants(gid, now)
    local g = Group.get(gid)
    if g == nil then return 0 end
    local W = Recruit.WANT
    local v = math.max(0, (Recruit.SIZE - Group.size(gid)) / (Recruit.SIZE - 1)) * W.few
    if foes(gid, now).odds then v = v + W.foes end
    v = v - Commons.short(gid, "food", now) * W.food
    v = v - (pe(Store.get(Group.voice(gid, now) or ""), "loner") - 50) * W.loner
    return v
end

-- Which group a household is: looked up once a game hour for all of them.
local byHouse, byHouseAt = {}, nil
local function groupOf(hid)
    local hour = math.floor(Group.now() / 60)
    if byHouseAt ~= hour then
        byHouse, byHouseAt = {}, hour
        for gid, g in pairs(Group.all()) do if g.hh ~= nil then byHouse[g.hh] = gid end end
    end
    return byHouse[hid]
end
Recruit.groupOf = groupOf
function Recruit.reset() byHouse, byHouseAt, foesOf, foesMin = {}, nil, {}, nil end
Events.OnGameStart.Add(Recruit.reset)
-- What the group is worth to this one, in the points of HN_House's weighing: for living there.
function Recruit.pull(rec, gid, now)
    local P = Recruit.PULL
    local food = Commons.short(gid, "food", now)
    local v = food < 0.5 and (0.5 - food) * 2 * P.fed or 0
    v = v + math.min(P.most, math.max(0, Group.size(gid) - 2) * P.many)
    if Recruit.asking == rec.id then v = v + Recruit.ASKED end -- (they came to ask this one in)
    -- (a quarrel that is going badly: what it has cost them; the brave mind it less)
    local cost = 0
    for side, m in pairs((Group.get(gid) or {}).mem or {}) do
        if m.war ~= nil then cost = math.max(cost, War.cost(gid, side, now)) end
    end
    return v - cost * P.losing * (1 - (pe(rec, "nerve") - 50) / 100)
end
local more = House.more
House.more = function(rec, id)
    local v = more ~= nil and (more(rec, id) or 0) or 0
    if not Recruit.ON or id == nil then return v end
    local gid = groupOf(id)
    if gid == nil or Group.get(gid) == nil then return v end
    return v + Recruit.pull(rec, gid, Group.now())
end

---------------------------------------------------------------------------
-- Taken from us
---------------------------------------------------------------------------

local leave = House.leave
House.leave = function(rec, why, quiet)
    local gid = rec.grp
    if gid ~= nil and Group.get(gid) ~= nil and rec.hh ~= nil then rec.leftGrp = { g = gid, at = Group.now() } end
    return leave(rec, why, quiet)
end
local moveIn = House.moveIn
House.moveIn = function(rec, id, why, with)
    moveIn(rec, id, why, with)
    local L = rec.leftGrp
    rec.leftGrp = nil
    if not Recruit.ON or Recruit.merging or L == nil or rec.hh ~= id then return end
    local now = Group.now()
    local old = Group.get(L.g)
    local side = Group.side(with)
    if old == nil or side == L.g or now - L.at > Recruit.POACH_MIN then return end
    -- (did they still want them? Those who are left, by what they think of the one who went)
    local t, n = 0, 0
    for _, mid in ipairs(Group.members(L.g)) do
        local o = mid ~= rec.id and Store.get(mid) or nil
        if o ~= nil then t, n = t + Bond.trust(o, rec.id), n + 1 end
    end
    if n == 0 or t / n < 0 then return end
    Group.note(L.g, side, { k = "poached", v = -Recruit.POACH, by = with, what = "took one of theirs in", own = true }, now)
    did("poached", L.g, side, 1)
    HN.log(Group.name(L.g) .. " hold it against " .. Group.sideName(side) .. " that " .. Store.fullName(rec) .. " lives there now")
end

---------------------------------------------------------------------------
-- A whole group joins another
---------------------------------------------------------------------------

-- Would a's voice still be listened to most, living with b?
function Recruit.keepsSay(a, b, now)
    if not Group.isId(b) or Group.isYours(b) then return false end
    local sa, sb = Group.says(a, now), Group.says(b, now)
    local va, vb = sa.top ~= nil and sa.v[sa.top] or 0, sb.top ~= nil and sb.v[sb.top] or 0
    return va * Group.size(a) > vb * Group.size(b)
end
-- What one of a makes of living with b (a group, or your side).
function Recruit.weighJoin(r, a, b, now, plight)
    local J = Recruit.JOIN
    local like = Group.view(r, b, now)
    return like * J.like + (plight or Recruit.plight(a, now)) * J.plight - ((r.home ~= nil and r.home.q) or 0) * J.home - (pe(r, "loner") - 50) * J.loner + J.base
end
-- Would group a go and live with b? Returns yes or no, those who would come, those who would
-- stay behind, and the sum over the line.
function Recruit.wouldJoin(a, b, now)
    local J = Recruit.JOIN
    local says = Group.says(a, now)
    local voice = Group.voice(a, now)
    local sum, w, come, stay = 0, 0, {}, {}
    local plight = Recruit.plight(a, now)
    for _, id in ipairs(Group.members(a)) do
        local r = Store.get(id)
        if r ~= nil then
            local x = Recruit.weighJoin(r, a, b, now, plight)
            if id == voice and not Recruit.keepsSay(a, b, now) then
                x = x - math.max(0, pe(r, "pride") - 50) * J.pride - math.max(0, pe(r, "ambition") - 50) * J.ambition
            end
            local say = says.v[id] or 1
            sum, w = sum + x * say, w + say
            if x > Recruit.STAY then come[#come + 1] = r else stay[#stay + 1] = r end
        end
    end
    -- (whoever travels with somebody who stays, stays with them: else the two houses would be one
    -- group by that tie, whatever anybody wanted)
    local staying = {}
    for _, r in ipairs(stay) do staying[r.id] = true end
    for i = #come, 1, -1 do
        local r = come[i]
        if r.party ~= nil and staying[r.party.w] then
            table.remove(come, i)
            stay[#stay + 1] = r
        end
    end
    local x = w > 0 and sum / w or -99
    return Group.over(a, "recruit.join", b, x, now) and #come > 0, come, stay, x
end
-- Would the people of b have those of a? (b: a group that is not yours.)
function Recruit.welcome(b, a, now)
    local L = Recruit.LET
    local s = Group.standing(b, a, now)
    local n = Group.isId(a) and Group.size(a) or 1
    return Group.over(b, "recruit.welcome", a, s.like - L.like - n * L.each - Commons.short(b, "food", now) * L.food, now)
end
-- They move in, those who would: into the household hid, whose host is `with` (an id, or your
-- key). Returns how many.
function Recruit.moveAll(come, hid, with, now)
    local h = Store.houses("hh")[hid]
    if h == nil then return 0 end
    local n = 0
    Recruit.merging = true
    -- (some stay behind: those who go take their share of what the house had put by. When all go,
    -- HN_Commons moves the stores with them)
    local from = come[1] ~= nil and come[1].grp or nil
    local share = {}
    if from ~= nil and Group.get(from) ~= nil and #come < #Group.members(from) then
        local stock = Commons.of(from) or {}
        local take = math.floor(#stock * #come / math.max(1, #Group.members(from)))
        for _ = 1, take do share[#share + 1] = table.remove(stock) end
    end
    for _, r in ipairs(come) do
        -- (what this one kept at the old house is theirs: it comes along, and is nowhere else)
        local kept = r.home ~= nil and r.home.store or nil
        if kept ~= nil then r.home.store = {} end
        local ok = pcall(House.moveIn, r, hid, "need", with)
        if kept ~= nil and r.home ~= nil then
            r.home.store = r.home.store or {}
            for i = 1, #kept do r.home.store[#r.home.store + 1] = kept[i] end
        end
        if ok and r.hh == hid then
            n = n + 1
            -- (a long way, and they are where you can see them, or their new home is: they walk it)
            if (HN.RT.bodies[r.id] ~= nil or getCell():getGridSquare(h.x, h.y, 0) ~= nil) and HN.Travel ~= nil and r.party == nil
                and HN.dist2(r.x or h.x, r.y or h.y, h.x, h.y) > 60 * 60 then
                HN.tryOnce("recruit.travel", HN.Travel.start, r, "home", h.x, h.y, nil, Places.now())
            end
            -- (far from you they are there by the time anybody looks; near you nobody is put anywhere:
            -- they walk to their new home as anybody walks home)
            if HN.RT.bodies[r.id] == nil and r.pp == nil and getCell():getGridSquare(h.x, h.y, 0) == nil then Store.setPos(r, h.x, h.y, h.z or 0) end
        end
    end
    Recruit.merging = nil
    House.touch()
    Group.touch()
    Group.sync(now)
    byHouseAt = nil
    -- (their share: into the stores of the house they live in now; what finds no room there, into a pack)
    local to = come[1] ~= nil and come[1].grp or nil
    for i = 1, #share do
        if to == nil or not Commons.put(to, share[i], true) then HN.Carry.put(come[1], share[i]) end
    end
    return n
end

Envoy.acts.invite = { arrive = function(t, who, hosts, now)
    local guest, host = hosts[1], who[1]
    local home = Group.home(t.from)
    if guest == nil or home == nil or host.hh == nil or Group.of(guest) ~= nil then return "gone" end
    Recruit.asking = guest.id
    local ok, why = House.would(guest, { ppl = {} }, host.id, host.home or home, host.hh)
    Recruit.asking = nil
    if not ok then
        HN.log(Store.fullName(guest) .. " will not come and live with " .. Group.name(t.from) .. " (" .. tostring(why) .. ")")
        return "no"
    end
    if not House.welcome(host.hh, host, guest) then return "unwelcome" end
    House.moveIn(guest, host.hh, why, host.id)
    -- (they walk back with those who came for them)
    t.who[#t.who + 1] = guest.id
    guest.pp = { til = now + Envoy.LOST_MIN + 60, trip = t.id }
    did("invited", t.from, guest.id, 1)
    HN.log(Store.fullName(guest) .. " goes to live with " .. Group.name(t.from))
    return "joined"
end }
Envoy.acts.join = { arrive = function(t, who, hosts, now)
    local a, b = t.from, t.to
    if not Group.isId(b) or Group.get(b) == nil or Group.isYours(b) or Group.get(b).hh == nil then return "gone" end
    local ok, come = Recruit.wouldJoin(a, b, now)
    if not ok then return "no" end -- (they thought better of it on the way)
    if not Recruit.welcome(b, a, now) then
        HN.log(Group.name(b) .. " will not have " .. Group.name(a) .. " come and live with them")
        return "no"
    end
    local host = hosts[1] ~= nil and hosts[1].id or Group.voice(b, now)
    -- (those who are out on this errand walk home to the new house; the others set out for it)
    local n = Recruit.moveAll(come, Group.get(b).hh, host, now)
    did("joined", a, b, n)
    HN.log(n .. " of " .. tostring(#Group.members(a) + n) .. " who were " .. tostring(a) .. " live with " .. Group.name(b) .. " now")
    return n > 0 and "joined" or "no"
end }

---------------------------------------------------------------------------
-- You
---------------------------------------------------------------------------

-- A roof of yours that others could live under: { b, x, y, z, q }, or nil.
function Recruit.yourRoof(key)
    local home = Visit.yourHome(key)
    if home == nil then return nil end
    if home.b ~= nil then return { b = home.b, x = home.x, y = home.y, z = home.z or 0, q = 20 } end
    local base = home.base ~= nil and HN.Base ~= nil and HN.Base.get(home.base) or nil
    local best, inside = nil, false
    for b, r in pairs(base ~= nil and base.b or {}) do
        local here = type(r) == "table" and r[1] ~= nil and home.x >= r[1] and home.x <= r[3] and home.y >= r[2] and home.y <= r[4]
        -- (the building the base's own point is in; else always the same one, whatever order the table gives them in)
        if (here and not inside) or (here == inside and (best == nil or tostring(b) < tostring(best))) then best, inside = b, here end
    end
    if best == nil then return nil end
    return { b = best, x = home.x, y = home.y, z = 0, q = 20 }
end
-- The household that is yours there: found when there is none yet.
local function yourHouse(key)
    local roof = Recruit.yourRoof(key)
    if roof == nil then return nil end
    local hid = House.yours(roof.b, key)
    if hid == nil then
        hid = House.found(roof, nil)
        Store.houses("hh")[hid].you = { [key] = true }
        House.touch()
    end
    return hid
end
-- They come and live with you, those of gid who would. Returns how many.
function Recruit.theyJoin(gid, key, come, now)
    local hid = yourHouse(key)
    if hid == nil then return 0 end
    local n = Recruit.moveAll(come, hid, key, now)
    if n > 0 then Recruit.oneHouse(Group.of(key) or gid, key) end
    did("theyjoin", gid, key, n)
    HN.log(n .. " of " .. tostring(gid) .. " come to live with you")
    return n
end
-- A household is not yours to live in any more.
function Recruit.unyou(o, key)
    if o.you == nil then return end
    o.you[key] = nil
    local any = false
    for _ in pairs(o.you) do any = true end
    if not any then o.you = nil end
    if o.joined ~= nil then o.joined[key] = nil end
end
-- Two sides have become one house: nobody is on the way to their own door any more, nothing is
-- in mind, and nobody owes themselves anything.
function Recruit.oneHouse(gid, key)
    local v = Visit.from(gid)
    if v ~= nil then Visit.over(v, "one house now") end
    local g = Group.get(gid)
    if g ~= nil then g.intent = nil end
    Parley.sideCheck(key)
    for _, p in pairs(Envoy.all()) do
        if p.from == p.to or (p.from == gid and (p.to == key or p.to == Group.side(key))) or (p.to == gid and (p.from == key or p.from == Group.side(key))) then Envoy.drop(p) end
    end
end
-- You move out of a house you had moved into. Those you brought stay or go by themselves, as anybody.
function Recruit.youLeave(key)
    for hid, o in pairs(Store.houses("hh")) do
        if o.joined ~= nil and o.joined[key] then
            Recruit.unyou(o, key)
            House.tidy(hid)
            House.touch()
            Group.touch()
            Group.sync(Group.now())
            byHouseAt = nil
            did("youleave", key, hid, 0)
            HN.log("You have moved out: they are their own people again")
            return true
        end
    end
    return false
end
-- You go and live with them; whoever lives with you and would, comes too.
function Recruit.youJoin(key, gid, now)
    local g = Group.get(gid)
    local h = g ~= nil and g.hh ~= nil and Store.houses("hh")[g.hh] or nil
    if h == nil then return false end
    local host = Group.voice(gid, now)
    local mine = {}
    for hid, o in pairs(Store.houses("hh")) do
        if o.you ~= nil and o.you[key] and hid ~= g.hh then
            -- (those who live with you: would they live there, with you? Those who would not go
            -- their own way: your old house is not theirs to keep)
            for _, id in ipairs(House.members(hid)) do
                local r = Store.get(id)
                if r ~= nil then
                    if House.weigh(r, { ppl = {} }, key, h, g.hh, true) >= House.STAY - (pe(r, "loyalty") - 50) * House.LOYAL then mine[#mine + 1] = r
                    else House.leave(r, "you went to live with others", false) end
                end
            end
            Recruit.unyou(o, key)
            House.tidy(hid)
        end
    end
    h.you = h.you or {}
    h.you[key] = true
    h.joined = h.joined or {}
    h.joined[key] = Group.now() -- (a house you moved into: you can move out of it again)
    local n = Recruit.moveAll(mine, g.hh, key, now)
    Recruit.oneHouse(gid, key)
    did("youjoin", key, gid, n)
    HN.log("You live with " .. tostring(gid) .. " now; " .. n .. " of yours come too")
    return true
end
-- Would they have you live with them?
function Recruit.welcomeYou(gid, key, now)
    local Y = Recruit.YOU
    local s = Group.standing(gid, Group.side(key), now)
    local voice = Store.get(Group.voice(gid, now) or "")
    return Group.over(gid, "recruit.you", key, s.like - Y.like - math.max(0, pe(voice, "pride") - 50) * Y.pride, now)
end

-- What they say at your door, or when they meet you, and what you answer (HN_Parley).
Thread.facts["envoy.invite"] = function(c) local m = Parley.matter(c) return m ~= nil and m.k == "invite" end
Thread.facts["envoy.join"] = function(c) local m = Parley.matter(c) return m ~= nil and m.k == "join" end
Thread.facts["envoy.joined"] = function(c) local m = Parley.matter(c) return m ~= nil and (m.res == "joined" or m.res == "theycome") end
-- (a roof to offer: not while you live in a house somebody else leads. It is not yours to fill)
local function roofToOffer(key) return Recruit.yourRoof(key) ~= nil and not (HN.Lead ~= nil and HN.Lead.theirs(key)) end
Thread.facts["you.have.roof"] = function(c) return roofToOffer(c.who) end
Thread.facts["envoy.house"] = function(c) -- (they have a house to ask you into)
    local m = Parley.matter(c)
    local g = m ~= nil and Group.get(m.from) or nil
    return g ~= nil and g.hh ~= nil and Store.houses("hh")[g.hh] ~= nil
end
Thread.facts["you.moved.in"] = function(c) -- (you live in this one's house, and it was theirs first)
    local h = c.rec.hh ~= nil and Store.houses("hh")[c.rec.hh] or nil
    return h ~= nil and h.joined ~= nil and h.joined[c.who] ~= nil
end
Thread.effects["recruit"] = function(c, word)
    if word == "leave" and Recruit.youLeave(c.who) and c.rec.grp ~= nil then Parley.mark(c.who, c.rec.grp, "livewith", "left", "out", Group.now()) end
end
Thread.facts["parley.theycome"] = function(c) return c.st.talk ~= nil and c.st.talk.pres == "theycome" end
Thread.facts["parley.youcome"] = function(c) return c.st.talk ~= nil and c.st.talk.pres == "youcome" end

Envoy.WEIGHT.invite, Envoy.WEIGHT.join = 1, 1
Visit.POLITE.invite, Visit.POLITE.join = true, true
Visit.LINE.invite, Visit.LINE.join = "groups.doorinvite", "groups.doorjoin"
Parley.CHANCE.invite, Parley.CHANCE.join = true, true

Parley.kinds.invite = function(m, word, c, now)
    local gid, key = m.from, m.to
    if word == "yes" then return Recruit.youJoin(key, gid, now) and "joined" or "no" end
    if word == "mine" then
        local ok, come = Recruit.wouldJoin(gid, Group.side(key), now)
        if ok and Recruit.theyJoin(gid, key, come, now) > 0 then return "theycome" end
        return "stay"
    end
    return "no"
end
Parley.kinds.join = function(m, word, c, now)
    local gid, key = m.from, m.to
    if word == "yes" then
        local _, come = Recruit.wouldJoin(gid, Group.side(key), now)
        if #come == 0 then come = {} for _, id in ipairs(Group.members(gid)) do come[#come + 1] = Store.get(id) end end -- (they asked: they come)
        return Recruit.theyJoin(gid, key, come, now) > 0 and "joined" or "no"
    end
    -- (turned away in their trouble: it is held against you by how bad the trouble is)
    local bad = Recruit.plight(gid, now)
    if bad > 0.3 then Group.note(gid, Group.side(key), { k = "refused", v = -bad * 6, by = key, src = c.rec.id, what = "turned them away when they asked to come in", own = true }, now) end
    return "no"
end
-- You, to one of them: "come and live with us, all of you"; "let me live with you".
Parley.words.comelive = function(c, gid, key, side, now)
    local m = Visit.memo(gid, key)
    if m.askedCome ~= nil and now - m.askedCome < 1440 then return "again" end
    m.askedCome = now
    if not roofToOffer(key) then return "no" end
    local ok, come = Recruit.wouldJoin(gid, side, now)
    if ok and Recruit.theyJoin(gid, key, come, now) > 0 then return "theycome" end
    return "no"
end
Parley.words.livewith = function(c, gid, key, side, now)
    local m = Visit.memo(gid, key)
    if m.askedLive ~= nil and now - m.askedLive < 1440 then return "again" end
    m.askedLive = now
    if Recruit.welcomeYou(gid, key, now) and Recruit.youJoin(key, gid, now) then return "youcome" end
    return "no"
end

---------------------------------------------------------------------------
-- What a group does about it, once a day (after everything else)
---------------------------------------------------------------------------

function Recruit.think(gid, g, now)
    if not Recruit.ON or Group.youLead(gid) or g.hh == nil or Envoy.busy(gid) ~= nil then return nil end
    local p = player()
    local key = p ~= nil and Grudge.key(p) or nil
    local side = key ~= nil and Group.side(key) or nil
    -- in trouble, and small: is there somebody to live with? (Not a house you live in: it does
    -- not get up and move in elsewhere, and leave you standing in an empty one.)
    if not Group.isYours(gid) and Group.size(gid) <= Recruit.SMALL and Recruit.plight(gid, now) >= Recruit.PLIGHT then
        local best, bv = nil, 0
        local sides = {}
        for s in pairs(Envoy.known(gid)) do sides[#sides + 1] = s end
        table.sort(sides)
        for _, s in ipairs(sides) do
            local m = g.mem ~= nil and g.mem[s] or nil
            if (Group.isId(s) or s == side) and (m == nil or m.askedIn == nil or now - m.askedIn >= Recruit.AGAIN)
                and Group.standing(gid, s, now).like >= Recruit.ASK_LIKE then -- (only people they are sure think well of them too)
                local ok, _, _, x = Recruit.wouldJoin(gid, s, now)
                if ok and x > bv then best, bv = s, x end
            end
        end
        if best ~= nil then
            if side ~= nil and best == side then
                local memo = Visit.memo(gid, key)
                if Recruit.yourRoof(key) ~= nil and not (HN.Lead ~= nil and HN.Lead.theirs(key)) and (memo.joinAt == nil or now - memo.joinAt >= Recruit.AGAIN) and Envoy.intend(gid, "join", side, nil, now) then
                    memo.joinAt = now
                    Group.slot(gid, best).askedIn = now
                    return "join"
                end
            elseif not Group.isYours(best) and Group.knowsHome(gid, best) ~= nil then
                local who = Envoy.pick(gid, 2, best, now)
                if who ~= nil and Envoy.start(gid, "join", best, who, {}, now) ~= nil then
                    Group.slot(gid, best).askedIn = now -- (asked: not again for a while, whatever they say)
                    return "join"
                end
            end
        end
    end
    -- wanting hands: somebody alone they know and think well of
    -- (in points, as every blurred line is: a tenth more or less of wanting is four points)
    if not Group.over(gid, "recruit.want", "hands", (Recruit.wants(gid, now) - Recruit.LINE) * 40, now) then return nil end
    local host = Store.get(Group.voice(gid, now) or "")
    local best, bv = nil, Recruit.LIKE
    local seen = {}
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        for who in pairs(r ~= nil and r.met or {}) do seen[who] = true end
    end
    local list = {}
    for who in pairs(seen) do list[#list + 1] = who end
    table.sort(list)
    for _, who in ipairs(list) do
        local o = Store.get(who)
        local m = g.mem ~= nil and g.mem[who] or nil
        if o ~= nil and o.grp == nil and o.hh == nil and o.party == nil and o.home ~= nil and Group.knowsHome(gid, who) ~= nil
            and (m == nil or m.askedIn == nil or now - m.askedIn >= Recruit.AGAIN) then
            local like = Group.standing(gid, who, now).like
            -- (nobody sets out to ask somebody in whom one of the house would not have)
            if like > bv and host ~= nil and House.welcome(g.hh, host, o) then best, bv = who, like end
        end
    end
    if best ~= nil then
        local who = Envoy.pick(gid, 1, best, now)
        if who ~= nil and Envoy.start(gid, "invite", best, who, {}, now) ~= nil then
            Group.slot(gid, best).askedIn = now
            return "invite"
        end
    end
    -- you, alone or with one other
    if key ~= nil and side ~= gid and Group.size(side) <= 2 and Group.knows(gid, side) then
        local memo = Visit.memo(gid, key)
        if (memo.invitedAt == nil or now - memo.invitedAt >= Recruit.AGAIN) and Group.standing(gid, side, now).like >= Recruit.LIKE
            and Envoy.intend(gid, "invite", side, nil, now) then
            memo.invitedAt = now
            return "invite"
        end
    end
    return nil
end
Envoy.thinkers[#Envoy.thinkers + 1] = Recruit.think

-- (the talk may have been read before this file was: what it left out for want of these facts
-- is read again. Once, as this file loads.)
HN.tryOnce("recruit.talk", function()
    local any = false
    for _ in pairs(Thread.data.threads) do any = true break end
    if any and Thread.data.threads["groups.invite"] == nil then Thread.add(require "HumanNature/HN_TalkData") end
end)

return Recruit
