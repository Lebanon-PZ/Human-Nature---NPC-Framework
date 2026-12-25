-- HN_DealTest.lua (v0.3.40): the one-press test of trading with another group out of your base (test window,
-- Routes page; HN_Deal, HN_BaseTrade). Debug tool: a player never runs this. In a town, near a house.
--
-- Trade test. The nearest house is your base; two people live there with you. A crate is the trade stall, with
-- cans in it, another the drop box. A made-up group of two lives 250 tiles off (on paper) and has bandages.
--   1. the tab Trade shows them (pictures), and can send somebody
--   2. sent: both take cans out of the stall, walk off, and are gone from here within four minutes
--   3. the road there and back is cut short by the test (the hours are; the swap is the real one)
--   4. home again: what they got for it lies in the drop box within four minutes: they walk in from the edge of what is loaded
--  * PASS: all of it, nothing lost and nothing made. FAIL: which. NOT RUN: no house or no room.
-- Everything is as it was afterwards.
--
-- Call rate: on command only; twice a second for ten minutes at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_BaseTest"
require "HumanNature/HN_BaseTrade"

local HN = HumanNature
local RT, Base, BU, Body, Store, Party, House, Build, Work, Zone, Deal, Group, Commons, Envoy, Barter, Carry = HN.RT, HN.Base, HN.BaseMode, HN.Body, HN.Store, HN.Party, HN.House, HN.Build, HN.Work, HN.Zone, HN.Deal, HN.Group, HN.Commons, HN.Envoy, HN.Barter, HN.Carry

local DT = {}
HN.DealTest = DT
DT.FAR = 250
DT.CANS = 12

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("dealtest.back", function()
        BU.close()
        Deal.callBack(c.id)
        for id, t in pairs(Envoy.trips()) do if t.d ~= nil and t.d.you == c.id then Envoy.trips()[id] = nil end end
        Base.giveUp(c.id)
        RT.dropPeople(c.made)
        for _, r in ipairs(c.others) do Store.remove(r.id) end
        if c.house ~= nil then Store.houses("hh")[c.house] = nil House.touch() end
        for _, q in ipairs(c.crates) do
            local o = Build.stands("Wood_Crate_Lvl1", "s", q.x, q.y, 0) or Build.stands("Wood_Crate_Lvl1", "e", q.x, q.y, 0)
            if o ~= nil then o:getSquare():transmitRemoveItemFromSquare(o) end
        end
        Group.sync(Group.now())
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    RT.say(c.player, text)
end
local function failed() for k in pairs(HN.disabled) do for _, n in ipairs({ "base", "zone", "deal", "group", "envoy", "barter", "commons", "goals" }) do if string.find(k, n, 1, true) ~= nil then return k end end end return nil end
local function inBox(c, s, t)
    local n = 0
    for _, p in ipairs(Base.parts(Base.get(c.id), "store", s)) do
        local box = Zone.open(p)
        local items = box ~= nil and box:getItems() or nil
        for i = 0, items ~= nil and items:size() - 1 or -1 do if items:get(i):getFullType() == t then n = n + 1 end end
    end
    return n
end
local function carried(c, t) local n = 0 for _, id in ipairs(c.made) do local r = Store.get(id) if r ~= nil then n = n + Carry.count(r, t) for i = 1, r.haul ~= nil and #r.haul or 0 do if r.haul[i].e.t == t then n = n + 1 end end end end return n end
local function doing(c) local o = {} for i, id in ipairs(c.made) do local r, st = Store.get(id), RT.walkState(id) o[i] = tostring((st.goal or {}).name) .. "/" .. tostring(r ~= nil and r.trek ~= nil and r.trek.stage) .. (RT.bodies[id] ~= nil and "" or " gone") end return table.concat(o, ", ") end

local step
local PHASE = {
    function(c) -- the tab
        BU.tab = "trade"
        HN.BaseTrade.side = nil
        BU.open()
        return true
    end,
    function(c)
        if HN.now() - c.t0 < 1500 then return nil end
        shot("deal1")
        local seen = false
        for _, q in ipairs(BU.tiles) do if q.key == "g_" .. c.gid then seen = true end end
        if not seen then return false, "the group is not on the screen (" .. #BU.tiles .. " pictures)" end
        HN.BaseTrade.side, HN.BaseTrade.k, HN.BaseTrade.who, HN.BaseTrade.want = c.gid, "trade", nil, "care"
        BU.fill()
        return true
    end,
    function(c)
        if HN.now() - c.t0 < 1500 then return nil end
        shot("deal2")
        for i, q in ipairs(BU.tiles) do if q.key == "send" then if q.off ~= nil then return false, "they can't be sent: " .. tostring(q.off) end BU.click(i) end end
        BU.close()
        if Store.get(c.made[1]).trek == nil then return false, "nobody was sent" end
        return true
    end,
    function(c) -- the stall, and off
        local n = carried(c, "Base.TinnedBeans")
        if n > 0 and not c.took then c.took = n shot("deal3") end
        for id, t in pairs(Envoy.trips()) do if t.d ~= nil and t.d.you == c.id then c.trip = id return true, "took " .. n .. " cans and were out of sight" end end
        if HN.now() - c.t0 > 260000 then return false, "they are not away" end
        return nil
    end,
    function(c) -- the road, cut short
        local t = Envoy.trips()[c.trip]
        local now = Group.now()
        if t ~= nil and t.stage == "out" then
            for _, r in ipairs(c.others) do HN.Needs.wake(r, HN.Needs.now()) r.pp = nil end
            t.arrive = now
            Envoy.hour(now)
            c.tries = (c.tries or 0) + 1
            if c.tries > 6 then return false, "nobody lets them in (" .. #Envoy.hosts(c.gid) .. " at home)" end
            return nil
        elseif t ~= nil then
            t.back = now
            Envoy.hour(now)
            return nil
        end
        c.res = Barter.last ~= nil and Barter.last.res or "nothing"
        if c.res ~= "swap" and c.res ~= "leaned" then return false, "no swap: " .. tostring(c.res) end
        c.give, c.get = Barter.last.give, Barter.last.get
        for _, id in ipairs(c.made) do -- (on their way back: the hours on paper cut short, the rest they walk)
            local r = Store.get(id)
            if r.trek == nil or r.trek.stage ~= "back" then return false, "they are not on their way back" end
            r.trek.t = now - 600
        end
        return true, c.give .. " cans for " .. c.get .. " bandages"
    end,
    function(c) -- home
        local b = inBox(c, "drop", "Base.Bandage")
        if b >= c.get then
            local cans = inBox(c, "drop", "Base.TinnedBeans") + inBox(c, "trade", "Base.TinnedBeans") + carried(c, "Base.TinnedBeans") + Commons.count(c.gid, "Base.TinnedBeans")
            if cans ~= DT.CANS then return false, "of " .. DT.CANS .. " cans there are " .. cans end
            return true, "back from " .. tostring(c.far) .. " tiles off, all of it in the drop box"
        end
        if not c.seen and RT.bodies[c.made[1]] ~= nil then c.seen = true local b = RT.bodies[c.made[1]] c.far = HN.round(math.sqrt(HN.dist2(b:getX(), b:getY(), c.player:getX(), c.player:getY()))) HN.log("trade test: they are there again, " .. c.far .. " tiles off") if c.far < 25 then return false, "they appear " .. c.far .. " tiles from you" end end
        if HN.now() - c.t0 > 240000 then return false, "what they brought is not in the drop box (" .. b .. " of " .. c.get .. "; they carry " .. carried(c, "Base.Bandage") .. ")" end
        return nil
    end,
    function(c) BU.tab = "home" BU.open() return true end,
    function(c) if HN.now() - c.t0 < 1500 then return nil end shot("deal4") return true end,
}
step = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "deal" then return end
    local k = failed()
    if k ~= nil then return done(c, "TRADE TEST FAIL: something failed: " .. k) end
    local fn = PHASE[c.n]
    if fn == nil then return done(c, "TRADE TEST PASS (" .. table.concat(c.words, "; ") .. ")") end
    c.t0 = c.t0 or HN.now()
    local ok, text = fn(c)
    if ok == false then shot("deal_fail") return done(c, "TRADE TEST FAIL: " .. tostring(text) .. " (they do: " .. doing(c) .. "; before it: " .. table.concat(c.words, "; ") .. ")") end
    if ok then
        if text ~= nil then c.words[#c.words + 1] = text .. " (" .. HN.round((HN.now() - c.t0) / 1000) .. " s)" HN.log("trade test: " .. text) end
        c.n, c.t0 = c.n + 1, nil
    end
    RT.after(0.5, step)
end

function DT.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Trade test: a test is already running") end
    local best = HN.BaseTest.house(player)
    if best == nil then return RT.say(player, "Trade test NOT RUN: no house near you that could be one") end
    local c = { kind0 = "deal", player = player, n = 1, made = {}, others = {}, crates = {}, words = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, x0 = player:getX(), y0 = player:getY(), z0 = player:getZ() }
    RT.talkTesting = c
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    player:teleportTo(best.x + 0.5, best.y + 0.5, 0)
    RT.say(player, "Trade test: hands off for up to ten minutes")
    RT.after(2, function()
        local id, why = Base.here(player)
        c.id = id
        if id == nil then return done(c, "TRADE TEST NOT RUN: this house can't be it (" .. tostring(why) .. ")") end
        local base, key = Base.get(id), HN.Grudge.key(player)
        local a = base.areas[1]
        local spots = {}
        for x = a[1], a[3] do for y = a[2], a[4] do spots[#spots + 1] = { x, y, HN.dist2(x, y, best.x, best.y) } end end
        table.sort(spots, function(p, q) if p[3] ~= q[3] then return p[3] < q[3] end return p[1] * 1000 + p[2] < q[1] * 1000 + q[2] end)
        for _, s in ipairs(spots) do
            local x, y, bad = s[1], s[2], false
            for _, q in ipairs(c.crates) do if math.abs(q.x - x) < 4 and math.abs(q.y - y) < 4 then bad = true end end
            if #c.crates < 2 and not bad then for dx = -1, 1 do for dy = -1, 1 do local o = getCell():getGridSquare(x + dx, y + dy, 0) if o == nil or not Body.isStandable(o) or o:getRoom() ~= nil or o:getTree() ~= nil then bad = true end end end end
            if #c.crates < 2 and not bad and HN.tryOnce("dealtest.crate", Build.put, "Wood_Crate_Lvl1", "s", x, y, 0, 3, player) ~= nil then c.crates[#c.crates + 1] = { x = x, y = y } end
        end
        if #c.crates < 2 then return done(c, "TRADE TEST NOT RUN: no room for the crates") end
        Base.set(id, "store", c.crates[1].x, c.crates[1].y, 0, "trade")
        Base.set(id, "store", c.crates[2].x, c.crates[2].y, 0, "drop")
        local box = Zone.open(Base.parts(base, "store", "trade")[1])
        for _ = 1, DT.CANS do box:AddItem(instanceItem("Base.TinnedBeans")) end
        for i = 1, 2 do
            local sq = Body.findFreeSquare(best.x, best.y, 0, 1, 5)
            local rec, body = nil, nil
            if sq ~= nil then rec, body = RT.newPerson(sq) end
            if body == nil then return done(c, "TRADE TEST NOT RUN: no room for two people") end
            c.made[i] = rec.id
            rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.tr, rec.job, rec.hours, rec.inv = nil, nil, nil, nil, nil, {}, nil, nil, nil
            rec.pe = rec.pe or {}
            rec.pe.nerve = 80
            Carry.touch(rec)
            for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
            RT.standBy(rec.id)
            for _ = 1, 4 do HN.Grudge.deed(rec, key, "saved") end
            House.withYou(rec, player, House.here(rec, player), "love")
        end
        -- the others, on paper
        local now = Group.now()
        local X, Y = math.floor(player:getX()) + DT.FAR, math.floor(player:getY())
        c.house = "dealtest"
        Store.houses("hh")[c.house] = { b = c.house, x = X, y = Y, z = 0, q = 30, at = now }
        for i = 1, 2 do
            local r = { id = Store.newId(), first = "Dale", last = i == 1 and "Mercer" or "Orton", tr = {}, prof = "none", x = X, y = Y, z = 0, inv = {}, born = 7,
                pe = { trust = 60, kindness = 60, caution = 50, loner = 40, nerve = 50, temper = 40, pride = 40, loyalty = 60, ambition = 50, honesty = 60 }, hh = c.house, hhAt = now, hhWhy = "love", home = { b = c.house, x = X, y = Y, z = 0, q = 30, at = now } }
            Store.add(r)
            c.others[i] = r
        end
        House.touch()
        Group.sync(now)
        c.gid = c.others[1].grp
        if c.gid == nil or Deal.gid(key) == nil then return done(c, "TRADE TEST FAIL: no group came of it (theirs " .. tostring(c.gid) .. ", yours " .. tostring(Deal.gid(key)) .. ")") end
        for _ = 1, 14 do Commons.put(c.gid, Carry.read(instanceItem("Base.Bandage")), true) end
        for i = 1, 2 do
            HN.Meet.face(Store.get(c.made[i]), c.others[1].id, HN.Places.now()).h = c.house
            HN.Meet.face(c.others[1], c.made[i], HN.Places.now())
        end
        step()
    end)
end

return DT
