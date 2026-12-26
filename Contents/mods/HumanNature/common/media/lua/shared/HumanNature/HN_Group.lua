-- HN_Group.lua (groups-plan.md G1 and G3): who is a group, and what a group remembers.
--
-- A group is people who stand together: those who share a home (HN_House) and whoever travels
-- with one of them (HN_Party). You, with the people who live or go with you, are one more.
-- Nobody is put in one and nobody is given a rank. Once a game hour the mod looks at who lives and
-- travels with whom and reads the groups off that (Group.sync): two or more who are linked are a
-- group; somebody who moved out is out; two households that became one are one.
--
-- What a group keeps, saved, and which outlasts any one member:
--   mem[side] = { l = { reasons } }   what it remembers of another side, and why. A side is another
--                                      group, or one person who is in none, or you alone.
--   (HN_Commons: its stores. HN_Envoy: what it owes, is owed and has promised.)
-- A reason = { k = what kind, v = how much for them (over 0) or against (under 0), f = how much it
-- frightened, at = game minute, by = who of theirs did it, src = who of ours knows it first hand,
-- told = the others have heard it, what = in words, n = times }.
--
-- Where reasons come from: every time one of ours holds something for or against somebody of
-- another side (HN_Grudge: a blow, a theft, a gift, a fair swap, a life saved), a share of it
-- (Group.SHARE) is the group's reason too. So nothing is known that nobody saw. It counts for the
-- others only once the one who saw it has been back among them (Group.NEAR tiles of another of
-- ours: Group.passOn). Dead or gone before that: the group never learns it.
-- Reasons fade as a grudge does: a small thing in days, a bad one over weeks, the worst never
-- quite.
--
-- What comes of it:
--   * each member thinks more or less of everybody of that side by what the group remembers
--     (Bond.more: "you are one of them"), so every choice that reads trust follows by itself;
--   * a member's view of a side (Group.view): what they make of those of it they know, or what
--     they heard;
--   * the say (Group.says): how much the others think of a member, or fear them, and how much
--     that one pushes. Nobody is the leader: a choice of the group is every member's view weighed
--     by their say, and whoever has most of it speaks for them (Group.voice). In a group of yours
--     you decide;
--   * the standing (Group.standing): regard, fear and need, and one word for it: friends, good,
--     nothing, wary, afraid, odds, enemies. The lines between the words are blurred per group and
--     per week (HN_Grey). No number of this is ever shown to a player.
--
-- Splitting and joining: the part that keeps the house keeps the group (and its stores); those who
-- leave take what the group knew with them. What others hold against a group follows the one who
-- did it.
--
-- Saved: Store.houses("grp")[id] = { id, at, hh = household or nil, you = { [your key] = true },
-- mem }; on each member rec.grp = id. Store.houses("grpN").n counts ids up. The rest is for the
-- session.
--
-- All numbers are Joe's to change. Hooks: Group.onHour(fn(nowMin)), Group.onThink(fn(gid, g,
-- nowMin)): once a game day per group, at an hour of its own; Group.onChange(fn(what, gid, other,
-- ids)): "born", "gone", "merged", "split", "joined", "left", "moved"; Group.needHook(gid, side, now).
--
-- Call rate: Group.tick rides on the paper hour (once a game hour per survivor): one compare, and
-- the first of the hour does the world: one pass over the survivors and the households, a few
-- table reads each. A reason: on the deed, two table reads for anybody in no group. Bond.more:
-- three table reads on each reading of trust. Nothing per frame, nothing per second.
-- No game calls.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Dice = require "HumanNature/HN_Dice"
local Traits = require "HumanNature/HN_Traits"
local Grey = require "HumanNature/HN_Grey"
local Health = require "HumanNature/HN_Health"
local Carry = require "HumanNature/HN_Carry"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Paper = require "HumanNature/HN_Paper"

local Group = {}
HN.Group = Group

Group.ON = true
Group.MIN = 2                 -- so many who stand together are a group
Group.NEAR = 12               -- tiles: this near another of theirs, they have told them
Group.SHARE = 0.6             -- a thing done to one of them counts this much for the group ...
Group.HEARD = 0.6             -- ... and this much of that in what each of the others makes of that side
Group.LEAST = 0.5             -- less than this left of a reason, a day on: forgotten
Group.REASONS = 16            -- reasons kept about one side
Group.MERGE_MIN = 1440        -- the same thing by the same one within a day is one reason
Group.SAME_MIN = 2            -- a blow, and others of theirs seeing it, within this many game minutes: one thing that happened
Group.FADE_MIN, Group.FADE_AT = 14 * 1440, 20 -- a reason this strong fades in two weeks (as a grudge)
Group.DEEP, Group.KEEP = 40, 0.5              -- over this, a share never goes
Group.FEAR_MIN = 4 * 1440     -- fear fades faster
Group.FEAR_REST = 0.25        -- fear does not add up as deeds do: the worst fright counts whole, the rest this much
Group.SAY = { base = 10, trust = 1, fear = 1.5, ambition = 0.2, nerve = 0.1 }
Group.LINES = { friends = 25, good = 8, wary = -4, odds = -12, enemies = -30, afraid = 15 }
Group.GREY, Group.GREY_MIN = 4, 7 * 1440 -- how blurred those lines are, and how long a line stays put
Group.SMALL = { time = true, word = true, told = true } -- everyday pleasantries and hearsay stay each one's own: a group remembers what happened
Group.YOU = 70                -- how strong you look, far away (nobody can see what you carry there)
Group.THINK = { 7, 18 }       -- a group thinks once a day, at an hour of its own between these
Group.needHook = nil
Group.last = nil              -- the last thing that changed, for tests: { what, gid, other }

local lists, youOf = nil, nil -- gid -> { ids }; your key -> gid. Made afresh when asked after a change
local says = {}               -- gid -> { v = { id = say }, top = id }
local heard = {}              -- gid -> { [side] = { v, f, by = { src = v }, hour } }
local greys = {}              -- gid -> the session's blurred lines
local hourFns, thinkFns, changeFns = {}, {}, {}
local lastHour = nil

function Group.onHour(fn) hourFns[#hourFns + 1] = fn end
function Group.onThink(fn) thinkFns[#thinkFns + 1] = fn end
function Group.onChange(fn) changeFns[#changeFns + 1] = fn end
local function changed(what, gid, other, ids)
    Group.last = { what = what, gid = gid, other = other, ids = ids }
    for i = 1, #changeFns do HN.tryOnce("group.change" .. i, changeFns[i], what, gid, other, ids) end
end

function Group.now() return Grudge.now() end
function Group.all() return Store.houses("grp") end
function Group.get(gid) return gid ~= nil and Group.all()[gid] or nil end
-- Is this the id of a group (and not somebody's)?
function Group.isId(s) return type(s) == "string" and string.find(s, "^grp%d+$") ~= nil end
local function isPerson(s) return type(s) == "string" and string.find(s, "^n%d+$") ~= nil end

local function ensure()
    if lists ~= nil then return end
    lists, youOf = {}, {}
    local all = Group.all()
    for id, r in pairs(Store.records()) do
        if r.grp ~= nil and all[r.grp] ~= nil then
            if lists[r.grp] == nil then lists[r.grp] = {} end
            lists[r.grp][#lists[r.grp] + 1] = id
        end
    end
    for _, l in pairs(lists) do table.sort(l) end
    for gid, g in pairs(all) do
        if g.you ~= nil then for key in pairs(g.you) do youOf[key] = gid end end
    end
end
function Group.touch() lists, youOf, says = nil, nil, {} end

-- Those of ours in it, by id. You are not in the list: Group.keys.
function Group.members(gid)
    ensure()
    return lists[gid] or {}
end
-- The players in it: { keys }, in order.
function Group.keys(gid)
    local g, out = Group.get(gid), {}
    if g ~= nil and g.you ~= nil then
        for key in pairs(g.you) do out[#out + 1] = key end
        table.sort(out)
    end
    return out
end
function Group.size(gid) return #Group.members(gid) + #Group.keys(gid) end
function Group.isYours(gid)
    local g = Group.get(gid)
    if g == nil or g.you == nil then return false end
    for _ in pairs(g.you) do return true end
    return false
end
-- Do you have the say in it? In a group with you in it, you; unless somebody else leads it
-- (Group.leadHook, fn(gid, now) -> an id or your key, or nil: HN_Lead). Such a group decides for itself.
Group.leadHook = nil
function Group.youLead(gid)
    if not Group.isYours(gid) then return false end
    if Group.leadHook ~= nil then
        local who = Group.leadHook(gid, Group.now())
        if who ~= nil then return not isPerson(who) end
    end
    return true
end
-- The group of a record, an id, or your key; or nil.
function Group.of(who)
    if type(who) == "table" then
        if who.grp ~= nil and Group.all()[who.grp] ~= nil then return who.grp end
        return nil
    end
    local r = Store.get(who)
    if r ~= nil then
        if r.grp ~= nil and Group.all()[r.grp] ~= nil then return r.grp end
        return nil
    end
    ensure()
    return youOf[who]
end
-- The side somebody is on: their group, or themselves alone.
function Group.side(who)
    if Group.isId(who) then return who end
    return Group.of(who) or who
end
-- Everybody of a side: ids and your keys.
function Group.people(side)
    if not Group.isId(side) then return { side } end
    local out = {}
    for _, id in ipairs(Group.members(side)) do out[#out + 1] = id end
    for _, key in ipairs(Group.keys(side)) do out[#out + 1] = key end
    return out
end
-- Where they live: the household's house { b, x, y, z }, or nil for people on the road.
function Group.home(gid)
    local g = Group.get(gid)
    if g == nil or g.hh == nil then return nil end
    return Store.houses("hh")[g.hh]
end

---------------------------------------------------------------------------
-- What is remembered
---------------------------------------------------------------------------

local function fade(h, at, now, span, deep)
    local a = math.abs(h or 0)
    if a <= 0 then return 0 end
    local keep = (deep and a > Group.DEEP) and (a - Group.DEEP) * Group.KEEP or 0
    local t = (now - at) / (span * math.max(0.25, a / Group.FADE_AT))
    local v = a * (1 - t)
    if v < keep then v = keep end
    if v < 0 then v = 0 end
    if h < 0 then return -v end
    return v
end
-- What is left of a reason now: for or against, and fear.
function Group.left(r, now)
    return fade(r.v, r.at, now, Group.FADE_MIN, true), fade(r.f, r.at, now, Group.FEAR_MIN, false)
end

local function memOf(g, side, make)
    if g.mem == nil then
        if not make then return nil end
        g.mem = {}
    end
    local m = g.mem[side]
    if m == nil and make then
        m = { l = {}, at = Group.now() }
        g.mem[side] = m
    end
    return m
end

local function put(g, side, r, now)
    local m = memOf(g, side, true)
    -- (the same blow, seen by several of them, is one thing that happened: the heaviest view of it counts)
    if r.k == "saw" or r.k == "struck" then
        for i = #m.l, 1, -1 do
            local o = m.l[i]
            if o.by == r.by and o.src ~= r.src and (o.k == "saw" or o.k == "struck") and (o.k == "saw" or r.k == "saw") and math.abs(now - o.at) < Group.SAME_MIN and (o.v or 0) < 0 and (r.v or 0) < 0 then
                if r.k == "struck" and o.k == "saw" then -- (the one it happened to is who knows it first hand)
                    o.k, o.src, o.told, o.what = "struck", r.src, r.told, r.what or o.what
                    if r.v < o.v then o.v, o.top = r.v, math.abs(r.v) end
                elseif o.k == "saw" and r.v < o.v then o.v, o.top, o.what = r.v, math.abs(r.v), r.what or o.what end
                return o
            end
        end
    end
    -- (a fright is part of what happened: it goes with the last thing that one did, if there is one)
    if r.k == "fear" and (r.v or 0) == 0 then
        for i = #m.l, 1, -1 do
            local o = m.l[i]
            if o.by == r.by and o.src == r.src and now - o.at < Group.MERGE_MIN and (o.told == true) == (r.told == true) then
                local _, f = Group.left(o, now)
                local v = Group.left(o, now)
                o.v, o.f, o.at = v, f + (r.f or 0), now
                return o
            end
        end
    end
    for i = 1, #m.l do
        local o = m.l[i]
        if o.k == r.k and o.by == r.by and o.src == r.src and now - o.at < Group.MERGE_MIN and (o.told == true) == (r.told == true) then
            local v, f = Group.left(o, now)
            if math.abs(r.v or 0) >= math.abs(o.top or 0) then o.top, o.what = math.abs(r.v or 0), r.what or o.what end
            o.v, o.f, o.at, o.n = v + (r.v or 0), f + (r.f or 0), now, (o.n or 1) + 1
            return o
        end
    end
    r.v, r.f, r.at, r.n, r.top = r.v or 0, r.f or 0, r.at or now, r.n or 1, math.abs(r.v or 0)
    m.l[#m.l + 1] = r
    while #m.l > Group.REASONS do -- (the one that matters least goes)
        local worst, wv = nil, nil
        for i = 1, #m.l do
            local v, f = Group.left(m.l[i], now)
            local s = math.abs(v) + f
            if m.l[i] ~= r and (wv == nil or s < wv) then worst, wv = i, s end
        end
        table.remove(m.l, worst or 1)
    end
    return r
end

-- The group gid has a reason to think of a side. r = { k, v, f, by, src, what }; src nil: all of
-- them know it (something the group did together). Returns the reason as kept, or nil.
function Group.note(gid, side, r, now)
    local g = Group.get(gid)
    if g == nil or side == nil or side == gid then return nil end
    now = now or Group.now()
    if math.abs(r.v or 0) < 0.2 and (r.f or 0) < 0.2 then return nil end
    if r.src == nil or not isPerson(r.src) then r.told = true
    elseif #Group.members(gid) <= 1 then r.told = true end -- (the only other one is you: you hear it)
    if Group.weighHook ~= nil then HN.tryOnce("group.weighHook", Group.weighHook, gid, side, r, now) end
    local out = put(g, side, r, now)
    heard[gid] = nil
    if Group.noteHook ~= nil then HN.tryOnce("group.noteHook", Group.noteHook, gid, side, out, now) end
    return out
end
Group.noteHook = nil -- fn(gid, side, reason, now): something was remembered
Group.weighHook = nil -- fn(gid, side, r, now): before it is: r.v, r.f and r.what may be changed (a warning given, a truce)
Group.toldHook = nil  -- fn(gid, side, r, now): the one who saw it has told the others: now the group knows

-- A place for what else a group keeps about a side (HN_Envoy: when it last asked, warned, what
-- that side wants). It is kept as long as the group is.
function Group.slot(gid, side)
    local g = Group.get(gid)
    if g == nil then return nil end
    local m = memOf(g, side, true)
    m.keep = true
    return m
end

-- One of ours holds something for or against "who" (HN_Grudge tells).
function Group.noted(rec, who, v, f, what, kind, now)
    local gid = Group.of(rec)
    if gid == nil or who == nil then return end
    local side = Group.side(who)
    if side == gid then return end
    Group.note(gid, side, { k = kind, v = v * Group.SHARE, f = f * Group.SHARE, by = who, src = rec.id, what = what }, now)
end

-- The reasons gid has about a side, the heaviest first: { reason, v = left, f = fear left }.
function Group.reasons(gid, side, now)
    local g, out = Group.get(gid), {}
    local m = g ~= nil and memOf(g, side, false) or nil
    now = now or Group.now()
    for i = 1, m ~= nil and #m.l or 0 do
        local v, f = Group.left(m.l[i], now)
        out[#out + 1] = { r = m.l[i], v = v, f = f }
    end
    table.sort(out, function(a, b)
        local x, y = math.abs(a.v) + a.f, math.abs(b.v) + b.f
        if x ~= y then return x > y end
        return a.r.at > b.r.at
    end)
    return out
end

-- What the group as a whole has heard of a side: for less against, fear, and what each of them
-- brought to it themselves. Worked out once a game hour for each pair that is asked about.
local function heardOf(gid, side, now)
    local hour = math.floor(now / 60)
    local h = heard[gid]
    if h == nil then
        h = {}
        heard[gid] = h
    end
    local e = h[side]
    if e ~= nil and e.hour == hour then return e end
    e = { v = 0, f = 0, by = {}, hour = hour }
    h[side] = e
    local g = Group.get(gid)
    local m = g ~= nil and memOf(g, side, false) or nil
    local top = 0
    for i = 1, m ~= nil and #m.l or 0 do
        local r = m.l[i]
        if r.told then
            local v, f = Group.left(r, now)
            e.v, e.f = e.v + v, e.f + f
            if f > top then top = f end
            if r.src ~= nil then e.by[r.src] = (e.by[r.src] or 0) + v end
        end
    end
    -- (fear does not add up like deeds: the worst fright, and a share of the rest)
    e.f = top + (e.f - top) * Group.FEAR_REST
    return e
end
-- For and against, and fear, of all that gid remembers of a side and has passed round.
function Group.memory(gid, side, now)
    local e = heardOf(gid, side, now or Group.now())
    return e.v, e.f
end
-- What one of them has heard from the others about a side (their own share left out: that is in
-- what they hold themselves).
function Group.heard(rec, side, now)
    local gid = rec.grp
    if gid == nil or side == gid or Group.all()[gid] == nil then return 0 end
    local e = heardOf(gid, side, now or Group.now())
    return (e.v - (e.by[rec.id] or 0)) * Group.HEARD
end

-- "You are one of them": what the group remembers of a side counts in what each of ours makes of
-- anybody of it.
local more = Bond.more
Bond.more = function(rec, who, now)
    local v = more ~= nil and more(rec, who, now) or 0
    if not Group.ON or rec.grp == nil then return v end
    return v + Group.heard(rec, Group.side(who), now)
end

-- What happened to one of ours is the group's as well.
local add, deed, scare = Grudge.add, Grudge.deed, Grudge.scare
Grudge.add = function(rec, who, harm, now, how)
    local out = add(rec, who, harm, now, how)
    if Group.ON and rec.grp ~= nil and harm ~= nil and harm > 0 and not (how ~= nil and how.k == "told") then
        HN.tryOnce("group.noted", Group.noted, rec, who, -harm, 0, how ~= nil and how.what or nil, how ~= nil and how.k or "struck", now)
    end
    return out
end
Grudge.deed = function(rec, who, kind, now, m)
    local got, off = deed(rec, who, kind, now, m)
    if Group.ON and rec.grp ~= nil and (got or 0) + (off or 0) > 0 and not Group.SMALL[kind] then
        local d = Grudge.DEEDS[kind]
        HN.tryOnce("group.noted", Group.noted, rec, who, (got or 0) + (off or 0), 0, m ~= nil and m.words or d ~= nil and d.words or nil, kind, now)
    end
    return got, off
end
Grudge.scare = function(rec, who, amount, now)
    local out = scare(rec, who, amount, now)
    if Group.ON and rec.grp ~= nil and amount ~= nil and amount > 0 and (out or 0) > 0 then
        HN.tryOnce("group.noted", Group.noted, rec, who, 0, amount, nil, "fear", now)
    end
    return out
end

-- Once a game hour: who has been back among the others has told them; what nobody can tell any
-- more, or is as good as forgotten, goes.
function Group.passOn(gid, now)
    local g = Group.get(gid)
    if g == nil or g.mem == nil then return end
    local l = Group.members(gid)
    local dirty = false
    for side, m in pairs(g.mem) do
        for i = #m.l, 1, -1 do
            local r = m.l[i]
            if not r.told then
                local src = Store.get(r.src)
                if src == nil or src.grp ~= gid then
                    table.remove(m.l, i)
                    dirty = true
                else
                    for j = 1, #l do
                        local o = l[j] ~= r.src and Store.get(l[j]) or nil
                        if o ~= nil and o.x ~= nil and src.x ~= nil and HN.dist2(src.x, src.y, o.x, o.y) <= Group.NEAR * Group.NEAR then
                            r.told, dirty = true, true
                            break
                        end
                    end
                    if not r.told and #l <= 1 then r.told, dirty = true, true end
                    if r.told and Group.toldHook ~= nil then HN.tryOnce("group.toldHook", Group.toldHook, gid, side, r, now) end
                end
            else
                local v, f = Group.left(r, now)
                if math.abs(v) < Group.LEAST and f < Group.LEAST and now - r.at >= Group.MERGE_MIN then
                    table.remove(m.l, i)
                    dirty = true
                end
            end
        end
    end
    for side, m in pairs(g.mem) do
        if #m.l == 0 and m.keep == nil then g.mem[side] = nil end
    end
    if dirty then heard[gid] = nil end
end

---------------------------------------------------------------------------
-- Who is a group
---------------------------------------------------------------------------

local function newId()
    local t = Store.houses("grpN")
    t.n = math.floor((t.n or 0) + 1)
    return "grp" .. tostring(t.n)
end

local function copyReason(r)
    local c = {}
    for k, v in pairs(r) do c[k] = v end
    return c
end

-- What "from" knew goes to "into" as well (those who left take it with them; two groups that
-- became one know what both knew). only: fn(reason) -> true for the ones to take.
local function inherit(into, from, only, now)
    if from.mem == nil then return end
    for side, m in pairs(from.mem) do
        if side ~= into.id then
            for i = 1, #m.l do
                local r, had = m.l[i], false
                for _, o in ipairs(into.mem ~= nil and into.mem[side] ~= nil and into.mem[side].l or {}) do -- (they knew it already, from before)
                    if o.k == r.k and o.by == r.by and o.src == r.src and math.abs(o.at - r.at) < Group.MERGE_MIN then had = true end
                end
                if not had and (only == nil or only(r)) then put(into, side, copyReason(r), now) end
            end
        end
    end
end

-- After a change of who is with whom: what the groups hold for and against others goes to where
-- those others are now. gone: { [gid] = { ids who were of it } } for groups that are no more.
local function resettle(gone, now)
    local all = Group.all()
    for gid, g in pairs(all) do
        local moves = {}
        for side, m in pairs(g.mem or {}) do
            if not Group.isId(side) then
                local to = Group.side(side)
                if to ~= side then
                    for i = 1, #m.l do moves[#moves + 1] = { r = m.l[i], to = to } end
                    m.l, m.keep = {}, nil -- (and whatever else was kept about them alone: they are not alone any more)
                end
            else
                for i = #m.l, 1, -1 do
                    local r = m.l[i]
                    local to = r.by ~= nil and Group.side(r.by) or side
                    if r.by ~= nil and Store.get(r.by) == nil and not Party.isYou(r.by) then to = side end -- (dead: it stays with their own)
                    if to ~= side then
                        moves[#moves + 1] = { r = r, to = to }
                        table.remove(m.l, i)
                    end
                end
                if gone[side] ~= nil or all[side] == nil then -- (that group is no more: what nobody in particular did, each of them answers for)
                    local seen = {}
                    for _, id in ipairs(gone[side] or {}) do
                        local to = Group.side(id)
                        if not seen[to] and (Store.get(id) ~= nil or Party.isYou(id)) then
                            seen[to] = true
                            for i = 1, #m.l do moves[#moves + 1] = { r = copyReason(m.l[i]), to = to } end
                        end
                    end
                    m.l = {}
                end
            end
        end
        for i = 1, #moves do
            if moves[i].to ~= gid then put(g, moves[i].to, moves[i].r, now) end
        end
        for side, m in pairs(g.mem or {}) do
            if #m.l == 0 and m.keep == nil then g.mem[side] = nil end
        end
    end
end

-- (Group.sync is in three parts: with debug on, the game can not read a function with more than 200 locals.)
-- The sets of people who live or travel together, the biggest first: { ids, you, hh }.
local function sets(recs)
    local parent = {}
    local function find(x)
        if parent[x] == nil then parent[x] = x end
        while parent[x] ~= x do
            parent[x] = parent[parent[x]]
            x = parent[x]
        end
        return x
    end
    local function link(a, b)
        local ra, rb = find(a), find(b)
        if ra ~= rb then parent[ra] = rb end
    end
    for id, r in pairs(recs) do
        if r.hh ~= nil then link(id, "H:" .. r.hh) end
        local p = r.party
        if p ~= nil and p.w ~= nil then
            if recs[p.w] ~= nil then link(id, p.w)
            elseif Party.isYou(p.w) then link(id, "Y:" .. p.w) end
        end
    end
    for hid, h in pairs(Store.houses("hh")) do
        if h.you ~= nil then for key in pairs(h.you) do link("H:" .. hid, "Y:" .. key) end end
    end
    local comps, order = {}, {}
    for node in pairs(parent) do
        local root = find(node)
        local c = comps[root]
        if c == nil then
            c = { ids = {}, you = {}, hh = {} }
            comps[root] = c
        end
        local pre = string.sub(node, 1, 2)
        if pre == "H:" then c.hh[#c.hh + 1] = string.sub(node, 3)
        elseif pre == "Y:" then c.you[#c.you + 1] = string.sub(node, 3)
        else c.ids[#c.ids + 1] = node end
    end
    for _, c in pairs(comps) do
        if #c.ids + #c.you >= Group.MIN and #c.ids >= 1 then
            table.sort(c.ids)
            table.sort(c.you)
            table.sort(c.hh)
            order[#order + 1] = c
        end
    end
    table.sort(order, function(a, b)
        local na, nb = #a.ids + #a.you, #b.ids + #b.you
        if na ~= nb then return na > nb end
        return a.ids[1] < b.ids[1]
    end)
    return order
end
-- Which set is which of the groups there were (c.gid). Returns the groups that go on, how many were in each, and the households.
local function same(order, all, was, wasYou)
    -- Which set of people is which group. The house keeps the group (and so its stores), whoever
    -- and however many stay in it. A group whose house is no more, or that never had one, goes on
    -- as whichever set holds most of those who were in it: more than half.
    local claimed, olds = {}, {}
    for _, gid in pairs(was) do olds[gid] = (olds[gid] or 0) + 1 end
    for _, gid in pairs(wasYou) do olds[gid] = (olds[gid] or 0) + 1 end
    local function older(x, y) return all[x].at < all[y].at or (all[x].at == all[y].at and x < y) end
    local byHouse = {}
    for gid, g in pairs(all) do
        if g.hh ~= nil and (byHouse[g.hh] == nil or older(gid, byHouse[g.hh])) then byHouse[g.hh] = gid end
    end
    for _, c in ipairs(order) do
        for _, hid in ipairs(c.hh) do
            local gid = byHouse[hid]
            if gid ~= nil and not claimed[gid] and (c.gid == nil or older(gid, c.gid)) then c.gid = gid end
        end
        if c.gid ~= nil then claimed[c.gid] = true end
    end
    local hhs = Store.houses("hh")
    for _, c in ipairs(order) do
        if c.gid == nil then
            local votes = {}
            local function vote(gid)
                if gid ~= nil and all[gid] ~= nil and not claimed[gid] and (all[gid].hh == nil or hhs[all[gid].hh] == nil) then votes[gid] = (votes[gid] or 0) + 1 end
            end
            for _, id in ipairs(c.ids) do vote(was[id]) end
            for _, key in ipairs(c.you) do vote(wasYou[key]) end
            local best, bn = nil, 0
            for gid, n in pairs(votes) do
                if n * 2 > (olds[gid] or 0) and (n > bn or (n == bn and older(gid, best))) then best, bn = gid, n end
            end
            c.gid = best
            if best ~= nil then claimed[best] = true end
        end
    end
    return claimed, olds, hhs
end
-- Read the groups off who lives and travels with whom. Returns true when something changed.
function Group.sync(now)
    now = now or Group.now()
    local recs, all = Store.records(), Group.all()
    local order = sets(recs)
    -- who was where
    local was, wasYou = {}, {}
    for id, r in pairs(recs) do if r.grp ~= nil and all[r.grp] ~= nil then was[id] = r.grp end end
    for gid, g in pairs(all) do if g.you ~= nil then for key in pairs(g.you) do wasYou[key] = gid end end end
    local claimed, olds, hhs = same(order, all, was, wasYou)
    local any = false
    local born, gone, moved = {}, {}, {}
    for _, c in ipairs(order) do
        if c.gid == nil then
            c.gid = newId()
            all[c.gid] = { id = c.gid, at = now }
            born[c.gid] = c
            any = true
        end
        local g = all[c.gid]
        local hh = c.hh[1]
        if g.hh ~= nil then for _, hid in ipairs(c.hh) do if hid == g.hh then hh = g.hh end end end
        local nb = hh ~= nil and hhs[hh] ~= nil and hhs[hh].b or nil
        if g.hh ~= hh or (nb ~= nil and g.b ~= nil and g.b ~= nb) then -- (another household, or another building)
            local before = g.hh
            g.hh, any = hh, true
            if born[c.gid] == nil then moved[#moved + 1] = { c.gid, before } end
        end
        g.b = nb or (hh ~= nil and g.b or nil) -- (the building, kept: the household's own record may be gone when it is asked for)
        local you = nil
        for _, key in ipairs(c.you) do
            you = you or {}
            you[key] = true
            if wasYou[key] ~= c.gid then any = true end
        end
        for key in pairs(g.you or {}) do if you == nil or not you[key] then any = true end end
        g.you = you
        for _, id in ipairs(c.ids) do
            if recs[id].grp ~= c.gid then
                recs[id].grp = c.gid
                any = true
            end
        end
    end
    local inGroup = {}
    for _, c in ipairs(order) do for _, id in ipairs(c.ids) do inGroup[id] = true end end
    for id, r in pairs(recs) do
        if r.grp ~= nil and not inGroup[id] then
            r.grp = nil
            any = true
        end
    end
    for gid in pairs(all) do
        if not claimed[gid] and born[gid] == nil then
            gone[gid] = {}
            any = true
        end
    end
    if not any then return false end
    Group.touch()
    says, heard = {}, {}
    for id, gid in pairs(was) do if gone[gid] ~= nil then gone[gid][#gone[gid] + 1] = id end end
    for key, gid in pairs(wasYou) do if gone[gid] ~= nil then gone[gid][#gone[gid] + 1] = key end end
    for _, l in pairs(gone) do table.sort(l) end
    -- what the ones who came knew comes with them
    for _, c in ipairs(order) do
        local g, from = all[c.gid], {}
        for _, id in ipairs(c.ids) do
            local old = was[id]
            if old ~= nil and old ~= c.gid then
                if from[old] == nil then from[old] = {} end
                from[old][id] = true
            end
        end
        for old, ids in pairs(from) do
            local o = all[old]
            local withHouse = o.hh == nil -- (did their house, and so their stores, come too? Or all of them together?)
            for _, hid in ipairs(c.hh) do if hid == o.hh then withHouse = true end end
            local n = 0
            for _ in pairs(ids) do n = n + 1 end
            if n >= (olds[old] or 0) then withHouse = true end
            if gone[old] ~= nil and withHouse then
                inherit(g, o, nil, now)
                changed("merged", c.gid, old, gone[old])
            else
                inherit(g, o, function(r) return r.told or ids[r.src] == true end, now)
                changed(born[c.gid] ~= nil and "split" or "joined", c.gid, old, c.ids)
            end
        end
        if born[c.gid] ~= nil then
            HN.log(Group.name(c.gid) .. " stand together now (" .. (#c.ids + #c.you) .. ")")
            changed("born", c.gid, nil, c.ids)
        end
    end
    for id, gid in pairs(was) do
        if recs[id] ~= nil and recs[id].grp ~= gid and gone[gid] == nil then changed("left", gid, recs[id].grp, { id }) end
    end
    for i = 1, #moved do changed("moved", moved[i][1], moved[i][2], nil) end
    resettle(gone, now)
    for gid, ids in pairs(gone) do
        changed("gone", gid, nil, ids)
        all[gid] = nil
        says[gid], heard[gid], greys[gid] = nil, nil, nil
    end
    Group.touch()
    return true
end

---------------------------------------------------------------------------
-- Who has the say
---------------------------------------------------------------------------

-- How much each of them is listened to: { v = { [id or key] = say }, top = who has the most }.
function Group.says(gid, now)
    local s = says[gid]
    if s ~= nil then return s end
    s = { v = {} }
    says[gid] = s
    local ids, S = Group.members(gid), Group.SAY
    local function one(who, rec)
        local t, f, n = 0, 0, 0
        for i = 1, #ids do
            local o = ids[i] ~= who and Store.get(ids[i]) or nil
            if o ~= nil then
                t, f, n = t + math.max(0, Bond.trust(o, who, now)), f + Bond.fear(o, who, now), n + 1
            end
        end
        local v = S.base
        if n > 0 then v = v + t / n * S.trust + f / n * S.fear end
        if rec ~= nil then v = v + (Traits.personality(rec, "ambition") - 50) * S.ambition + (Traits.personality(rec, "nerve") - 50) * S.nerve end
        if v < 1 then v = 1 end
        s.v[who] = v
        if isPerson(who) and (s.top == nil or v > s.v[s.top]) then s.top = who end
    end
    for i = 1, #ids do one(ids[i], Store.get(ids[i])) end
    for _, key in ipairs(Group.keys(gid)) do one(key, nil) end
    return s
end
-- Who speaks for them: you, in a group of yours; else whoever has the most say.
function Group.voice(gid, now)
    if Group.leadHook ~= nil then
        local who = Group.leadHook(gid, now or Group.now())
        if who ~= nil then return who end
    end
    local keys = Group.keys(gid)
    if #keys > 0 then return keys[1] end
    return Group.says(gid, now).top
end

---------------------------------------------------------------------------
-- What they make of another side
---------------------------------------------------------------------------

-- What one of ours makes of a side: what they think of those of it they know, or, knowing none,
-- what they heard. Returns regard, fear, and whether they know anybody of it.
function Group.view(rec, side, now)
    now = now or Group.now()
    local sum, n, fear = 0, 0, 0
    for _, who in ipairs(Group.people(side)) do
        if Meet.met(rec, who) ~= nil or (rec.gr ~= nil and rec.gr[who] ~= nil) then
            sum, n = sum + Bond.trust(rec, who, now), n + 1
            fear = math.max(fear, Bond.fear(rec, who, now))
        end
    end
    local like
    if n == 0 then like = Bond.rest(rec) + Group.heard(rec, side, now) else like = sum / n end
    if rec.grp ~= nil and Group.all()[rec.grp] ~= nil then
        local _, f = Group.memory(rec.grp, side, now)
        fear = math.max(fear, f * Group.HEARD)
    end
    return like, fear, n > 0
end

-- Does anybody of gid know a face of that side?
function Group.knows(gid, side)
    local theirs = Group.people(side)
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        for i = 1, r ~= nil and #theirs or 0 do
            if Meet.met(r, theirs[i]) ~= nil then return true end
        end
    end
    return false
end
-- Do they know where that side lives? The house, or nil: one of ours has seen one of them at
-- home there (HN_Meet keeps the house with the face).
function Group.knowsHome(gid, side)
    local home = Group.isId(side) and Group.home(side) or nil
    if home == nil and isPerson(side) then
        local r = Store.get(side)
        home = r ~= nil and r.home or nil
    end
    if home == nil then return nil end
    local theirs = Group.people(side)
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        for i = 1, r ~= nil and #theirs or 0 do
            local m = Meet.met(r, theirs[i])
            if m ~= nil and m.h == home.b then return home end
        end
    end
    return nil
end

-- One line that is blurred per group, per side and per week.
local function over(gid, key, side, x, now)
    local st = greys[gid]
    if st == nil then
        st = {}
        greys[gid] = st
    end
    return Grey.over({ id = gid }, st, "group." .. key .. "|" .. tostring(side), x, Group.GREY, now / Group.GREY_MIN * Grey.PERIOD_MS)
end
Group.over = over

-- The word for it. One of: "friends", "good", "nothing", "wary", "afraid", "odds", "enemies".
function Group.word(gid, side, like, fear, now)
    local L = Group.LINES
    now = now or Group.now()
    if fear > like and over(gid, "afraid", side, fear - L.afraid, now) then return "afraid" end
    if over(gid, "friends", side, like - L.friends, now) then return "friends" end
    if over(gid, "good", side, like - L.good, now) then return "good" end
    if not over(gid, "enemies", side, like - L.enemies, now) then return "enemies" end
    if not over(gid, "odds", side, like - L.odds, now) then return "odds" end
    if not over(gid, "wary", side, like - L.wary, now) then return "wary" end
    return "nothing"
end
Group.WORDS = { friends = "are friends of", good = "are on good terms with", nothing = "have nothing either way with", wary = "are wary of",
    afraid = "are afraid of", odds = "are at odds with", enemies = "are enemies of" }

-- What gid makes of a side, all of them together by their say: { like, fear, need, word, known }.
-- In a group of yours this is what your people think: what is done about it is yours to say.
function Group.standing(gid, side, now)
    now = now or Group.now()
    local s = Group.says(gid, now)
    local like, fear, w = 0, 0, 0
    for _, id in ipairs(Group.members(gid)) do
        local r = Store.get(id)
        if r ~= nil then
            local l, f = Group.view(r, side, now)
            local say = s.v[id] or 1
            like, fear, w = like + l * say, fear + f * say, w + say
        end
    end
    if w > 0 then like, fear = like / w, fear / w end
    local need = Group.needHook ~= nil and HN.tryOnce("group.needHook", Group.needHook, gid, side, now) or 0
    return { like = like, fear = fear, need = need, word = Group.word(gid, side, like, fear, now), known = Group.knows(gid, side) }
end

---------------------------------------------------------------------------
-- How strong they look, and what they are called
---------------------------------------------------------------------------

-- One person, as they would stand in a fight far away: weapon, health, nerve.
function Group.might(rec)
    local wd = 0
    Carry.best(rec, function(x)
        if x.wd ~= nil and x.wd > wd then wd = x.wd end
        if x.g then wd = math.max(wd, 3) end
        return nil
    end)
    return math.max(5, wd * 12 + Health.overall(rec) * 0.4 + (Traits.personality(rec, "nerve") - 50) * 0.3)
end
-- A side's strength. by: only those of it whose faces this group knows (what they have seen).
function Group.strength(side, by)
    local v, n = 0, 0
    for _, who in ipairs(Group.people(side)) do
        local seen = by == nil
        if not seen then
            for _, id in ipairs(Group.members(by)) do
                local r = Store.get(id)
                if r ~= nil and Meet.met(r, who) ~= nil then seen = true break end
            end
        end
        if seen then
            local r = Store.get(who)
            if r ~= nil then v, n = v + Group.might(r), n + 1 elseif not isPerson(who) then v, n = v + Group.YOU, n + 1 end
        end
    end
    return v, n
end

-- What people call them: by whoever speaks for them. (Only somebody who knows them can tell you.)
function Group.name(gid)
    if Group.isYours(gid) then return "your people" end
    local l = Group.members(gid)
    if #l == 0 then return "nobody" end
    if #l == 2 then return Store.fullName(Store.get(l[1])) .. " and " .. Store.fullName(Store.get(l[2])) end
    local v = Group.voice(gid) or l[1]
    local r = Store.get(v)
    return (r ~= nil and Store.fullName(r) or "somebody") .. "'s people"
end
-- A side's name: a group's, somebody's, or "you".
function Group.sideName(side)
    if Group.isId(side) then return Group.name(side) end
    local r = Store.get(side)
    if r ~= nil then return Store.fullName(r) end
    return isPerson(side) and "somebody gone" or "you"
end

-- For "Show them": whom they stand with, who speaks, and what they make of you and yours.
function Group.describe(rec, me)
    local gid = Group.of(rec)
    if gid == nil then return nil end
    local out = {}
    local v = Group.voice(gid)
    out[1] = "One of " .. Group.name(gid) .. " (" .. Group.size(gid) .. "); " .. (v == rec.id and "speaks for them" or v == me and "you speak for them" or (Group.sideName(v) .. " speaks for them"))
    local side = Group.side(me)
    if side ~= gid then
        local s = Group.standing(gid, side)
        local line = "They " .. Group.WORDS[s.word] .. " " .. (Group.isId(side) and "your people" or "you")
        local why = Group.reasons(gid, side)[1]
        if why ~= nil and why.r.what ~= nil then line = line .. " (" .. tostring(why.r.what) .. ")" end
        out[2] = line
    end
    return out
end

---------------------------------------------------------------------------
-- The hour
---------------------------------------------------------------------------

-- Once a game hour for the world.
-- later: the groups whose hour of the day to think has come do it one after the other, a millisecond at a time
-- (Group.thinkStep, v0.3.47: with 700 groups all of it at once held the game up for a tenth of a second).
local waiting, waitAt = {}, 1
function Group.thinkStep()
    if waiting[waitAt] == nil then return end
    local t0, all = getTimestampMs(), Group.all()
    repeat
        local w = waiting[waitAt]
        waiting[waitAt] = nil
        waitAt = waitAt + 1
        local g = all[w[1]]
        if g ~= nil then for j = 1, #thinkFns do HN.tryOnce("group.think" .. j, thinkFns[j], w[1], g, w[2]) end end
    until waiting[waitAt] == nil or getTimestampMs() - t0 >= 1
    if waiting[waitAt] == nil then waiting, waitAt = {}, 1 end
end
function Group.hour(now, later)
    now = now or Group.now()
    Group.sync(now)
    says = {}
    local all = Group.all()
    local ids = {}
    for gid in pairs(all) do ids[#ids + 1] = gid end
    table.sort(ids)
    for i = 1, #ids do Group.passOn(ids[i], now) end
    for i = 1, #hourFns do HN.tryOnce("group.hour" .. i, hourFns[i], now) end
    local day, hour, n = math.floor(now / 1440), HN.hourOfDay(), 0
    while waiting[waitAt + n] ~= nil do n = n + 1 end
    for i = 1, #ids do
        local g = all[ids[i]]
        if g ~= nil and g.thought ~= day then
            local at = Group.THINK[1] + math.floor(Dice.roll01(ids[i] .. "|think") * (Group.THINK[2] - Group.THINK[1] + 1))
            if hour >= at then
                g.thought = day
                if later then waiting[waitAt + n] = { ids[i], now } n = n + 1
                else for j = 1, #thinkFns do HN.tryOnce("group.think" .. j, thinkFns[j], ids[i], g, now) end end
            end
        end
    end
end

-- Rides on the paper hour: the first survivor of each game hour does the world.
function Group.tick()
    local now = Group.now()
    local h = math.floor(now / 60)
    if h == lastHour then return end
    lastHour = h
    Group.hour(now, true)
end
HN.Sched:add({ name = "group.think", every = 250, clock = "game", perNpc = false, minRealMs = 20, fn = function() Group.thinkStep() end, why = "groups whose hour to think it is, a millisecond at a time; nothing while none waits" })
local onHour = Paper.onHour
Paper.onHour = function(id)
    if Group.ON then Paper.lap() HN.tryOnce("group.tick", Group.tick) Paper.lap("the groups") end
    return onHour(id)
end

-- Somebody is gone from the world: the lists are made afresh (the next hour sorts out the rest).
local remove = Store.remove
Store.remove = function(id)
    remove(id)
    Group.touch()
    says = {}
end

function Group.reset()
    lists, youOf, says, heard, greys, lastHour = nil, nil, {}, {}, {}, nil
end
-- A world is loaded: nothing of the last one's is kept. Once per load.
if Events ~= nil and Events.OnInitGlobalModData ~= nil then Events.OnInitGlobalModData.Add(function() Group.reset() end) end

return Group
