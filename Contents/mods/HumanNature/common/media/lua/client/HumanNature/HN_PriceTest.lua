-- HN_PriceTest.lua (prices-plan.md): the one-press check of what things are worth (test window, Company page).
-- Debug tool: a player never runs this. It changes nothing in the world: things are made in thin air and
-- the three survivors exist on paper only.
--
-- Prices test. On the game's real things:
--   1. A butter knife, a bat, an axe and a katana, each worth more than the one before; a box of rounds holds what the game says.
--   2. The world can be read: the season, power and water, what is left of each sort of loot.
--   3. Somebody who hunts, somebody who farms, a nurse: rounds, seeds and a suture needle are worth most to the
--      right one of them.
--   4. Dying of thirst, one gives a good weapon for two bottles of water; with plenty to drink, not.
--   5. Two hundred things of all sorts: a sound price for each, and how long it took.
--  * The console has a table: everyday things, what they are worth to the three today.
--  * PASS: all of it. FAIL: which.
--
-- Call rate: on command only; a tenth of a second or so, once.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Price"

local HN = HumanNature
local RT, Price, Value, Carry, Needs, Skills = HN.RT, HN.Price, HN.Value, HN.Carry, HN.Needs, HN.Skills

local PT = {}
HN.PriceTest = PT
PT.TABLE = { "TinnedBeans", "Steak", "Potato", "WaterBottle", "Bandage", "Antibiotics", "SutureNeedle", "BaseballBat", "Axe", "Pistol", "308Box", "Hammer", "CarrotBagSeed2", "Jacket_Padded", "Bag_Schoolbag", "Battery", "CigarettePack" }

local made = 0
local function who(skills, things)
    made = made + 1
    local r = { id = "price" .. made, first = "Price", last = "Check", x = 0, y = 0, z = 0, inv = {}, sk = {}, kn = {}, tr = {},
        pe = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 50, temper = 50, pride = 50, loyalty = 50, ambition = 50, honesty = 50 }, nd = { at = Needs.now(), h = 0, t = 0, f = 0 } }
    for id, lv in pairs(skills) do for _ = 1, lv do Skills.levelUp(r, id, "test") end end
    for _, t in ipairs(things) do
        local item = instanceItem("Base." .. t)
        if item == nil then error("the game has no " .. t) end
        r.inv[#r.inv + 1] = Carry.read(item)
    end
    Carry.touch(r)
    return r
end
local function thing(t)
    local item = instanceItem("Base." .. t)
    if item == nil then error("the game has no " .. t) end
    return Carry.read(item)
end
local function two(v) return tostring(math.floor(v * 100 + 0.5) / 100) end

local function check()
    local from = made + 1
    Value.reset()
    Price.reset()
    local t0 = getTimestampMs()
    Value.tables()
    local tTables = getTimestampMs() - t0
    local function v(t) return Value.of("Base." .. t).v end
    if not (v("ButterKnife") < v("BaseballBat") and v("BaseballBat") < v("Axe") and v("Axe") < v("Katana")) then return "knife, bat, axe, katana: " .. two(v("ButterKnife")) .. ", " .. two(v("BaseballBat")) .. ", " .. two(v("Axe")) .. ", " .. two(v("Katana")) end
    local box = Value.of("Base.Bullets9mmBox")
    if box.boxN ~= 50 or box.box ~= "Base.Bullets9mm" then return "a box of 9mm rounds: " .. tostring(box.boxN) .. " of " .. tostring(box.box) end
    if Value.rare("Base.Katana") <= Value.rare("Base.Hammer") then return "the loot tables were not read" end
    local w = Value.world()
    if w.by.Ammo == nil or w.by.Food == nil or w.cold < 0 or w.cold > 1 then return "the world could not be read" end
    local hunter = who({ Aiming = 5, Trapping = 4, Butchering = 4 }, { "HuntingRifle", "308Bullets", "Steak", "Steak", "Steak" })
    local farmer = who({ Farming = 7 }, { "Potato", "Potato", "Potato", "Potato", "GardenFork" })
    local nurse = who({ Doctor = 7 }, { "Bandage", "Bandage", "Bandage", "TinnedBeans" })
    local three = { hunter, farmer, nurse }
    local function most(t, r)
        local mine = Price.of(r, thing(t))
        for _, o in ipairs(three) do if o ~= r and (Price.of(o, thing(t))) >= mine then return t .. " is not worth most to the right one: " .. two(mine) .. ", " .. two((Price.of(o, thing(t)))) end end
        return nil
    end
    local wrong = most("308Box", hunter) or most("CarrotBagSeed2", farmer) or most("SutureNeedle", nurse)
    if wrong ~= nil then return wrong end
    local dry = who({ Strength = 5 }, { "BaseballBat" })
    Needs.set(dry, "thirst", 0.95)
    local st = { ppl = {} }
    local function offer() return HN.Trade.weigh(dry, st, "price", { { e = thing("WaterBottle") }, { e = thing("WaterBottle") } }, { dry.inv[1] }) end
    local a = offer()
    if a.verdict ~= "fair" and a.verdict ~= "rich" then return "dying of thirst, a bat for two bottles: " .. a.verdict .. " (" .. two(a.gain) .. " for " .. two(a.loss) .. ")" end
    Needs.set(dry, "thirst", 0)
    for _ = 1, 5 do Carry.put(dry, thing("WaterBottle")) end
    local b = offer()
    if b.verdict ~= "short" then return "with plenty to drink, the bat for two bottles: " .. b.verdict end
    -- a good many things of all sorts
    t0 = getTimestampMs()
    local n, all, bad = 0, getScriptManager():getAllItems(), nil
    local step = math.max(1, math.floor(all:size() / 200))
    for i = 0, all:size() - 1, step do
        local s = all:get(i)
        if not s:getObsolete() and not s:isHidden() then
            local item = instanceItem(s:getFullName())
            if item ~= nil then
                local e = Carry.read(item)
                local x = Price.of(nurse, e)
                n = n + 1
                if type(x) ~= "number" or x ~= x or x < 0 or x > 500 then bad = e.t .. ": " .. tostring(x) end
            end
        end
    end
    local tAll = getTimestampMs() - t0
    if bad ~= nil then return "no sound price for " .. bad end
    for _, k in ipairs({ "price.weigh", "price.of", "price.offer", "value.tables" }) do if HN.disabled[k] then return k .. " was switched off by a fault" end end
    HN.log(Value.describe())
    for _, t in ipairs(PT.TABLE) do
        local line = "PRICE " .. t .. ":"
        for i, r in ipairs(three) do
            local x, p = Price.put(Price.book(r), thing(t), 1)
            line = line .. " " .. ({ "hunter", "farmer", "nurse" })[i] .. " " .. two(x) .. " (" .. tostring(Price.why(p, x > Value.of("Base." .. t).v)) .. ")"
        end
        HN.log(line)
    end
    for i = from, made do Needs.forget("price" .. i) Carry.forget("price" .. i) Skills.forget("price" .. i) end
    return true, n .. " things priced in " .. tAll .. " ms, the loot tables read in " .. tTables .. " ms; a bat for two bottles: " .. a.verdict .. " when dying of thirst, " .. b.verdict .. " with plenty"
end

function PT.run(player)
    player = player or getSpecificPlayer(0)
    local ok, res, more = pcall(check)
    local text = not ok and "PRICES TEST FAIL: " .. tostring(res) or res ~= true and "PRICES TEST FAIL: " .. tostring(res) or "PRICES TEST PASS: " .. more
    RT.say(player, text)
    return text
end

return PT
