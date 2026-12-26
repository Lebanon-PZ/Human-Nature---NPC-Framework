-- HN_ZoneTest.lua (v0.3.32): the one-press test of what is marked in a base (test window, Base page;
-- HN_Zone, HN_Base, HN_BaseMode). Debug tool: a player never runs this. In a town, near a house, by day.
--
-- Zones test. The nearest house is your base, with a yard; three people live there with you. Five crates are
-- put up in it: a drop box with a bat, a hammer, planks, bandages and an axe in it, and stores for weapons,
-- tools, materials and medicine.
--   1. sorted     within 100 seconds everything of the drop box lies in the store it belongs in
--   2. the dead   a body (laid there if there is none) is dragged to the dump within 100 seconds
--   3. wood       when there is a tree near: somebody takes the axe, fells it, and a log lies in the store
--   4. the alarm  a zombie in the yard, in sight of one of them: it is told
--  * PASS: all of it. FAIL: which. NOT RUN: no house or no room. Without a tree: said, and no failure.
-- Everything is as it was afterwards.
--
-- Work test (v0.3.43). The same house, crates and people, and their work by numbers.
--   1. never      one of them never puts things away, one does it first of all: only that one goes to the drop box
--   2. swapped    the numbers the other way round: now it is the other one
--   3. seen       the Work tab, the stores as a list by type, and the whole pieces by kind (pictures work1 to work4)
--
-- Call rate: on command only; twice a second for six minutes at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_BaseTest"

local HN = HumanNature
local RT, Base, BU, Body, Store, Party, House, Build, Work, Zone = HN.RT, HN.Base, HN.BaseMode, HN.Body, HN.Store, HN.Party, HN.House, HN.Build, HN.Work, HN.Zone

local ZT = {}
HN.ZoneTest = ZT
ZT.STORES = { "drop", "arms", "tools", "mats", "meds" }
ZT.PUT = { "Base.BaseballBat", "Base.Hammer", "Base.Plank", "Base.Plank", "Base.Bandage", "Base.Bandage", "Base.WoodAxe" }

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    if HN.Pyre ~= nil then HN.Pyre.FRESH = c.fresh end
    RT.talkTesting = nil
    HN.tryOnce("zonetest.back", function()
        BU.close()
        if c.z ~= nil then c.z:removeFromWorld() c.z:removeFromSquare() end
        Base.giveUp(c.id)
        RT.dropPeople(c.made)
        for _, q in ipairs(c.crates) do
            local o = Build.stands("Wood_Crate_Lvl1", "s", q.x, q.y, 0) or Build.stands("Wood_Crate_Lvl1", "e", q.x, q.y, 0)
            if o ~= nil then o:getSquare():transmitRemoveItemFromSquare(o) end
        end
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, Zone.DAY = false, c.walkUp, c.chatOn, c.stanceOn, c.day
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    RT.say(c.player, text)
end
local function failed() for k in pairs(HN.disabled) do for _, n in ipairs({ "base", "zone", "work", "goals" }) do if string.find(k, n, 1, true) ~= nil then return k end end end return nil end
local function free(x, y, room)
    local sq = getCell():getGridSquare(x, y, 0)
    return sq ~= nil and Body.isStandable(sq) and sq:getTree() == nil and (not room or sq:getRoom() == nil) and #(Base.parts(Base.get(RT.talkTesting.id), "store") or {}) >= 0 and sq
end
-- How many of a type lie in the crate marked for s.
local function inStore(c, s, t)
    local n = 0
    for _, p in ipairs(Base.parts(Base.get(c.id), "store", s)) do
        local box = Zone.open(p)
        local items = box ~= nil and box:getItems() or nil
        for i = 0, items ~= nil and items:size() - 1 or -1 do if items:get(i):getFullType() == t then n = n + 1 end end
    end
    return n
end
local function doing(c)
    local o = {}
    for i, id in ipairs(c.made) do
        local r, st, b = Store.get(id), RT.walkState(id), RT.bodies[id]
        local s = ""
        for _, k in ipairs({ "gear", "sort", "clear", "chop" }) do s = s .. " " .. k .. " " .. HN.round(HN.tryOnce("zonetest.score", HN.Goals.byName[k].score, r, st, HN.Places.now(), b:getX(), b:getY()) or -1) end
        o[i] = tostring((st.goal or {}).name) .. " (" .. s .. "; lives there: " .. tostring(HN.Watch.base(r)) .. "; health " .. HN.round(HN.Health.overall(r)) .. ", thinks in " .. HN.round(((st.gThinkAt or 0) - HN.now()) / 1000) .. " s, busy " .. tostring(HN.Goals.busy(st)) .. ", last " .. tostring(st.gLast ~= nil and st.gLast.text) .. ")"
    end
    return table.concat(o, "; ")
end

local PHASE = {}
function PHASE.sorted(c)
    if inStore(c, "drop", "Base.BaseballBat") == 0 and inStore(c, "tools", "Base.Hammer") > 0 and inStore(c, "mats", "Base.Plank") == 2 and inStore(c, "drop", "Base.Bandage") == 0 then return "sorted" end
end
function PHASE.dead(c)
    if c.phaseAt == nil then
        c.phaseAt = HN.now()
        local base = Base.get(c.id)
        local a = base.areas[1]
        for _, q in ipairs({ { a[3], a[4] }, { a[1], a[4] }, { a[3], a[2] }, { a[1], a[2] } }) do if c.dump == nil and free(q[1], q[2], true) and Base.set(c.id, "dump", q[1], q[2], 0) == true then c.dump = q end end
        if c.dump == nil then return "no corner for the dead" end
        Work.supply[c.id] = nil
        c.n0 = Zone.cleared or 0
    end
    local s = Work.supply[c.id]
    if not c.laid and s ~= nil and s.done then
        c.laid, c.many = true, 0
        for _, q in ipairs(s.dead) do if not Zone.dumpNear(Base.get(c.id), q.x, q.y, q.z) then c.many = c.many + 1 end end
        if c.many == 0 then
            local sq = Body.findFreeSquare(math.floor(c.player:getX()), math.floor(c.player:getY()), 0, 3, 8)
            local z = sq ~= nil and createZombie(sq:getX() + 0.5, sq:getY() + 0.5, 0, nil, 0, IsoDirections.S) or nil
            if z ~= nil then z:Kill(nil) Work.supply[c.id] = nil end
        end
    end
    for id, d in pairs(Zone.drag) do
        c.pull = (c.pull or 0) + 1
        local b = RT.bodies[id]
        if b ~= nil and d.dead:getSquare() ~= nil then c.apart = math.max(c.apart or 0, math.sqrt(HN.dist2(b:getX(), b:getY(), d.dead:getX(), d.dead:getY()))) end
        c.late = math.max(c.late or 0, d.late or 0)
        if b ~= nil and d.dead:getSquare() ~= nil and c.apart > 3.5 and not c.odd then
            c.odd = true
            HN.log("zones test: far apart: " .. b:getX() .. "," .. b:getY() .. " and " .. d.dead:getX() .. "," .. d.dead:getY() .. "; last pulled " .. (HN.now() - d.at) .. " ms ago, longest " .. tostring(d.late) .. "; speed " .. tostring(getGameTime():getTrueMultiplier()))
        end
        if c.pull == 5 then shot("zone2") end
    end
    if (Zone.cleared or 0) > c.n0 then return "a body dragged to the dump, " .. HN.round((c.apart or 0) * 10) / 10 .. " tiles behind at most, " .. math.floor(c.late or 0) .. " ms between two pulls" end
end
function PHASE.wood(c)
    if c.phaseAt == nil then
        c.phaseAt = HN.now()
        local x0, y0, best, bestD = math.floor(c.player:getX()), math.floor(c.player:getY()), nil, nil
        for x = x0 - 45, x0 + 45 do for y = y0 - 45, y0 + 45 do
            local sq = getCell():getGridSquare(x, y, 0)
            local d = sq ~= nil and sq:getTree() ~= nil and HN.dist2(x, y, x0, y0) or nil
            if d ~= nil and (bestD == nil or d < bestD) then best, bestD = { x, y }, d end
        end end
        if best == nil then return "no tree near" end
        local why = Base.setRoom(c.id, "wood", { { best[1] - 3, best[2] - 3, best[1] + 3, best[2] + 3 } }, 0)
        if why ~= nil then return "no woods: " .. why end
        c.f0, c.tree = Zone.felled or 0, best
        Zone.setJob(Store.get(c.made[1]), "chop")
        Work.supply[c.id] = nil
        HN.log("zones test: a tree at " .. best[1] .. "," .. best[2])
    end
    local b = RT.bodies[c.made[1]]
    local st = RT.walkState(c.made[1])
    if st.goal ~= nil and st.goal.chopping then
        c.cut = (c.cut or 0) + 1
        if c.cut == 3 then c.player:teleportTo(b:getX() + 2, b:getY() + 2, 0) elseif c.cut == 7 then shot("zone3") c.player:teleportTo(c.hx, c.hy, 0) end
    end
    if (Zone.felled or 0) > c.f0 and inStore(c, "mats", "Base.Log") > 0 then return "a tree felled, its log in the store" end
end
function PHASE.alarm(c)
    if c.phaseAt == nil then
        c.phaseAt = HN.now()
        for _, id in ipairs(c.made) do if RT.walkState(id).asleep then HN.Needs.wake(Store.get(id), HN.Needs.now()) end end
        Zone.alarms = {}
        local b = RT.bodies[c.made[2]]
        local sq = nil
        for r = 6, 3, -1 do for _, d in ipairs({ { r, 0 }, { -r, 0 }, { 0, r }, { 0, -r } }) do
            local o = getCell():getGridSquare(math.floor(b:getX()) + d[1], math.floor(b:getY()) + d[2], 0)
            if sq == nil and o ~= nil and Body.isStandable(o) and Base.kindAt(c.id, o:getX(), o:getY()) ~= nil and HN.Sense ~= nil and b:getCurrentSquare() ~= nil and o:getRoom() == b:getCurrentSquare():getRoom() then sq = o end
        end end
        if sq == nil then return "no spot for a zombie" end
        b:faceLocationF(sq:getX() + 0.5, sq:getY() + 0.5)
        c.z = createZombie(sq:getX() + 0.5, sq:getY() + 0.5, 0, nil, 0, IsoDirections.S)
    end
    local a = Zone.alarms[c.id]
    if a ~= nil then
        if not c.rang then c.rang = HN.now() BU.tab = "zones" BU.open() return nil end
        if HN.now() - c.rang < 1200 then return nil end
        shot("zone4")
        return "the alarm: " .. a.k
    end
end
-- Who goes to the drop box, by the numbers: a does it first of all, b never.
local function ranked(c, a, b)
    local rec1, rec2 = Store.get(c.made[a]), Store.get(c.made[b])
    if c.phaseAt == nil then
        c.phaseAt = HN.now()
        if BU.on then BU.close() end
        local box = Zone.open(Base.parts(Base.get(c.id), "store", "drop")[1])
        for _, t in ipairs(ZT.PUT) do local it = instanceItem(t) if it ~= nil then box:AddItem(it) end end
        for i = 1, 3 do local st = RT.walkState(c.made[i]) if st.goal ~= nil and st.goal.name == "sort" then c.old = c.old or {} c.old[c.made[i]] = true end end
        for _, k in ipairs(Zone.JOBS) do Zone.setRank(rec2, k, 3) end
        Zone.setRank(rec1, "sort", 1) Zone.setRank(rec2, "sort", 0)
        c.did = nil
    end
    for i = 1, 3 do
        local st = RT.walkState(c.made[i])
        local on = st.goal ~= nil and st.goal.name == "sort"
        if not on and c.old ~= nil then c.old[c.made[i]] = nil end -- (what was begun before the numbers changed is brought to its end)
        if on and i ~= a and (c.old == nil or not c.old[c.made[i]]) then c.wrong = Store.fullName(Store.get(c.made[i])) .. (i == b and ", who never does it," or "") .. " goes to the drop box" end
        if on and i == a and rec1.haul ~= nil then c.did = true end
    end
    if c.did and HN.now() - c.phaseAt > 12000 then return Store.fullName(rec1) .. " alone goes to the drop box" end
end
function PHASE.never(c) return ranked(c, 2, 1) end
function PHASE.swapped(c) return ranked(c, 1, 2) end
function PHASE.seen(c)
    local at = c.phaseAt ~= nil and HN.now() - c.phaseAt or 0
    if c.phaseAt == nil then
        c.phaseAt, c.view = HN.now(), 0
        local l = { { "build", 1, "chop", 4, "watch", 2 }, { "watch", 1, "out", 0, "farm", 2 }, { "out", 1, "clear", 2, "build", 4 } }
        for i = 1, 3 do for k = 1, 5, 2 do Zone.setRank(Store.get(c.made[i]), l[i][k], l[i][k + 1]) end end
        BU.tab = "work" BU.open()
    elseif c.view == 0 and at > 1500 then shot("work1") c.view = 1
    elseif c.view == 1 and at > 3000 then
        BU.go("stores")
        if BU.by.k ~= "type" then BU.sortBy("type") end
        BU.fill()
        if BU.list == nil or #BU.tiles == 0 then c.wrong = "the stores have no list" end
        c.view = 2
    elseif c.view == 2 and at > 4500 then shot("work2") c.view = 3
    elseif c.view == 3 and at > 6000 then
        BU.sortBy("n")
        BU.kind = "whole" BU.piece = "all" BU.go("build")
        local n = 0
        for _, q in ipairs(BU.tiles) do if q.head ~= nil then n = n + 1 end end
        if n < 5 then c.wrong = "only " .. n .. " kinds of whole pieces" end
        c.kinds, c.view = n, 4
    elseif c.view == 4 and at > 7500 then shot("work3") BU.piece = "food" BU.fill() c.view = 5
    elseif c.view == 5 and at > 9000 then
        shot("work4")
        BU.kind = "wall"
        return c.kinds .. " kinds of whole pieces"
    end
end
ZT.WORK = { { "never", 60 }, { "swapped", 70 }, { "seen", 20 } }
ZT.ORDER = { { "sorted", 100 }, { "dead", 100 }, { "wood", 160 }, { "alarm", 30 } }

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "zones" then return end
    local q = c.list[c.n]
    local k = failed()
    if k ~= nil then shot("zone_fail") return done(c, c.title .. " TEST FAIL: something failed: " .. k) end
    if q == nil then return done(c, c.title .. " TEST PASS (" .. table.concat(c.words, "; ") .. ")") end
    if c.wrong ~= nil then shot("zone_fail") return done(c, c.title .. " TEST FAIL: " .. c.wrong .. " (before it: " .. table.concat(c.words, "; ") .. ")") end
    c.t0 = c.t0 or HN.now()
    local text = PHASE[q[1]](c)
    if text ~= nil then
        c.words[#c.words + 1] = text .. " (" .. HN.round((HN.now() - c.t0) / 1000) .. " s)"
        HN.log("zones test: " .. c.words[#c.words])
        c.n, c.t0, c.phaseAt = c.n + 1, nil, nil
    elseif HN.now() - c.t0 > q[2] * 1000 then
        shot("zone_fail")
        return done(c, c.title .. " TEST FAIL: " .. q[1] .. " (they do: " .. doing(c) .. "; the drop box: " .. inStore(c, "drop", "Base.Plank") .. " planks; dead: " .. tostring(Work.supply[c.id] ~= nil and Work.supply[c.id].dead ~= nil and #Work.supply[c.id].dead) .. "; before it: " .. table.concat(c.words, "; ") .. ")")
    end
    RT.after(0.5, step)
end

function ZT.go(player, what)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Zones test: a test is already running") end
    local best = HN.BaseTest.house(player)
    if best == nil then return RT.say(player, "Zones test NOT RUN: no house near you that could be one") end
    local c = { kind0 = "zones", title = what == "work" and "WORK" or "ZONES", list = what == "work" and ZT.WORK or ZT.ORDER, player = player, n = 1, made = {}, crates = {}, words = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, day = Zone.DAY, fresh = HN.Pyre ~= nil and HN.Pyre.FRESH or nil, x0 = player:getX(), y0 = player:getY(), z0 = player:getZ(), hx = best.x + 0.5, hy = best.y + 0.5 }
    RT.talkTesting = c
    if HN.Pyre ~= nil then HN.Pyre.FRESH = 0 end
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, Zone.DAY = false, true, false, false, false, { 0, 24 }
    player:teleportTo(c.hx, c.hy, 0)
    RT.say(player, what == "work" and "Work test: hands off for up to three minutes" or "Zones test: hands off for up to six minutes")
    RT.after(2, function()
        local id, why = Base.here(player)
        c.id = id
        if id == nil then return done(c, c.title .. " TEST NOT RUN: this house can't be it (" .. tostring(why) .. ")") end
        local base = Base.get(id)
        local a = base.areas[1]
        Base.add(id, Base.rect(math.max(a[1] - 5, a[3] - 58), math.max(a[2] - 5, a[4] - 58), math.min(a[3] + 5, a[1] + 58), math.min(a[4] + 5, a[2] + 58)), "yard")
        -- the crates: in the open, apart from each other
        local spots = {}
        for x = a[1], a[3] do for y = a[2], a[4] do spots[#spots + 1] = { x, y, HN.dist2(x, y, best.x, best.y) } end end
        table.sort(spots, function(p, q) if p[3] ~= q[3] then return p[3] < q[3] end return p[1] * 1000 + p[2] < q[1] * 1000 + q[2] end)
        for _, s in ipairs(spots) do
            local x, y, near = s[1], s[2], false
            for _, q in ipairs(c.crates) do if math.abs(q.x - x) < 4 and math.abs(q.y - y) < 4 then near = true end end
            if #c.crates < #ZT.STORES and not near then for dx = -1, 1 do for dy = -1, 1 do if not free(x + dx, y + dy, true) then near = true end end end end -- (room to walk round it)
            if #c.crates < #ZT.STORES and not near and HN.tryOnce("zonetest.crate", Build.put, "Wood_Crate_Lvl1", "s", x, y, 0, 3, player) ~= nil then
                c.crates[#c.crates + 1] = { x = x, y = y }
            end
        end
        if #c.crates < #ZT.STORES then return done(c, c.title .. " TEST NOT RUN: no room for the crates (" .. #c.crates .. ")") end
        for i, s in ipairs(ZT.STORES) do
            local set, no = Base.set(id, "store", c.crates[i].x, c.crates[i].y, 0, s)
            if set ~= true then return done(c, c.title .. " TEST FAIL: the crate can't be the store for " .. s .. " (" .. tostring(no) .. ")") end
        end
        local box = Zone.open(Base.parts(base, "store", "drop")[1])
        if what ~= "work" then for _, t in ipairs(ZT.PUT) do local it = instanceItem(t) if it ~= nil then box:AddItem(it) end end end
        BU.tab = "zones"
        BU.open()
        RT.after(1.5, function()
            shot("zone1")
            BU.close()
            for i = 1, 3 do
                local sq = Body.findFreeSquare(best.x, best.y, 0, 1, 5)
                local rec, body = nil, nil
                if sq ~= nil then rec, body = RT.newPerson(sq) end
                if body == nil then return done(c, c.title .. " TEST NOT RUN: no room for three people") end
                c.made[i] = rec.id
                rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.tr, rec.job, rec.hours, rec.ranks = nil, nil, nil, nil, nil, {}, nil, nil, nil
                rec.inv = nil
                HN.Carry.touch(rec)
                for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
                RT.standBy(rec.id)
                for _ = 1, 4 do HN.Grudge.deed(rec, HN.Grudge.key(player), "saved") end
                House.withYou(rec, player, House.here(rec, player), "love")
            end
            step()
        end)
    end)
end

return ZT
