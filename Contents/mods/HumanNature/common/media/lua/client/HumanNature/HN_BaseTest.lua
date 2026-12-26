-- HN_BaseTest.lua (v0.3.10): the one-press test of a base of your own (test window, Routes page;
-- HN_Base, HN_BaseMode). Debug tool: a player never runs this. In a town, near a house.
--
-- Base test. You are put into the nearest house. It is made your base, the base mode is opened, the
-- drawing tool adds a piece of land, and all of it is given up again.
--   1. The house is in it, and three tiles round it. 2. The mode opens, and each tab has something in it (pictures).
--   3. The tool shows its areas (a picture) and adds the land. 4. The new land and a name are there. A yard
--      round it, one edge of it pulled in, the piece of land taken off again.
--   5. Three people live there with you. A cupboard is the food store, a spot outside a guard post: within
--      40 seconds one of them stands there and looks out, and that cupboard is where they keep food.
--  * PASS: all of it, with nothing failed on the way. FAIL: which. NOT RUN: no house near.
--
-- Call rate: on command only; eighteen steps, a second and a half apart, for a minute at most.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"

local HN = HumanNature
local RT, Base, BU, Places, Body, Store, Party, House, Watch = HN.RT, HN.Base, HN.BaseMode, HN.Places, HN.Body, HN.Store, HN.Party, HN.House, HN.Watch

local BT = {}
HN.BaseTest = BT
BT.R = 30

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("basetest.back", function()
        BU.close()
        BU.cost = nil
        for _, id in ipairs(c.ids) do Base.giveUp(id) end
        Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, c.walkUp, c.chatOn, c.stanceOn
        RT.dropPeople(c.made)
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    RT.say(c.player, text)
end
local function failed() for k in pairs(HN.disabled) do if string.find(k, "base", 1, true) ~= nil then return k end end return nil end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "base" then return end
    local p = c.player
    local function fail(text) shot("base_fail") return done(c, "BASE TEST FAIL: " .. text) end
    if failed() ~= nil then return fail("something failed: " .. failed()) end
    c.n = c.n + 1
    if c.n == 1 then
        local id, why = Base.here(p)
        if id == nil then return done(c, "BASE TEST NOT RUN: this house can't be it (" .. tostring(why) .. ")") end
        c.ids[1], c.id = id, id
        local base = Base.get(id)
        if base.b[c.b] == nil then return fail("the house is not in its own base") end
        c.size = (base.areas[1][3] - base.areas[1][1] + 1) .. " x " .. (base.areas[1][4] - base.areas[1][2] + 1)
        BU.tab, BU.kind = "build", "wall"
        BU.cost = { ms = 0, frames = 0 }
        if not BU.open() then return fail("the base mode does not open") end
        if BU.id ~= id then return fail("it opens on another base") end
    elseif c.n == 2 then
        if #BU.tiles < 10 or BU.tiles[1].list == nil then return fail("the walls: " .. #BU.tiles .. " pictures, the first is " .. tostring(BU.tiles[1] and BU.tiles[1].key)) end
        shot("base1")
    elseif c.n == 3 then
        for _, k in ipairs(BU.order) do BU.go(k) BU.fill() if #BU.tiles == 0 and BU.none == nil then return fail("the tab " .. k .. " is empty") end end
        BU.go("zones")
        BU.draw(c.id)
        if BU.tool == nil then return fail("the drawing tool does not start") end
        local a = Base.get(c.id).areas[1]
        c.land = nil
        for _, r in ipairs({ { a[3] + 1, a[2], a[3] + 6, a[4] }, { a[1] - 6, a[2], a[1] - 1, a[4] }, { a[1], a[4] + 1, a[3], a[4] + 6 }, { a[1], a[2] - 6, a[3], a[2] - 1 } }) do
            if c.land == nil and Base.no(r, c.id) == nil then c.land = r end
        end
        if c.land == nil then return fail("no land to be had beside it") end
        BU.x1, BU.y1, BU.padX, BU.padY = c.land[1], c.land[2], c.land[3], c.land[4]
    elseif c.n == 4 then shot("base2")
    elseif c.n == 5 then
        BU.finish()
        if BU.tool ~= nil or not BU.on then return fail("the land is drawn, and the tool is still in hand") end
        if #Base.get(c.id).areas ~= 2 then return fail("the land was not added") end
        Base.rename(c.id, "Test House")
    elseif c.n == 6 then
        if BU.base.n ~= "Test House" then return fail("the new name is not there (" .. tostring(BU.base.n) .. ")") end
        -- (v0.3.31) a yard round all of it, one edge of it pulled in, the first piece added taken off again
        local x1, y1, x2, y2 = Base.bounds(BU.base)
        local why = Base.add(c.id, Base.rect(math.max(x1 - 6, x2 - 57), math.max(y1 - 6, y2 - 57), math.min(x2 + 6, x1 + 57), math.min(y2 + 6, y1 + 57)), "yard")
        if why ~= nil then return fail("no yard round it: " .. why) end
        BU.go("land")
        BU.resize()
        local a = Base.get(c.id).areas[3]
        BU.padX, BU.padY = a[1], math.floor((a[2] + a[4]) / 2)
        c.edge = a[1]
    elseif c.n == 7 then
        BU.world()
        if BU.tool.grab == nil or BU.tool.grab.i ~= 3 then return fail("the edge of the yard can't be taken hold of") end
        BU.x1, BU.y1 = BU.padX, BU.padY
        BU.padX = BU.padX + 2
        shot("base3")
    elseif c.n == 8 then
        BU.finish()
        if Base.get(c.id).areas[3][1] ~= c.edge + 2 then return fail("the edge did not move") end
        BU.put()
        if not Base.drop(c.id, 2) or #Base.get(c.id).areas ~= 2 or Base.get(c.id).areas[2].k ~= "yard" then return fail("the piece does not come off") end
        BU.go("zones")
        BU.fill()
        BU.setRoom("beds") -- (the picture shows the hint for what is in the hand)
    elseif c.n == 9 then shot("base6")
    elseif c.n == 10 then
        BU.close()
        for i = 1, 3 do
            local sq = Body.findFreeSquare(math.floor(p:getX()), math.floor(p:getY()), 0, 1, 4)
            local rec, body = nil, nil
            if sq ~= nil then rec, body = RT.newPerson(sq) end
            if body == nil then return done(c, "BASE TEST NOT RUN: no room for three people") end
            c.made[i] = rec.id
            rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.inv, rec.hours, rec.job = nil, nil, nil, nil, nil, nil, nil, nil
            for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
            RT.standBy(rec.id)
            for _ = 1, 4 do HN.Grudge.deed(rec, HN.Grudge.key(p), "saved") end
            local here = House.here(rec, p)
            if here == nil then return fail("they can't live in your base with you") end
            House.withYou(rec, p, here, "love")
        end
        local base = Base.get(c.id)
        local r = base.b[c.b]
        for x = r[1], r[3] do for y = r[2], r[4] do
            if c.cup == nil and Base.noPart(c.id, "store", x, y, 0) == nil then c.cup = { x, y } Base.set(c.id, "store", x, y, 0) end
        end end
        local a = base.areas[1]
        for _, q in ipairs({ { a[1], a[2] }, { a[3], a[4] }, { a[1], a[4] }, { a[3], a[2] }, { math.floor((a[1] + a[3]) / 2), a[4] }, { math.floor((a[1] + a[3]) / 2), a[2] } }) do
            if c.post == nil and Base.noPart(c.id, "post", q[1], q[2], 0) == nil then c.post = q Base.set(c.id, "post", q[1], q[2], 0) end
        end
        if c.post == nil then return done(c, "BASE TEST NOT RUN: no spot for a post") end
        c.at = HN.now()
    elseif c.n == 11 then
        local who = nil
        for i = 1, 3 do
            local st = RT.walkState(c.made[i])
            if st.goal ~= nil and st.goal.name == "watch" and st.goal.there ~= nil then who = c.made[i] end
        end
        if who == nil then
            if HN.now() - c.at > 45000 then return fail("nobody stands watch: " .. tostring((RT.walkState(c.made[1]).goal or {}).name) .. ", " .. tostring((RT.walkState(c.made[2]).goal or {}).name) .. ", " .. tostring((RT.walkState(c.made[3]).goal or {}).name)) end
            c.n = c.n - 1
            return RT.after(0.5, step)
        end
        c.took = HN.round((HN.now() - c.at) / 1000)
        if c.cup ~= nil then
            local b = HN.Larder.box(Store.get(who), Places.now())
            if b == nil or b.x ~= c.cup[1] or b.y ~= c.cup[2] then return fail("the food store is not theirs") end
        end
        BU.tab = "people"
        BU.open()
    elseif c.n == 12 then shot("base4")
    elseif c.n == 13 then BU.go("home")
    elseif c.n == 14 then
        shot("base7")
        if #BU.tiles < 8 then return fail("the overview has " .. #BU.tiles .. " numbers") end
        local r = Store.get(c.made[1])
        HN.Zone.setHours(r, 7, 18, "w") HN.Zone.setHours(r, 19, 21, "f") HN.Zone.setHours(r, 22, 23, "s") HN.Zone.setHours(r, 0, 6, "s")
        HN.Zone.setHours(Store.get(c.made[2]), 0, 9, "w")
        BU.go("hours")
    elseif c.n == 15 then
        shot("base8")
        BU.go("stores")
    elseif c.n == 16 then
        if #BU.tiles == 0 then return fail("nothing is in the stores of a furnished house") end
        shot("base5")
    else
        local k = BU.cost or { ms = 0, frames = 1 }
        local cost = math.floor(k.ms / math.max(1, k.frames) * 100 + 0.5) / 100
        return done(c, "BASE TEST PASS (the mode takes " .. cost .. " ms a frame over " .. k.frames .. " frames; " .. c.size .. ", and " .. (c.land[3] - c.land[1] + 1) .. " x " .. (c.land[4] - c.land[2] + 1) .. " more land; " .. #BU.tiles .. " kinds of things in the stores; on watch after " .. tostring(c.took) .. " s" .. (c.cup ~= nil and ", the food store is theirs" or ", no cupboard here") .. ")")
    end
    RT.after(1.5, step)
end

-- Room to walk off in every direction? (a corner behind desks is no place to live)
local function open(sq)
    local n = 0
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local o = getCell():getGridSquare(sq:getX() + d[1], sq:getY() + d[2], sq:getZ())
        if o ~= nil and Body.isStandable(o) and not sq:isBlockedTo(o) then n = n + 1 end
    end
    return n >= 3
end
-- The nearest house that could be one: { x, y (a spot in it), b }, or nil.
function BT.house(player)
    local x, y, best = math.floor(player:getX()), math.floor(player:getY()), nil
    for dx = -BT.R, BT.R, 2 do
        for dy = -BT.R, BT.R, 2 do
            local sq = getCell():getGridSquare(x + dx, y + dy, 0)
            if sq ~= nil and sq:getRoom() ~= nil and Body.isStandable(sq) and open(sq) and (best == nil or dx * dx + dy * dy < best.d) then
                local def, b = Places.buildingOf(sq)
                if def ~= nil and Base.house(b, nil) == nil and def:getX2() - def:getX() <= 30 and def:getY2() - def:getY() <= 30 and not Base.lived(b, HN.Grudge.key(player)) then best = { d = dx * dx + dy * dy, x = x + dx, y = y + dy, b = b } end
            end
        end
    end
    return best
end

function BT.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Base test: a test is already running") end
    local best = BT.house(player)
    if best == nil then return RT.say(player, "Base test NOT RUN: no house near you that could be one") end
    RT.talkTesting = { kind0 = "base", player = player, n = 0, ids = {}, made = {}, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, b = best.b, x0 = player:getX(), y0 = player:getY(), z0 = player:getZ() }
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON = false, true, false, false, false
    player:teleportTo(best.x + 0.5, best.y + 0.5, 0)
    RT.say(player, "Base test: hands off for a minute")
    RT.after(1.5, step)
end

return BT
