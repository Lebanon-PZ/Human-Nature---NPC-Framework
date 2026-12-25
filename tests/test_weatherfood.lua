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
function getGameTime() return { getWorldAgeHours = function() return hours end, getTimeOfDay = function() return hours % 24 end, getMinutesPerDay = function() return W.day or 60 end, getWorldAgeDaysSinceBegin = function() return hours / 24 end } end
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
W.order = { "base:tshirt", "base:sweater", "base:jacket", "base:jackethat_bulky", "base:hat" }
BodyLocations = { getGroup = function() return { isExclusive = function(_, a, b) return a == "base:jacket" and b == "base:jackethat_bulky" end,
    indexOf = function(_, l) for i, x in ipairs(W.order) do if x == l then return i end end return 0 end } end }
function instanceItem(t)
    local d = W.items[t]
    if d == nil then return nil end
    return W.make(t, d)
end
function W.make(t, d)
    local it
    it = H.java(d.class or "Clothing", { getInsulation = function() return d.i end, getWindresistance = function() return d.w end, getWaterResistance = function() return d.r or 0 end,
        getCoveredParts = function() return list(d.on or {}) end, getBodyLocation = function() return d.loc or "base:tshirt" end, getActualWeight = function() return d.kg or 1 end, getCondition = function() return 10 end, getConditionMax = function() return 10 end,
        isCanBandage = function() return false end, getMaxAmmo = function() return 0 end, getWorldItem = function() return d.wio end, getItemType = function() return t end, getFluidContainer = function() return nil end, hasTag = function() return false end,
        getVisual = function() return { getItemType = function() return t end, getTextureChoice = function() return 1 end, getBaseTexture = function() return 1 end, getTint = function() return nil end, setTextureChoice = function() end, setBaseTexture = function() end } end, getFullType = function() return t end, getDisplayName = function() return d.name or t end })
    return it
end

for _, m in ipairs({ "Core", "Store", "Runtime" }) do require("HumanNature/HN_" .. m) end
local HN = HumanNature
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
        setVariable = function(_, k, v) vars[k] = v end, getCurrentSquare = function() return square(r.x, r.y) end, resetModelNextFrame = function() vars.reset = (vars.reset or 0) + 1 end, faceLocationF = function() end,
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

for id in pairs(HN.disabled) do expect(false, "nothing was switched off on the way: " .. id) end

H.done()
