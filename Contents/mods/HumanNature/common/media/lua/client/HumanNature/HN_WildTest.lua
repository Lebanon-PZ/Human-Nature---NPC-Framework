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
        RT.say(player, "Weather and food tests NOT RUN: no survivor nearby")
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
            for _, k in ipairs({ "weather", "dress", "fire", "cook", "boil", "gen.", "forage", "farm" }) do if string.find(id, k, 1, true) == 1 or string.find(id, "." .. k, 1, true) ~= nil then return id end end
        end
        return true
    end)
    RT.say(p, "WILD TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")")
end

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
RT.testBusy = function() return WT.running ~= nil or busy() end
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

function WT.boil(player, fire)
    local c = begin(player)
    if c == nil then return end
    local title = fire and "FIRE BOIL TEST" or "BOIL TEST"
    local r, body, B, P = c.rec, RT.bodies[c.rec.id], HN.Boil, HN.Places
    if not fire and not getWorld():isHydroPowerOn() then RT.say(c.player, title .. " NOT RUN: the power is off, press the one by a fire") return end
    local def, b = P.buildingOf(body:getCurrentSquare())
    if r.home == nil then
        if def == nil then RT.say(c.player, title .. " NOT RUN: they have no home and stand in no house") return end
        r.home = { b = b, x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()), q = 30, at = P.now() }
    end
    local spot = nil
    for d = 2, 14 do
        for x = r.home.x - d, r.home.x + d do for y = r.home.y - d, r.home.y + d do
            if spot == nil and math.max(math.abs(x - r.home.x), math.abs(y - r.home.y)) == d then
                local sq = getCell():getGridSquare(x, y, 0)
                if sq ~= nil and sq:isOutside() and HN.Body.isStandable(sq) and sq:getObjects():size() <= 1 and P.standBeside(x, y, 0, r.home.x, r.home.y) ~= nil then spot = { x, y } end
            end
        end end
    end
    local face = nil
    for f in pairs((HN.Build.get("RainCollector") or { faces = {} }).faces) do face = face or f end
    if spot == nil or face == nil or HN.Build.put("RainCollector", face, spot[1], spot[2], 0, 7, c.player) == nil then RT.say(c.player, title .. " NOT RUN: no room for a barrel by the house") return end
    local barrel = nil
    local objs = getCell():getGridSquare(spot[1], spot[2], 0):getObjects()
    for i = 0, objs:size() - 1 do if objs:get(i):getFluidContainer() ~= nil then barrel = objs:get(i) end end
    if barrel == nil then RT.say(c.player, title .. " FAIL: the barrel holds no water") return end
    barrel:addFluid(FluidType.TaintedWater, 60)
    local mains, power, tap, stove = HN.Paper.mains, B.power, P.TEST.water, P.TEST.stove
    HN.Paper.mains, P.TEST.water = function() return false end, function() return false end
    if fire then
        B.power = function() return false end
        P.TEST.stove = function(o, who) return not instanceof(o, "IsoStove") and stove(o, who) end
    end
    B.reset()
    r.inv, r.places, r.pot, r.il = {}, nil, nil, nil
    for _, t in ipairs(fire and { "Base.Pot", "Base.WaterBottle", "Base.Lighter", "Base.Newspaper", "Base.Plank" } or { "Base.Pot", "Base.WaterBottle" }) do
        local e = Carry.read(instanceItem(t))
        if e.fc ~= nil then e.fl, e.ft, e.fp, e.sl = nil, nil, nil, nil end
        Carry.put(r, e)
    end
    for _ = 1, 60 do B.step() end
    HN.Goals.drop(c.st, "a test")
    HN.Needs.set(r, "thirst", 0.3)
    c.at = "they never went to the barrel"
    HN.log(title .. ": a barrel at " .. spot[1] .. "," .. spot[2] .. " for " .. Store.fullName(r))
    scene(c, title, function()
        if #HN.Cook.pots2boil(r) > 0 then c.at = "the pot was filled, but never went on a stove or a fire" end
        if r.pot ~= nil then
            c.at, c.hot = "it went on, but did not get clean", true
            local o = HN.Cook.at(r.pot)
            if o ~= nil and HN.Fire.isHearth(o) and HN.Fire.lit(o) then c.burnt = true end
        end
        if c.hot and B.clean(r) > 0 then
            c.clean = math.max(c.clean or 0, B.clean(r))
            c.at = "it was clean, but nobody drank it"
        end
        if c.clean ~= nil and HN.Needs.level(r, "thirst") == 0 then
            if r.il ~= nil then return "FAIL: they were made ill by it" end
            if fire and not c.burnt then return "FAIL: it was boiled, but on no fire" end
            return "PASS: " .. HN.round(c.clean * 10) / 10 .. " litres boiled, and a drink of it"
        end
        return nil
    end, function() HN.Paper.mains, B.power, P.TEST.water, P.TEST.stove = mains, power, tap, stove end)
end

function WT.gen(player, fetch)
    local c = begin(player)
    if c == nil then return end
    local title = fetch and "GENERATOR FETCH TEST" or "GENERATOR TEST"
    local r, body, G, P = c.rec, RT.bodies[c.rec.id], HN.Gen, HN.Places
    local def, b = P.buildingOf(body:getCurrentSquare())
    if r.home == nil then
        if def == nil then RT.say(c.player, title .. " NOT RUN: they have no home and stand in no house") return end
        r.home = { b = b, x = math.floor(body:getX()), y = math.floor(body:getY()), z = math.floor(body:getZ()), q = 30, at = P.now() }
    end
    r.gen, r.places = nil, nil
    local sq = nil
    if fetch then
        for d = 24, 40 do
            for _, s in ipairs({ { d, 0 }, { -d, 0 }, { 0, d }, { 0, -d } }) do
                local q = getCell():getGridSquare(r.home.x + s[1], r.home.y + s[2], 0)
                if sq == nil and q ~= nil and q:isOutside() and HN.Body.isStandable(q) and q:getObjects():size() <= 1 then sq = q end
            end
        end
    else sq = G.spot(r) end
    if sq == nil then RT.say(c.player, title .. " NOT RUN: no room for a generator") return end
    local e = { t = "Base.Generator_Old", c = 56, f = 0 }
    if G.put(e, sq, false) == nil then RT.say(c.player, title .. " FAIL: the game makes no generator") return end
    local power, knows, hours = HN.Boil.power, G.knows, G.hours
    HN.Boil.power, G.knows, G.hours = function() return false end, function() return true end, function() return true end
    HN.Boil.reset() G.reset()
    r.inv = {}
    local can = Carry.read(instanceItem("Base.PetrolCan"))
    can.fl, can.ft, can.fp = math.min(can.fc or 0, 6), HN.Fuel.PETROL, nil
    Carry.put(r, can)
    for _ = 1, 2 do Carry.put(r, Carry.read(instanceItem("Base.ElectronicsScrap"))) end
    if fetch then
        local x, y = sq:getX(), sq:getY()
        local sx, sy = P.standBeside(x, y, 0, r.home.x, r.home.y)
        P.remember(r, "genoff", x, y, 0, sx or x, sy or y, nil, P.now())
    end
    for _ = 1, 60 do HN.Boil.step() end
    HN.Goals.drop(c.st, "a test")
    HN.log(title .. ": a generator at " .. sq:getX() .. "," .. sq:getY() .. " for " .. Store.fullName(r))
    c.at = fetch and "they never went for it" or "they never went to it"
    scene(c, title, function()
        HN.Goals.news(r.id)
        if r.gen ~= nil then c.took, c.at = true, "it was picked up, but not set down at home" end
        local p, o = G.home(r)
        if o == nil then return nil end
        if fetch and not c.took then return nil end
        c.at = "it stands at home, condition " .. o:getCondition() .. ", " .. HN.round(o:getFuel()) .. " litres, " .. (o:isConnected() and "connected" or "not connected") .. ", not running"
        if not o:isActivated() then return nil end
        local h = getCell():getGridSquare(r.home.x, r.home.y, r.home.z)
        if h == nil or not h:haveElectricity() then c.at = "it runs, but the house has no power" return nil end
        return "PASS: condition " .. o:getCondition() .. ", " .. HN.round(o:getFuel()) .. " litres in it, running, and the house has power"
    end, function() HN.Boil.power, G.knows, G.hours = power, knows, hours end)
end

function WT.scare(player)
    local c = begin(player)
    if c == nil then return end
    local p, S = c.player, HN.Scare
    local body = RT.bodies[c.rec.id]
    S.step(HN.now())
    c.n, c.at = 0, "they never came near"
    scene(c, "JUMP SCARE TEST", function()
        local d = math.sqrt(HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()))
        if p:getEmitter():isPlaying("ZombieSurprisedPlayer") then return "FAIL: the noise plays, " .. HN.round(d) .. " tiles from them" end
        if d <= S.OURS and p:getTimeSinceLastStab() >= S.FULL then return "FAIL: the noise is ready to go off, with a survivor " .. HN.round(d) .. " tiles away" end
        if d <= S.OURS then c.n = c.n + 1 end
        if c.n < 25 then return nil end
        return "PASS: 25 looks with a survivor near, and not a sound"
    end)
end

function WT.load(player)
    local c = begin(player)
    if c == nil then return end
    local r, body, st, H = c.rec, RT.bodies[c.rec.id], c.st, HN.Health
    local far = 9
    local a, b = nil, nil
    local bx, by, bz = math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local ok = b == nil
        for i = 1, ok and far or 0 do
            local q, w = getCell():getGridSquare(bx + d[1] * i, by + d[2] * i, bz), getCell():getGridSquare(bx + d[1] * (i - 1), by + d[2] * (i - 1), bz)
            if q == nil or w == nil or not HN.Body.isStandable(q) or q:isBlockedTo(w) then ok = false break end
        end
        if ok then a, b = { bx, by }, { bx + d[1] * far, by + d[2] * far } end
    end
    if b == nil then RT.say(c.player, "LOAD TEST NOT RUN: no straight free way of " .. far .. " tiles where they stand") return end
    local inv, hp = r.inv, r.hp
    r.inv, r.hp = {}, nil
    Carry.touch(r)
    local think = HN.Goals.think
    HN.Goals.think = function() end
    HN.Goals.drop(st, "a test")
    local pace = {}
    local function leg(to) HN.Walk.go(body, r, st, to[1], to[2], bz, nil, nil, "load test") c.last = nil end
    c.leg = 1
    leg(b)
    c.at = "they did not walk"
    local function sample()
        if WT.running ~= "LOAD TEST" then return end
        local x, y, t = body:getX(), body:getY(), HN.now()
        if c.last ~= nil and t > c.last[3] then
            local v = math.sqrt(HN.dist2(x, y, c.last[1], c.last[2])) / (t - c.last[3]) * 1000
            local da, db = HN.dist2(x, y, a[1] + 0.5, a[2] + 0.5), HN.dist2(x, y, b[1] + 0.5, b[2] + 0.5)
            if da > 4 and db > 4 and v > 0.05 and r.goalX ~= nil then
                local p = pace[c.leg] or { 0, 0 }
                p[1], p[2] = p[1] + v, p[2] + 1
                pace[c.leg] = p
            end
        end
        c.last = { x, y, t }
        RT.after(0.25, sample)
    end
    scene(c, "LOAD TEST", function()
        local to = c.leg == 1 and b or a
        if HN.dist2(body:getX(), body:getY(), to[1] + 0.5, to[2] + 0.5) > 2.3 and r.goalX ~= nil then return nil end
        if pace[c.leg] == nil or pace[c.leg][2] < 3 then
            c.tries = (c.tries or 0) + 1
            if c.tries > 6 then return "NOT RUN: they do not walk the way" end
            leg(to)
            return nil
        end
        if c.leg == 1 then
            c.leg = 2
            r.inv = { { t = "Base.Plank", d = "a test load", w = Carry.limit(r) * 1.6 } }
            Carry.touch(r)
            Carry.mood(r, st)
            c.lv, c.from = Carry.level(r), H.overall(r)
            leg(a)
            return nil
        end
        local v1, v2 = pace[1][1] / pace[1][2], pace[2][1] / pace[2][2]
        local lost, got = c.from - H.overall(r), v2 / v1
        local words = "level " .. c.lv .. ": " .. HN.round(v1 * 100) / 100 .. " tiles a second, then " .. HN.round(v2 * 100) / 100 .. " (" .. HN.round(got * 100) .. " in 100), health down " .. HN.round(lost * 10) / 10
        if got > 0.93 then return "FAIL: not slowed enough, " .. words end
        if lost <= 0 then return "FAIL: it cost no health, " .. words end
        return "PASS: " .. words
    end, function() HN.Goals.think = think r.inv, r.hp = inv, hp Carry.touch(r) Carry.mood(r, st) end)
    sample()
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
    for _ = 1, 5 do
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
