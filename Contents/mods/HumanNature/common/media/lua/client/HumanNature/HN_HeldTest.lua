require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_Tie"

local HN = HumanNature
local RT, Body, Store, House, Group, Party, Carry, Places = HN.RT, HN.Body, HN.Store, HN.House, HN.Group, HN.Party, HN.Carry, HN.Places
local UI, Talk = HN.TalkUI, HN.Talk

local HT = {}
HN.HeldTest = HT
HT.BASE = "hntestbase"
HT.HH = "hhtH"
if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.prisoner, HN.Auto.LONG.captive = 400, 400 end

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    RT.talkTesting = nil
    HN.Tie.real = false
    HN.tryOnce("heldtest.back", function()
        if UI.open ~= nil then UI.close("closed") end
        if HN.Captive.of(c.key) ~= nil then HN.Captive.free(c.key, "test") end
        Store.houses("base")[HT.BASE] = nil
        HN.Base.touch(HT.BASE)
        Store.houses("hh")[HT.HH] = nil
        for _, id in ipairs(c.made) do local r = Store.get(id) if r ~= nil and r.grp ~= nil and Store.houses("grpKnow")[c.key] ~= nil then Store.houses("grpKnow")[c.key][r.grp] = nil end end
        HN.Feud.testing, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Stance.test, HN.Defend.testHostile = nil, false, c.walkUp, c.chatOn, c.stanceOn, nil, nil
        HN.HeldMind.ON = true
        HN.Held.touch()
        for _, it in ipairs(c.things or {}) do local k = it:getContainer() if k ~= nil then k:Remove(it) end end
        for _ = 1, 9 do
            local it = c.player:getInventory():getFirstTypeRecurse("Base.Rope")
            if it == nil or c.player:getInventory():getItemCountRecurse("Base.Rope") <= c.ropes0 then break end
            it:getContainer():Remove(it)
        end
        for dx = -1, 1 do for dy = -1, 1 do
            local sq = c.batX ~= nil and getCell():getGridSquare(c.batX + dx, c.batY + dy, 0) or nil
            local w = sq ~= nil and sq:getWorldObjects() or nil
            for i = w ~= nil and w:size() - 1 or -1, 0, -1 do
                local o = w:get(i)
                if o:getItem() ~= nil and o:getItem():getFullType() == "Base.BaseballBat" then sq:transmitRemoveItemFromSquare(o) o:removeFromWorld() o:removeFromSquare() end
            end
        end end
        RT.dropPeople(c.made)
        House.touch() Group.touch()
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    RT.say(c.player, text)
end
local function person(c, x, y)
    local sq = Body.freeNear(x, y, 0)
    local rec, body = nil, nil
    if sq ~= nil then rec, body = RT.newPerson(sq) end
    if body == nil then return nil end
    c.made[#c.made + 1] = rec.id
    rec.gr, rec.met, rec.party, rec.hh, rec.inv, rec.home = nil, nil, nil, nil, nil, nil
    for k, v in pairs({ trust = 55, kindness = 50, caution = 45, loner = 40, nerve = 55, temper = 50, pride = 45, honesty = 60, loyalty = 50 }) do rec.pe[k] = v end
    for _, n in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, n, 0) end
    HN.Meet.face(rec, c.key, Places.now())
    HN.Feud.testing = HN.Feud.testing or {}
    HN.Feud.testing[rec.id] = true
    return rec
end
local function dist(c, rec)
    local b = RT.bodies[rec.id]
    if b == nil then return 999 end
    return math.sqrt(HN.dist2(b:getX(), b:getY(), c.player:getX(), c.player:getY()))
end
local function go(c, x, y)
    local f = Body.freeNear(math.floor(x), math.floor(y), 0)
    if f == nil then return false end
    c.player:teleportTo(f:getX() + 0.5, f:getY() + 0.5, 0)
    return true
end
local function where(c, rec)
    local st = RT.walkState(rec.id)
    local h = rec.held
    return HN.round(dist(c, rec)) .. " tiles off, goal " .. tostring((st.goal or {}).name) .. (h == nil and ", not held" or (h.rope and ", tied" or ", untied") .. (h.stay ~= nil and ", waiting" or "") .. (h.run ~= nil and ", running" or "") .. (h.back and ", brought back" or ""))
end
local function talk(c, rec, steps, thread)
    local why = UI.talkTo(rec.id, thread)
    if why ~= nil then return "the talk does not open (" .. tostring(why) .. "): " .. where(c, rec) end
    for _, step in ipairs(steps) do
        local at = nil
        for i, pk in ipairs(Talk.view(rec.id).picks) do if at == nil and (pk.to == step or string.find(pk.to, step, 1, true) ~= nil) then at = i end end
        if at == nil then return "'" .. step .. "' is not offered: " .. tostring(Talk.view(rec.id).line) end
        Talk.choose(rec.id, at)
        if UI.refill ~= nil then UI.refill() end
    end
    return nil
end

local PRISONER = {
    function(c)
        c.A = person(c, c.x0 + 3, c.y0)
        if c.A == nil then return "no room for somebody" end
        Carry.put(c.A, Carry.read(instanceItem("Base.BaseballBat")))
        HN.HeldMind.ON = false
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        local b, st = RT.bodies[c.A.id], RT.walkState(c.A.id)
        if HN.Fight.weapon(c.A.id, b) == nil then return "they have a bat, and not in hand" end
        b:setVariable("HNSignPlayed", false)
        HN.Yield.give(b, c.A, st, c.key, HN.now(), "the test")
        return true
    end,
    function(c, since)
        if since < 3 then return nil end
        local b = RT.bodies[c.A.id]
        if c.A.gave == nil then return "they gave up, and it is over already" end
        if HN.Fight.weapon(c.A.id, b) ~= nil or Carry.count(c.A, "Base.BaseballBat") > 0 then return "they gave up, and still have the bat" end
        local n = 0
        for dx = -1, 1 do for dy = -1, 1 do
            local sq = getCell():getGridSquare(math.floor(b:getX()) + dx, math.floor(b:getY()) + dy, 0)
            local w = sq ~= nil and sq:getWorldObjects() or nil
            for i = 0, w ~= nil and w:size() - 1 or -1 do if w:get(i):getItem() ~= nil and w:get(i):getItem():getFullType() == "Base.BaseballBat" then n = n + 1 end end
        end end
        if n < 1 then return "the bat is not on the ground (" .. n .. ")" end
        c.batX, c.batY = math.floor(b:getX()), math.floor(b:getY())
        local up = b:getVariableBoolean("HNSignPlayed") == true
        shot("held1")
        if not up then return "their hands are not up" end
        c.did[#c.did + 1] = "gave up: the bat on the ground, hands up"
        c.rope = c.player:getInventory():AddItem(instanceItem("Base.Rope"))
        go(c, b:getX() - 1.5, b:getY())
        return true
    end,
    function(c, since)
        if since < 1 then return nil end
        local why = talk(c, c.A, { "tie" })
        if why ~= nil then return why end
        shot("held2")
        return true
    end,
    function(c, since)
        if c.A.held ~= nil and c.A.held.rope then
            if UI.open ~= nil then UI.close("closed") end
            if Carry.count(c.A, "Base.Rope") ~= 1 or c.player:getInventory():getItemCountRecurse("Base.Rope") ~= c.ropes0 then return "tied, and the rope is not where it should be" end
            c.did[#c.did + 1] = "tied in " .. HN.round(since) .. " s"
            return true
        end
        if since > 15 then return "you tie them, and after 15 s they are not tied: " .. where(c, c.A) end
    end,
    function(c, since)
        if since < 1 then return nil end
        if not go(c, c.x0 - 12, c.y0) then return "nowhere to walk to" end
        return true
    end,
    function(c, since)
        if since > 2 and dist(c, c.A) <= 3.5 then
            shot("held3")
            c.did[#c.did + 1] = "came after you in " .. HN.round(since) .. " s"
            return true
        end
        if since > 40 then return "tied, and they do not come after you: " .. where(c, c.A) end
    end,
    function(c, since)
        if since < 1 then return nil end
        HN.Order.give(c.key, c.player, "hold", "word", 1, 0)
        if c.A.held.stay == nil then return "told to wait, they were not told" end
        go(c, c.x0 + 2, c.y0)
        return true
    end,
    function(c, since)
        if since < 6 then return nil end
        if dist(c, c.A) < 8 then return "told to wait, they came along: " .. where(c, c.A) end
        c.did[#c.did + 1] = "waited where told"
        HN.Order.give(c.key, c.player, "with", "shout", 1, 0)
        return true
    end,
    function(c, since)
        if dist(c, c.A) > 3.5 then if since > 40 then return "called, they do not come: " .. where(c, c.A) end return nil end
        local x, y = math.floor(c.player:getX()), math.floor(c.player:getY())
        Store.houses("base")[HT.BASE] = { who = c.key, n = "test", at = Places.now(), x = x, y = y, areas = { { x - 9, y - 9, x + 9, y + 9 } }, b = {} }
        HN.Base.touch(HT.BASE)
        c.bx, c.by = x, y
        HN.Held.untie(c.A, c.player, "the test")
        if c.A.held.rope or c.A.held.base ~= HT.BASE then return "untied on your land, and it is not theirs to go about in" end
        if not c.player:getInventory():containsTypeRecurse("Base.Rope") then return "untied, and the rope is gone" end
        return true
    end,
    function(c, since)
        local b = RT.bodies[c.A.id]
        if b == nil then return "they are gone" end
        if math.abs(b:getX() - c.bx) > 11 or math.abs(b:getY() - c.by) > 11 then return "untied, they walked off the land: " .. where(c, c.A) end
        if since < 15 then return nil end
        c.did[#c.did + 1] = "stayed on the land"
        HN.HeldMind.bolt(c.A, Group.now(), "the test")
        return true
    end,
    function(c, since)
        local b = RT.bodies[c.A.id]
        if c.A.held == nil then return "they ran, and were gone before anybody could stop them" end
        if since > 4.5 and dist(c, c.A) > 4 and c.chased == nil then
            c.chased = true
            shot("held4")
            c.did[#c.did + 1] = "ran: " .. HN.round(math.sqrt(HN.dist2(b:getX(), b:getY(), c.bx, c.by))) .. " tiles in " .. HN.round(since) .. " s"
        end
        if c.chased then c.player:teleportTo(b:getX() + 0.6, b:getY(), 0) end
        if c.A.held.run == nil then
            if not c.chased then return "they did not get anywhere" end
            if not c.A.held.warned then return "caught, and not warned" end
            c.did[#c.did + 1] = "caught and warned"
            go(c, c.bx, c.by)
            return true
        end
        if since > 40 then return "running for 40 s: " .. where(c, c.A) end
    end,
    function(c, since)
        local b = RT.bodies[c.A.id]
        if c.A.held == nil then return "caught, and not held any more" end
        if since > 3 and HN.Base.at(b:getX(), b:getY()) == HT.BASE and dist(c, c.A) < 7 then
            go(c, b:getX() + 1.5, b:getY())
            return true
        end
        if since > 60 then return "caught, and not back on the land: " .. where(c, c.A) end
    end,
    function(c, since)
        if since < 1 then return nil end
        if dist(c, c.A) > 1.9 and since < 25 then
            local b = RT.bodies[c.A.id]
            if b ~= nil then c.player:teleportTo(b:getX() + 1.1, b:getY(), 0) end
            return nil
        end
        local why = talk(c, c.A, { "rope", "freed" }, "held.prisoner")
        if why ~= nil then return why end
        if c.A.held ~= nil then return "you let them go, and they are still held" end
        c.did[#c.did + 1] = "let go"
        shot("held5")
        return true
    end,
}

local CAPTIVE = {
    function(c)
        for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }) do
            local sq = getCell():getGridSquare(c.x0 + d[1] * 32, c.y0 + d[2] * 32, 0)
            local f = c.ax == nil and sq ~= nil and Body.freeNear(sq:getX(), sq:getY(), 0) or nil
            if f ~= nil and f:getRoom() == nil then c.ax, c.ay, c.dx, c.dy = f:getX(), f:getY(), d[1], d[2] end
        end
        if c.ax == nil then return "no room for their house" end
        Store.houses("hh")[HT.HH] = { b = "hntestH", x = c.ax, y = c.ay, z = 0, at = Places.now() }
        c.A, c.B = person(c, c.x0 + 2, c.y0), person(c, c.ax + 2, c.ay)
        if c.A == nil or c.B == nil then return "no room for them" end
        for _, r in ipairs({ c.A, c.B }) do
            r.hh = HT.HH
            r.home = { b = "hntestH", x = c.ax, y = c.ay, z = 0, q = 50, at = Places.now() }
        end
        Carry.put(c.A, Carry.read(instanceItem("Base.Rope")))
        House.touch() Group.touch()
        Group.sync()
        local bat = c.player:getInventory():AddItem(instanceItem("Base.BaseballBat"))
        c.things = { bat }
        c.player:setPrimaryHandItem(bat)
        return true
    end,
    function(c, since)
        if since < 1 then return nil end
        local had = Carry.count(c.A, "Base.BaseballBat")
        if not HN.Captive.take(c.player, c.A) then return "they have a rope and a house, and do not take you" end
        if c.player:getPrimaryHandItem() ~= nil or c.player:getInventory():containsTypeRecurse("Base.BaseballBat") then return "they have you, and you still have your weapon" end
        if Carry.count(c.A, "Base.BaseballBat") ~= had + 1 then return "they have you, and your weapon is nowhere" end
        return true
    end,
    function(c, since)
        if since < 1 then return nil end
        if c.tried == nil then
            c.tried = c.player:getInventory():AddItem(instanceItem("Base.Hammer"))
            c.things[#c.things + 1] = c.tried
            c.player:setPrimaryHandItem(c.tried)
            return nil
        end
        if since < 4 then return nil end
        if c.player:getPrimaryHandItem() ~= nil then return "your hands are tied, and there is a hammer in them" end
        if c.player:isAuthorizeMeleeAction() then return "your hands are tied, and you can still hit" end
        c.did[#c.did + 1] = "tied: no weapon, no blow"
        shot("captive1")
        return true
    end,
    function(c, since)
        local cap = HN.Captive.of(c.key)
        if cap == nil then return "on the way you got loose by itself (" .. tostring((HN.Captive.last or {}).more) .. ")" end
        if cap.there then
            c.did[#c.did + 1] = "led to their place in " .. HN.round(since) .. " s"
            shot("captive2")
            return true
        end
        local b = RT.bodies[c.A.id]
        if since > 6 and since < 11 then
            c.hung = true
        elseif dist(c, c.A) > 4 then c.player:teleportTo(b:getX() - c.dx * 1.5, b:getY() - c.dy * 1.5, 0) end
        if since > 150 then return "150 s, and not there: " .. where(c, c.A) .. ", " .. HN.round(math.sqrt(HN.dist2(b:getX(), b:getY(), c.ax, c.ay))) .. " tiles from their house" end
    end,
    function(c, since)
        if since < 2 then return nil end
        if HN.Captive.bound() then return "at their place, and the rope is still on" end
        local b = RT.bodies[c.A.id]
        c.player:teleportTo(b:getX() + 1.2, b:getY(), 0)
        return true
    end,
    function(c, since)
        if since < 1 then return nil end
        if dist(c, c.A) > 1.9 and since < 25 then
            local b = RT.bodies[c.A.id]
            if b ~= nil then c.player:teleportTo(b:getX() + 1.1, b:getY(), 0) end
            return nil
        end
        local why = talk(c, c.A, { "work" }, "held.captive")
        if why ~= nil then return why end
        shot("captive3")
        if HN.Captive.of(c.key).work == nil then return "you ask for work, and there is none" end
        c.did[#c.did + 1] = "given work"
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        if UI.open ~= nil then UI.close("closed") end
        local n = nil
        for _, f in ipairs({ 60, 54, 48 }) do if n == nil and go(c, c.ax - c.dx * f, c.ay - c.dy * f) then n = f end end
        if n == nil then return "nowhere to run to" end
        return true
    end,
    function(c, since)
        if HN.Captive.of(c.key) == nil then
            if HN.Captive.last.more ~= "ran" then return "you ran, and it came to " .. tostring(HN.Captive.last.more) end
            if not c.player:isAuthorizeMeleeAction() then return "free, and your hands do not work" end
            c.did[#c.did + 1] = "got away after " .. HN.round(since) .. " s"
            return true
        end
        local b = RT.bodies[c.A.id]
        if b ~= nil and dist(c, c.A) < 25 and (c.ranAt == nil or since - c.ranAt > 1) then
            c.ranAt, c.legs = since, (c.legs or 0) + 1
            local ok = false
            for _, f in ipairs({ 50, 44, 38 }) do for _, s in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 }, { 0.7, 0.7 }, { -0.7, -0.7 } }) do
                if not ok and HN.dist2(b:getX() + s[1] * f, b:getY() + s[2] * f, c.ax, c.ay) > 40 * 40 then ok = go(c, b:getX() + s[1] * f, b:getY() + s[2] * f) end
            end end
        end
        if since > 100 then return "running from them for 100 s (" .. (c.legs or 0) .. " times on), and still held: " .. where(c, c.A) end
    end,
}

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "held" then return end
    local function fail(text) shot(c.id .. "_fail") return done(c, c.title .. " FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    for k in pairs(HN.disabled) do
        for _, n in ipairs({ "held", "yield", "captive", "ransom", "raid", "tie.", "talk.", "gaveup", "leadyou" }) do if string.find(k, n, 1, true) ~= nil then return fail("something failed: " .. k) end end
    end
    local f = c.steps[c.n]
    if f == nil then return done(c, c.title .. " PASS (" .. table.concat(c.did, "; ") .. ")") end
    local ok, r = pcall(f, c, (HN.now() - c.at) / 1000)
    if not ok then return fail("the test itself broke: " .. tostring(r)) end
    if type(r) == "string" then return fail(r) end
    if r == true then c.n, c.at = c.n + 1, HN.now() end
    RT.after(0.5, step)
end
local function outdoors(player)
    local sq = player:getCurrentSquare()
    if sq ~= nil and sq:getRoom() == nil and sq:getZ() == 0 then return true end
    local x, y = math.floor(player:getX()), math.floor(player:getY())
    for r = 1, 25 do
        for dx = -r, r do for dy = -r, r do
            if math.abs(dx) == r or math.abs(dy) == r then
                local s = getCell():getGridSquare(x + dx, y + dy, 0)
                if s ~= nil and s:getRoom() == nil and s:isFree(false) then player:teleportTo(s:getX() + 0.5, s:getY() + 0.5, 0) return true end
            end
        end end
    end
    return false
end
local function start(player, id, title, steps)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, title .. ": a test is already running") end
    if not outdoors(player) then return RT.say(player, title .. " NOT RUN: stand outdoors") end
    local c = { kind0 = "held", id = id, title = title, steps = steps, player = player, key = HN.Grudge.key(player), n = 1, at = HN.now(), did = {}, made = {}, ropes0 = player:getInventory():getItemCountRecurse("Base.Rope"),
        walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, x0 = math.floor(player:getX()), y0 = math.floor(player:getY()), z0 = math.floor(player:getZ()) }
    RT.talkTesting = c
    HN.Tie.real = true
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Stance.test = false, true, false, false, false, "ease"
    RT.say(player, title .. ": hands off, a few minutes")
    RT.after(1, step)
end
function HT.prisoner(player) start(player, "prisoner", "PRISONER TEST", PRISONER) end
function HT.captive(player) start(player, "captive", "CAPTIVE TEST", CAPTIVE) end

return HT
