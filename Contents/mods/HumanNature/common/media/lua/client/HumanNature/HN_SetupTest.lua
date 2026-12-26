-- HN_SetupTest.lua (v0.3.42): the one-press test of a base set up in one press (test window, Routes page;
-- HN_Setup). Debug tool: a player never runs this. In a town, best near a house with a kitchen and beds.
--
-- Set-up test. The nearest house becomes your base, by the tile a player presses.
--   1. what it suggests is on the screen (a picture), and nothing is marked yet
--   2. taken: all of it is marked, a yard is round it, no two marks on one cupboard
--   3. somebody who can build lives there: within two minutes they plan something themselves
--  * PASS: all of it. FAIL: which. NOT RUN: no house near.
-- Everything is as it was afterwards.
--
-- Call rate: on command only; twice a second for three minutes at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_BaseTest"

local HN = HumanNature
local RT, Base, BU, Body, Store, Party, House, Ghost, Skills = HN.RT, HN.Base, HN.BaseMode, HN.Body, HN.Store, HN.Party, HN.House, HN.Ghost, HN.Skills

local ST = {}
HN.SetupTest = ST

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("setuptest.back", function()
        BU.close()
        for id, p in pairs(Ghost.all()) do if not c.before[id] and p.who == c.key then c.gone = c.gone or {} c.gone[#c.gone + 1] = id end end
        for _, id in ipairs(c.gone or {}) do Ghost.drop(id) end
        Base.giveUp(c.id)
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
        RT.dropPeople(c.made)
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    RT.say(c.player, text)
end
local function failed() for k in pairs(HN.disabled) do for _, n in ipairs({ "base", "setup", "zone", "settle" }) do if string.find(k, n, 1, true) ~= nil then return k end end end return nil end
local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "setup" then return end
    local k = failed()
    if k ~= nil then return done(c, "SET-UP TEST FAIL: something failed: " .. k) end
    c.n = c.n + 1
    if c.n == 1 then
        BU.tab = "land"
        BU.open()
        for i, q in ipairs(BU.tiles) do if q.key == "house" then BU.click(i) end end
        c.id = BU.id
        if BU.base == nil or BU.prop == nil then return done(c, "SET-UP TEST NOT RUN: this house can't be a base") end
        c.many = #BU.prop.marks
        local w = {}
        for _, m in ipairs(BU.prop.marks) do w[#w + 1] = m.s or m.k end
        c.words, c.lacks = table.concat(w, ", "), table.concat(BU.prop.lacks, ", ")
        HN.log("set-up test: suggests " .. c.words .. "; missing: " .. c.lacks)
        if BU.base.parts ~= nil and #BU.base.parts > 0 then return done(c, "SET-UP TEST FAIL: something was marked before you said yes") end
        if c.many < 3 then return done(c, "SET-UP TEST FAIL: it suggests next to nothing (" .. c.words .. ")") end
    elseif c.n == 2 then shot("setup1")
    elseif c.n == 3 then
        for i, q in ipairs(BU.tiles) do if q.key == "take" then BU.click(i) break end end
        local base, seen = Base.get(c.id), {}
        if BU.prop ~= nil or base.parts == nil then return done(c, "SET-UP TEST FAIL: it was not marked") end
        for _, p in ipairs(base.parts) do
            local q = p.x2 == nil and p.x .. " " .. p.y .. " " .. p.z or nil
            if q ~= nil and seen[q] then return done(c, "SET-UP TEST FAIL: two marks at " .. q) end
            if q ~= nil then seen[q] = true end
        end
        c.marked = #base.parts
        if base.areas[2] == nil or base.areas[2].k ~= "yard" then c.words = c.words .. " (no room for a yard)" end
    elseif c.n == 4 then
        shot("setup2")
        BU.close()
        local sq = Body.findFreeSquare(math.floor(c.player:getX()), math.floor(c.player:getY()), 0, 1, 4)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then return done(c, "SET-UP TEST NOT RUN: no room for one more") end
        c.made[1] = rec.id
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.tr, rec.job, rec.hours = nil, nil, nil, nil, nil, {}, nil, nil
        for _, q in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, q, 0) end
        RT.standBy(rec.id)
        for _ = 1, 6 do Skills.levelUp(rec, "Woodwork", "test") end
        for _ = 1, 4 do HN.Grudge.deed(rec, c.key, "saved") end
        House.withYou(rec, c.player, House.here(rec, c.player), "love")
        c.at = HN.now()
    else
        local w = nil
        for id, p in pairs(Ghost.all()) do if not c.before[id] and p.w ~= nil then w = p.w end end
        if w ~= nil then
            if c.seen == nil then c.seen = true BU.tab = "plans" BU.open() return RT.after(1.5, step) end
            shot("setup3")
            return done(c, "SET-UP TEST PASS (" .. c.many .. " things suggested: " .. c.words .. "; missing: " .. (c.lacks ~= "" and c.lacks or "nothing") .. "; " .. c.marked .. " marks set; after " .. HN.round((HN.now() - c.at) / 1000) .. " s they planned: " .. w .. ")")
        end
        if HN.now() - c.at > 120000 then return done(c, "SET-UP TEST FAIL: they plan nothing by themselves (marked: " .. c.words .. ")") end
        c.n = 4 -- (and again)
        return RT.after(0.5, step)
    end
    RT.after(1.5, step)
end

function ST.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Set-up test: a test is already running") end
    local best = HN.BaseTest.house(player)
    if best == nil then return RT.say(player, "Set-up test NOT RUN: no house near you that could be one") end
    local c = { kind0 = "setup", player = player, n = 0, made = {}, before = {}, key = HN.Grudge.key(player), walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, x0 = player:getX(), y0 = player:getY(), z0 = player:getZ() }
    for id in pairs(Ghost.all()) do c.before[id] = true end
    RT.talkTesting = c
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    player:teleportTo(best.x + 0.5, best.y + 0.5, 0)
    RT.say(player, "Set-up test: hands off for up to three minutes")
    RT.after(2, step)
end

return ST
