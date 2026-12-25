-- HN_WildTest.lua (weather-food-plan.md): one-press tests for weather and food (test window).
-- Debug tool: a player never runs this.
--
-- Weather and food self-test: asks the game itself for every kind of thing HN_Weather, HN_Dress,
--   HN_Fire, HN_Cook, HN_Forage and HN_Farm lean on. After a game update press this first.
-- Three scenes with the nearest survivor (best with God mode and Invisible on, by day):
--   Weather test: a frost and hard rain only they feel. Do they go in, and does it show on them?
--     PASS: under a roof, wet or cold. Then they are given a padded jacket. PASS: they wear it.
--   Cook test: a raw steak and an empty stomach (near a kitchen, the power on). PASS: it was cooked.
--   Garden test: seeds, water and a trowel, and this house is their home (in or near a house).
--     PASS: a bed is dug, sown and wet. The beds stay.
--   NOT RUN: what was missing here.
--
-- Call rate: on command only; a scene looks once a second for at most WildTest.MOST_S seconds.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Carry = HN.RT, HN.Store, HN.Carry

local WT = {}
HN.WildTest = WT
WT.MOST_S = 300

local function near(player)
    player = player or getSpecificPlayer(0)
    if player == nil then return nil end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then
        RT.say(player, "Human Nature: no survivor nearby")
        return nil
    end
    return Store.get(id), player, RT.bodies[id], RT.walkState(id)
end

function WT.selfTest(player)
    local rec, p, body, st = near(player)
    if rec == nil then return end
    local ok, n = 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        if good and res == true then ok = ok + 1 end
        HN.log("wild test " .. n .. (good and res == true and " ok: " or good and " FAIL: " or " ERROR: ") .. what .. " (" .. tostring(res == true and detail or res) .. ")")
    end
    local function item(t) local i = instanceItem(t) if i == nil then error("the game has no " .. t) end return i end
    local W, D, F, K, O, A = HN.Weather, HN.Dress, HN.Fire, HN.Cook, HN.Forage, HN.Farm
    step("the weather where they stand can be read", function()
        local e = W.at(body, rec, st)
        if type(e.air) ~= "number" or type(e.wind) ~= "number" then return "no temperature" end
        return true, HN.round(e.air) .. " degrees, feels like " .. HN.round(e.wind) .. (e.roof and ", under a roof" or ", outside")
    end)
    step("a padded jacket covers the body and keeps the cold out; their own clothes can be read", function()
        local g = W.garment("Base.Jacket_Padded")
        if not g or #g.on < 4 or g.i < 1 then return g and #g.on .. " parts, " .. g.i or "no garment" end
        local mine = W.together(W.worn(body))
        return true, "covers " .. #g.on .. " parts; theirs keep out " .. HN.round(mine.i * 100)
    end)
    step("the game knows what can not be worn together", function()
        local a, b, h = D.spot("Base.Jacket_Padded"), D.spot("Base.Jacket_ArmyCamoDesert"), D.spot("Base.Hat_Beany")
        if not a or not a.over or not b or not h or not h.over then return "a jacket or a hat is not known" end
        if not D.clash(a, a) or D.clash(b, h) then return "a jacket and a hat clash, or two jackets do not" end
        return true, a.n .. ", " .. b.n .. ", " .. h.n
    end)
    step("paper and wood burn, a lighter lights", function()
        local l, w, pa = Carry.read(item("Base.Lighter")), Carry.read(item("Base.Plank")), Carry.read(item("Base.Newspaper"))
        if not l.lt or (w.fu or 0) < 10 or not pa.ti then return tostring(l.lt) .. ", " .. tostring(w.fu) .. ", " .. tostring(pa.ti) end
        return true, "a plank burns " .. w.fu .. " minutes"
    end)
    step("a steak is raw, and cooked once it is cooked", function()
        local s = item("Base.Steak")
        local e = Carry.read(s)
        if e.rw == nil or e.ok then return "raw: " .. tostring(e.rw) .. ", good to eat: " .. tostring(e.ok) end
        s:setCooked(true)
        local c = Carry.read(s)
        if not c.ck or c.rw ~= nil or not c.ok or not Carry.make(c):isCooked() then return "cooked it is not known for it" end
        return true, "wants " .. HN.round(e.rw) .. " minutes; the power is " .. (getWorld():isHydroPowerOn() and "on" or "off")
    end)
    step("the four skills are in the game's list", function()
        for _, k in ipairs({ "Cooking", "PlantScavenging", "Fishing", "Farming" }) do if HN.Skills.byId[k] == nil then return "no " .. k end end
        return true
    end)
    step("the game can say what grows wild", function()
        local seen = {}
        for _ = 1, 20 do
            local t, kind = forageSystem.pickRandomItemType("Forest")
            if t ~= nil then
                local def = forageSystem.itemDefs[t]
                if def == nil or instanceItem(def.type or t) == nil then return "no such thing: " .. tostring(t) end
                seen[#seen + 1] = tostring(kind)
            end
        end
        if #seen == 0 then return "nothing in twenty tries" end
        local z = O.ground(body:getX(), body:getY())
        return true, seen[1] .. "; the ground here: " .. (z ~= nil and tostring(z.name) .. ", " .. HN.round(z.itemsLeft) .. " left" or "none")
    end)
    step("the game can say what bites, and make the fish", function()
        local c = O.bite(body, math.floor(body:getX()), math.floor(body:getY()))
        local bait = nil
        for _, f in ipairs(Fishing.fishes) do for k in pairs(f.lure) do bait = bait or k end end
        if bait == nil or not O.isBait(bait) then return "no bait" end
        local f = Fishing.fishes[1]
        local fish = Fishing.Fish.createFish(setmetatable({ x = math.floor(body:getX()), y = math.floor(body:getY()), fishingLvl = 0 }, { __index = Fishing.Fish }), f)
        if fish == nil or fish:getHungChange() >= 0 then return "the fish is no food" end
        return true, "chance " .. HN.round(c * 100) .. " in 100; " .. fish:getDisplayName()
    end)
    step("cabbage seeds grow cabbages, and the ground can be asked", function()
        if A.growsFrom("Base.CabbageSeed") ~= "Cabbages" then return tostring(A.growsFrom("Base.CabbageSeed")) end
        local e = Carry.read(item("Base.CabbageBagSeed2"))
        if e.sn ~= A.SEEDS then return "a packet is not known for one" end
        if SFarmingSystem.instance:getLuaObjectAt(0, 0, 0) ~= nil then return "a plant at 0,0" end
        local can = ISFarmingMenu.canDigHereSquare(body:getCurrentSquare())
        return true, "to be sown now: " .. tostring(A.season("Cabbages")) .. "; here one can " .. (can and "" or "not ") .. "dig; " .. A.litres() .. " l a use"
    end)
    step("nothing of it has been switched off by an error", function()
        for id in pairs(HN.disabled) do
            for _, k in ipairs({ "weather", "dress", "fire", "cook", "forage", "farm" }) do if string.find(id, k, 1, true) == 1 or string.find(id, "." .. k, 1, true) ~= nil then return id end end
        end
        return true
    end)
    RT.say(p, "WILD TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")")
end

-- A scene: look(c) once a second -> words when it is a PASS; nil: go on.
local function scene(c, title, look, back)
    c.start = HN.now()
    local function finish(text)
        if back ~= nil then HN.tryOnce("wildtest.back", back, c) end
        WT.running = nil
        RT.say(c.player, title .. " " .. text)
    end
    local function again()
        if Store.get(c.rec.id) == nil then return finish("FAIL: they died") end
        if RT.bodies[c.rec.id] == nil then return finish("NOT RUN: they left the ground the game has loaded") end
        local text = look(c)
        if text ~= nil then return finish(text) end
        if HN.now() - c.start > WT.MOST_S * 1000 then return finish("FAIL: " .. (c.at or "nothing happened")) end
        RT.after(1, again)
    end
    WT.running = title
    RT.after(1, again)
end
local busy = RT.testBusy
RT.testBusy = function() return WT.running ~= nil or busy() end -- (the self-running tests wait for it)
local function begin(player)
    local rec, p, body, st = near(player)
    if rec == nil then return nil end
    if WT.running ~= nil then RT.say(p, "NOT RUN: the " .. WT.running .. " is still going") return nil end
    rec.gNo = nil
    HN.Stock.standBy(rec, st, body)
    HN.Goals.news(rec.id)
    return { rec = rec, player = p, st = st }
end

function WT.weather(player)
    local c = begin(player)
    if c == nil then return end
    local W = HN.Weather
    c.st.wxNew = true
    W.test = { air = -6, wind = -10, rain = 1 }
    c.at = "they never felt it"
    HN.log("WEATHER TEST: frost and hard rain for " .. Store.fullName(c.rec))
    scene(c, "WEATHER TEST", function()
        local e = c.st.wx
        if c.n == nil then
            if e == nil then return nil end
            c.at = "they stayed out in it"
            if e.roof and (W.coldLevel(c.rec) > 0 or W.wetLevel(c.rec) > 0 or c.rec.wx.cw > 5 or c.rec.wx.c < 36.8) then
                c.n, c.felt = 1, W.describe(c.rec)
                Carry.put(c.rec, Carry.read(instanceItem("Base.Jacket_Padded")))
                c.at = "they went in, but did not put the jacket on"
            end
            return nil
        end
        for _, x in ipairs(c.rec.wear or {}) do if x.t == "Base.Jacket_Padded" then return "PASS: went in (" .. tostring(c.felt) .. ") and put the jacket on" end end
        return nil
    end, function() W.test = nil end)
end

function WT.cook(player)
    local c = begin(player)
    if c == nil then return end
    if not getWorld():isHydroPowerOn() then RT.say(c.player, "COOK TEST NOT RUN: the power is off") return end
    Carry.put(c.rec, Carry.read(instanceItem("Base.Steak")))
    HN.Needs.set(c.rec, "hunger", 0.3)
    c.at = "they never put it on a stove"
    scene(c, "COOK TEST", function()
        if c.rec.pot ~= nil then c.at = "it went on the stove, but was not cooked" end
        local ck = Carry.best(c.rec, function(e) return e.t == "Base.Steak" and e.ck and 1 or nil end)
        if ck ~= nil then return "PASS: the steak is cooked" end
        return nil
    end)
end

function WT.garden(player)
    local c = begin(player)
    if c == nil then return end
    local r, body = c.rec, RT.bodies[c.rec.id]
    local def, b = HN.Places.buildingOf(body:getCurrentSquare())
    if r.home == nil then
        if def == nil then RT.say(c.player, "GARDEN TEST NOT RUN: they have no home and stand in no house") return end
        r.home = { b = b, x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()), q = 30, at = HN.Places.now() }
    end
    local what = nil
    for k, p in pairs(farming_vegetableconf.props) do if what == nil and p.seedName ~= nil and HN.Farm.growsFrom(p.seedName) == k and HN.Farm.season(k) then what = p.seedName end end
    if what == nil then RT.say(c.player, "GARDEN TEST NOT RUN: nothing is sown at this time of year") return end
    Carry.put(r, Carry.read(instanceItem(what)))
    Carry.put(r, Carry.read(instanceItem("Base.HandShovel")))
    for _ = 1, 5 do -- (a dry bed takes several litres)
        local bottle = Carry.read(instanceItem("Base.WaterBottle"))
        bottle.fl, bottle.ft, bottle.fp = bottle.fc, "Water", 0.5
        Carry.put(r, bottle)
    end
    HN.Goals.news(r.id)
    local had = #(r.beds or {})
    c.at = "no bed was dug"
    scene(c, "GARDEN TEST", function()
        for i = had + 1, #(r.beds or {}) do
            local p = HN.Farm.plant(r.beds[i])
            if p ~= nil and p.state == "plow" then c.at = "a bed was dug, but not sown" end
            if p ~= nil and p.state == "seeded" then
                c.at = "a bed was sown, but not watered"
                if not HN.Farm.dry(p) then return "PASS: a bed dug, sown and watered at " .. r.beds[i].x .. "," .. r.beds[i].y end
            end
        end
        return nil
    end)
end

return WT
