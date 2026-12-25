-- The body of tests/test_prices.lua.
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return s end
local GI = dofile("tests/game_items.lua")
if GI == nil then OUT("the game is not here: nothing checked") H.expect(false, "the game's own item files are there") H.done() return end
GI.install()
GI.world()
local function r2(v) return tostring(math.floor(v * 100 + 0.5) / 100) end
local function pad(s, n) s = tostring(s) return s .. string.rep(" ", math.max(1, n - #s)) end
local function prices(day)
    session({ Group = true, Commons = true, Envoy = true, Barter = true, War = true })
    for _, m in ipairs({ "Value", "Price" }) do package.loaded["HumanNature/HN_" .. m] = nil require("HumanNature/HN_" .. m) end
    worldHours = (day or 5) * 24 + 12
    if HN.Cook ~= nil then HN.Cook.ON = true end
    HN.Value.reset() HN.Price.reset()
    return HN.Value, HN.Price
end
if WHAT == "values" then
    local V = prices()
    for _, n in ipairs({ "Axe", "HandAxe", "BaseballBat", "Crowbar", "Hammer", "KitchenKnife", "HuntingKnife", "ButterKnife", "Screwdriver", "Machete", "Katana", "Sledgehammer", "Plank", "SpearCrafted", "GardenHoe", "Pistol", "Shotgun", "HuntingRifle", "AssaultRifle", "Bullets9mm", "Bullets9mmBox", "Bullets9mmCarton", "ShotgunShells", "ShotgunShellsBox", "308Box", "556Box", "9mmClip",
        "TinnedBeans", "Rice", "Coffee2", "Antibiotics", "Pills", "PillsVitamins", "SutureNeedle", "Disinfectant", "Splint", "Saw", "Nails", "NailsBox", "BlowTorch", "Generator", "PetrolCan", "Battery", "HandTorch", "Matches", "Lighter", "CigarettePack", "Pencil", "Spoon", "Money", "Bag_ALICEpack", "Bag_Schoolbag", "Bag_DuffelBag", "Bag_FannyPackFront", "Plasticbag",
        "Jacket_Padded", "Hat_WoolyHat", "Tshirt_WhiteTINT", "Vest_BulletCivilian", "Jacket_LeatherBlack", "BookFarming1", "Book", "Magazine", "CarrotBagSeed2", "WalkieTalkie1", "HamRadio1", "EngineParts", "CarBattery1", "Woodglue", "DuctTape", "Rope", "WaterBottle", "CannedPeas_Box", "Scope", "Mov_WashingMachine" }) do
        local i = V.of("Base." .. n)
        OUT(pad(n, 22) .. pad(math.floor(i.v * 1000 + 0.5) / 1000, 8) .. pad(i.role, 8) .. pad(i.lt, 15) .. "rare " .. pad(r2(V.rare("Base." .. n)), 6) .. (i.box and (i.box .. " x" .. i.boxN) or (i.warm and "warm " .. i.warm or "")))
    end
    for _, d in ipairs({ 0, 5, 30, 90, 120, 175, 240, 300 }) do worldHours = d * 24 V.reset() OUT(V.describe()) end
    return
end

local E = function(n) return entry("Base." .. n) end
local ST = { ppl = {} }
-- Somebody's skills, as given: { [record id] = { Doctor = 5 } }.
local SKILL = {}
local function skilled(rec, t) SKILL[rec.id] = t end
local function fresh(day)
    local V, P = prices(day)
    SKILL = {}
    local real = HN.Skills.level
    HN.Skills.level = function(rec, id) local t = SKILL[rec.id] if t ~= nil then return t[id] or 0 end return real(rec, id) end
    -- (as in the game: by id; the names on the screen may be in any language)
    local ids = {}
    for _, l in pairs(P.CRAFT) do for _, x in ipairs(l) do ids[x] = true end end
    for _, x in ipairs({ "Cooking", "PlantScavenging", "Maintenance", "Woodwork" }) do ids[x] = true end
    HN.Skills.find = function(k) return ids[k] and k or nil end
    return V, P
end
-- A household of its own: n people, what they can do, what they have put by.
local homeX = 60000
local function home(n, skills, things)
    homeX = homeX + 300
    local list = {}
    for i = 1, n do
        list[i] = person(nil, i == 1, homeX, 41000)
        skilled(list[i], skills[i] or {})
    end
    household(list[1], unpack(list, 2))
    HN.Group.sync()
    local gid = list[1].grp
    HN.Commons.ROOM = 100000
    for _, x in ipairs(things) do for _ = 1, x[2] do HN.Commons.put(gid, entry("Base." .. x[1]), true) end end
    HN.Commons.ask(gid, "none", "Base.Nothing", 0) HN.Commons.unask(gid, "none") -- (counted afresh)
    return list, gid
end
local HOMES = {
    hunters = { 3, { { Aiming = 5, Trapping = 4, Butchering = 4, Reloading = 2 }, { Aiming = 3, Fishing = 4, Tracking = 3 }, { SmallBlade = 2, Trapping = 2 } },
        { { "Steak", 14 }, { "HuntingRifle", 1 }, { "308Bullets", 6 }, { "HuntingKnife", 2 }, { "RippedSheets", 3 }, { "WaterBottle", 5 } } },
    farm = { 3, { { Farming = 7, Husbandry = 3, Woodwork = 2 }, { Farming = 4, Cooking = 4 }, { Woodwork = 1 } },
        { { "Potato", 40 }, { "Carrots", 25 }, { "GardenFork", 1 }, { "Bandage", 1 }, { "WaterBottle", 6 }, { "TinnedBeans", 3 } } },
    nurse = { 3, { { Doctor = 7 }, { Doctor = 2, Tailoring = 2 }, {} },
        { { "Bandage", 9 }, { "Antibiotics", 1 }, { "SutureNeedle", 2 }, { "TinnedBeans", 6 }, { "Crisps", 5 }, { "KitchenKnife", 1 }, { "WaterBottle", 4 } } },
}
local function three(day)
    local V, P = fresh(day)
    local out = {}
    for _, k in ipairs({ "hunters", "farm", "nurse" }) do local h = HOMES[k] local l, gid = home(h[1], h[2], h[3]) out[k] = { gid = gid, list = l } end
    hours(1 / 30)
    return V, P, out
end
if WHAT == "time" then -- (how long a click in the panel takes here; the game's Lua is slower, some three to five times)
    local V, P, g = three(60)
    local gid, r = g.nurse.gid, g.nurse.list[1]
    for _, n in ipairs({ "Plank", "NailsBox", "TinnedBeans", "Bandage", "BaseballBat", "Bullets9mmBox", "Hammer", "Crisps" }) do for _ = 1, 40 do HN.Commons.put(gid, E(n), true) end end
    for _ = 1, 20 do HN.Carry.put(r, E("Crisps")) end
    local yours, theirs = {}, {}
    for i = 1, 5 do yours[i], theirs[i] = { e = E("TinnedBeans") }, r.inv[i] end
    local t0 = os.clock()
    for _ = 1, 100 do HN.Trade.weigh(r, ST, "you", yours, theirs) end
    HN.Carry.limit = function() return 1000 end
    t0 = os.clock()
    local last for _ = 1, 100 do last = HN.Trade.weigh(r, ST, "you", yours, theirs) end
    OUT(last.verdict .. ": a click, " .. #HN.Commons.of(gid) .. " things in the stores: " .. (os.clock() - t0) * 10 .. " ms")
    local cargo = {}
    for i = 1, 8 do cargo[i] = HN.Commons.of(gid)[i] end
    t0 = os.clock()
    for _ = 1, 10 do HN.Barter.offer(gid, g.farm.gid, cargo, "stuff", "food", HN.Group.now()) end
    OUT("a swap of two groups: " .. (os.clock() - t0) * 100 .. " ms")
    return
end
if WHAT == "table" then
    local ITEMS = { "TinnedBeans", "Steak", "Potato", "WaterBottle", "Bandage", "Antibiotics", "SutureNeedle", "BaseballBat", "Axe", "Pistol", "308Box", "Hammer", "CarrotBagSeed2", "Jacket_Padded", "Bag_Schoolbag", "Battery", "CigarettePack" }
    local res = {}
    for _, day in ipairs({ 5, 185 }) do
        local V, P, g = three(day)
        for _, n in ipairs(ITEMS) do
            res[n] = res[n] or {}
            for _, k in ipairs({ "hunters", "farm", "nurse" }) do
                local b = P.book(g[k].gid)
                local v, p = P.put(b, entry("Base." .. n), 1)
                local u, d = P.why(p, true), P.why(p, false)
                res[n][#res[n] + 1] = { v = v, why = u ~= nil and "+" .. u or d ~= nil and "-" .. d or "" }
            end
        end
        for k, x in pairs(g) do local s = k .. " day " .. day .. ":" for _, kind in ipairs(HN.Commons.KINDS) do s = s .. " " .. kind .. " " .. r2(HN.Commons.short(x.gid, kind)) end OUT(s) end
    end
    OUT(pad("", 16) .. pad("JULY hunters", 20) .. pad("farm", 20) .. pad("nurse", 20) .. pad("JANUARY hunters", 20) .. pad("farm", 20) .. "nurse")
    for _, n in ipairs(ITEMS) do
        local s = pad(n, 16)
        for _, x in ipairs(res[n]) do s = s .. pad(r2(x.v) .. " " .. x.why, 20) end
        OUT(s)
    end
    for k in pairs(HN.disabled) do OUT("DISABLED " .. k) end
    return
end

---------------------------------------------------------------------------
-- The checks
---------------------------------------------------------------------------
local function ok(v, what) H.expect(v, what) end
local function v(V, n) return V.of("Base." .. n).v end
local seed = 7
local function dice(n) seed = math.fmod(seed * 16807, 2147483647) return math.floor(seed / 2147483647 * n) + 1 end

-- 1. The thing itself
local function things()
    local V, P = fresh(5)
    ok(v(V, "ButterKnife") < v(V, "KitchenKnife") and v(V, "KitchenKnife") < v(V, "BaseballBat") and v(V, "BaseballBat") < v(V, "Axe") and v(V, "Axe") < v(V, "Katana"), "a butter knife, a kitchen knife, a bat, an axe, a katana: each worth more than the one before")
    ok(v(V, "Katana") > v(V, "ButterKnife") * 20, "junk and great are far apart")
    ok(v(V, "Pistol") > v(V, "Axe") and v(V, "Generator") > v(V, "Pistol"), "a gun is worth more than an axe, a generator more than a gun")
    ok(v(V, "Bag_ALICEpack") > v(V, "Bag_Schoolbag") * 2 and v(V, "Bag_Schoolbag") > v(V, "Plasticbag"), "an army pack, a school bag, a plastic bag")
    local b = V.of("Base.Bullets9mmBox")
    ok(b.box == "Base.Bullets9mm" and b.boxN == 50 and near(b.v, v(V, "Bullets9mm") * 50), "a box of rounds is worth the rounds in it, all fifty")
    ok(V.of("Base.Bullets9mmCarton").box == "Base.Bullets9mm" and V.of("Base.Bullets9mmCarton").boxN > 300, "and so is a carton of boxes")
    ok(v(V, "Pencil") < 0.12 and v(V, "Money") < 0.01, "a pencil and paper money are next to nothing")
    ok(v(V, "Antibiotics") > v(V, "Pills") and v(V, "Antibiotics") > 2, "antibiotics are known to be worth something")
    -- something out of a mod: by its numbers, not by its name
    itemDefs["Mod.Blade"] = { class = "HandWeapon", name = "Blade", w = 2, cmax = 13, minD = 2, maxD = 3, range = 1.23, crit = 20, critMul = 5, lower = 25, raw0 = { kind = "weapon", DisplayCategory = "GardeningWeapon" } }
    itemDefs["Mod.Broken"] = { class = "Food", name = "Odd", w = 1, cmax = 0 }
    ok(v(V, "Machete") / V.of("Mod.Blade").v < 1.4 and v(V, "Machete") / V.of("Mod.Blade").v > 1, "a blade out of a mod is worth what the machete is, but for how rare that one is")
    ok(V.of("Mod.Broken").v == V.ODD and V.of("Mod.NotThere").v == V.ODD, "one that cannot be read, or is not there, is next to nothing, and nothing breaks")
    local n = V.reads
    for _ = 1, 50 do V.of("Base.Axe") end
    ok(V.reads == n, "each type is read once")
    -- its state
    local new, old = E("Axe"), E("Axe")
    old.c = 2
    ok(near(V.state(new, V.of("Base.Axe")), 1) and V.state(old, V.of("Base.Axe")) < 0.45, "a worn axe is worth less than half")
    local full, half = E("BlowTorch"), E("BlowTorch")
    half.u = half.u / 2
    ok(near((select(2, V.state(half, V.of("Base.BlowTorch")))), 0.5) and near((select(2, V.state(full, V.of("Base.BlowTorch")))), 1), "a torch half used up: half")
    local p1, p2 = P.of(person(), full), P.of(person(), half)
    ok(near(p2, p1 / 2, 0.02), "and half the price")
    ok(v(V, "PipeBomb") > 1 and v(V, "Molotov") > 0.5, "a pipe bomb is worth something, whatever the game says it hits for")
    local a1, a2 = E("Apple"), E("Apple")
    a2.a = 7
    ok(V.keeps(E("TinnedBeans"), 0) == 1 and V.keeps(a1, HN.Needs.now()) > V.keeps(a2, HN.Needs.now()), "a tin keeps; an old apple counts for less than a fresh one")
    HN.Trade.base["Mod.Gem"] = 6
    itemDefs["Mod.Gem"] = { class = "InventoryItem", name = "Gem", w = 0.1, cmax = 0 }
    ok(V.of("Mod.Gem").v == 6, "an add-on can say what its things are worth")
    HN.Trade.base["Mod.Gem"] = nil
    nothingFailed({ "value", "price" })
end

-- 2. The world
local function world()
    local V = fresh(0)
    local last, worst, days = nil, 0, 0
    local tests = { "Bullets9mm", "Antibiotics", "TinnedBeans", "Apple", "Battery", "Hammer", "Axe", "Jacket_Padded", "Generator" }
    local lo, hi = {}, {}
    for d = 0, 720 do
        worldHours = d * 24 + 6
        local w, now = V.world(), {}
        for _, n in ipairs(tests) do
            now[n] = V.today("Base." .. n, V.of("Base." .. n), w)
            lo[n], hi[n] = math.min(lo[n] or 99, now[n]), math.max(hi[n] or 0, now[n])
            if last ~= nil then worst = math.max(worst, math.abs(now[n] / last[n] - 1)) end
        end
        last = now
    end
    ok(worst < 0.07, "no price moves more than a few in a hundred from one day to the next, for two years (" .. r2(worst * 100) .. ")")
    ok(hi.Bullets9mm > lo.Bullets9mm * 1.6 and hi.Hammer < lo.Hammer * 1.5, "rounds get a good deal dearer, a hammer not by much")
    for _, n in ipairs(tests) do ok(n == "Jacket_Padded" or hi[n] <= V.MOST and lo[n] >= V.LEAST, "and never more than " .. V.MOST .. " times: " .. n) end
    local function at(day, n) worldHours = day * 24 V.reset() return (V.today("Base." .. n, V.of("Base." .. n))) end
    ok(at(180, "Jacket_Padded") > at(5, "Jacket_Padded") * 2 and at(100, "Jacket_Padded") > at(5, "Jacket_Padded") * 1.15 and at(365, "Jacket_Padded") < at(180, "Jacket_Padded") * 0.6, "a warm jacket: dear in January, rising in October, cheap again next July")
    ok(at(12, "Battery") < at(30, "Battery"), "the power goes off after two weeks, and batteries go up")
    local t = V.reads
    worldHours = 200 * 24
    local one = V.world()
    worldHours = 200 * 24 + 20
    ok(V.world() == one, "worked out once a day")
    -- the settings
    GI.sand.set = 0.1
    local scarce = at(5, "Bullets9mm")
    GI.sand.set = 2
    local plenty = at(5, "Bullets9mm")
    GI.sand.set = 0.6
    ok(scarce > at(5, "Bullets9mm") * 1.3 and plenty < at(5, "Bullets9mm") * 0.85, "in a world set to little loot things are dearer, in a rich one cheaper")
    local normal = at(200, "Bullets9mm")
    SandboxVars.HoursForLootRespawn = 720
    ok(at(200, "Bullets9mm") < normal * 0.85, "where loot comes back, they run out less")
    SandboxVars.HoursForLootRespawn = 0
    ok(V.coldness(0, 5) > 0.95 and V.coldness(6, 10) < 0.05 and V.coldness(9, 20) > 0.4 and V.coldness(6, 10, -10) >= 0.5, "cold: January all of it, July none, October already; and a mod's snow in July counts")
    getClimateManager = function() error("no weather") end
    V.reset()
    ok(V.world().cold > 0, "no weather to ask: the calendar will do")
    GI.world()
    nothingFailed({ "value", "price" })
end

-- 3. Who they are
local function people3()
    local V, P, g = three(5)
    local function worth(k, n) return (P.of(g[k].gid, E(n))) end
    ok(worth("hunters", "308Box") > worth("farm", "308Box") * 2, "hunters pay up for rounds")
    ok(worth("farm", "GardenHoe") > worth("nurse", "GardenHoe") * 1.1 and worth("farm", "CarrotBagSeed2") > worth("nurse", "CarrotBagSeed2") * 2, "a farm wants a hoe and seeds")
    ok(worth("nurse", "SutureNeedle") > worth("farm", "SutureNeedle") * 1.5 and worth("nurse", "Antibiotics") > worth("hunters", "Antibiotics") * 1.5, "a nurse knows what a suture needle and antibiotics are worth")
    ok(worth("farm", "Potato") < worth("nurse", "Potato") / 2, "a farm lets potatoes go cheap")
    -- meat: the same stores, one house hunts and the other does not
    local h = HOMES.hunters
    local _, plain = home(3, {}, h[3])
    hours(1 / 30)
    ok((P.of(g.hunters.gid, E("Steak"))) < (P.of(plain, E("Steak"))) * 0.85, "hunters let meat go cheaper than people who cannot get more of it")
    -- not a label: it goes with the person who knows
    local before = worth("nurse", "SutureNeedle")
    SKILL[g.nurse.list[2].id] = { Doctor = 6 }
    ok(near(worth("nurse", "SutureNeedle"), before), "(looked at once an hour)")
    hours(1)
    local after = worth("nurse", "SutureNeedle")
    ok(after > before * 1.05, "another of them learns to treat wounds, and it is worth more to them")
    SKILL[g.nurse.list[1].id], SKILL[g.nurse.list[2].id] = {}, {}
    hours(1)
    ok(worth("nurse", "SutureNeedle") < before * 0.7, "nobody left who knows: not worth much to them any more")
    g.farm.list[1].beds = nil
    SKILL[g.farm.list[1].id], SKILL[g.farm.list[2].id] = {}, {}
    hours(1)
    local bare = worth("farm", "CarrotBagSeed2")
    g.farm.list[1].beds = { {}, {}, {}, {} }
    hours(1)
    ok(worth("farm", "CarrotBagSeed2") > bare * 1.4, "beds they have sown count, whatever they knew before")
    nothingFailed({ "value", "price", "barter" })
end

-- 4. What they have, and need over all
local function needs()
    local V, P = fresh(5)
    local r = person()
    skilled(r, {})
    r.inv = { E("Axe") }
    HN.Carry.touch(r)
    HN.Needs.set(r, "thirst", 0.95)
    local w = P.of(r, E("WaterBottle"))
    local axe = P.of(r, r.inv[1])
    local bottle = E("WaterBottle")
    local t = HN.Trade.weigh(r, ST, "x", { { e = bottle }, { e = E("WaterBottle") } }, { r.inv[1] })
    ok(t.verdict == "fair" or t.verdict == "rich", "dying of thirst: their only axe for two bottles of water (" .. r2(w) .. " a bottle, " .. r2(axe) .. " the axe)")
    ok(t.why == "needwater" and t.what == bottle.d, "and they say why: they need water")
    HN.Needs.set(r, "thirst", 0)
    for _ = 1, 6 do HN.Carry.put(r, E("WaterBottle")) end
    ok((P.of(r, E("WaterBottle"))) < w / 8, "with six bottles and no thirst another is worth very little")
    t = HN.Trade.weigh(r, ST, "x", { { e = E("WaterBottle") }, { e = E("WaterBottle") } }, { r.inv[1] })
    ok(t.verdict == "short" and t.why ~= nil, "and the axe stays where it is (" .. tostring(t.why) .. ", " .. tostring(t.what) .. ")")
    -- the second of a kind
    local e1 = P.of(r, E("Axe"))
    r.inv = {}
    HN.Carry.touch(r)
    ok(e1 < (P.of(r, E("Axe"))) * 0.45, "a second axe is worth less than half the first")
    r.inv = { E("ButterKnife") }
    HN.Carry.touch(r)
    ok((P.of(r, E("Axe"))) > e1 * 2, "to somebody with a butter knife an axe is worth nearly all of it")
    -- rounds, by the gun
    r.inv = {}
    HN.Carry.touch(r)
    local none = P.of(r, E("Bullets9mmBox"))
    r.inv = { E("Pistol") }
    HN.Carry.touch(r)
    local some = P.of(r, E("Bullets9mmBox"))
    ok(some > none * 1.7 and near((P.of(r, E("ShotgunShellsBox"))), (P.of(r, E("ShotgunShellsBox")))) and (P.of(r, E("ShotgunShellsBox"))) < v(V, "ShotgunShellsBox"), "rounds are worth it to somebody whose gun they fit, and others are only something to swap (" .. r2(some) .. ", " .. r2(none) .. ")")
    for _ = 1, 4 do HN.Carry.put(r, E("Bullets9mmBox")) end
    ok((P.of(r, E("Bullets9mmBox"))) < some / 1.7, "with two hundred of them they want no more")
    -- asked for: up to as many as were asked for, and never bought dear and sold back cheap
    local _, gid = home(2, {}, {})
    HN.Commons.ask(gid, "wall", "Base.Plank", 3, "a wall")
    local C = HN.Commons
    local p1 = P.of(gid, E("Plank"))
    for _ = 1, 3 do C.put(gid, E("Plank")) end
    local mine, more = P.of(gid, C.of(gid)[1]), P.of(gid, E("Plank"))
    ok(p1 >= 0.5 and near(mine, p1, 0.02) and more < p1 / 3, "planks they asked for: dear until they have them, not given back cheap, and a fourth is only a plank")
end

-- 4b. What the reviewers found (each failed before its fix)
local function found()
    local V, P = fresh(5)
    local function lone(things, skills)
        local r = person()
        skilled(r, skills or {})
        for _, t in ipairs(things) do for _ = 1, t[2] do r.inv[#r.inv + 1] = E(t[1]) end end
        HN.Carry.touch(r)
        return r
    end
    local function many(r, n, k) local b, sum = P.book(r), 0 for _ = 1, k do sum = sum + P.put(b, E(n), 1) end return sum end
    -- a box of things is the things in it
    local full = lone({ { "TinnedBeans", 60 }, { "Crisps", 10 } })
    ok(V.of("Base.TinnedBeans_Box").boxN == 6 and near(many(full, "TinnedBeans_Box", 1), many(full, "TinnedBeans", 6), 0.02), "a box of six tins is worth six tins, to somebody with a full larder")
    local empty = lone({})
    HN.Needs.set(empty, "hunger", 0.7)
    ok(near(many(empty, "TinnedBeans_Box", 1), many(empty, "TinnedBeans", 6), 0.1) and many(empty, "TinnedBeans_Box", 1) > many(empty, "TinnedBeans", 1) * 2, "and to somebody starving")
    ok(near(many(empty, "NailsBox", 1), many(empty, "Nails", 100), 0.02) and near(many(empty, "BandageBox", 1), many(empty, "Bandage", V.of("Base.BandageBox").boxN), 0.05), "a box of nails is a hundred nails, a box of bandages the bandages (" .. r2(many(empty, "NailsBox", 1)) .. ", " .. r2(many(empty, "Nails", 100)) .. "; " .. tostring(V.of("Base.BandageBox").boxN) .. ": " .. r2(many(empty, "BandageBox", 1)) .. ", " .. r2(many(empty, "Bandage", V.of("Base.BandageBox").boxN or 1)) .. ")")
    local piles = lone({ { "Nails", 300 } })
    ok(many(piles, "Nails", 100) < 0.45 and near(many(piles, "Nails", 100), many(piles, "NailsBox", 1), 0.01), "to somebody with three hundred nails another hundred are worth little, loose or in a box")
    -- what they would give most for is true
    local well = lone({ { "TinnedBeans", 8 }, { "WaterBottle", 5 }, { "Bandage", 5 }, { "BaseballBat", 1 }, { "Bag_Schoolbag", 1 }, { "Hammer", 1 } })
    local says = P.likes(well)
    ok(says ~= "coats" and says ~= "food" and says ~= "water" and says ~= "care", "in July somebody with enough of everything does not ask for coats or food (" .. tostring(says) .. ")")
    local shooter = lone({ { "Pistol", 1 }, { "Bullets9mmBox", 5 }, { "TinnedBeans", 8 }, { "WaterBottle", 5 }, { "Bandage", 5 } }, { Aiming = 6 })
    ok(P.likes(shooter) ~= "rounds", "nor somebody with two hundred and fifty rounds for rounds")
    local wrong = nil
    for _, d in ipairs({ 5, 30, 90, 200, 300 }) do
        worldHours = d * 24
        for _, x in ipairs({ { well, "water", "food", "care" }, { shooter, "rounds", "food", "water" } }) do
            HN.Needs.set(x[1], "hunger", 0) HN.Needs.set(x[1], "thirst", 0)
            local l = P.likes(x[1])
            for i = 2, 4 do if l == x[i] then wrong = l .. " on day " .. d end end
            if l == "coats" and V.world().cold < 0.3 then wrong = "coats on day " .. d end
        end
    end
    ok(wrong == nil, "nor at any time of the year (" .. tostring(wrong) .. ")")
    worldHours = 5 * 24 + 12
    HN.Needs.set(empty, "thirst", 0.9)
    ok(P.likes(empty) == "water" or P.likes(empty) == "food", "somebody starving and dry does say so")
    -- food in a bag is counted once
    local function two(bagged)
        local l, gid = home(2, {}, {})
        for _, r in ipairs(l) do
            local bag = E("Bag_Schoolbag")
            bag.worn = true
            r.inv = { bag }
            for _ = 1, 8 do table.insert(bagged and bag.n or r.inv, E("Crisps")) end
            HN.Carry.touch(r)
        end
        hours(1 / 30)
        return gid
    end
    local g1, g2 = two(false), two(true)
    ok(near(P.book(g1).have.food, P.book(g2).have.food, 0.01), "food in their bags counts as much as food in their pockets, and once")
    -- a hammer is a weapon and a hammer
    local carp = lone({ { "Axe", 1 }, { "BaseballBat", 1 } }, { Woodwork = 8 })
    ok((P.of(carp, E("Hammer"))) > 0.7, "a carpenter with an axe and a bat still wants a hammer")
    -- nobody has enough of what they have none of
    local bare = lone({ { "Pistol", 1 } })
    local offer = {}
    for i = 1, 6 do offer[i] = { e = E("TinnedBeans") } end
    HN.Carry.limit = function() return 1000 end
    local t = HN.Trade.weigh(bare, ST, "x", { offer[1] }, { bare.inv[1] })
    ok(t.verdict == "short" and t.why ~= "plentyfood", "one tin for their gun: too little, but not because they have enough to eat")
    t = HN.Trade.weigh(bare, ST, "x", offer, { bare.inv[1] })
    ok(t.why ~= "plentyfood", "nor with six")
    for i = 1, 4 do offer[i] = { e = E("Screwdriver") } end
    offer[5], offer[6] = nil, nil
    local hoarder = lone({ { "Generator", 1 } })
    t = HN.Trade.weigh(hoarder, ST, "x", offer, { hoarder.inv[1] })
    ok(t.verdict == "short" and t.why ~= "have", "four screwdrivers to somebody with none: not \"I've already got one\" (" .. tostring(t.why) .. ")")
    -- a wound
    local hurt = lone({})
    local before = P.of(hurt, E("SutureNeedle"))
    hurt.hp = { dummy = true }
    local _, p = P.put(P.book(hurt), E("SutureNeedle"), 1)
    ok(p.d > before * 2 and P.why(p, true) == "wound", "somebody wounded gives a good deal more for a suture needle, and says why")
    -- their share of what is put by
    local l, gid = home(3, {}, { { "Bandage", 80 }, { "WaterBottle", 60 } })
    hours(1 / 30)
    ok((P.of(l[2], E("Bandage"))) < (P.of(gid, E("Bandage"))) * 1.4 and (P.of(l[2], E("WaterBottle"))) < (P.of(gid, E("WaterBottle"))) * 1.6, "one of a house full of bandages and water does not pay as if there were none (" .. r2((P.of(l[2], E("Bandage")))) .. ", " .. r2((P.of(gid, E("Bandage")))) .. "; " .. r2((P.of(l[2], E("WaterBottle")))) .. ", " .. r2((P.of(gid, E("WaterBottle")))) .. ")")
    -- words that fit
    local tape = E("DuctTape")
    tape.u = 1
    _, p = P.put(P.book(empty), tape, 1)
    ok(P.why(p, false) ~= "worn", "a roll of tape half used up is not falling apart")
    _, p = P.put(P.book(empty), E("Bullets9mmBox"), 1)
    ok(P.why(p, false) == "nofit", "rounds for no gun of theirs do not fit; they are not \"enough\"")
    -- books, by the game's own names for the skills
    local medic = lone({}, { Doctor = 0 })
    ok((P.of(medic, E("BookFirstAid1"))) > 0.7 and (P.of(medic, E("BookCarpentry1"))) > 0.7 and (P.of(medic, E("BookFirstAid5"))) < 0.3, "a first book on first aid or carpentry teaches a beginner something, the fifth does not yet")
    -- a loaded magazine
    local gunner = lone({ { "Pistol", 1 } })
    local m1, m2 = E("9mmClip"), E("9mmClip")
    m2.am = 15
    ok((P.of(gunner, m2)) > (P.of(gunner, m1)) + 1, "a full magazine is worth its rounds as well")
    -- asked for: no fortune in nails
    local _, gn = home(2, {}, {})
    HN.Commons.ask(gn, "wall", "Base.Nails", 10, "a wall")
    ok(many(gn, "Nails", 10) < 2, "ten nails they asked for do not buy a gun")
    HN.Commons.ask(gn, "wall", "Base.Plank", 3, "a wall")
    _, p = P.put(P.book(gn), E("Plank"), 1)
    ok(P.why(p, false) ~= "noneofus" and P.why(p, true) == "asked", "a plank they asked for is not \"no use here\"")
    -- what is known of only as a sum (a base of yours)
    local real = HN.Commons.have
    local _, gy = home(3, {}, {})
    local poor = P.of(gy, E("Bandage"))
    HN.Commons.have = function(gid2, now) local h = real(gid2, now) h.care = 40 return h end
    ok((P.of(gy, E("Bandage"))) < poor / 2, "forty bandages known to lie in the boxes of a base count")
    HN.Commons.have = real
    -- known for, and what is scarce
    ok(P.known(carp) == "build" and P.known(shooter) == "shoot" and P.known(empty) == nil, "a carpenter is known for building, a shot for shooting, somebody with no skill for nothing")
    local seen = {}
    for d = 0, 400, 10 do worldHours = d * 24 seen[P.scarce() or "nothing"] = true end
    ok(seen.nothing and seen.warm and seen.rounds and seen.light, "what is hard to find changes over the year")
    nothingFailed({ "value", "price" })
end

-- 5. There and back is nothing
local function circles()
    local V, P, g = three(60)
    local pool = { "TinnedBeans", "Apple", "Steak", "WaterBottle", "Bandage", "RippedSheets", "AlcoholBandage", "Axe", "BaseballBat", "KitchenKnife", "Hammer", "Pistol", "Bullets9mmBox", "Bullets9mm", "9mmClip", "Bag_Schoolbag", "Plank", "NailsBox", "Antibiotics", "TinOpener", "Jacket_Padded", "BookFarming1", "CigarettePack", "Battery", "Pencil", "SutureNeedle", "TinnedBeans_Box", "Nails", "Nails", "BandageBox", "GardenHoe", "PipeBomb" }
    local worst = 0
    for _, who in ipairs({ g.hunters.gid, g.farm.gid, g.nurse.gid, g.nurse.list[1], g.hunters.list[2] }) do
        local b = P.book(who)
        for _ = 1, 12 do
            local list, sum, gross = {}, 0, 0
            for i = 1, 8 do list[i] = E(pool[dice(#pool)]) end
            for i = 1, 8 do local x, p = P.put(b, list[i], 1) sum = sum + x gross = gross + x end
            while #list > 0 do local x = P.put(b, table.remove(list, dice(#list)), -1) sum = sum - x end
            worst = math.max(worst, math.abs(sum) / gross)
        end
    end
    ok(worst < 0.02, "eight things in, and out again in any other order: it comes to nothing (" .. r2(worst * 100) .. " in a hundred)")
end

-- 6. Somebody who tries to make a living out of it. trust: how much they like him. Returns the least any of them ended
-- up with, against what they had; and how much his own pile is worth, at half time and at the end.
local PLAIN = function(V, P, list)
    local sum = 0
    for i = 1, #list do
        local e = list[i]
        local i2 = V.of(e.t)
        sum = sum + (e.cn ~= nil and 0.4 or e.fp ~= nil and e.fl * e.fp or e.bp ~= nil and 0.6 or i2.v)
    end
    return sum
end
local function dealer(trust, steps, smart)
    local V, P, g = three(60)
    HN.Bond.trust = function() return trust end
    local pile = {}
    for _, n in ipairs({ "TinnedBeans", "TinnedBeans", "TinnedBeans", "WaterBottle", "WaterBottle", "Bandage", "Bandage", "BaseballBat", "Hammer", "Pistol", "Bullets9mmBox", "308Box", "CigarettePack", "Antibiotics", "CarrotBagSeed2", "KitchenKnife" }) do pile[#pile + 1] = E(n) end
    local them, was = {}, {}
    for _, k in ipairs({ "hunters", "farm", "nurse" }) do
        local r = g[k].list[1]
        for _, n in ipairs({ "Bandage", "RippedSheets", "TinnedBeans", "Crisps", "WaterBottle", "BaseballBat", "KitchenKnife", "Screwdriver", "Bag_Schoolbag", "Matches", "Battery" }) do HN.Carry.put(r, E(n)) end
        HN.Carry.limit = function() return 1000 end
        them[#them + 1] = r
        was[r] = P.total(P.book(r))
    end
    local start, half, swaps = PLAIN(V, P, pile), nil, 0
    for s = 1, steps do
        local r = them[dice(#them)]
        local theirs, yours = {}, {}
        local inv = {}
        for _, x in ipairs(HN.Trade.theirs(r)) do for _, e in ipairs(x.items) do inv[#inv + 1] = e end end
        for _ = 1, dice(3) do local i = dice(#inv) if inv[i] ~= nil then theirs[#theirs + 1] = table.remove(inv, i) end end
        local from = {}
        for i = 1, #pile do from[i] = pile[i] end
        for _ = 1, dice(3) do local i = dice(#from) if from[i] ~= nil then yours[#yours + 1] = { e = table.remove(from, i) } end end
        local mine = {}
        for i = 1, #yours do mine[i] = yours[i].e end
        local good = PLAIN(V, P, theirs) > PLAIN(V, P, mine) or not smart and dice(3) == 1 and PLAIN(V, P, theirs) > PLAIN(V, P, mine) * 0.7
        if good and #theirs > 0 and #yours > 0 then
            local t = HN.Trade.weigh(r, ST, "you", yours, theirs)
            if t.verdict == "fair" or t.verdict == "rich" then
                swaps = swaps + 1
                for i = 1, #theirs do HN.Carry.drop(r, theirs[i]) pile[#pile + 1] = theirs[i] end
                for i = 1, #yours do
                    HN.Carry.put(r, yours[i].e)
                    for j = 1, #pile do if pile[j] == yours[i].e then table.remove(pile, j) break end end
                end
                r.deals = r.deals or {}
                r.deals.you = r.deals.you or { n = 0 }
                P.settled(r, "you", t)
            end
        end
        if s == math.floor(steps / 2) then half = PLAIN(V, P, pile) end
    end
    local least = 99
    for _, r in ipairs(them) do least = math.min(least, P.total(P.book(r)) - was[r]) end
    return least, start, half, PLAIN(V, P, pile), swaps
end
local function milking()
    for _, c in ipairs({ { 0, true, "strangers" }, { 60, true, "good friends" }, { 60, false, "good friends, and he takes a loss now and then to get round them" } }) do
        local least, start, half, last, swaps = dealer(c[1], 1500, c[2])
        ok(swaps >= 3, "(" .. c[3] .. ": he does trade, " .. swaps .. " times)")
        ok(least > -3.2, "fifteen hundred tries at " .. c[3] .. ": none of them ends up with less than they had, but for a favour (" .. r2(least) .. ")")
        ok(last < half * 1.12 and last < start * 3, "and his pile stops growing (" .. r2(start) .. ", " .. r2(half) .. ", " .. r2(last) .. ")")
    end
end

-- 7. Friends, fear, and there is an end to favours
local function favours()
    local V, P = fresh(5)
    local r = person()
    skilled(r, {})
    r.inv = { E("BaseballBat"), E("BaseballBat"), E("Hammer") }
    for _ = 1, 6 do HN.Carry.put(r, E("TinnedBeans")) HN.Carry.put(r, E("WaterBottle")) end
    local feel = { 0, 0 }
    HN.Bond.trust, HN.Bond.fear = function() return feel[1] end, function() return feel[2] end
    local function want(n) return HN.Trade.weigh(r, ST, "you", { { e = E("Pencil") } }, { n or r.inv[3] }) end
    local s = want()
    ok(near(s.want / s.loss, 1.25, 0.02), "a stranger wants a quarter more than even")
    feel[1] = 55
    local f = want()
    ok(f.want < f.loss * 0.9 and f.want > f.loss * 0.6, "a friend settles for less")
    r.deals = { you = { n = 1 } }
    for _ = 1, 12 do P.settled(r, "you", { loss = 1, gain = 0.7 }) end
    ok(want().want >= want().loss - 0.001, "after a good many favours even a friend wants what it is worth")
    hours(P.FAVOUR_MIN / 60 + 1)
    ok(near(want().want, f.want, 0.05), "some days later they are as easy as before")
    for _ = 1, 12 do P.settled(r, "you", { loss = 1, gain = 0 }) end
    local less = want().want
    P.settled(r, "you", { loss = 1, gain = 2 })
    ok(want().want < less, "and giving more than it was worth makes up for one")
    feel[1], feel[2] = 0, 60
    local a = HN.Trade.weigh(r, ST, "you", { { e = E("KitchenKnife") }, { e = E("Bandage") } }, { r.inv[3] })
    ok(want().want < s.want * 0.7, "somebody afraid settles for less, favour or not")
    ok(a.verdict ~= "fair" or a.gain >= a.loss * P.FORCED or a.forced == true, "and what they were pushed to is held to be forced")
end

-- 8. One worth, whichever way you trade
local function oneWorth()
    local V, P, g = three(60)
    local Bt, G, C = HN.Barter, HN.Group, HN.Commons
    local gid, r = g.nurse.gid, g.nurse.list[1]
    for _, n in ipairs({ "Axe", "Hammer", "SutureNeedle", "308Box", "Bag_Schoolbag", "Jacket_Padded", "Generator" }) do
        ok(near((P.of(gid, E(n))), (P.of(r, E(n))), 0.001) and near(Bt.worth(gid, E(n), "stuff", G.now()), (P.of(gid, E(n))), 0.001), "worth the same to one of them in front of you as to their group far away: " .. n)
    end
    -- the swap of groups goes by the same sums
    local A, B, ga, gb = twoGroups(70000, 70100, 3)
    HN.Commons.SHORT.water = function() return 0 end
    stock(ga, "Base.TinnedBeans", 40) stock(gb, "Base.Bandage", 12)
    local cargo = {}
    for i = 1, 6 do cargo[i] = E("TinnedBeans") HN.Carry.put(A[2], cargo[i]) end
    local give, get, forced, why = Bt.offer(ga, gb, cargo, "food", "care", G.now())
    ok(give ~= nil and #get >= 1 and #get <= 6, "beans for bandages, between two who each have what the other lacks (" .. tostring(why) .. ", " .. tostring(give and #give) .. " for " .. tostring(get and #get) .. ")")
    local o = P.lastOffer
    ok(o.gainB >= o.lossB * 1.2 and o.gainA >= o.lossA * 1.2, "both gain by it")
    local t0a, t0b = P.total(P.book(ga)), P.total(P.book(gb))
    for _, e in ipairs(give) do HN.Carry.drop(A[2], e) C.put(gb, e, true) end
    for _, e in ipairs(get) do C.take(gb, e) HN.Carry.put(A[2], e) end
    hours(1 / 30)
    ok(P.total(P.book(ga)) > t0a and P.total(P.book(gb)) > t0b, "and have more after it than before, by their own books")
    Bt.done(ga, gb, "food", "care", give, get, forced, { A[2] }, B, G.now())
    -- afraid of the callers: they give more than it is worth to them, and it is held to be forced
    local std = G.standing
    local one = { E("TinnedBeans"), E("TinnedBeans") }
    for i = 1, 2 do HN.Carry.put(A[3], one[i]) end
    stock(gb, "Base.Bandage", 20)
    local _, g0, f0 = Bt.offer(ga, gb, one, "food", "care", G.now())
    G.standing = function(x, y, n) local r = std(x, y, n) if x == gb then local c = {} for k, z in pairs(r) do c[k] = z end c.fear, c.like = 60, 0 return c end return r end
    local _, g1, f1 = Bt.offer(ga, gb, one, "food", "care", G.now())
    G.standing = std
    ok(g0 ~= nil and g1 ~= nil and f0 == false and #g1 >= #g0 and (f1 == true or P.lastOffer.gainB >= P.lastOffer.lossB * P.FORCED), "people afraid of the callers give as much or more, and below even it counts as leaned on (" .. #g0 .. ", " .. #g1 .. ", " .. tostring(f1) .. ")")
    -- what is not in the book costs them all the same
    local lone = person()
    skilled(lone, {})
    HN.Needs.set(lone, "hunger", 0.6)
    ok((P.put(P.book(lone), E("TinnedBeans"), -1)) > 0.5 and (P.put(P.book(lone), E("Bullets9mmBox"), -1)) > 1, "a tin and a box of rounds nobody wrote down are not given away for nothing")
    -- nothing they would give for it, and why
    local _, _, _, no = Bt.offer(ga, g.nurse.gid, { E("Pencil") }, "stuff", "care", G.now())
    ok(no == "worth", "a pencil for a nurse's bandages: no")
    -- when it breaks, the old rule goes on
    local bend = P.bend
    P.bend = function() error("broken on purpose") end
    local t = HN.Trade.weigh(r, ST, "you", { { e = E("Pencil") } }, { HN.Commons.of(gid)[1] })
    ok(t.verdict ~= nil and HN.disabled["price.weigh"] == true, "if it breaks, trading goes on by the old rule")
    ok(Bt.worth(gid, E("Axe"), "arms", G.now()) > 0 and Bt.offer(ga, gb, cargo, "food", "care", G.now()) ~= false, "and between groups as well")
    P.bend = bend
end

-- How often two groups come to a swap, by the new rule and the old. (No price so high that nobody trades.)
local function rate()
    local n, new, old, items = 0, 0, 0, { 0, 0 }
    local pool = { food = { "TinnedBeans", "Crisps", "Apple", "Potato" }, care = { "Bandage", "RippedSheets", "AlcoholBandage" }, arms = { "BaseballBat", "KitchenKnife", "Axe" } }
    for round = 1, 150 do
        local V, P = fresh(dice(300))
        HN.Commons.SHORT.water, HN.Commons.SHORT.arms = function() return 0 end, function() return 0 end
        local craft = { {}, { Farming = 5 }, { Doctor = 4 }, { Aiming = 4, Trapping = 3 } }
        local hs = {}
        for i = 1, 2 do
            local th = {}
            -- (one has food and few bandages, the other the other way round, more or less)
            for k, l in pairs(pool) do
                local rich = k == (i == 1 and "food" or "care") or k == "arms"
                for _, t in ipairs(l) do th[#th + 1] = { t, rich and 2 + dice(k == "food" and 20 or 5) or dice(3) == 1 and 1 or 0 } end
            end
            local l, gid = home(1 + dice(3), { craft[dice(4)] }, th)
            hs[i] = { l = l, gid = gid }
        end
        hours(1 / 30)
        local Bt, a, b = HN.Barter, hs[1].gid, hs[2].gid
        local have, want = Bt.wares(a, HN.Group.now())
        if have ~= nil then
            local cargo = {}
            for _, e in ipairs(HN.Commons.of(a)) do if HN.Commons.kind(e) == have and #cargo < 6 then cargo[#cargo + 1] = e end end
            if #cargo > 0 and HN.Commons.short(b, want) < HN.Envoy.ASK then
                n = n + 1
                local give, get = Bt.offer(a, b, cargo, have, want, HN.Group.now())
                if give ~= nil then new, items[1] = new + 1, items[1] + #get / #give end
                P.ON = false
                give, get = Bt.offer(a, b, cargo, have, want, HN.Group.now())
                if give ~= nil then old, items[2] = old + 1, items[2] + #get / #give end
                P.ON = true
            end
        end
        for k in pairs(HN.disabled) do OUT("DISABLED " .. k) end
    end
    return n, new, old, items[1] / math.max(1, new), items[2] / math.max(1, old)
end
local function trading()
    local n, new, old, r1, r0 = rate()
    ok(n >= 10 and new >= n * 0.5 and new >= old * 0.8, "of " .. n .. " callers with something to sell and something they lack, " .. new .. " come to a swap (" .. old .. " by the old rule); things had for each one given " .. r2(r1) .. " (" .. r2(r0) .. ")")
end

-- 9. They can say why
local function words()
    local V, P = fresh(5)
    local D = dofile("Contents/mods/HumanNature/common/media/lua/shared/HumanNature/HN_TalkData.lua")
    local miss = ""
    for _, w in ipairs({ "gone", "season", "summer", "power", "mains", "worn", "stale", "asked", "have", "good", "junk", "wound", "nofit" }) do if D.count["why_" .. w] == nil then miss = miss .. " " .. w end end
    for w in pairs(P.CRAFT) do if w ~= "sew" and D.count["why_" .. w] == nil then miss = miss .. " " .. w end end
    for _, w in ipairs({ "wehunt", "wegrow", "learn", "noneofus" }) do if D.count["why_" .. w] == nil then miss = miss .. " " .. w end end
    for _, k in ipairs({ "food", "water", "care", "rounds" }) do for _, d in ipairs({ "need", "plenty" }) do if D.count["why_" .. d .. k] == nil then miss = miss .. " " .. d .. k end end end
    -- somebody living alone says them too
    local we = nil
    for k, l in string.gmatch(read("Contents/mods/HumanNature/common/media/lua/shared/Translate/EN/IG_UI.json"), '"IGUI_HNT_([%w_]+)"%s*:%s*"([^\n]*)"') do
        if string.find(k, "^why_") or string.find(k, "^trade_pays") or string.find(k, "^trade_known") or string.find(k, "^trade_scarce") then
            for w in string.gmatch(string.lower(l), "%a+") do if w == "we" or w == "us" or w == "our" then we = l end end
        end
    end
    ok(we == nil, "no \"we\" where somebody alone may be speaking (" .. tostring(we) .. ")")
    ok(miss == "", "there are words for every reason (missing:" .. miss .. ")")
    -- and every reason that comes up is one of them
    local odd = nil
    for _, day in ipairs({ 5, 100, 185 }) do
        local V2, P2, g = three(day)
        for _, k in ipairs({ "hunters", "farm", "nurse" }) do
            for t in pairs(GI.raw) do
                if string.find(t, "[aeiou]r$") or string.find(t, "Bag_S") or string.find(t, "Box$") or string.find(t, "Seed") then
                    local e = entry(t)
                    local x, p = P2.put(P2.book(g[k].gid), e, 1)
                    for _, up in ipairs({ true, false }) do local w = P2.why(p, up) if w ~= nil and D.count["why_" .. w] == nil then odd = t .. ": " .. w end end
                    if not (x >= 0 and x < 200) then odd = t .. " " .. tostring(x) end
                end
            end
            if k == "hunters" and day == 5 then ok(P2.likes(g[k].list[1]) ~= nil, "asked what they would give most for, they know (" .. tostring(P2.likes(g[k].list[1])) .. ")") end
        end
        nothingFailed({ "value", "price" })
    end
    ok(odd == nil, "hundreds of things, three homes, three times of the year: a sound price and a reason with words (" .. tostring(odd) .. ")")
end

for _, c in ipairs({ { "things", things }, { "world", world }, { "people", people3 }, { "needs", needs }, { "found", found }, { "circles", circles }, { "milking", milking }, { "favours", favours }, { "oneworth", oneWorth }, { "trading", trading }, { "words", words } }) do
    if WHAT == nil or WHAT == c[1] then
        local fine, err = pcall(c[2])
        H.expect(fine, c[1] .. " ran to the end (" .. tostring(err) .. ")")
    end
end
H.done()
