-- HN_Living.lua (v0.2.104, living-plan.md L9): one self-test for needs, health and survival.
--
-- One press asks the sums of every stage of living-plan.md on made-up people, and the game
-- itself for every kind of thing those stages lean on: is an apple still food, does a tin of
-- beans still open, what does a school bag hold, can the game still roll loot into a cupboard
-- that is nowhere, what does its map say is about. After a game update this is the first
-- thing to press: what the game has changed shows here before a survivor starves of it.
--
-- Call rate: on command only ("Run all checks" and its own button). About 20 items made and
-- dropped, two cupboards rolled. Nobody real is changed.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Moods = require "HumanNature/HN_Moods"
local Health = require "HumanNature/HN_Health"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Bag = require "HumanNature/HN_Bag"
local Meal = require "HumanNature/HN_Meal"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Home = require "HumanNature/HN_Home"
local Larder = require "HumanNature/HN_Larder"
local Treat = require "HumanNature/HN_Treat"
local Ill = require "HumanNature/HN_Ill"
local Paper = require "HumanNature/HN_Paper"

local Living = {}
HN.Living = Living

local function near(a, b, tol) return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (tol or 0.01) end

function Living.selfTest(body, rec, st)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = ""
        if detail ~= nil then tail = " (" .. tostring(detail) .. ")" end
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = "living test " .. n .. " ok: " .. what .. tail
        elseif good then
            lines[#lines + 1] = "living test " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else
            lines[#lines + 1] = "living test " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")"
        end
    end
    local now = Needs.now()
    local made = 0
    local ids = {}
    local function who(h, t, f)
        made = made + 1
        local r = { id = "livingTest" .. made, first = "Test", last = "Person", tr = {}, pe = { caution = 50 }, nd = { at = now, h = h or 0, t = t or 0, f = f or 0 } }
        ids[made] = r.id
        return r
    end
    local function item(t)
        local i = instanceItem(t)
        if i == nil then error("the game has no " .. t) end
        return i
    end
    local function thing(t) return Carry.read(item(t)) end
    local units = Health.units()

    -- L2: the extremes
    step("dying of thirst takes 100 health in 100 / (0.0165 / 10) units of the wound clock, hunger five times as long", function()
        local dry, starved = 100 / (Health.PARCH * units) / 60, 100 / (Health.STARVE * units) / 60
        if not near(starved / dry, 5) or not near(dry * units * 60 * 0.00165, 100) then return dry .. ", " .. starved end
        return true, HN.round(dry * 10) / 10 .. " and " .. HN.round(starved * 10) / 10 .. " game hours here"
    end)
    -- L3: a pack
    step("food, tins, bottles and openers are known for what they are", function()
        local a, b, w, o = thing("Base.Apple"), thing("Base.TinnedBeans"), thing("Base.WaterBottle"), thing("Base.TinOpener")
        if not a.ok or a.om == nil then return "an apple is no food" end
        if b.cn == nil or not Pack.inCan(b.cn) then return "tinned beans do not open" end
        if not w.bt or w.fc == nil then return "a water bottle holds nothing" end
        if o.op ~= 1 then return "a can opener opens nothing" end
        return true, "beans fill " .. HN.round(Pack.inCan(b.cn).fill * 100) .. ", the bottle holds " .. HN.round(w.fc * 100) / 100 .. " l"
    end)
    step("every closed can on our list is still in the game, and so is what is in it", function()
        for closed, open in pairs(Pack.CANS) do
            if instanceItem(closed) == nil then return "no " .. closed end
            if not Pack.inCan(open) then return "no " .. open end
        end
        return true
    end)
    step("an apple past its day is thrown away, and one in a bottle's place is not drunk", function()
        local r = who(0.3)
        local e = thing("Base.Apple")
        e.a = e.om + 1
        Carry.put(r, e)
        if Pack.food(r) ~= nil then return "it would be eaten" end
        if Pack.drink(r, nil, now, nil, nil) ~= nil then return "it would be drunk" end
        return true
    end)
    step("each way of eating has a move", function()
        local a, s = Meal.food(item("Base.Apple")), Meal.food(item("Base.OpenBeans"))
        if a == nil or s == nil or a.move == nil or s.move == nil then return "no move" end
        return true, "apple: " .. a.move .. ", beans: " .. s.move
    end)
    -- L4: stocking up, bags
    step("someone with nothing wants to stock up, someone well supplied hardly, and less at night", function()
        local poor, rich = who(), who()
        for _ = 1, 6 do Carry.put(rich, thing("Base.CannedSardines")) end
        for _ = 1, 2 do Carry.put(rich, thing("Base.WaterBottle")) end
        for _ = 1, 2 do Carry.put(rich, thing("Base.Bandage")) end
        Carry.put(rich, thing("Base.Hammer"))
        local a, b = Stock.short(poor), Stock.short(rich)
        if not (a > 0.9 and b < a) then return a .. ", " .. b end
        return true, "short of " .. HN.round(a * 100) .. " and " .. HN.round(b * 100) .. " in 100"
    end)
    step("bags are told apart: a big hiking bag over a school bag over a satchel", function()
        local big, school, small = Bag.worth(thing("Base.Bag_BigHikingBag")), Bag.worth(thing("Base.Bag_Schoolbag")), Bag.worth(thing("Base.Bag_Satchel"))
        if not (big > school and school > small and small > 0) then return big .. ", " .. school .. ", " .. small end
        return true, HN.round(big * 10) / 10 .. ", " .. HN.round(school * 10) / 10 .. ", " .. HN.round(small * 10) / 10
    end)
    -- L5: a home
    step("home pulls at night, not by day, and never over a tired body's bed", function()
        if Home.pull(12) ~= 0 or Home.pull(23) ~= 50 or not (Home.pull(19) > 0 and Home.pull(19) < 50) then return Home.pull(12) .. ", " .. Home.pull(19) .. ", " .. Home.pull(23) end
        if Home.MOST >= Goals.NIGHT_DROWSY then return "home beats bed" end
        return true
    end)
    step("a day's food stays on them, the rest can go home", function()
        local r = who()
        for _ = 1, 12 do Carry.put(r, thing("Base.Apple")) end
        local list, sum = Larder.spare(r, now)
        local food = Pack.stock(r, now)
        if #list == 0 or #list >= 12 or food - sum < Pack.FOOD_DAY - 0.01 then return #list .. " of 12, " .. sum .. " of " .. food end
        return true, #list .. " of 12 apples"
    end)
    -- L6: treatment
    step("things to treat a wound with are known: tweezers, wipes, a suture needle, a bandage", function()
        local t, w, s, b = thing("Base.Tweezers"), thing("Base.AlcoholWipes"), thing("Base.SutureNeedle"), thing("Base.Bandage")
        if not t.mb or w.ma == nil or not s.ms or b.bp == nil then return tostring(t.mb) .. ", " .. tostring(w.ma) .. ", " .. tostring(s.ms) .. ", " .. tostring(b.bp) end
        return true
    end)
    step("a deep wound: disinfected, stitched, bandaged, in that order", function()
        local r = who()
        for _, t in ipairs({ "Base.AlcoholWipes", "Base.SutureNeedle", "Base.Bandage" }) do Carry.put(r, thing(t)) end
        r.hp, r.hpAt = { [3] = { dw = { at = now, t = 18 } } }, now
        local did = {}
        for i = 1, 3 do
            local a = Treat.choose(r)
            if a == nil then break end
            did[i] = a.kind
            if a.kind == "disinfect" then r.hp[3].al = 4 elseif a.kind == "stitch" then r.hp[3].dw, r.hp[3].st = nil, { at = now, t = 3 } end
        end
        local s = table.concat(did, ", ")
        if s ~= "disinfect, stitch, bandage" then return s end
        return true
    end)
    -- L7: being ill
    step("poison and sickness: 30 of poison is a Fever in the end, and it passes", function()
        local p, f = Ill.run(30, 0, 30000)
        local _, later = Ill.run(30, 0, 30000 + 100 / Ill.EASES)
        if p > 0.001 or not near(f, 100, 0.1) or later > 0.1 then return p .. ", " .. f .. ", " .. later end
        return true, "worst after " .. HN.round(30000 / units / 60 * 10) / 10 .. " game hours, over after " .. HN.round((30000 + 100 / Ill.EASES) / units / 60 * 10) / 10
    end)
    step("raw meat is risky and an apple is not; nobody takes the risk who does not have to", function()
        local r = who(0.5, 0.5)
        if not Places.riskyFood(item("Base.Steak")) or Places.riskyFood(item("Base.Apple")) or Places.goodFood(item("Base.Steak")) then return "told apart wrongly" end
        if Ill.inFood(r, Ill.read(item("Base.Steak"))) ~= Ill.RAW then return "no poison in raw meat" end
        if Ill.dares(r, "hunger", now) or not Ill.dares(who(0.9, 0.9), "thirst", now) then return "the wrong ones dare" end
        return true
    end)
    -- L8: far away
    step("the game still rolls its loot into a cupboard that is nowhere", function()
        local plan, items = Paper.plan({ "kitchen", "bathroom", "bedroom" }), 0
        if #plan == 0 then return "no cupboards in a kitchen" end
        for i = 1, #plan do items = items + #Paper.open(plan[i], false) end
        if #plan > Paper.BOXES then return #plan .. " cupboards" end
        return true, items .. " things in " .. #plan .. " cupboards"
    end)
    step("the map can be asked for houses that are not loaded", function()
        local r = who()
        r.x, r.y, r.z = math.floor(body:getX()), math.floor(body:getY()), 0
        local h, d = Paper.house(r, "supplies")
        if h == false then return "there is no map to ask" end
        if h == nil then return true, "none within " .. Paper.REACH[#Paper.REACH] .. " tiles" end
        return true, "the nearest is " .. HN.round(d) .. " tiles away, " .. h.n .. " rooms"
    end)
    step("the taps: running or not is known", function()
        local on = Paper.mains()
        if type(on) ~= "boolean" then return tostring(on) end
        return true, on and "the water is on" or "the water is off"
    end)
    step(Store.fullName(rec) .. "'s own life can be told", function()
        local parts = { Needs.describe(rec, now), Health.describe(rec, now), "carries " .. Carry.tenths(Carry.load(rec)) .. " of " .. Carry.limit(rec) }
        if rec.home ~= nil then parts[#parts + 1] = "home at " .. rec.home.x .. "," .. rec.home.y end
        return true, table.concat(parts, "; ")
    end)
    for i = 1, #ids do
        Needs.forget(ids[i])
        Carry.touch({ id = ids[i] })
    end
    lines[#lines + 1] = "LIVING TEST: " .. ok .. " of " .. n .. " OK (" .. Store.fullName(rec) .. ")"
    return lines
end

return Living
