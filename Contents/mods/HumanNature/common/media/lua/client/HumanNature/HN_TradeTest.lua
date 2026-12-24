-- HN_TradeTest.lua (v0.2.117): the one-press test of swapping (test window, People page).
-- Debug tool: a player never runs this. What it puts in your pockets, or swaps into them, is
-- taken back at the end.
--
-- Trade test. Somebody is made beside you with plenty of food in their pack and nothing to drink,
-- thirsty; you are lent two bottles of water and a pencil. Through the real windows:
--   1. The pencil for a tin: they will not have it, and say so.
--   2. A bottle of water for the same tin: fair, or better. Swap: both really change pockets.
--   3. Their last bottle of water, for the pencil: no.
--   4. You ask somebody who holds a blow against you: no swap at all.
--  * PASS: all four. FAIL: which. NOT RUN: no open ground beside you.
--
-- Call rate: on command only; a look every quarter second for under a minute.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TradePanel"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Talk, UI, Side, TP, Trade, Carry, Grudge, Needs = HN.RT, HN.Store, HN.Talk, HN.TalkUI, HN.SidePanel, HN.TradePanel, HN.Trade, HN.Carry, HN.Grudge, HN.Needs
local PT = HN.PeopleTest

local TT = {}
HN.TradeTest = TT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    HN.Stance.test, HN.Stance.testYou = nil, nil
    if UI.open ~= nil then UI.close("closed") end
    HN.tryOnce("tradetest.back", function() -- (your pockets as they were)
        local items = c.player:getInventory():getItems()
        for i = items:size() - 1, 0, -1 do
            local item = items:get(i)
            if not c.had[item] then c.player:getInventory():Remove(item) end
        end
    end)
    PT.finish(c, text)
end
local function lend(c, t)
    local item = instanceItem(t)
    c.player:getInventory():AddItem(item)
    return item
end
-- Click the thing of this type in a column, as the mouse would.
local function click(c, col, t, by)
    local w = Side.win
    for i, r in ipairs(w.cols[col]) do
        if string.sub(r.g.key, 1, #t + 1) == t .. "|" then TP.click(col, i, by or 1) return true end
    end
    return false
end
local function says() return table.concat(UI.win.lines, " ") end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "trade" then return end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    if rec == nil or body == nil then return done(c, "TRADE TEST NOT RUN: they went away") end
    local now, n, s = HN.now(), c.n, Side.open
    local function fail(text) shot("trade_fail") return done(c, "TRADE TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    if now - c.at < 1300 then return RT.after(0.25, step) end
    if n == 0 then
        c.player:faceLocationF(body:getX(), body:getY())
        local why = UI.talkTo(c.id, "trade.swap")
        if why ~= nil then return done(c, "TRADE TEST NOT RUN: they can't talk now (" .. why .. ")") end
        if Side.open == nil or Side.open.kind ~= "trade" then return fail("asked to swap: " .. says()) end
        c.did[1] = "\"" .. says() .. "\""
    elseif n == 1 then
        if not click(c, 1, "Base.Pencil") or not click(c, 2, "Base.TinnedBeans") then return fail("the pencil or their beans are not in the lists") end
        if s.verdict ~= "short" then return fail("a pencil for a tin of beans: " .. tostring(s.verdict)) end
        c.did[2] = "a pencil for beans: " .. s.mind
    elseif n == 2 then
        shot("trade1")
        click(c, 1, "Base.Pencil", -1)
        if not click(c, 1, c.water) then return fail("the water is not in the list") end
        if s.verdict ~= "fair" and s.verdict ~= "rich" then return fail("water for beans, thirsty and with a pack of food: " .. tostring(s.verdict)) end
        c.did[3] = "water for beans: " .. s.mind
    elseif n == 3 then
        shot("trade2")
        TP.click(3, 1, 1)
        if s.doing == nil then return fail("the Swap button did nothing") end
    elseif n == 4 then
        if s.doing ~= nil then
            if now - c.at > 15000 then return fail("the handing over never ended") end
            return RT.after(0.25, step)
        end
        if Trade.last == nil or Trade.last.id ~= c.id then return fail("nothing changed hands: " .. says()) end
        local beans = 0
        local items = c.player:getInventory():getItems()
        for i = 0, items:size() - 1 do if items:get(i):getFullType() == "Base.TinnedBeans" and not c.had[items:get(i)] then beans = beans + 1 end end
        if beans ~= 1 or Carry.count(rec, c.water) ~= 1 or Carry.count(rec, "Base.TinnedBeans") ~= c.beans - 1 then return fail("it was not one for one: you have " .. beans .. " tin(s), they " .. Carry.count(rec, c.water) .. " bottle(s)") end
        if Grudge.goodLevel(rec, c.who) <= 0 then return fail("a fair swap, and they think no better of you") end
        shot("trade3")
        c.did[4] = "done: \"" .. says() .. "\""
    elseif n == 5 then
        if not click(c, 2, c.water) or not click(c, 1, "Base.Pencil") then return fail("the bottle is not in their list") end
        if s.verdict ~= "last" then return fail("their only water for a pencil: " .. tostring(s.verdict)) end
        c.did[5] = "their only water: " .. s.mind
        UI.close("closed")
        rec.gr = nil
        Grudge.add(rec, c.who, 40, nil, { k = "struck", what = "a blow" })
        HN.Stance.test = "ease"
    elseif n == 6 then
        if now - c.at < 2500 then return RT.after(0.25, step) end
        local why = UI.talkTo(c.id, "trade.swap")
        if why == nil and Side.open ~= nil then return fail("struck by you, and they would swap") end
        c.did[6] = "struck by you: " .. (why ~= nil and "will not even talk" or "\"" .. says() .. "\"")
        return done(c, "TRADE TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n, c.at = n + 1, now
    RT.after(0.25, step)
end

function TT.trade(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Trade test: a test is already running") end
    local rec = RT.spawnInSight(player, 1)
    if rec == nil then return RT.say(player, "Trade test NOT RUN: no open ground beside you") end
    for k, v in pairs({ trust = 50, kindness = 50, caution = 45, loner = 40, nerve = 50, temper = 40, pride = 40, honesty = 50, loyalty = 50 }) do rec.pe[k] = v end
    rec.hp, rec.home, rec.gr, rec.met, rec.inv, rec.tk, rec.deals, rec.tr = nil, nil, nil, nil, nil, nil, nil, {}
    local c = { kind0 = "trade", player = player, made = { rec.id }, id = rec.id, n = 0, did = {}, at = HN.now(), had = {}, who = Grudge.key(player), beans = 6 }
    local items = player:getInventory():getItems()
    for i = 0, items:size() - 1 do c.had[items:get(i)] = true end
    for _ = 1, c.beans do Carry.put(rec, Carry.read(instanceItem("Base.TinnedBeans"))) end
    for _ = 1, 5 do Carry.put(rec, Carry.read(instanceItem("Base.Crisps"))) end
    Carry.put(rec, Carry.read(instanceItem("Base.TinOpener")))
    Carry.touch(rec)
    Needs.set(rec, "hunger", 0)
    Needs.set(rec, "thirst", 0.6)
    lend(c, "Base.Pencil")
    c.water = "Base.WaterBottle"
    lend(c, c.water)
    lend(c, c.water)
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 200000
    HN.Goals.pending[rec.id] = nil
    HN.Defend.testHostile, HN.Stance.test, HN.Stance.testYou = false, "ease", {}
    RT.talkTesting = c
    Trade.last = nil
    RT.say(player, "Trade test: stand still; the swap is done by itself. Under half a minute")
    RT.after(0.5, step)
end

return TT
