-- Human Nature: weather and food (weather-food-plan.md). Desk checks for HN_Weather and what follows it.
-- Run from the HumanNature folder: lua5.1 tests/test_weatherfood.lua (about a second)
-- (PZ_SKILL = the pz skill folder; HN_LUA = another media/lua folder for break-it checks)

local H = dofile((os.getenv("PZ_SKILL") or "C:/Users/josep/.claude/skills/pz") .. "/scripts/kahlua_harness.lua")
local LUA = os.getenv("HN_LUA") or "Contents/mods/HumanNature/common/media/lua"
package.path = LUA .. "/shared/?.lua;" .. LUA .. "/client/?.lua;" .. package.path
local expect = H.expect
local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.01) end

---------------------------------------------------------------------------
-- a small world
---------------------------------------------------------------------------
local ms, hours = 1000000, 100
function getTimestampMs() return ms end
local W = { air = 15, wind = nil, rain = 0, inside = false }
function getGameTime() return { getWorldAgeHours = function() return hours end, getTimeOfDay = function() return hours % 24 end, getMinutesPerDay = function() return W.day or 60 end, getMonth = function() return W.month or 4 end, getWorldAgeDaysSinceBegin = function() return hours / 24 end } end
GameTime = { getInstance = getGameTime }
function getClimateManager()
    return H.java("ClimateManager", { getTemperature = function() return W.air end, getRainIntensity = function() return W.rain end, isRaining = function() return W.rain > 0 end,
        getAirTemperatureForCharacter = function(_, b, wind) if wind then return W.wind or W.air end return W.air end })
end
function ZombRand(a, b) if b ~= nil then return a end return 0 end
function getText(k) return k end
IsoFlagType, IsoDirections, ItemTag = { bed = "bed", solidfloor = "solidfloor" }, { S = "S" }, setmetatable({}, { __index = function(_, k) return k end })
CharacterTrait = ItemTag
ModData = { getOrCreate = function() return {} end }
local function list(t) return { clear = function() for i = #t, 1, -1 do t[i] = nil end end, size = function() return #t end, get = function(_, i) return t[i + 1] end, add = function(_, v) t[#t + 1] = v end, remove = function(_, v) for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end end, isEmpty = function() return #t == 0 end, raw = t } end
W.list = list
local ALL = { "Torso_Upper", "Torso_Lower", "UpperArm_L", "UpperArm_R", "ForeArm_L", "ForeArm_R" }
W.items = {
    ["Base.Tshirt"] = { i = 0.1, w = 0.05, on = { "Torso_Upper", "Torso_Lower", "UpperArm_L", "UpperArm_R" } },
    ["Base.Jeans"] = { i = 0.25, w = 0.2, on = { "Groin", "UpperLeg_L", "UpperLeg_R", "LowerLeg_L", "LowerLeg_R" } },
    ["Base.Shoes"] = { i = 0.45, w = 0.3, on = { "Foot_L", "Foot_R" } },
    ["Base.Padded"] = { i = 0.95, w = 0.95, r = 0.6, on = ALL, loc = "base:jackethat_bulky", kg = 3 },
    ["Base.Denim"] = { i = 0.3, w = 0.3, r = 0.1, on = ALL, loc = "base:jacket", kg = 2 },
    ["Base.Helmet"] = { i = 1, w = 1, on = { "Head" }, loc = "base:fullhat" },
    ["Base.Beanie"] = { i = 0.6, w = 0.3, on = { "Head" }, loc = "base:hat", kg = 0.1 },
    ["Base.Poncho"] = { i = 0.1, w = 0.75, r = 1, on = { "Head", "Neck", unpack(ALL) } },
}
W.items["Base.Lighter"] = { class = "Thing", tag = "START_FIRE", uses = 2, kg = 0.1 }
W.items["Base.Newspaper"] = { class = "Thing", fuel = 10, tinder = true, kg = 0.2 }
W.items["Base.Plank"] = { class = "Thing", fuel = 120, kg = 3 }
ISCampingMenu = { isValidFuel = function(i) return (W.items[i:getFullType()] or {}).fuel ~= nil end, isValidTinder = function(i) return (W.items[i:getFullType()] or {}).tinder == true end,
    getFuelDurationForItem = function(i) return W.items[i:getFullType()].fuel end }
W.order = { "base:tshirt", "base:sweater", "base:jacket", "base:jackethat_bulky", "base:hat" }
BodyLocations = { getGroup = function() return { isExclusive = function(_, a, b) return a == "base:jacket" and b == "base:jackethat_bulky" end,
    indexOf = function(_, l) for i, x in ipairs(W.order) do if x == l then return i end end return 0 end } end }
-- food, cooking the way the game does it: W.cook(minutes) moves it on
W.items["Base.Steak"] = { hung = -0.3, raw = true, cook = 20, burn = 50, kg = 0.5, om = 4 }
W.items["Base.Apple"] = { hung = -0.15, kg = 0.2, om = 8 }
W.items["Base.Dough"] = { hung = -0.15, raw = true, cook = 10, burn = 30, kg = 0.3, om = 4, into = "Base.Bread" }
W.items["Base.Bread"] = { hung = -0.4, kg = 0.3, om = 6 }
function W.food(t, d)
    local f = { age = 0, hung = d.hung, cooked = d.done == true, burnt = false, t = 0 }
    local it
    it = H.java("Food", { getCategory = function() return "Food" end, isIsCookable = function() return d.cook ~= nil end, getMinutesToCook = function() return d.cook or 0 end, isCooked = function() return f.cooked end, setCooked = function(_, v) f.cooked = v end,
        isBurnt = function() return f.burnt end, isbDangerousUncooked = function() return d.raw == true end, isFrozen = function() return d.frozen == true end, isRotten = function() return f.age >= d.om end, isPoison = function() return false end, isSpice = function() return false end, isAlcoholic = function() return false end,
        getHungChange = function() return f.hung end, getHungerChange = function() return f.hung end, setHungChange = function(_, v) f.hung = v end, getAge = function() return f.age end, setAge = function(_, v) f.age = v end, getOffAge = function() return d.om / 2 end, getOffAgeMax = function() return d.om end,
        getThirstChange = function() return 0 end, getUnhappyChange = function() return 0 end, getCustomEatSound = function() return nil end, getScriptItem = function() return nil end, getEatType = function() return nil end, getCustomMenuOption = function() return nil end,
        getFullType = function() return t end, getType = function() return (string.gsub(t, "^Base.", "")) end, getDisplayName = function() return (string.gsub(t, "^Base.", "")) end, getActualWeight = function() return d.kg end, getCondition = function() return 10 end, getConditionMax = function() return 10 end,
        isCanBandage = function() return false end, getDigType = function() return nil end, IsDrainable = function() return false end, getMaxAmmo = function() return 0 end, getWorldItem = function() return nil end, getFluidContainer = function() return nil end, hasTag = function() return false end, getCurrentUses = function() return 1 end })
    rawset(it, "f", f) rawset(it, "d", d)
    return it
end
function W.box(kind, items)
    local c = { list = items or {}, power = true }
    c.c = H.java("ItemContainer", { getType = function() return kind end, getItems = function() return list(c.list) end, contains = function(_, i) for _, x in ipairs(c.list) do if x == i then return true end end return false end,
        AddItem = function(_, i) c.list[#c.list + 1] = i end, DoRemoveItem = function(_, i) for k = #c.list, 1, -1 do if c.list[k] == i then table.remove(c.list, k) end end end, setDrawDirty = function() end, isPowered = function() return c.power end, isExplored = function() return true end,
        getCapacity = function() return 15 end, getCapacityWeight = function() return 0 end, isItemAllowed = function() return true end, getContainerPosition = function() return nil end,
        getItemsFromCategory = function() local o = {} for _, x in ipairs(c.list) do if x.__class == "Food" then o[#o + 1] = x end end return list(o) end })
    return c
end
function W.stove()
    local s = { on = false, box = W.box("stove") }
    s.obj = H.java("IsoStove", { isMicrowave = function() return false end, isBroken = function() return false end, getContainer = function() return s.box.c end, Activated = function() return s.on end, Toggle = function() s.on = not s.on end, PlayToggleSound = function() end, getX = function() return 11 end, getY = function() return 10 end, getZ = function() return 0 end,
        getSquare = function() return true end, getProperties = function() return nil end, getContainerCount = function() return 1 end, getContainerByIndex = function() return s.box.c end, getName = function() return nil end })
    s.cook = function(min)
        if not s.on then return end
        for k = #s.box.list, 1, -1 do
            local x = s.box.list[k]
            x.f.t = x.f.t + min
            if x.d.cook ~= nil and x.f.t > x.d.cook then
                if x.d.into ~= nil then table.remove(s.box.list, k) local n = W.food(x.d.into, W.items[x.d.into]) n.f.cooked = true s.box.list[#s.box.list + 1] = n
                else x.f.cooked = true end
            end
            if x.d.burn ~= nil and x.f.t > x.d.burn then x.f.burnt, x.f.cooked = true, false end
        end
    end
    return s
end
W.power = true
function getWorld() return { isHydroPowerOn = function() return W.power end, getMetaGrid = function() return nil end } end
ItemPicker = { updateOverlaySprite = function() end }
function instanceItem(t)
    local d = W.items[t]
    if d == nil then return nil end
    return W.make(t, d)
end
function W.make(t, d)
    local it
    if d.hung ~= nil then return W.food(t, d) end
    it = H.java(d.class or "Clothing", { getInsulation = function() return d.i end, getWindresistance = function() return d.w end, getWaterResistance = function() return d.r or 0 end,
        getCoveredParts = function() return list(d.on or {}) end, getBodyLocation = function() return d.loc or "base:tshirt" end, getActualWeight = function() return d.kg or 1 end, getCondition = function() return 10 end, getConditionMax = function() return 10 end,
        isCanBandage = function() return false end, getDigType = function() return d.dig end, IsDrainable = function() return false end, setCurrentUses = function() end, getType = function() return (string.gsub(t, "^Base.", "")) end, getCurrentUses = function() return d.uses or 1 end, getMaxAmmo = function() return 0 end, getWorldItem = function() return d.wio end, getItemType = function() return t end, getFluidContainer = function() return nil end, hasTag = function(_, k) return d.tag == k end,
        getVisual = function() return { getItemType = function() return t end, getTextureChoice = function() return 1 end, getBaseTexture = function() return 1 end, getTint = function() return nil end, setTextureChoice = function() end, setBaseTexture = function() end } end, getFullType = function() return t end, getDisplayName = function() return d.name or t end })
    return it
end

for _, m in ipairs({ "Core", "Store", "Runtime" }) do require("HumanNature/HN_" .. m) end
local HN = HumanNature
HN.Fight.showHeld = function() end -- (what is in their hands has its own checks)
HN.Grey.exact = true
local We, G, S, N, He = HN.Weather, HN.Goals, HN.Store, HN.Needs, HN.Health
expect(We ~= nil, "HN_Weather loads with the rest of the mod")
for id in pairs(HN.disabled) do expect(false, "nothing is switched off by loading: " .. id) end

local recs = {}
S.get = function(id) return recs[id] end
S.records = function() return recs end
S.fullName = function(r) return r.first .. " " .. r.last end
local n = 0
local function person(t)
    n = n + 1
    local r = { id = "wf" .. n, first = "Mara", last = "Hale" .. n, tr = {}, pe = { caution = 50 }, nd = { at = N.now(), h = 0, t = 0, f = 0 }, x = 10, y = 10, z = 0 }
    for k, v in pairs(t or {}) do r[k] = v end
    recs[r.id] = r
    return r
end
local function env(t) local e = { air = 15, rain = 0, roof = false, work = 1.5 } for k, v in pairs(t) do e[k] = v end e.wind = e.wind or e.air return e end
local function after(r, h, e) local t = N.now() We.ensure(r, t) We.advance(r, t + h * 60, e) r.wx.at = t return r.wx end

---------------------------------------------------------------------------
-- W1: the sums
---------------------------------------------------------------------------
-- the numbers are the game's own 17-part sum, worked out part by part outside the game
do
    local dressed = We.together({ We.garment("Base.Tshirt"), We.garment("Base.Jeans"), We.garment("Base.Shoes") })
    local coat = We.together({ We.garment("Base.Tshirt"), We.garment("Base.Jeans"), We.garment("Base.Shoes"), We.garment("Base.Padded") })
    expect(coat.i > dressed.i + 0.3 and coat.r > 0.2, "a padded jacket keeps out more cold and some rain (" .. dressed.i .. " to " .. coat.i .. ", rain " .. coat.r .. ")")
    local function core(clo, air, wet, work, h)
        local r = person({ clo = { i = clo, w = clo * 0.4, r = 0 } })
        We.ensure(r, N.now())
        r.wx.w, r.wx.cw = wet, 0
        local e, now = env({ air = air, work = work }), N.now()
        for _ = 1, h * 60 do r.wx.w = wet We.step(r, r.wx, e, 120, 0, 0) end
        return r.wx.c, r
    end
    expect(near(core(0, 22, 0, 1.5, 3), 36.6, 0.1), "bare in a warm room: 36.6, as the game's sum")
    expect(near(core(0, 0, 0, 1.5, 4), 25.0, 1), "bare at 0 degrees for four hours: 25, as the game's")
    expect(near(core(0, 10, 100, 1.5, 4), 28.3, 1), "bare and drenched at 10: 28, as the game's")
    expect(near(core(0.22, 5, 0, 3.1, 4), 36.2, 0.2), "a summer shirt at 5 degrees, walking: 36.2, only Chilly")
    expect(core(0.22, 5, 0, 1.5, 2) < core(0.83, 5, 0, 1.5, 2) - 1, "standing still in it is another matter, and a jumper and a coat help")
    expect(near(core(0.83, 40, 0, 1.5, 4), 37.45, 0.15), "40 degrees standing: warm, not ill")
    local full = { at = 1e9, h = 0, t = 0, f = 0 }
    local a, b = person({ nd = full }), person({ nd = full })
    local e = env({ air = 2, rain = 0.5 })
    after(a, 5, e)
    for _ = 1, 300 do local t = N.now() We.ensure(b, t) b.wx.at = t - 1 We.advance(b, t, e) end
    expect(near(a.wx.c, b.wx.c, 0.05) and near(a.wx.cw, b.wx.cw, 0.5), "five hours in one go is the same as minute by minute (" .. a.wx.c .. ", " .. b.wx.c .. ")")
end
do -- rain
    local r, p = person({}), person({ clo = { i = 0.4, w = 0.5, r = 1 } })
    local e = env({ rain = 1 })
    after(r, 0.5, e)
    expect(near(r.wx.cw, 54, 1) and r.wx.w < 5, "half an hour of the hardest rain: clothes half soaked, skin hardly (" .. r.wx.cw .. ")")
    after(r, 1, e)
    expect(We.wetLevel(r) == 2 and r.wx.cw == 100, "another hour: Wet to the skin")
    after(p, 1.5, e)
    expect(p.wx.cw == 0 and p.wx.w == 0, "a poncho all over: dry")
    after(r, 3, env({ air = 22, roof = true }))
    expect(r.wx.cw == 0 and r.wx.w == 0, "three hours in a warm room: dry again")
    local c = person({})
    after(c, 1.5, e)
    after(c, 3, env({ air = 0, roof = true }))
    expect(c.wx.cw > 60, "at 0 degrees hardly anything dries (" .. c.wx.cw .. ")")
end
do -- a cold
    local r, tough = person({}), person({ tr = { "base:outdoorsman" } })
    local e = env({ air = 0, rain = 0.6 })
    local hrs = 0
    while r.wx == nil or r.wx.cs == nil and hrs < 40 do after(r, 0.25, e) hrs = hrs + 0.25 end
    expect(r.wx.cs ~= nil and hrs > 0.5 and hrs < 12, "wet and freezing they catch a cold (" .. hrs .. " h)")
    after(tough, hrs, e)
    expect(tough.wx.cs == nil, "an outdoorsman not in that time")
    r.wx.cs, r.wx.w, r.wx.cw, r.wx.c = 50, 0, 0, 37
    after(r, 0.3, env({ air = 22, roof = true }))
    expect(r.wx.cs < 40, "warm, dry, fed and under a roof it gets better")
    r.wx.cs = 50
    after(r, 0.3, env({ air = 22 }))
    expect(r.wx.cs > 55, "out of doors it gets worse")
    r.wx.cs, r.wx.w, r.wx.cw = 50, 60, 100
    after(r, 0.1, env({ air = 22, roof = true }))
    expect(r.wx.cs > 50, "nor does it get better in wet things, even indoors")
    r.wx.cs, r.wx.w, r.wx.cw = 1, 0, 0
    after(r, 0.5, env({ air = 22, roof = true }))
    expect(r.wx.cs == nil, "and in the end it is over")
    local m = person({})
    after(m, 24, env({ air = 15 }))
    expect(m.wx.cs == nil, "nobody catches one from an ordinary cool day")
end
do -- harm
    local dead
    He.onZero = function(r, why) dead = why end
    local r = person({ clo = { i = 0, w = 0, r = 0 } })
    after(r, 2.5, env({ air = -15 }))
    expect(We.coldLevel(r) == 4 and r.wx.d > 0.1 and r.wx.d < 1, "undressed in hard frost for two and a half hours: Hypothermia, and it does harm (" .. r.wx.d .. ")")
    We.tell(r, r.wx)
    after(r, 6, env({ air = -15 }))
    expect(r.wx.d == 1 and We.tell(r, r.wx) == true and dead == "of the cold" and r.dead, "in the end it kills")
    local s = person({ clo = { i = 0, w = 0, r = 0 } })
    after(s, 24, env({ air = 2, roof = true }))
    expect(s.wx.d == 0, "over freezing it kills nobody")
    s.wx.d = 0.5
    expect(near(He.overall(s), 50, 0.01), "the harm shows in their health")
    expect(He.walkPace(s) <= 0.33, "and they can hardly walk")
    after(s, 2, env({ air = 30, roof = true }))
    expect(s.wx.d == 0 and near(He.overall(s), 100, 0.01), "warm again, it is gone")
    He.onZero = nil
end

---------------------------------------------------------------------------
-- W1: with a body, news and the goal
---------------------------------------------------------------------------
local function square(x, y, t)
    t = t or {}
    return { getX = function() return x end, getY = function() return y end, getZ = function() return 0 end, isInARoom = function() return W.inside end, isOutside = function() return not W.inside end,
        getRoom = function() return nil end, getBuilding = function() return nil end, getObjects = function() return list(t.objs or {}) end, getWorldObjects = function() return list({}) end, isFree = function() return true end, isBlockedTo = function() return false end }
end
local function bodyOf(r, worn)
    local iv = {}
    for i, t in ipairs(worn or { "Base.Tshirt", "Base.Jeans", "Base.Shoes" }) do iv[i] = { getItemType = function() return t end } end
    local vars = {}
    local b = { getX = function() return r.x + 0.5 end, getY = function() return r.y + 0.5 end, getZ = function() return 0 end, getItemVisuals = function() return b0 end, vars = vars, iv = iv,
        setVariable = function(_, k, v) vars[k] = v end, setPrimaryHandItem = function() end, setSecondaryHandItem = function() end, getPrimaryHandItem = function() return nil end, getSecondaryHandItem = function() return nil end, getVariableBoolean = function() return true end, getCurrentSquare = function() return square(r.x, r.y) end, resetModelNextFrame = function() vars.reset = (vars.reset or 0) + 1 end, faceLocationF = function() end,
        getEmitter = function() return { playSound = function(_, s) vars.sound = s return 1 end, stopOrTriggerSound = function() end, isPlaying = function() return true end } end }
    b.getItemVisuals = function() return list(iv) end
    HN.RT.bodies[r.id] = b
    return b
end
do
    H.clear()
    local r = person({})
    local b = bodyOf(r, { "Base.Tshirt", "Base.Jeans", "Base.Shoes", "Base.Padded" })
    local st = HN.RT.walkState(r.id)
    We.reset()
    We.minute()
    expect(r.clo ~= nil and r.clo.i > 0.4 and st.wx ~= nil and not st.wx.roof, "once a game minute: their clothes and the weather where they stand are read")
    local at = r.wx.at
    We.minute()
    expect(r.wx.at == at, "nothing more until the next game minute")
    W.rain, W.air = 1, 5
    for _ = 1, 70 do hours = hours + 1 / 60 We.minute() end
    expect(H.logged("Mara Hale%d+ is Moist") or H.logged("is Moodles_Wet_lvl1"), "getting wet is news")
    expect(We.score(r, st, HN.Places.now(), 10, 10) > 20, "out in the rain they want to go in (" .. We.score(r, st, HN.Places.now(), 10, 10) .. ")")
    local dry = HN.Stock.score(r, st, HN.Places.now(), 10, 10, 0)
    We.ON = false
    expect(HN.Stock.score(r, st, HN.Places.now(), 10, 10, 0) > dry, "and put off going out for supplies")
    We.ON = true
    W.inside = true
    hours = hours + 1 / 60
    We.minute()
    expect(We.score(r, st, HN.Places.now(), 10, 10) == 0, "indoors they do not go looking for a roof")
    st.goal = { name = "shelter", goal = G.byName.shelter }
    expect(We.score(r, st, HN.Places.now(), 10, 10) > 20, "but having gone in, they stay while it rains")
    local g = st.goal
    G.byName.shelter.prepare(b, r, st, g, true)
    expect(G.byName.shelter.use(b, r, st, g, true, HN.Places.now()) == false, "waiting")
    expect(type(G.byName.shelter.use(b, r, st, g, true, HN.Places.now() + We.STAY_H * 60 + 1)) == "string", "not for ever")
    W.rain, W.air = 0, 22
    for _ = 1, 240 do hours = hours + 1 / 60 We.minute() end
    expect(type(G.byName.shelter.use(b, r, st, g, true, HN.Places.now())) == "string" and r.gNo.shelter ~= nil, "dry, and the rain over: out again")
    st.goal, r.gNo, W.inside, W.rain, W.air = nil, nil, false, 0, 15
    hours = hours + 1 / 60
    We.minute()
    expect(We.score(r, st, HN.Places.now(), 10, 10) == 0, "on a fair day nobody looks for shelter")
    r.places = { { k = "roof", x = 1, y = 1 }, { k = "water", x = 2, y = 2 } }
    We.score(r, st, HN.Places.now(), 10, 10)
    expect(#r.places == 1 and r.places[1].k == "water", "a roof they stood under does not push out the taps they know")
    -- no in and out of the door
    W.inside, r.wx.c, r.wx.w, r.wx.cw = true, 36.55, 0, 0
    st.goal = { name = "shelter", goal = G.byName.shelter, stage = "use" }
    st.wx.roof = true
    expect(We.score(r, st, HN.Places.now(), 10, 10) >= 14, "just over Chilly is no reason to go out again")
    r.wx.c = 36.8
    expect(We.score(r, st, HN.Places.now(), 10, 10) == 0, "warm is")
    W.inside, r.wx.c = false, 34
    expect(G.byName.shelter.use(b, r, st, { till = 1e9 }, true, 1) == nil, "beside the house is not in it")
    st.goal, st.wx.roof, r.wx.c = nil, false, 37
    -- with others
    r.party = {}
    r.wx.c = 34
    expect(G.mayHook(r, st, G.byName.shelter) == false, "with others they stay with them")
    r.wx.c = 29
    expect(G.mayHook(r, st, G.byName.shelter) == true, "but not when it is Freezing")
    r.wx.c = 40.5
    expect(G.mayHook(r, st, G.byName.shelter) == true, "nor Sunstruck")
    r.wx.c = 37
    r.party = nil
    -- sneezing
    local kinds = {}
    HN.Sound.coughNow = function(_, _, _, _, k) kinds[#kinds + 1] = k end
    r.wx.cs = 50
    local now = 5000000
    for i = 0, 60 do HN.Sound.cough(b, r, st, now + i * 1000) end
    expect(#kinds >= 4 and #kinds <= 6 and kinds[1] == "sneeze", "with the Sniffles they sneeze every ten seconds or so, as a player does (" .. #kinds .. " a minute)")
    HN.RT.bodies[r.id] = nil
end
do -- far away
    local r = person({})
    W.air = -20
    for _ = 1, 48 do hours = hours + 1 We.paper(r.id) end
    expect(r.wx.c >= 27 and not r.dead, "far away in hard frost they get no colder than Freezing: nobody dies of it unseen")
    W.air = 15
end
---------------------------------------------------------------------------
-- W2: dressing for it
---------------------------------------------------------------------------
do
    local D, C, St = HN.Dress, HN.Carry, HN.Stock
    local floor = {}
    HN.Bag.leave = function(_, l) for _, e in ipairs(l) do floor[#floor + 1] = e.t end end
    local r = person({})
    local b = bodyOf(r, { "Base.Denim", "Base.Tshirt", "Base.Jeans", "Base.Shoes" })
    local st = HN.RT.walkState(r.id)
    local function types() local t = {} for i, v in ipairs(b.iv) do t[i] = string.gsub(v:getItemType(), "Base.", "") end return table.concat(t, " ") end
    We.test = { air = 18 }
    We.look(b, r)
    local function would(t) return C.wants(r, st, W.make(t, W.items[t])) end
    expect(would("Base.Padded") == false and St.have(r).warm == nil, "on a mild day nobody wants a winter coat")
    We.test = { air = -5 }
    expect(would("Base.Padded") and would("Base.Beanie") and St.have(r).warm ~= nil, "in frost they do, and a hat, and are short of warm clothes")
    expect(not would("Base.Helmet") and not would("Base.Tshirt"), "nobody wears a crash helmet for warmth, or a second shirt under the first")
    expect(not would("Base.Denim"), "nor a jacket no better than theirs")
    local _, v1 = St.weigh(r, st, W.make("Base.Padded", W.items["Base.Padded"]))
    local _, v2 = St.weigh(r, st, W.make("Base.Beanie", W.items["Base.Beanie"]))
    expect(v1 > v2, "the coat before the hat (" .. v1 .. ", " .. v2 .. ")")
    C.put(r, C.read(W.make("Base.Padded", W.items["Base.Padded"])))
    expect(r.inv[1].gm == true and not would("Base.Padded"), "one in the bag is enough")
    local w0, i0 = C.load(r), r.clo.i
    local now = 9000000
    expect(D.step(b, r, st, now) == true and st.dress ~= nil and b.vars.HNMeal == "wear", "standing about, they put it on, and it shows")
    expect(D.step(b, r, st, now + 500) == true and #r.inv == 1, "it takes a second")
    D.step(b, r, st, now + 1100)
    expect(#r.inv == 0 and r.wear[1].t == "Base.Padded" and b.vars.HNMeal == "", "on")
    expect(types() == "Tshirt Jeans Shoes Padded" and r.bare["Base.Denim"] and floor[1] == "Base.Denim", "in place of the denim jacket, over the shirt; the old one is on the floor (" .. types() .. ")")
    expect(r.clo.i > i0 + 0.2, "and it is warmer (" .. i0 .. " to " .. r.clo.i .. ")")
    expect(near(w0, 3) and near(C.load(r), 0.9), "worn, a coat of 3 kilos weighs 0.9")
    -- built again: first clothes from the game, theirs over them
    local b2 = bodyOf(r, { "Base.Denim", "Base.Tshirt", "Base.Jeans", "Base.Shoes" })
    D.shownOn[r.id] = nil
    D.show(b2, r)
    b = b2
    We.ensure(r, N.now())
    expect(types() == "Tshirt Jeans Shoes Padded", "back after you were away: dressed the same (" .. types() .. ")")
    D.show(b2, r)
    expect(types() == "Tshirt Jeans Shoes Padded", "shown twice is not worn twice")
    -- not while busy
    C.put(r, C.read(W.make("Base.Beanie", W.items["Base.Beanie"])))
    st.fleeing = true
    expect(D.step(b, r, st, now + 200000) == false and st.dress == nil, "nobody fiddles with a hat while running from zombies")
    st.fleeing = nil
    D.step(b, r, st, now + 300000)
    expect(b.vars.HNMeal == "wearhead", "a hat has its own move")
    st.fleeing = true
    D.step(b, r, st, now + 300100)
    expect(st.dress == nil and #r.inv == 1 and #r.wear == 1, "a fright breaks it off, and the hat is still in the bag")
    st.fleeing = nil
    D.step(b, r, st, now + 400000) D.step(b, r, st, now + 402000)
    expect(#r.wear == 2 and types() == "Tshirt Jeans Shoes Padded Beanie", "then it goes on")
    -- too warm
    We.test = { air = 25 }
    D.step(b, r, st, now + 600000) D.step(b, r, st, now + 602000)
    expect(#r.wear == 1 and r.wear[1].t == "Base.Beanie" and r.inv[1].t == "Base.Padded", "a warm day: the coat comes off and into the bag")
    expect(D.choose(r) ~= "on", "and does not go straight on again")
    -- never on and off and on: whatever the day, once they have chosen they leave it
    We.ensure(r, N.now())
    for air = -5, 25, 2 do
        r.inv, r.wear, r.bare, r.warmTill = {}, nil, nil, nil
        b = bodyOf(r, { "Base.Tshirt", "Base.Jeans", "Base.Shoes" })
        D.shownOn[r.id], st.worn = nil, nil
        We.look(b, r)
        We.test, r.wx.c = { air = air }, 37
        C.put(r, C.read(W.make("Base.Padded", W.items["Base.Padded"])))
        local n = 0
        for _ = 1, 10 do
            local what, e = D.choose(r)
            if what == "on" then D.putOn(b, r, st, e) n = n + 1 elseif what == "off" then D.takeOff(b, r, st, e) n = n + 1 end
        end
        if n > 1 then expect(false, "at " .. air .. " degrees the coat goes on and off " .. n .. " times") end
    end
    r.inv, r.wear, r.wx.c = {}, {}, 38
    We.test = { air = 5 }
    C.put(r, C.read(W.make("Base.Padded", W.items["Base.Padded"])))
    expect(D.choose(r) == nil, "too hot from running, nobody puts a coat on, even in the cold")
    r.wx.c = 37
    expect(D.choose(r) == nil, "nor straight after")
    r.wx.c = 36
    expect(D.choose(r) == "on", "but when they are Chilly")
    r.wx.c, r.warmTill = 37, nil
    st.goal = { name = "shelter", goal = G.byName.shelter, stage = "use", useAt = 1 }
    st.dressAt = nil
    expect(D.step(b, r, st, now + 5000000) == true, "waiting under a roof they put on what they have")
    D.stop(st)
    st.goal = nil
    -- a better one in place of one they put on themselves
    r.inv, r.wear, r.bare, floor[1] = {}, { C.read(W.make("Base.Denim", W.items["Base.Denim"])) }, nil, nil
    b = bodyOf(r, { "Base.Tshirt", "Base.Jeans" })
    D.shownOn[r.id], st.worn = nil, nil
    D.show(b, r) We.look(b, r)
    We.test = { air = -5 }
    C.put(r, C.read(W.make("Base.Padded", W.items["Base.Padded"])))
    D.putOn(b, r, st, r.inv[1])
    expect(#r.wear == 1 and r.wear[1].t == "Base.Padded" and r.bare == nil and floor[1] == "Base.Denim" and types() == "Tshirt Jeans Padded", "a jacket they found themselves gives way to a better one, once (" .. types() .. ")")
    We.test = nil
    HN.RT.bodies[r.id] = nil
end

---------------------------------------------------------------------------
-- W3: a fire
---------------------------------------------------------------------------
do
    local F, C, St = HN.Fire, HN.Carry, HN.Stock
    local function hearth()
        local f = { fuel = 0, on = false }
        f.obj = H.java("IsoFireplace", { getFuelAmount = function() return f.fuel end, addFuel = function(_, n) f.fuel = f.fuel + n end, hasFuel = function() return f.fuel > 0 end, isLit = function() return f.on end,
            turnOn = function() f.on = true end, getName = function() return nil end, getX = function() return 11 end, getY = function() return 10 end, getZ = function() return 0 end })
        return f
    end
    local r = person({ nd = { at = 1e9, h = 0, t = 0, f = 0 } })
    local b = bodyOf(r)
    local st = HN.RT.walkState(r.id)
    local function give(t) C.put(r, C.read(W.make(t, W.items[t]))) end
    local function would(t) return C.wants(r, st, W.make(t, W.items[t])) end
    We.test = { air = 20 }
    expect(would("Base.Lighter") and not would("Base.Plank") and St.have(r).fire == nil, "a lighter is worth having any day, planks not in summer")
    We.test = { air = 0 }
    expect(would("Base.Plank") and would("Base.Newspaper") and St.have(r).fire ~= nil, "in the cold so is something to burn")
    give("Base.Lighter")
    expect(not would("Base.Lighter"), "one lighter is enough")
    r.wx, W.inside = nil, true
    We.ensure(r, N.now()).c = 34
    We.reset() We.minute()
    expect(F.score(r, st, HN.Places.now(), 10, 10) == 0, "cold, with nothing to burn: no fire")
    give("Base.Newspaper") give("Base.Plank")
    r.wx.c = 34
    local fs, ss = F.score(r, st, HN.Places.now(), 10, 10), We.SCORE.cold[2]
    expect(fs > ss + G.KEEP, "with it, a fire is worth getting up for from under a roof (" .. fs .. ")")
    local h = hearth()
    expect(HN.Places.TEST.hearth(h.obj, r), "a fireplace is a place for a fire")
    local g = { name = "fire", goal = G.byName.fire, stage = "use" }
    st.goal = g
    expect(g.goal.prepare(b, r, st, g, h.obj) == "BBQRegularLight" and near(g.useFor, F.MS), "lighting it takes a player's two seconds")
    expect(g.goal.use(b, r, st, g, h.obj, HN.Places.now()) == false and h.on, "it burns, and they stay")
    expect(h.fuel == 130 and #r.inv == 1 and r.inv[1].u == 1, "paper first, then the plank; one use of the lighter gone")
    give("Base.Plank")
    g.goal.use(b, r, st, g, h.obj, HN.Places.now())
    expect(h.fuel == 130, "nothing more on it while it burns well")
    h.fuel = 5
    g.goal.use(b, r, st, g, h.obj, HN.Places.now())
    expect(h.fuel == 125, "burning low, the next plank goes on")
    r.wx.c, r.wx.w, r.wx.cw = 36.8, 0, 0
    expect(type(g.goal.use(b, r, st, g, h.obj, HN.Places.now())) == "string", "warm and dry: enough")
    -- the last use
    h.on, h.fuel = false, 0
    give("Base.Newspaper")
    expect(F.start(r, h.obj) and F.means(r).light == nil, "an empty lighter is thrown away")
    h.on, h.fuel = false, 0
    expect(g.goal.prepare(b, r, st, g, h.obj) == nil and not F.start(r, h.obj) and h.fuel == 0, "without a light nothing burns, and nothing is wasted")
    -- a plank counts as a weapon too, and is firewood all the same
    campingFuelType = { Plank = 2 }
    r.inv = { { t = "a", d = "a", w = 1, fu = 60, wd = 0.6, wood = true }, { t = "b", d = "b", w = 1, fu = 60, wd = 0.5, wood = true } }
    expect(F.means(r).min == 60, "of two planks one is burnt: the other is all they have to fight with")
    expect(C.read(W.make("Base.Plank", W.items["Base.Plank"])).wood == true, "the game's list says what is wood")
    r.inv = { { t = "s", d = "seeds", w = 0.1, fu = 1, ti = true, sd = "Cabbages", sn = 5 } }
    expect(F.means(r).tinder == nil, "nobody lights a fire with their seeds")
    r.inv = {}
    -- what they need is not burnt
    expect(not F.spare({ fu = 60, wd = 1 }) and not F.spare({ fu = 5, bp = 2 }) and not F.spare({ fu = 5, gm = true }), "nobody burns their weapon, bandages or coat")
    -- a campfire
    st.goal, W.inside = nil, false
    r.inv = {}
    give("Base.Lighter") give("Base.Newspaper") give("Base.Plank")
    r.wx.c = 34
    st.wx = { air = 0, wind = 0, rain = 0, roof = false }
    local made = {}
    SCampfireSystem = { instance = { addCampfire = function(_, sq) made[1] = sq return {} end, getLuaObjectAt = function() return nil end } }
    getCell = function() return { getGridSquare = function(_, x, y) return square(x, y) end } end
    HN.Body.isStandable = function() return true end
    local camp = G.byName.camp
    expect(camp.score(r, st, HN.Places.now(), 10, 10) == 0, "no campfire while there may be a house")
    r.gNo = { shelter = HN.Places.now() + 20 }
    expect(camp.score(r, st, HN.Places.now(), 10, 10) > 0, "no house near: a campfire")
    st.wx.rain = 0.5
    expect(camp.score(r, st, HN.Places.now(), 10, 10) == 0, "not in the rain")
    st.wx.rain = 0
    r.places = nil
    local text = camp.own(b, r, st, {}, 1)
    expect(made[1] ~= nil and r.places[1].k == "hearth" and r.places[1].sx == 10, "laid beside them, and they know where it is (" .. tostring(text) .. ")")
    expect(camp.score(r, st, HN.Places.now(), 10, 10) == 0 and F.score(r, st, HN.Places.now(), 10, 10) > 0, "one is enough; next they light it")
    We.test, SCampfireSystem = nil, nil
    HN.RT.bodies[r.id] = nil
end

---------------------------------------------------------------------------
-- F1: cooking
---------------------------------------------------------------------------
do
    local K, C, P, St, Pl = HN.Cook, HN.Carry, HN.Pack, HN.Stock, HN.Places
    local function make(t) return W.make(t, W.items[t]) end
    local r = person({})
    local b = bodyOf(r)
    local st = HN.RT.walkState(r.id)
    local cook, eat = G.byName.cook, G.byName.eat
    local function give(t) local e = C.read(make(t)) C.put(r, e) return e end
    local function min(n) hours = hours + n / 60 end
    local function pot(s) local g = { name = "cook", goal = cook, stage = "use", place = { x = 11, y = 10, z = 0, sx = 10, sy = 10 } } st.goal = g return g end
    -- raw food is wanted when there is a way to cook it
    expect(C.wants(r, st, make("Base.Steak")) == true, "with the power on, a steak is worth packing")
    W.power = false
    expect(C.wants(r, st, make("Base.Steak")) == false, "with no power and no fire it is left")
    W.power = true
    W.items["Base.Steak"].frozen = true
    expect(C.wants(r, st, make("Base.Steak")) == false, "frozen solid it is left too")
    W.items["Base.Steak"].frozen = nil
    -- cooking it
    local e = give("Base.Steak")
    expect(e.rw == 20 and P.food(r) == nil and P.fill(e, N.now(), nil) == nil, "raw, it is not something to eat")
    expect(cook.score(r, st, Pl.now(), 10, 10) == K.IDLE, "not hungry, they cook when there is nothing better to do")
    N.set(r, "hunger", 0.3)
    expect(cook.score(r, st, Pl.now(), 10, 10) > eat.score(r, st, Pl.now(), 10, 10), "hungry with a raw steak: cooking comes first")
    local s = W.stove()
    getCell = function() return { getGridSquare = function(_, x, y) return square(x, y, x == 11 and y == 10 and { objs = { s.obj } } or nil) end } end
    s.box.power = false
    expect(not Pl.TEST.stove(s.obj, r), "an oven with no power is no stove")
    s.box.power = true
    expect(Pl.TEST.stove(s.obj, r), "with power it is")
    local g = pot(s)
    expect(cook.prepare(b, r, st, g, s.obj) == false and cook.use(b, r, st, g, s.obj, Pl.now()) == false, "it goes on")
    expect(s.on and #s.box.list == 1 and #r.inv == 0 and r.pot ~= nil, "the oven is on, the steak is in it and off them")
    min(10) s.cook(10)
    expect(cook.use(b, r, st, g, s.obj, Pl.now()) == false and #s.box.list == 1, "half done it stays in")
    min(12) s.cook(12)
    local text = cook.use(b, r, st, g, s.obj, Pl.now())
    expect(type(text) == "string" and not s.on and #s.box.list == 0 and r.pot == nil, "done: out it comes, the oven goes off (" .. tostring(text) .. ")")
    local c = r.inv[1]
    expect(c.ck and c.ok and c.rw == nil and near(P.fill(c, N.now(), nil), 0.39), "cooked it fills 39 and not 30")
    expect(C.make(c):isCooked(), "and is still cooked when it is taken out of the bag")
    expect(P.food(r) == c, "and is what they eat next")
    expect(r.il == nil and P.eat(r, c) ~= nil and r.il == nil, "it makes nobody ill")
    -- something of somebody else's in the oven stays
    N.set(r, "hunger", 0.3)
    s.box.list[1] = make("Base.Bread")
    give("Base.Dough")
    g = pot(s)
    cook.prepare(b, r, st, g, s.obj) cook.use(b, r, st, g, s.obj, Pl.now())
    min(12) s.cook(12)
    cook.use(b, r, st, g, s.obj, Pl.now())
    expect(#s.box.list == 1 and #r.inv == 1 and r.inv[1].t == "Base.Bread" and r.inv[1].ck, "dough turns into bread, and only theirs is taken")
    -- called away
    r.inv, s.box.list = {}, {}
    give("Base.Steak")
    g = pot(s)
    cook.prepare(b, r, st, g, s.obj) cook.use(b, r, st, g, s.obj, Pl.now())
    G.stopUse(g)
    st.goal = nil
    expect(s.on and cook.score(r, st, Pl.now(), 10, 10) >= 40, "called away: it stays on, and they want to go back")
    local p = Pl.known(r, "stove", Pl.now(), 10, 10)
    expect(p ~= nil and p.x == 11, "they know where")
    min(22) s.cook(22) K.watch()
    K.pots = {} -- (as after a save)
    s.box.power = false
    expect(Pl.TEST.stove(s.obj, r), "theirs is on it: power or no power, that is where they go")
    s.box.power = true
    g = pot(s)
    cook.prepare(b, r, st, g, s.obj)
    expect(g.pot ~= nil and #g.pot.items == 1, "back at it, even after a save: they know their own steak")
    expect(type(cook.use(b, r, st, g, s.obj, Pl.now())) == "string" and r.inv[1].ck and not s.on and r.pot == nil, "and it is done")
    -- no way back
    r.inv, r.gNo = {}, nil
    give("Base.Steak")
    g = pot(s)
    cook.prepare(b, r, st, g, s.obj) cook.use(b, r, st, g, s.obj, Pl.now())
    G.stopUse(g) st.goal = nil
    Pl.fail(Pl.known(r, "stove", Pl.now(), 10, 10), Pl.now())
    expect(cook.score(r, st, Pl.now(), 10, 10) == 0 and Pl.known(r, "stove", Pl.now(), 10, 10) == nil, "they can not get back to it: they let it be, and do not try for ever")
    for _ = 1, 22 do min(1) s.cook(1) K.watch() end
    expect(s.on, "the oven stays on at first")
    for _ = 1, 40 do min(1) s.cook(1) K.watch() end
    expect(not s.on and r.pot == nil, "half an hour after it was done it goes off")
    -- they die at the stove
    r.inv, r.gNo, s.box.list = {}, nil, {}
    give("Base.Steak")
    g = pot(s)
    cook.prepare(b, r, st, g, s.obj) cook.use(b, r, st, g, s.obj, Pl.now())
    recs[r.id] = nil
    for _ = 1, 60 do min(1) s.cook(1) K.watch() end
    expect(not s.on and next(K.pots) == nil, "dead: their oven goes off too")
    recs[r.id], r.pot = r, nil
    -- somebody else's food in it
    r.inv, r.gNo, s.box.list = {}, nil, { make("Base.Steak") }
    give("Base.Steak")
    expect(not Pl.TEST.stove(s.obj, r), "an oven with your food in it is not touched")
    s.box.list = {}
    g = pot(s)
    cook.prepare(b, r, st, g, s.obj) cook.use(b, r, st, g, s.obj, Pl.now())
    s.box.list[2] = make("Base.Steak")
    min(22) s.box.list[1].f.cooked = true
    cook.use(b, r, st, g, s.obj, Pl.now())
    expect(s.on and #s.box.list == 1 and r.inv[1].ck, "you put yours in meanwhile: they take theirs and leave it on")
    s.on = false
    s.box.list = { make("Base.Steak") }
    expect(K.rawIn(s.obj, r) == nil, "nobody takes somebody's dinner out of an oven")
    -- gone off
    r.inv, r.gNo = {}, nil
    local old = give("Base.Steak")
    old.a = 9
    expect(#K.raws(r) == 0 and #r.inv == 0, "raw food that has gone off is thrown away")
    -- burnt
    r.inv, s.box.list, r.gNo = {}, {}, nil
    give("Base.Steak")
    g = pot(s)
    cook.prepare(b, r, st, g, s.obj) cook.use(b, r, st, g, s.obj, Pl.now())
    min(60) s.cook(60)
    text = cook.use(b, r, st, g, s.obj, Pl.now())
    expect(string.find(tostring(text), "burn", 1, true) ~= nil and #r.inv == 0 and not s.on and r.gNo.cook ~= nil, "left too long it burns, and nobody eats that")
    -- out of a cupboard: ready food first, else the raw
    r.gNo = nil
    local fridge = W.box("fridge", { make("Base.Steak"), make("Base.Apple") })
    local fo = H.java("IsoObject", { getContainerCount = function() return 1 end, getContainerByIndex = function() return fridge.c end, getProperties = function() return nil end })
    expect(eat.rank(fo, r) == Pl.REAL_BED, "an apple beside it: that will do")
    fridge.list = { make("Base.Steak") }
    expect(Pl.TEST.food(fo, r) and eat.rank(fo, r) < Pl.REAL_BED and eat.badWords("fridge") == K.WHAT, "only a steak: noted")
    g = { name = "eat", goal = eat, fallback = { what = K.WHAT } }
    st.goal = g
    expect(eat.cantWait(r) == true, "and nobody goes to another house for want of an apple")
    g.place = { x = 1, y = 1 }
    expect(eat.prepare(b, r, st, g, fo) == false and g.raw ~= nil, "they take it out")
    expect(string.find(eat.use(b, r, st, g, fo, Pl.now()), "to cook", 1, true) ~= nil and #fridge.list == 0 and r.inv[1].rw == 20, "to cook")
    -- desperate
    N.set(r, "hunger", 0.95)
    W.power = false
    expect(cook.score(r, st, Pl.now(), 10, 10) == 0 and P.food(r) == nil and P.food(r, true) ~= nil, "no way to cook it: only the desperate would eat it raw")
    expect(string.find(P.eat(r, r.inv[1]), "eats raw", 1, true) ~= nil and r.il ~= nil and r.il.p >= 15, "and it makes them ill")
    W.power = true
    HN.RT.bodies[r.id], st.goal = nil, nil
end

---------------------------------------------------------------------------
-- F2: foraging and fishing
---------------------------------------------------------------------------
do
    local F, C, P, Pl = HN.Forage, HN.Carry, HN.Pack, HN.Places
    local function make(t) return W.make(t, W.items[t]) end
    W.items["Base.Berry"] = { hung = -0.2, kg = 0.1, om = 6 }
    W.items["Base.Worm"] = { hung = -0.01, kg = 0.01, om = 100 }
    W.items["Base.Rod"] = { class = "Thing", tag = "FISHING_ROD", kg = 1, fuel = 60 }
    W.items["Base.Trout"] = { hung = -0.3, raw = true, cook = 20, burn = 50, kg = 1, om = 3 }
    local woods = { name = "Forest", itemsLeft = 2 }
    local picked = { "Base.Berry", "Berries" }
    forageSystem = { getForageZoneAt = function(x) if x >= 20 then return woods end return nil end, pickRandomItemType = function() return picked[1], picked[2] end,
        itemDefs = { ["Base.Berry"] = { type = "Base.Berry", skill = 0, minCount = 1, maxCount = 1, xp = 5, poisonChance = 5, poisonPowerMin = 20, poisonPowerMax = 30 }, ["Base.Apple"] = { type = "Base.Apple", skill = 3 } },
        takeItem = function(z, n) z.itemsLeft = z.itemsLeft - n return z.itemsLeft end }
    local r = person({ pe = { caution = 20 }, x = 20 })
    local b = bodyOf(r)
    local st = HN.RT.walkState(r.id)
    hours = 100 + 12 - HN.mod(100, 24)
    st.wx = nil
    W.rain, W.air = 0, 18
    We.reset() We.minute()
    local forage = G.byName.forage
    expect(forage.score(r, st, Pl.now(), 20, 10) > 0 and forage.score(r, st, Pl.now(), 20, 10) < 15, "short of food on a fair day: worth a thought, behind the houses")
    N.set(r, "hunger", 0.3)
    expect(forage.score(r, st, Pl.now(), 20, 10) == 0, "hungry they go through the cupboards first")
    r.gNo = { eat = Pl.now() + 50 }
    expect(forage.score(r, st, Pl.now(), 20, 10) == 60, "nothing in them: then outside, as pressing as eating")
    hours = hours + 11
    r.gNo.eat = Pl.now() + 50
    expect(forage.score(r, st, Pl.now(), 20, 10) == 0, "not at night")
    hours = hours - 11
    local ground = F.find(10, 10)
    expect(ground ~= nil and ground.x >= 20 and ground.zone == "Forest", "from the street they find the woods (" .. tostring(ground and ground.x) .. ")")
    local real = ZombRand
    local low = true
    ZombRand = function(a, c) if c ~= nil then return a end if a == HN.Forage.STEP * 2 + 1 then return HN.Forage.STEP end return low and 0 or a - 1 end
    -- a spot
    r.tr = { "base:herbalist" }
    expect(#F.search(r, st, 25, 10) == 0 and woods.itemsLeft == 2, "a herbalist sees the poisonous ones and leaves them")
    r.tr = {}
    local got = F.search(r, st, 25, 10)
    expect(#got == 1 and woods.itemsLeft == 1 and r.inv[1].po ~= nil and r.inv[1].h > -0.05, "a careless one takes them: poisonous, small as wild food is, and gone from the ground")
    P.eat(r, r.inv[1])
    expect(r.il ~= nil and r.il.p > 20, "and is ill of it")
    r.il, r.inv = nil, {}
    local careful = person({ pe = { caution = 80 } })
    expect(#F.search(careful, HN.RT.walkState(careful.id), 25, 10) == 0, "a careful one eats no berries they do not know")
    N.set(careful, "hunger", 0.95)
    expect(F.trusts(careful, "Berries"), "unless they are starving")
    picked = { "Base.Apple", "Fruits" }
    expect(#F.search(r, st, 25, 10) == 0, "what needs more skill than they have they walk past")
    forageSystem.itemDefs["Base.Apple"].skill = 0
    low = false
    expect(#F.search(r, st, 25, 10) == 0, "not every spot has something")
    low = true
    woods.itemsLeft = 0
    expect(F.search(r, st, 25, 10) == nil and F.find(10, 10) == nil, "ground that is picked bare is no ground")
    -- the whole outing
    woods.itemsLeft = 50
    getCell = function() return { getGridSquare = function(_, x, y) return square(x, y) end } end
    HN.Body.isStandable = function() return true end
    local walks = {}
    G.go = function(_, rec, _, g, x, y) walks[#walks + 1] = { x, y } rec.x, rec.y = x, y return true end
    W.items["Base.Apple"].hung = -2
    N.set(r, "hunger", 0)
    local g = { name = "forage", goal = forage }
    st.goal = g
    local now, text = HN.now(), nil
    local shown = false
    for i = 1, 400 do
        text = forage.own(b, r, st, g, now + i * 1000)
        shown = shown or b.vars.HNMeal == "forage"
        if text ~= nil then break end
    end
    expect(text ~= nil and string.find(text, "has foraged: Apple", 1, true) ~= nil and shown, "they walk there, search with a player's move, and come away with something (" .. tostring(text) .. ")")
    expect(b.vars.HNMeal == "" and r.gNo.forage > Pl.now(), "then they leave it for a few hours")
    -- a fright
    r.inv = {}
    g = { name = "forage", goal = forage }
    st.goal = g
    for i = 1, 3 do forage.own(b, r, st, g, now + 500000 + i * 1000) end
    expect(g.till ~= nil, "at it again")
    G.stopUse(g)
    expect(g.till == nil and b.vars.HNMeal == "", "broken off by a fright, that spot is begun afresh")
    -- the rod
    Fishing = { fishes = { { itemType = "Base.Trout", lure = { ["Base.Worm"] = 10 }, maxWeight = 1, isRiver = true, isLake = false }, { itemType = "Base.Pike", lure = { ["Base.Worm"] = 10 }, maxWeight = 9, isRiver = true, isLake = true } }, isRiver = function() return true end,
        Utils = { skillSizeLimit = { [0] = 1.4 }, getTemperatureParams = function() return { coeff = 1 } end, getWeatherParams = function() return { coeff = 1 } end, getTimeParams = function() return { coeff = 1 } end, getFishNumParams = function() return { coeff = W.fish or 1 } end },
        Fish = { createFish = function(self, f) expect(self.fishingLvl == 0 and self.x == 30, "the game makes the fish, for their skill and that water") return make(f.itemType) end } }
    local caught = 0
    FishSchoolManager = { getInstance = function() return { catchFish = function() caught = caught + 1 end } end }
    r.inv = {}
    expect(F.gear(r) == nil and C.wants(r, st, make("Base.Rod")), "a rod is worth having")
    C.put(r, C.read(make("Base.Rod")))
    expect(not C.wants(r, st, make("Base.Rod")) and F.gear(r) == nil, "one; without bait it is no use")
    expect(r.inv[1].fr and not HN.Fire.spare(r.inv[1]), "and nobody burns it")
    C.put(r, C.read(make("Base.Worm")))
    expect(F.gear(r) ~= nil and F.pick(0, "Base.Worm", true).itemType == "Base.Trout", "with a worm: a trout, and not the pike they could not land")
    local fish = F.cast(b, r, 30, 10)
    expect(fish == "Trout" and caught == 1 and F.gear(r) == nil, "a bite: the fish is theirs, one less in the water, the worm is gone")
    expect(#HN.Cook.raws(r) == 1, "and it is raw food to cook")
    C.put(r, C.read(make("Base.Worm")))
    low = false
    expect(F.cast(b, r, 30, 10) == nil and F.gear(r) ~= nil, "no bite, nothing lost")
    ZombRand = real
    st.goal, forageSystem, Fishing, FishSchoolManager = nil, nil, nil, nil
    W.items["Base.Apple"].hung = -0.15
    HN.RT.bodies[r.id] = nil
end

---------------------------------------------------------------------------
-- F3: beds
---------------------------------------------------------------------------
do
    local A, C, Pl = HN.Farm, HN.Carry, HN.Places
    local function make(t) return W.make(t, W.items[t]) end
    W.items["Base.Cabbage"] = { hung = -0.3, kg = 0.5, om = 6 }
    W.items["Base.CabbageSeed"] = { class = "Thing", kg = 0.01 }
    W.items["Base.CabbageBagSeed2"] = { class = "Thing", kg = 0.1 }
    W.items["Base.CabbageBagSeed2_Empty"] = { class = "Thing", kg = 0.1 }
    W.items["Base.Trowel"] = { class = "Thing", kg = 0.5, dig = "Trowel" }
    farming_vegetableconf = { props = { Cabbages = { vegetableName = "Base.Cabbage", seedName = "Base.Cabbage", seedTypes = { "Base.CabbageSeed" }, sowMonth = { 5 }, minVeg = 2, maxVeg = 4, minVegAutorized = 6, maxVegAutorized = 8 }, Roses = { vegetableName = "Base.Rose", seedName = "Base.RoseSeed", isFlower = true } }, getSpriteName = function() return "s" end }
    function getVegetablesNumber() return 3 end
    function getSandboxOptions() return { getOptionByName = function() return { getValue = function() return true end } end, getWaterShutModifier = function() return 1000 end } end
    IsoPropertyType = { GRASS_FLOOR = "g" }
    local plants = {}
    local function key(x, y) return x .. "," .. y end
    local S2 = {}
    SFarmingSystem = { instance = S2 }
    function S2:getLuaObjectAt(x, y) return plants[key(x, y)] end
    function S2:getLuaObjectOnSquare(sq) return plants[key(sq:getX(), sq:getY())] end
    function S2:removeTallGrass() end
    function S2:removePlant(p) plants[key(p.x, p.y)] = nil end
    function S2:plow(sq)
        local p = { x = sq:getX(), y = sq:getY(), state = "plow", waterLvl = 0, waterNeeded = 0, health = 60 }
        function p:isAlive() return self.state == "seeded" end
        function p:canHarvest() return self:isAlive() and self.hasVegetable == true end
        function p:seed(t, l) self.state, self.typeOfSeed, self.waterNeeded = "seeded", t, 60 end
        function p:water(src, n) self.waterLvl = math.min(100, self.waterLvl + 10 * n) end
        function p:harvestThis() self.state = "harvested" end
        plants[key(p.x, p.y)] = p
    end
    W.inside, W.month, W.rain, W.air = false, 4, 0, 18
    -- the house is x 8 to 12, y 8 to 12; the ground outside it can be dug
    local function sq(x, y)
        local s = square(x, y)
        local inn = x >= 8 and x <= 12 and y >= 8 and y <= 12
        s.isOutside, s.isInARoom = function() return not inn end, function() return inn end
        s.getFloor = function() return { getProperties = function() return { has = function() return false end } end } end
        return s
    end
    getCell = function() return { getGridSquare = function(_, x, y) return sq(x, y) end } end
    ISFarmingMenu = { canDigHereSquare = function(s) local p = plants[key(s:getX(), s:getY())] return s:isOutside() and (p == nil or p.state == "harvested") end }
    A.forget()
    HN.Home.usable = function() return true end
    HN.Home.ON = true
    HN.Larder.score = function() return 0 end
    hours = hours + 12 - HN.mod(hours, 24)
    local r = person({ home = { b = "h", x = 10, y = 10, z = 0, q = 20 } })
    local b = bodyOf(r)
    local st = HN.RT.walkState(r.id)
    We.reset() We.minute()
    local function give(t) local e = C.read(make(t)) C.put(r, e) return e end
    expect(A.score(r, st, Pl.now(), 10, 10) == 0, "without seeds there is nothing to do")
    expect(C.wants(r, st, make("Base.CabbageBagSeed2")) and not C.wants(r, st, make("Base.CabbageBagSeed2_Empty")), "a packet of seeds is worth taking home, an empty one not")
    local e = give("Base.CabbageBagSeed2")
    expect(e.sd == "Cabbages" and e.sn == 5 and not HN.Fire.spare(e), "five seeds, for the garden and not for the fire")
    expect(A.score(r, st, Pl.now(), 10, 10) > G.CARRY_ON, "a home, seeds, the right month: a bed")
    W.month = 10
    expect(A.score(r, st, Pl.now(), 10, 10) == 0, "not in November")
    W.month = 4
    local spot = A.spot(r)
    expect(spot ~= nil and (spot.x < 7 or spot.x > 13 or spot.y < 7 or spot.y > 13), "outside, and not right against the house (" .. spot.x .. "," .. spot.y .. ")")
    -- a morning's work
    G.go = function(_, rec, _, g, x, y) rec.x, rec.y = x, y return true end
    local bottle = { t = "Base.Tshirt", d = "bottle", w = 0.2, bt = true, fc = 2, fl = 2, ft = "Water", fp = 0.5 }
    C.put(r, bottle)
    local g = { name = "farm", goal = G.byName.farm }
    st.goal = g
    H.clear()
    local now, text = HN.now(), nil
    for i = 1, 600 do text = G.byName.farm.own(b, r, st, g, now + i * 1000) if text ~= nil then break end end
    local n, sown, wet = 0, 0, 0
    for _, p in pairs(plants) do n = n + 1 if p.state == "seeded" then sown = sown + 1 end if p.waterLvl >= 60 then wet = wet + 1 end end
    expect(text ~= nil and n >= 2 and n <= 6 and #r.beds == n and sown == n, "they dig and sow a few beds and stop by themselves (" .. n .. ", " .. tostring(text) .. ")")
    expect(wet >= 2 and bottle.fl == nil or bottle.fl ~= nil and bottle.fl < 2, "and water them, out of their bottle (" .. wet .. " wet)")
    expect(b.vars.HNMeal == "", "and stand up again after it")
    for _, p in pairs(plants) do p.waterLvl = 100 end
    r.gNo = nil
    r.inv = {}
    expect(A.score(r, st, Pl.now(), 10, 10) == 0, "wet and growing: nothing to do but wait")
    -- somebody else's
    S2:plow(sq(30, 30))
    plants["30,30"].state, plants["30,30"].hasVegetable, plants["30,30"].typeOfSeed = "seeded", true, "Cabbages"
    expect(A.job(r) == nil, "a ripe bed that is not theirs is not their business")
    -- harvest
    local bed = r.beds[1]
    local p = A.plant(bed)
    p.hasVegetable, p.hasSeed = true, true
    expect(A.job(r) == "harvest", "ripe: that first")
    text = A.harvest(r, bed, function(x) C.put(r, x) return true end)
    expect(C.count(r, "Base.Cabbage") >= 3 and p.state == "harvested", "three cabbages (" .. tostring(text) .. ")")
    expect(A.harvest(r, bed, function() return true end) == nil, "once")
    -- trampled
    local gone = r.beds[2]
    plants[key(gone.x, gone.y)] = nil
    local before = #r.beds
    A.beds(r)
    expect(#r.beds == before - 1, "a bed that is gone is forgotten")
    -- far away
    HN.RT.bodies[r.id] = nil
    HN.Paper.atHome = function() return true end
    HN.Paper.homeTap = function() return true end
    local left = r.beds[2]
    A.plant(left).waterLvl = 0
    A.paper(r.id)
    expect(A.plant(left).waterLvl >= 50, "far away they go on watering")
    A.plant(left).hasVegetable = true
    A.paper(r.id)
    expect(#(r.home.store or {}) == 3 and A.plant(left).state == "harvested", "and harvest into their stores")
    HN.Home.ON = false
    SFarmingSystem, ISFarmingMenu = nil, nil
end

-- far away: bigger steps, and none where nothing changed (v0.3.47)
do
    local worst, levels, n = 0, 0, 0
    for _, air in ipairs({ -15, -5, 0, 5, 10, 15, 20, 25, 30, 36, 40 }) do
        for _, rain in ipairs({ 0, 0.6 }) do
            for _, work in ipairs({ We.WORK.asleep, We.WORK.still, We.WORK.walk }) do
                for _, clo in ipairs({ We.BARE, { i = 1.5, w = 1, r = 0.4 } }) do
                    local a, b = { id = "fa" .. n, clo = clo, need = {} }, { id = "fb" .. n, clo = clo, need = {} }
                    local e = { air = air, wind = air - 2, rain = rain, roof = rain == 0, work = work }
                    local t0 = N.now()
                    We.ensure(a, t0) We.ensure(b, t0)
                    for hour = 1, 12 do -- (six hours of it, then six indoors)
                        if hour == 7 then e = { air = We.indoors(air), wind = We.indoors(air), rain = 0, roof = true, work = We.WORK.still } end
                        a.wx.at, b.wx.at = t0 - 60, t0 - 60
                        We.advance(a, t0, e) We.advance(b, t0, e, We.FAR_STEP)
                        n = n + 1
                        worst = math.max(worst, math.abs(a.wx.c - b.wx.c))
                        if We.coldLevel(a) ~= We.coldLevel(b) or We.hotLevel(a) ~= We.hotLevel(b) then levels = levels + 1 end
                    end
                end
            end
        end
    end
    expect(worst <= 0.6 and levels <= n * 0.03, "big steps come to the same warmth (" .. n .. " hours: at most " .. math.floor(worst * 100) / 100 .. " degrees off, another moodle in " .. levels .. " of them)")
    local r = person({ })
    local id = r.id or "still"
    local did, adv = 0, We.advance
    We.advance = function(...) did = did + 1 return adv(...) end
    local wm, clock = HN.worldMinutes, HN.worldMinutes()
    HN.worldMinutes = function() return clock end
    for _ = 1, 24 do clock = clock + 60 HN.Needs.set(r, "hunger", 0.1) HN.Needs.set(r, "thirst", 0.1) We.paper(id) end
    expect(did > 0 and did <= 12 and r.wx.at == HN.Needs.now(), "at home all day, fed: the sums are done until they have settled, and not again (" .. did .. " of 24 hours)")
    did = 0
    r.wx.cw, r.wx.w = 60, 30
    clock = clock + 60 We.paper(id)
    expect(did == 1, "wet: they are")
    HN.worldMinutes, We.advance = wm, adv
end

for id in pairs(HN.disabled) do expect(false, "nothing was switched off on the way: " .. id) end

H.done()
