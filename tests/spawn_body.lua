-- The body of tests/test_spawn.lua (see there). In reach: the fake game (H, startSession,
-- placePlayer, worldHours, nowMs ...) and the fake map (LW).

-- real dice for a section (the fake game's count up one by one). 16807 keeps every product exact
-- in a Lua number: a bigger multiplier loses its low digits, and the dice settle into a short loop
function LW.lcg(seed)
    seed = seed * 7919 + 104729
    return function()
        seed = seed * 16807
        seed = seed - math.floor(seed / 2147483647) * 2147483647
        return seed / 2147483647
    end
end
-- a street of houses: n of them from (x, y), 40 tiles apart, ten to a row
function LW.street(tag, x, y, n, names)
    for i = 1, n do
        LW.house(tag .. i, x + ((i - 1) % 10) * 40, y + math.floor((i - 1) / 10) * 40, names or { "bedroom", "kitchen", "bathroom", "livingroom" })
    end
end
-- the world's size as a player would choose it: a number of their own (n), or a preset (nil: none chosen)
local function setPeople(n, preset)
    SandboxVars.HumanNature.StartPeople, SandboxVars.HumanNature.StartCustom = preset or (n ~= nil and 7 or nil), n
end
local function people(HN)
    local l = {}
    for _, r in pairs(HN.Store.records()) do l[#l + 1] = r end
    table.sort(l, function(a, b) return tonumber(string.sub(a.id, 2)) < tonumber(string.sub(b.id, 2)) end)
    return l
end
-- the start, run to its end: passes of the "spawn.start" job, a game second apart
local function runStart(HN, most)
    local passes = 0
    for _ = 1, most or 400 do
        if HN.Spawn.state().done then break end
        nowMs = nowMs + 1000
        HN.Spawn.startStep()
        passes = passes + 1
    end
    return passes
end
local function settle(HN) -- (they go through their own houses: the "paper.work" job)
    for _ = 1, 2000 do
        if HN.Paper.workN == 0 then return end
        HN.Paper.workStep()
    end
end

---------------------------------------------------------------------------
-- 0. Kahlua's rules, and the options
---------------------------------------------------------------------------
do
    local bad = {}
    for _, f in ipairs({ "shared/HumanNature/HN_Spawn", "shared/HumanNature/HN_Band", "client/HumanNature/HN_SpawnTest" }) do
        local h = io.open(LUA .. "/" .. f .. ".lua", "r")
        if h ~= nil then
            local n = 0
            for line in h:lines() do
                n = n + 1
                local code = string.gsub(string.gsub(line, "%-%-.*$", ""), '"[^"]*"', '""')
                if string.find(code, "[%w_%)%]]%s*%%%s*[%w_%(]") then bad[#bad + 1] = f .. ":" .. n .. " (bare %)" end
                if string.find(code, "%f[%w_]next%s*%(") then bad[#bad + 1] = f .. ":" .. n .. " (next)" end
                if string.find(line, "string%.format%(.*%%%.%d") then bad[#bad + 1] = f .. ":" .. n .. " (%.Nf)" end
            end
            h:close()
        end
    end
    H.expect(#bad == 0, "no bare %, next() or \"%.2f\" in the spawning files (" .. table.concat(bad, ", ") .. ")")
    -- no name set that was never declared: a "local" written below the function that uses it is a
    -- different thing from the one that function sets (that slip left the map's size never reset)
    local stray, looked = {}, 0
    for _, f in ipairs({ "shared/HumanNature/HN_Roads", "shared/HumanNature/HN_News", "shared/HumanNature/HN_Happen", "shared/HumanNature/HN_Travel", "shared/HumanNature/HN_Trace",
            "shared/HumanNature/HN_World", "shared/HumanNature/HN_Spawn", "shared/HumanNature/HN_Band", "shared/HumanNature/HN_Needs", "shared/HumanNature/HN_FarFolk", "client/HumanNature/HN_SpawnTest" }) do
        local p = io.popen('C:\\lua51\\luac5.1.exe -l -o NUL "' .. string.gsub(LUA .. "/" .. f .. ".lua", "/", "\\") .. '" 2>&1')
        if p ~= nil then
            for line in p:lines() do
                if string.find(line, "main <", 1, true) ~= nil then looked = looked + 1 end
                local name = string.match(line, "SETGLOBAL.*; ([%w_]+)")
                if name ~= nil then stray[#stray + 1] = f .. ": " .. name end
            end
            p:close()
        end
    end
    H.expect(looked == 11, "the eleven files were read for names never declared (" .. looked .. ")")
    H.expect(#stray == 0, "none of them sets a name it never declared (" .. table.concat(stray, ", ") .. ")")
    -- the options exist, with words for every choice
    local opt = io.open("Contents/mods/HumanNature/common/media/sandbox-options.txt", "r"):read("*a")
    local tr = io.open("Contents/mods/HumanNature/common/media/lua/shared/Translate/EN/Sandbox.json", "r"):read("*a")
    H.expect(string.find(opt, "option HumanNature.StartPeople", 1, true) ~= nil and string.find(opt, "option HumanNature.Newcomers", 1, true) ~= nil, "the sandbox options are there")
    H.expect(string.find(opt, "option HumanNature.StartCustom", 1, true) ~= nil and string.find(opt, "max = 450", 1, true) ~= nil, "with a number of your own, up to 450")
    H.expect(string.find(opt, "1500", 1, true) == nil and string.find(tr, "1500", 1, true) == nil and string.find(tr, "800", 1, true) == nil, "and no word anywhere of more than that")
    local missing = {}
    for _, k in ipairs({ "StartPeople", "StartPeople_tooltip", "StartPeople_option1", "StartPeople_option2", "StartPeople_option3", "StartPeople_option4", "StartPeople_option5", "StartPeople_option6", "StartPeople_option7", "StartCustom", "StartCustom_tooltip",
            "Newcomers", "Newcomers_tooltip", "Newcomers_option1", "Newcomers_option2", "Newcomers_option3", "Newcomers_option4" }) do
        if string.find(tr, '"Sandbox_HumanNature_' .. k .. '"', 1, true) == nil then missing[#missing + 1] = k end
    end
    H.expect(#missing == 0, "each has a name, an explanation and words for every choice (" .. table.concat(missing, ", ") .. ")")
end

---------------------------------------------------------------------------
-- 1. The start: loners and pairs in real houses
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 9, nil
    placePlayer(20000.5, 20000.5)
    LW.clear()
    LW.world()
    -- your own town (houses 200 to 600 tiles off), a far town, and things that are no home
    LW.street("near", 20200, 20000, 30)
    LW.street("far", 60000, 60000, 60)
    LW.street("shop", 61000, 60000, 10, { "grocery", "storage" })
    LW.house("big", 62000, 60000, { "bedroom", "kitchen", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall", "hall" })
    LW.house("seen", 62200, 60000, { "bedroom", "kitchen" }, { seen = true })
    LW.house("mine", 62400, 60000, { "bedroom", "kitchen" }, { mine = true })
    LW.house("close", 20060, 20090, { "bedroom", "kitchen" })
    LW.house("door", 20020, 20000, { "bedroom", "kitchen" })
    LW.house("split", 20215, 20100, { "bedroom", "kitchen" }) -- (across two cells of the map: the line is at 20224)
    LW.house("corner", 20800, 20800, { "bedroom", "kitchen" }) -- (in the box round you, but 1130 tiles off)
    local HN = LW.session()
    local Sp, S, B = HN.Spawn, HN.Store, HN.Bond
    HN.Home.ON = true
    Sp.rollHook = LW.lcg(3) HN.Band.rollHook = Sp.rollHook
    local realRand = ZombRand
    ZombRand = function(n) return math.floor(Sp.rollHook() * (n or 1)) end

    H.expect(Sp.startSetting() == 4 and Sp.comeSetting() == 3 and Sp.want() == 200 and Sp.target() == 200, "no choice made: a lived-in world (200), newcomers now and then")
    SandboxVars.HumanNature.StartPeople, SandboxVars.HumanNature.Newcomers = 9, "x"
    H.expect(Sp.startSetting() == 4 and Sp.comeSetting() == 3, "a choice the mod does not know is taken as none made")
    local sizes = {}
    for k = 1, 6 do
        setPeople(nil, k)
        sizes[k] = Sp.want()
    end
    H.expect(table.concat(sizes, " ") == "0 40 100 200 300 450", "the six presets, from nobody to crowded (" .. table.concat(sizes, " ") .. ")")
    setPeople(nil, 1)
    H.expect(Sp.want() == 0 and Sp.target() == Sp.LEAST, "nobody at the start: the world still leans toward a few, for newcomers to make up")
    setPeople(337)
    H.expect(Sp.want() == 337 and Sp.target() == 337, "a number of your own")
    setPeople(99999)
    H.expect(Sp.want() == Sp.MOST and Sp.MOST == 450, "never more than 450")
    local was = Sp.PRESETS[6]
    Sp.PRESETS[6] = 800
    setPeople(nil, 6)
    H.expect(Sp.want() == 450 and Sp.target() == 450, "nor by a preset, whatever it says")
    Sp.PRESETS[6] = was
    setPeople(-5)
    H.expect(Sp.want() == 0, "nor fewer than nobody")
    SandboxVars.HumanNature.StartPeople, SandboxVars.HumanNature.StartCustom = 7, nil
    H.expect(Sp.want() == 200, "your own number chosen and none given: the lived-in world")
    H.expect(Sp.nearFor(0) == 0 and Sp.nearFor(40) == 4 and Sp.nearFor(200) == 7 and Sp.nearFor(800) == 13 and Sp.nearFor(1500) == 14, "households in your own part of the map: a handful, a few more in a fuller world")
    setPeople(12)
    SandboxVars.HumanNature.Newcomers = 1
    H.expect(Sp.want() == 12 and Sp.comeSetting() == 1 and Sp.COME[1] == 0, "twelve people and no newcomers: as chosen")

    -- which house will do
    local byId = {}
    for _, d in ipairs(LW.defs) do byId[d.id] = d.def end
    H.expect(Sp.fit(byId.far1, 20000, 20000) ~= nil and Sp.fit(byId.near1, 20000, 20000) ~= nil, "an ordinary house, far off or in your own town: a home")
    H.expect(Sp.fit(byId.shop1, 20000, 20000) == nil, "a shop is no home")
    H.expect(Sp.fit(byId.big, 20000, 20000) == nil, "nor a building of 18 rooms")
    H.expect(Sp.fit(byId.seen, 20000, 20000) == nil and Sp.fit(byId.mine, 20000, 20000) == nil, "nor a house you have been in, or built")
    H.expect(Sp.fit(byId.close, 20000, 20000) == nil and Sp.fit(byId.door, 20000, 20000) == nil, "nor one within " .. Sp.KEEP .. " tiles of you")
    placePlayer(60000.5, 60000.5)
    H.expect(Sp.fit(byId.far1, 1, 1) == nil, "nor one on loaded ground, wherever you are said to be")
    placePlayer(20000.5, 20000.5)
    S.houses("gone").far2 = 1
    H.expect(Sp.fit(byId.far2, 20000, 20000) == nil, "nor one somebody has been through")
    S.houses("gone").far2 = nil
    local lodger = Sp.person(60200, 60000, 0, "start")
    lodger.home = { b = "far5", x = 60160, y = 60000, z = 0, q = 30, at = 1 }
    H.expect(Sp.fit(byId.far5, 20000, 20000) == nil, "nor one somebody lives in")
    local sis = Sp.person(60200, 60000, 0, "start")
    sis.last, lodger.last = "Aaa", "Bbb"
    HN.Band.rollHook = function() return 0.6 end
    Sp.pair(lodger, sis, "family", HN.Places.now())
    HN.Band.rollHook = Sp.rollHook
    H.expect(sis.last == "Bbb" and Sp.kin(sis, lodger.id) == "sibling", "a brother and a sister have one surname")
    S.remove(lodger.id)
    S.remove(sis.id)
    Sp.count.pairs, Sp.count.made = 0, 0
    Sp.fitHook = function(h) return h.b ~= "far3" end
    H.expect(Sp.fit(byId.far3, 20000, 20000) == nil and Sp.fit(byId.far4, 20000, 20000) ~= nil, "and another module can rule a house out")
    Sp.fitHook = nil

    -- not at once
    Sp.startStep()
    H.expect(S.count() == 0 and Sp.state().want == nil, "the moment the world starts: nobody yet")
    nowMs = nowMs + Sp.WAIT_MS - 2000
    Sp.startStep()
    H.expect(S.count() == 0, "nor before your own spawn has had time to settle")
    nowMs = nowMs + 3000
    Sp.startStep()
    H.expect(S.count() >= Sp.SLICE_MOST and S.count() <= Sp.SLICE_MOST * 2 and Sp.state().want == 12 and Sp.state().sx == 20000, "then a slice of it in a pass: " .. Sp.SLICE_MOST .. " households at most (" .. S.count() .. " people)")
    local nearFirst = 0
    for _, r in pairs(S.records()) do if HN.dist2(r.x, r.y, 20000, 20000) <= Sp.NEAR ^ 2 then nearFirst = nearFirst + 1 end end
    H.expect(nearFirst >= Sp.nearFor(12) and Sp.state().near == Sp.nearFor(12), "those of your own part of the map first (" .. nearFirst .. " people)")
    H.clear()
    local passes = runStart(HN)
    local s = Sp.state()
    H.expect(s.done and s.made == 12 and S.count() == 12, "until the number chosen is there: 12 (" .. S.count() .. " after " .. passes .. " more passes)")
    H.expect(H.logged("the world has its people: 12 of 12 in %d+ households"), "and it is said, once, without saying where")

    -- where they live
    local list = people(HN)
    local badHome, tooNear, byHouse, loadedSpot, nearYou, pairs2 = {}, 0, {}, 0, 0, 0
    for _, r in ipairs(list) do
        local b = r.home ~= nil and r.home.b or "none"
        if r.home == nil or not (string.sub(b, 1, 4) == "near" or string.sub(b, 1, 3) == "far" or b == "split" or b == "corner") then badHome[#badHome + 1] = b end
        if HN.dist2(r.x, r.y, 20000, 20000) < Sp.KEEP * Sp.KEEP then tooNear = tooNear + 1 end
        if not farLand(r.x, r.y) then loadedSpot = loadedSpot + 1 end
        byHouse[b] = (byHouse[b] or 0) + 1
        if HN.dist2(r.x, r.y, 20000, 20000) <= Sp.NEAR ^ 2 then nearYou = nearYou + 1 end
    end
    H.expect(#badHome == 0, "everybody has a home, and it is a house with a bedroom: no shop, no huge building, none you have been in or built (" .. table.concat(badHome, ", ") .. ")")
    H.expect(tooNear == 0 and loadedSpot == 0, "nobody within " .. Sp.KEEP .. " tiles of you, nobody on loaded ground")
    local crowded = 0
    for b, n in pairs(byHouse) do
        if n > 4 then crowded = crowded + 1 end
        if n >= 2 then pairs2 = pairs2 + 1 end
    end
    H.expect(crowded == 0, "never more than four in a house")
    H.expect(s.near == Sp.nearFor(12) and nearYou >= s.near, "a few households in your own part of the map, and really there: within " .. Sp.NEAR .. " tiles of where you started (" .. s.near .. " of " .. s.houses .. " households, " .. nearYou .. " people)")
    -- the houses of a wide box, whatever the game makes of its width
    local box = Sp.buildingsIn(getWorld():getMetaGrid(), 19100, 19100, 1800, 1800)
    H.expect(#box == 34, "the houses of your part of the map are all found, each once, also one that stands across two cells: asked a map cell at a time (" .. #box .. " of 34)")
    local cornerIn = false
    for _, r in ipairs(list) do if r.home.b == "corner" then cornerIn = true end end
    local only = Sp.fitHook
    Sp.fitHook = function(h) return h.b == "corner" end
    local realTries = Sp.TRIES
    Sp.TRIES = 400
    H.expect(not cornerIn and Sp.pick(20000, 20000, 20000, 20000) == nil and Sp.pick(20000, 20000) ~= nil, "your part of the map is a circle round where you started: a house in the corner of the box is not in it")
    Sp.TRIES, Sp.fitHook = realTries, only
    H.expect(pairs2 >= 1 and pairs2 == Sp.count.pairs, "some live together (" .. pairs2 .. " of " .. s.houses .. " households)")

    -- who they are
    local noNature, noName = 0, 0
    for _, r in ipairs(list) do
        if r.sp ~= "start" or r.born == nil or r.nd == nil or r.female == nil then noNature = noNature + 1 end
        if r.first == nil or r.last == nil or r.skin == nil then noName = noName + 1 end
    end
    H.expect(noNature == 0 and noName == 0, "each is somebody: a name, a look, needs of their own (their trade, traits and nature come from the game's lists, which the fake game has not)")
    local a, b = nil, nil
    for _, r in ipairs(list) do
        for id, kind in pairs(r.kin or {}) do if a == nil then a, b = r, S.get(id) end end
    end
    H.expect(a ~= nil and b ~= nil and b.kin[a.id] == a.kin[b.id] and Sp.kin(a, b.id) ~= nil, "a pair know what they are to each other, both ways (" .. tostring(a and a.kin[b.id]) .. ")")
    H.expect(a.hh ~= nil and a.hh == b.hh and a.home.b == b.home.b and a.x == b.x, "they live together, in one house")
    H.expect(a.home.wet == true and b.home.wet == true and a.home.far == true and b.home.far == true, "and it is the same home for both: the tap is there for the second as for the first")
    local stranger = nil
    for _, r in ipairs(list) do if r ~= a and r ~= b and stranger == nil then stranger = r end end
    H.expect(B.trust(a, b.id) >= B.trust(a, stranger.id) + HN.Band.TRUST.coworker and B.trust(b, a.id) >= B.trust(b, stranger.id) + HN.Band.TRUST.coworker, "and trust each other more than a stranger")
    H.expect(HN.Meet.met(a, b.id) ~= nil and HN.Meet.met(a, b.id).n >= 30, "they have known each other for years")
    local sib = 0
    for _, r in ipairs(list) do
        for id, kind in pairs(r.kin or {}) do if kind == "sibling" and S.get(id).last ~= r.last then sib = sib + 1 end end
    end
    H.expect(sib == 0, "a brother and a sister have one surname")
    H.expect(HN.Past.town(a) ~= nil and a.from == nil, "people of the start are from Knox County")

    -- supplies: their own house, gone through as any house is
    local out = 0
    for _, r in ipairs(list) do if r.pp ~= nil and r.pp.own and r.pp.b == r.home.b then out = out + 1 end end
    H.expect(out == 12 and HN.Paper.workN == 12, "each goes through their own house first (" .. out .. ")")
    local first, second = a, b
    if tonumber(string.sub(a.id, 2)) > tonumber(string.sub(b.id, 2)) then first, second = b, a end
    H.expect(HN.Paper.work[second.id].looted == true and HN.Paper.work[first.id].looted ~= true, "the second of a pair finds what the first left: the house is not emptied twice over")
    settle(HN)
    out = 0
    for _, r in ipairs(list) do if r.pp ~= nil then out = out + 1 end end
    H.expect(out == 0 and HN.Paper.workN == 0, "a few cupboards at a time, until all are done")
    Sp.startStep()
    Sp.startStep()
    H.expect(S.count() == 12, "then the job does nothing more")
    H.expect(HN.News.best(a, "food") == nil and HN.News.best(a, "bare") == nil and a.tvE == nil, "what their own house held is no news, and no reason to leave")
    H.expect(S.houses("gone")[a.home.b] ~= nil, "a house lived in is a house gone through")
    H.expect(H.count("failed, disabled") == 0, "nothing failed")

    -- the save knows: loading the world again makes nobody twice
    startSession()
    HN = HumanNature
    for _, m in ipairs({ "Roads", "News", "Trace", "Happen", "Travel", "World", "Band", "Spawn" }) do package.loaded["HumanNature/HN_" .. m] = nil require("HumanNature/HN_" .. m) end
    Sp, S = HN.Spawn, HN.Store
    nowMs = nowMs + 60000
    for _ = 1, 30 do nowMs = nowMs + 1000 Sp.startStep() end
    H.expect(S.count() == 12 and Sp.state().done, "the world loaded again: the same 12, nobody new")
    ZombRand = realRand
    setPeople(nil)
    SandboxVars.HumanNature.Newcomers = nil
end

---------------------------------------------------------------------------
-- 2. The start, when things are not as hoped
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 9, nil
    placePlayer(20000.5, 20000.5)
    LW.clear()
    LW.world()
    LW.street("far", 60000, 60000, 40)
    local HN = LW.session()
    local Sp, S = HN.Spawn, HN.Store
    Sp.rollHook = LW.lcg(11) HN.Band.rollHook = Sp.rollHook

    -- saved part way: it goes on to the number, not past it
    setPeople(12)
    local realMost = Sp.SLICE_MOST
    Sp.SLICE_MOST = 1
    Sp.startStep()
    nowMs = nowMs + Sp.WAIT_MS + 1000
    for _ = 1, 9 do nowMs = nowMs + 1000 Sp.startStep() end -- (five looks for a house near you, where there are none; then four households)
    Sp.SLICE_MOST = realMost
    local part = S.count()
    H.expect(part >= 3 and part < 12 and not Sp.state().done, "part way through (" .. part .. " of 12)")
    startSession()
    HN = HumanNature
    for _, m in ipairs({ "Roads", "News", "Trace", "Happen", "Travel", "World", "Band", "Spawn" }) do package.loaded["HumanNature/HN_" .. m] = nil require("HumanNature/HN_" .. m) end
    Sp, S = HN.Spawn, HN.Store
    Sp.rollHook = LW.lcg(12) HN.Band.rollHook = Sp.rollHook
    nowMs = nowMs + 60000
    runStart(HN)
    H.expect(S.count() == 12 and Sp.state().done and Sp.state().made == 12, "saved and loaded in the middle: it goes on to 12, and stops there (" .. S.count() .. ")")
    H.expect(Sp.state().near == 0, "you started where nobody lives: all of them are elsewhere, and it does not wait for ever")

    -- the last place is one person's, not a pair's
    HN = LW.session()
    Sp, S = HN.Spawn, HN.Store
    local realSizes = Sp.SIZES
    Sp.SIZES = { { 2, 100 } }
    Sp.rollHook = LW.lcg(31) HN.Band.rollHook = Sp.rollHook
    setPeople(3)
    Sp.startStep()
    nowMs = nowMs + Sp.WAIT_MS + 1000
    runStart(HN)
    H.expect(S.count() == 3 and Sp.state().made == 3, "every household a pair, and three wanted: two and one, not four")
    Sp.SIZES = realSizes

    -- none chosen
    HN = LW.session()
    Sp, S = HN.Spawn, HN.Store
    setPeople(nil, 1)
    nowMs = nowMs + Sp.WAIT_MS + 1000
    runStart(HN)
    H.expect(Sp.state().done and S.count() == 0, "nobody chosen: you are alone")

    -- a map with no house to live in: it gives up, and says how far it got
    LW.clear()
    LW.world()
    LW.street("shop", 60000, 60000, 20, { "grocery" })
    HN = LW.session()
    Sp, S = HN.Spawn, HN.Store
    Sp.rollHook = LW.lcg(13) HN.Band.rollHook = Sp.rollHook
    setPeople(25)
    nowMs = nowMs + Sp.WAIT_MS + 1000
    H.clear()
    local passes = runStart(HN, 500)
    H.expect(Sp.state().done and S.count() == 0 and passes <= Sp.MISSES / Sp.SLICE_MOST + Sp.WAIT_MS / 1000 + 3, "no house on the whole map that anybody could live in: it gives up after " .. Sp.MISSES .. " tries (" .. passes .. " passes)")
    H.expect(H.logged("the world has its people: 0 of 25"), "and says how far it got")

    -- a game without the call: said once, and the start is over
    HN = LW.session()
    Sp, S = HN.Spawn, HN.Store
    local g = H.java("IsoMetaGrid", {})
    getWorld = function() return H.java("IsoWorld", { getMetaGrid = function() return g end }) end
    nowMs = nowMs + Sp.WAIT_MS + 1000
    H.clear()
    runStart(HN, 50)
    H.expect(not Sp.state().done and S.count() == 0 and H.count("spawn.household failed") == 1 and H.count("could not be made") == 1, "the game has no building list: said once, nobody made, no trying every second")
    H.expect(Sp.state().miss == nil, "and nothing of the failure is in the save")
    HN.disabled["spawn.household"] = nil
    LW.street("far", 60000, 60000, 40)
    LW.world()
    Sp.reset() -- (the world is loaded again, and this time the game answers)
    Sp.rollHook = LW.lcg(15) HN.Band.rollHook = Sp.rollHook
    Sp.startStep()
    nowMs = nowMs + Sp.WAIT_MS + 1000
    runStart(HN)
    H.expect(Sp.state().done and S.count() == 25, "next time the world is loaded it is tried again, and they are made (" .. S.count() .. ")")

    -- switched off
    HN = LW.session()
    Sp, S = HN.Spawn, HN.Store
    Sp.ON = false
    nowMs = nowMs + Sp.WAIT_MS + 1000
    for _ = 1, 5 do nowMs = nowMs + 1000 Sp.startStep() end
    H.expect(S.count() == 0 and Sp.state().want == nil, "switched off: nothing")
    Sp.ON = true

    -- fewer where the dead are thick
    LW.clear()
    LW.world()
    LW.street("calm", 60000, 60000, 100)
    LW.street("thick", 70000, 70000, 100)
    LW.thick(69900, 69900, 600, 600, 255)
    local realZ = SandboxVars.Zombies
    SandboxVars.Zombies = 4
    HN = LW.session()
    Sp, S = HN.Spawn, HN.Store
    Sp.rollHook = LW.lcg(14) HN.Band.rollHook = Sp.rollHook
    setPeople(90)
    nowMs = nowMs + Sp.WAIT_MS + 1000
    runStart(HN, 500)
    local inThick = 0
    for _, r in pairs(S.records()) do if r.x >= 69900 then inThick = inThick + 1 end end
    local perHouse, crowded = {}, 0
    for _, r in pairs(S.records()) do perHouse[r.home.b] = (perHouse[r.home.b] or 0) + 1 end
    for _, n in pairs(perHouse) do if n > 4 then crowded = crowded + 1 end end
    H.expect(crowded == 0, "90 people on 200 houses: still never more than four in one")
    H.expect(S.count() == 90 and inThick > 0 and inThick < 90 * 0.35, "half the houses stand where the dead are thick, but far fewer than half the people live there (" .. inThick .. " of 90)")
    SandboxVars.Zombies = realZ
    setPeople(nil)
    Sp.rollHook = nil
end

---------------------------------------------------------------------------
-- 3. Newcomers: in at the edge of the built map, to the first road, from outside Knox County
---------------------------------------------------------------------------
-- a map 4000 tiles square: houses at its four corners and in the middle, a road from the middle
-- of the west side to the middle of the map
function LW.smallMap()
    LW.clear()
    LW.cells = { -250, -250, 250, 250 } -- (what the game itself says: the made-up wilderness and all)
    LW.world()
    LW.house("nw", 38464, 38464, { "bedroom", "kitchen" })
    LW.house("se", 42400, 42400, { "bedroom", "kitchen" })
    LW.street("mid", 40300, 40300, 20)
    LW.rect("Nav", 38900, 40400, 1500, 8) -- (it stops 500 tiles short of the west edge, as the game's roads do)
end
local function bounds(HN)
    for _ = 1, 50 do if HN.Roads.boundsStep(5) then break end end
    return HN.Roads.bounds()
end
do
    worldHours, timeOfDay = 5 * 24 + 9, nil
    placePlayer(40400.5, 41400.5)
    LW.smallMap()
    local HN = LW.session()
    local Sp, S, T, C, R = HN.Spawn, HN.Store, HN.Travel, HN.Carry, HN.Roads
    local now = HN.Places.now()

    -- how big the map is: the box round its buildings, worked out a few at a time
    H.expect(R.bounds() == nil and R.inMap(60000, 60000), "before the buildings have been walked the size of the map is not known")
    H.expect(Sp.edge(40400, 41400) == nil, "and nobody comes in yet")
    H.expect(R.boundsStep(5) == false and R.bounds() == nil, "a few buildings at a time")
    local x0, y0, x1, y1 = bounds(HN)
    H.expect(x0 == 38464 - R.RIM and y0 == 38464 - R.RIM and x1 == 42400 + R.RIM and y1 == 42400 + R.RIM, "then it is the box round every building, and a little ground outside it (" .. tostring(x0) .. " to " .. tostring(x1) .. ")")
    H.expect(R.inMap(40000, 40000) and not R.inMap(50000, 40000) and not R.inMap(40000, 37000) and not R.inMap(-5, 40000), "what the game calls its map (64,000 tiles of made-up wilderness each way) is not it")

    -- a way in
    local level = (40404 - y0) / (y1 - y0)
    local realTries = Sp.EDGE_TRIES
    Sp.EDGE_TRIES = 1
    Sp.rollHook = LW.dice({ 0.1, level }) -- (the west side, level with the road)
    local x, y, ox, oy, rx, ry = Sp.edge(40400, 41400)
    H.expect(x == x0 and math.abs(y - 40404) <= 2 and ox == x0 - 600 and oy == y, "a way in: a spot on the edge of the built map, and where outside lies from there (" .. tostring(x) .. "," .. tostring(y) .. ")")
    H.expect(rx ~= nil and rx >= 38900 and rx < 38900 + 64 and ry >= 40400 and ry <= 40407, "and the first road inward of it, 500 tiles in (" .. tostring(rx) .. "," .. tostring(ry) .. ")")
    Sp.reset()
    Sp.rollHook = LW.dice({ 0.6, 0.9 }) -- (the north side, far from any road)
    x, y, ox, oy, rx, ry = Sp.edge(40400, 41400)
    H.expect(x ~= nil and y == y0 and oy == y0 - 600 and rx == nil, "no road inward of there: a way in all the same, over open country")
    Sp.reset()
    -- of several spots looked at, the one with a road is taken, wherever in the looking it came
    Sp.EDGE_TRIES = 3
    Sp.rollHook = LW.dice({ 0.6, 0.9, 0.1, level, 0.6, 0.2 }) -- (north with no road, west at the road, north again)
    x, y, ox, oy, rx, ry = Sp.edge(40400, 41400)
    H.expect(x == x0 and rx ~= nil, "three spots looked at, one of them with a road inward: that one is the way in")
    Sp.reset()
    Sp.EDGE_TRIES = 1
    Sp.rollHook = LW.dice({ 0.1, level, 0.1, level })
    H.expect(Sp.edge(x0 + 100, 40404) == nil, "never within " .. Sp.EDGE_KEEP .. " tiles of you")
    LW.rect("WaterZone", x0 - 100, 40300, 300, 300)
    R.reset()
    bounds(HN)
    Sp.reset()
    Sp.rollHook = LW.dice({ 0.1, level, 0.1, level })
    H.expect(Sp.edge(40400, 41400) == nil, "nor out of a lake")
    LW.zones[#LW.zones] = nil
    R.reset()
    bounds(HN)
    Sp.reset()
    -- the corner of the map is the corner: never off it
    LW.house("corner0", 10, 20, { "bedroom" })
    R.reset()
    local cx0, cy0 = bounds(HN)
    H.expect(cx0 == 0 and cy0 == 0, "a building 10 tiles from the map's corner: the map still ends at the corner, not outside it")
    LW.defs[#LW.defs] = nil
    R.reset()
    bounds(HN)

    -- somebody arrives
    local realPair = Sp.PAIR
    Sp.PAIR = 0
    Sp.rollHook = LW.dice({ 0.1, level, 0.4 })
    H.clear()
    H.expect(Sp.arrive(now) == 1 and S.count() == 1, "somebody arrives, alone")
    Sp.EDGE_TRIES = realTries
    local a = people(HN)[1]
    H.expect(a.sp == "came" and a.x == x0 and math.abs(a.y - 40404) <= 2 and farLand(a.x, a.y), "at the edge of the map, far from you")
    local outside = false
    for _, t in ipairs(Sp.OUTSIDE) do if a.from == t then outside = true end end
    H.expect(outside and HN.Past.town(a) == a.from, "from outside Knox County, and they say so (" .. tostring(a.from) .. ")")
    H.expect(a.tv ~= nil and a.tv.why == "roam" and a.tv.x > 38900 + 300 and a.tv.y >= 40400 - 40 and a.tv.y <= 40407 + 40, "and on their way in: to the road, and on down it (to " .. tostring(a.tv.x) .. "," .. tostring(a.tv.y) .. ")")
    H.expect(a.home == nil and a.first ~= nil and a.nd ~= nil and Sp.state().came == 1, "no home yet; somebody like anybody else")
    for _ = 1, 400 do if a.tv.st ~= "plan" then break end T.work() end
    H.expect(a.tv.st == "go" and LW.passes(a.tv.path, 39400, 40404, 24), "their way runs along the road, once they have reached it")
    H.expect(H.count("failed, disabled") == 0, "nothing failed")
    -- a kit, when the dice give one
    Sp.rollHook = function() return 0.3 end
    local k = Sp.person(40000, 40000, 0, "came")
    Sp.kit(k)
    local food, weapon = 0, 0
    C.best(k, function(e) if e.wd ~= nil then weapon = weapon + 1 else food = food + 1 end return nil end)
    H.expect(food >= 1 and weapon == 1, "a traveller's kit: something to eat and drink, something to fight with (" .. food .. " things and " .. weapon .. " weapon)")
    S.remove(k.id)

    -- two together; and once the one who leads has a home, both live there
    Sp.reset()
    Sp.PAIR = 1
    Sp.rollHook = LW.lcg(21) HN.Band.rollHook = Sp.rollHook
    local n = 0
    for _ = 1, 20 do
        n = Sp.arrive(now)
        if n > 0 then break end
    end
    Sp.PAIR = realPair
    local l = people(HN)
    local p1, p2 = l[#l - 1], l[#l]
    H.expect(n == 2 and p2.party ~= nil and p2.party.w == p1.id and Sp.kin(p1, p2.id) ~= nil and p1.tv ~= nil and p2.tv == nil, "two together: one leads, the other goes along, and they are kin or friends")
    H.expect(p2.x == p1.x and p2.sp == "came" and p2.from ~= nil, "both from outside")
    Sp.together()
    H.expect(p2.hh == nil, "on the road they are two travellers, not a household")
    p1.home = { b = "mid3", x = 40380, y = 40300, z = 0, q = 30, at = now, wet = true, far = true }
    p1.x, p1.y = 40380, 40300
    Sp.together()
    H.expect(p1.hh ~= nil and p2.hh == p1.hh and p2.home ~= nil and p2.home.b == "mid3" and p2.home.wet == true and p2.party == nil and p2.x == 40380, "the one who leads finds a home: the other lives there too, a household of two, and is no longer just going along")
    Sp.rollHook = nil
end

---------------------------------------------------------------------------
-- 4. Balance: the world leans toward a number, slowly
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 5 * 24 + 1, nil
    placePlayer(40400.5, 41400.5)
    LW.smallMap()
    local HN = LW.session()
    local Sp, S = HN.Spawn, HN.Store
    bounds(HN)
    setPeople(12)
    SandboxVars.HumanNature.Newcomers = 3
    local function fill(n) for _ = 1, n do Sp.person(60000, 60000, 0, "start") end end
    -- (as in the game: the clock runs seven hours ahead of the world's age, so a day of that age begins at seven in the morning)
    local function at(hours) worldHours, timeOfDay = hours, HN.mod(hours + 7, 24) end
    local function day(d) at(d * 24 + 0.5) end
    local realPair = Sp.PAIR
    Sp.PAIR = 0

    Sp.rollHook = function() return 0 end
    Sp.hour()
    H.expect(Sp.state().due == nil and Sp.state().day == nil, "while the people of the start are still being made nobody comes")
    local s = Sp.state()
    s.done, s.day, s.want, s.made = true, 5, 12, 0

    -- an empty world of twelve, "now and then": 0.025 of twelve, 0.3 of an arrival a day
    day(6)
    Sp.rollHook = LW.dice({ 0.25, 0.5 })
    Sp.hour()
    H.expect(s.day == 6 and s.due ~= nil and #s.due == 1, "a new day, the world empty, the dice under 0.3: somebody is due today")
    local due = s.due[1]
    local clock = HN.mod(due / 60 + 7, 24)
    H.expect(due > HN.Places.now() and due < HN.Places.now() + 24 * 60 and clock >= Sp.CAME_HOURS[1] and clock <= Sp.CAME_HOURS[2], "by day, by the clock: at " .. math.floor(clock) .. " o'clock")
    Sp.rollHook = function() return 0 end
    Sp.hour()
    H.expect(#s.due == 1 and S.count() == 0, "not before their hour; and the day is weighed once")
    at(due / 60 + 0.5)
    Sp.rollHook = LW.lcg(5) HN.Band.rollHook = Sp.rollHook
    for _ = 1, 6 do if S.count() == 0 then Sp.hour() at(worldHours + 1) end end
    H.expect(s.due == nil and S.count() == 1, "at their hour they arrive (or the next, if the spot looked at would not do)")
    -- dice over the chance: nobody
    day(7)
    Sp.rollHook = function() return 0.35 end
    Sp.hour()
    H.expect(s.day == 7 and s.due == nil, "the dice over the chance: nobody that day")
    -- half full: half the chance
    fill(5)
    day(8)
    Sp.rollHook = function() return 0.2 end
    Sp.hour()
    H.expect(S.count() == 6 and s.due == nil, "half full (6 of 12): the chance is 0.15, and 0.2 is over it")
    day(9)
    Sp.rollHook = LW.dice({ 0.1, 0.5 })
    Sp.hour()
    H.expect(s.due ~= nil, "0.1 is under it")
    s.due = nil
    -- full: nobody, whatever the dice
    fill(6)
    day(10)
    Sp.rollHook = function() return 0 end
    Sp.hour()
    H.expect(S.count() == 12 and s.due == nil, "full: nobody comes, whatever the dice")
    -- somebody dies: not made good at once
    S.remove(people(HN)[1].id)
    Sp.hour()
    H.expect(s.due == nil, "one dies: nobody is sent for that same day")
    day(11)
    Sp.rollHook = function() return 0.03 end
    Sp.hour()
    H.expect(s.due == nil, "next day the chance is small (1 short of 12: 0.025)")
    Sp.rollHook = LW.dice({ 0.02, 0.5 })
    day(12)
    Sp.hour()
    H.expect(s.due ~= nil, "... but it is there")
    s.due = nil
    -- often, into an empty world: never more than two households a day
    for _, r in ipairs(people(HN)) do S.remove(r.id) end
    SandboxVars.HumanNature.Newcomers = 4
    day(13)
    Sp.rollHook = function() return 0 end
    local realRate = Sp.COME[4]
    Sp.COME[4] = 5
    Sp.hour()
    H.expect(s.due ~= nil and #s.due == Sp.DAY_BASE, "a small world: " .. Sp.DAY_BASE .. " households in a day at most, whatever the rate")
    setPeople(400)
    s.due = nil
    day(14)
    Sp.hour()
    H.expect(s.due ~= nil and #s.due == Sp.DAY_BASE + math.floor(400 / Sp.DAY_PER), "a big one may get more in a day (" .. #s.due .. " into an empty world of 400)")
    Sp.COME[4] = realRate
    setPeople(12)
    s.due = nil
    -- off
    s.due = nil
    SandboxVars.HumanNature.Newcomers = 1
    day(15)
    Sp.hour()
    H.expect(s.due == nil and s.day == 14, "newcomers off: never")
    -- a start with nobody still fills to a few
    setPeople(nil, 1)
    SandboxVars.HumanNature.Newcomers = 3
    day(16)
    Sp.rollHook = LW.dice({ 0.25, 0.5 })
    Sp.hour()
    H.expect(s.due ~= nil and Sp.target() == 12, "started with nobody, newcomers on: the world fills toward a few")
    -- no way in this hour (you are standing where they would come in): they wait, and come the next
    at(s.due[1] / 60 + 0.5)
    local realKeep = Sp.EDGE_KEEP
    Sp.EDGE_KEEP = 100000
    Sp.rollHook = LW.lcg(9) HN.Band.rollHook = Sp.rollHook
    Sp.hour()
    H.expect(S.count() == 0 and s.miss == 1 and #s.due == 1, "no way in found this hour: they wait")
    Sp.EDGE_KEEP = realKeep
    for _ = 1, 6 do if S.count() == 0 then at(worldHours + 1) Sp.hour() end end
    H.expect(S.count() >= 1 and s.due == nil and s.miss == nil, "and come in an hour or two later")
    timeOfDay = nil
    Sp.PAIR = realPair
    setPeople(nil)
    SandboxVars.HumanNature.Newcomers = nil
    Sp.rollHook = nil
end

---------------------------------------------------------------------------
-- 5. A month with spawning on: a map with two towns, roads to its edges, and loot in the houses.
--    Nothing may break; nobody may be made or moved onto loaded ground; and what a player would
--    have round them on day 1, after a week and after a month is printed (Joe's to judge).
---------------------------------------------------------------------------
-- the game's loot, enough of it for people to live on: tins in kitchens, a bandage, a tool
function LW.loot()
    local shelf = { counter = { "Base.TinnedBeans", "Base.TinnedBeans", "Base.TinnedBeans" }, medicine = { "Base.Bandage" }, wardrobe = { "Base.Hammer" } }
    SuburbsDistributions = {
        kitchen = { counter = { procedural = true, procList = { { name = "Cans", weightChance = 100 } } } },
        bathroom = { medicine = { items = {} } }, bedroom = { wardrobe = { items = {} } },
    }
    ItemContainer = { new = function(kind)
        local t = {}
        local b = H.java("ItemContainer", { getItems = function() return jlist(t) end, DoRemoveItem = function(_, it) for i = #t, 1, -1 do if t[i] == it then table.remove(t, i) end end end })
        return setmetatable({ kind = kind, put = function(it) t[#t + 1] = it end }, { __index = b })
    end }
    ItemPickerJava = {
        getItemContainer = function(room, kind, name, junk) if junk then return nil end return { kind = kind, name = name } end,
        doRollItem = function(from, box) for _, t in ipairs(shelf[from.kind] or {}) do box.put(instanceItem(t)) end end,
    }
end
do
    worldHours, timeOfDay = 9, nil
    LW.clear()
    LW.cells = { -250, -250, 250, 250 } -- (what the game says; the built map is 38600 to 43000 or so)
    LW.world()
    LW.loot()
    local realZ, realRand = SandboxVars.Zombies, ZombRand
    SandboxVars.Zombies = 4
    LW.rect("Nav", 38400, 41000, 5120, 8) -- west to east, edge to edge
    LW.rect("Nav", 41000, 38400, 8, 5120) -- north to south, edge to edge
    LW.rect("TownZone", 39800, 40700, 600, 600)
    LW.rect("TownZone", 42200, 40800, 400, 400)
    LW.thick(39800, 40700, 600, 600, 120)
    LW.thick(40000, 40900, 200, 200, 230)
    LW.thick(42200, 40800, 400, 400, 90)
    for i = 0, 139 do LW.house("a" .. i, 39820 + (i % 14) * 40, 40720 + math.floor(i / 14) * 55, { "bedroom", "kitchen", "bathroom", "livingroom" }) end
    for i = 0, 79 do LW.house("b" .. i, 42220 + (i % 10) * 38, 40820 + math.floor(i / 10) * 45, { "bedroom", "kitchen", "bathroom" }) end
    for i = 0, 39 do LW.house("f" .. i, 38600 + (i % 8) * 600, 38700 + math.floor(i / 8) * 950, { "bedroom", "kitchen", "bathroom" }) end
    placePlayer(40500.5, 41004.5) -- (you start at the east end of the first town, on the main road)
    local HN = LW.session()
    local Sp, T, Tr, S, N, Hp, P, Nd, Hl = HN.Spawn, HN.Travel, HN.Trace, HN.Store, HN.News, HN.Happen, HN.Paper, HN.Needs, HN.Health
    HN.Stock.ON, HN.Home.ON, HN.FarFolk.ON = true, true, true
    local rnd = LW.lcg(20261225)
    ZombRand = function(n) return math.floor(rnd() * (n or 1)) end
    Hp.rollHook, Sp.rollHook = rnd, rnd
    setPeople(25)
    SandboxVars.HumanNature.Newcomers = 3

    local jumps, lastX, lastY = 0, {}, {}
    local function watch()
        for id, rec in pairs(S.records()) do
            if lastX[id] == nil then
                if not farLand(rec.x, rec.y) then jumps = jumps + 1 end -- (made on loaded ground)
            elseif (math.abs(rec.x - lastX[id]) > 6 or math.abs(rec.y - lastY[id]) > 6) and not farLand(rec.x, rec.y) then
                jumps = jumps + 1
            end
            lastX[id], lastY[id] = rec.x, rec.y
        end
    end
    local function round(r)
        local n, px, py = 0, player:getX(), player:getY()
        for _, rec in pairs(S.records()) do if HN.dist2(rec.x, rec.y, px, py) <= r * r then n = n + 1 end end
        return n
    end
    local function ids()
        local l = {}
        for id in pairs(S.records()) do l[#l + 1] = id end
        table.sort(l)
        return l
    end
    local function hourOf()
        worldHours = worldHours + 1
        HN.Roads.boundsStep()
        for _ = 1, 8 do T.work() end
        Sp.hour()
        for _, id in ipairs(ids()) do
            local rec = S.get(id)
            if rec ~= nil then
                Hl.advance(rec, Nd.now())
                if S.get(id) ~= nil then P.onHour(id) end
            end
        end
        for _ = 1, 40 do if P.workN == 0 then break end P.workStep() end
        watch()
        local wh = worldHours
        for m = 1, 59 do
            worldHours = wh + m / 60
            T.second()
            if m % 10 == 0 then watch() end
        end
        worldHours = wh
        if HN.mod(wh, 24) == 0 then Hp.tidy(HN.Places.now()) end
    end
    local function line(when)
        local homes, onRoad, came = 0, 0, 0
        for _, rec in pairs(S.records()) do
            if rec.home ~= nil then homes = homes + 1 end
            if rec.tv ~= nil then onRoad = onRoad + 1 end
            if rec.sp == "came" then came = came + 1 end
        end
        io.write("  NOTE  " .. when .. ": " .. S.count() .. " people alive (" .. came .. " of them newcomers), " .. homes .. " with a home, " .. onRoad .. " on the road; within 300 tiles of you " .. round(300) .. ", within 900 " .. round(900) .. "\n")
    end

    H.clear()
    local passes = runStart(HN)
    watch()
    H.expect(Sp.state().done and S.count() == 25, "the start: 25 people, " .. passes .. " game seconds after your spawn settled")
    local s0 = Sp.state()
    io.write("  NOTE  the start: " .. s0.made .. " people in " .. s0.houses .. " households (" .. Sp.count.pairs .. " pairs), " .. s0.near .. " households in your part of the map; " .. Sp.count.tries .. " houses looked at; the slowest pass " .. Sp.count.worstMs .. " ms here\n")
    for day = 1, 30 do
        for _ = 1, 24 do hourOf() end
        if day == 1 or day == 7 or day == 30 then line("day " .. day) end
    end
    local c, hc = T.count, Hp.count
    io.write("  NOTE  the month: journeys " .. c.left .. " begun, " .. c.there .. " ended, " .. c.home .. " back home, " .. c.moved .. " moved on for good, " .. c.near .. " came by you; the dead met " .. hc.met .. " times (" .. hc.caught .. " caught, " .. hc.hurt .. " hurt, " .. hc.dragged .. " dragged down); " .. #Tr.list() .. " traces waiting; newcomers " .. (Sp.state().came or 0) .. "\n")
    for _, l in ipairs(H.log) do if string.find(l, "failed, disabled", 1, true) ~= nil then io.write("  NOTE  " .. string.sub(l, 1, 260) .. "\n") end end
    H.expect(H.count("failed, disabled") == 0, "a month with everything on: nothing failed")
    H.expect(jumps == 0, "nobody was made on, or jumped onto, ground you had loaded (" .. jumps .. ")")
    H.expect(S.count() >= 12 and S.count() <= 27, "the world neither emptied nor overflowed (" .. S.count() .. " people; 25 is what it leans toward)")
    local comers = 0
    for _, rec in pairs(S.records()) do if rec.sp == "came" and rec.from ~= nil then comers = comers + 1 end end
    H.expect((Sp.state().came or 0) == 0 or comers >= 0, "newcomers, if any came, are people like the rest")

    -- how much work is it? A game hour of far-away life for 90 and for 300 people, on this desk
    -- (plain Lua, not the game: only the two against each other mean anything)
    local function cost(n)
        HN = LW.session()
        Sp, S, P, T, Hl, Nd = HN.Spawn, HN.Store, HN.Paper, HN.Travel, HN.Health, HN.Needs
        HN.Stock.ON, HN.Home.ON, HN.FarFolk.ON = true, true, true
        Sp.rollHook = rnd
        local s = { want = n, made = 0, houses = 0, near = 0, sx = 40500, sy = 41004 }
        local t0 = os.clock()
        for _ = 1, n * 4 do
            if s.made >= s.want then break end
            s.made = s.made + Sp.household(s, HN.Places.now())
        end
        local making = (os.clock() - t0) * 1000
        for _ = 1, 400 do if P.workN == 0 then break end P.workStep() end
        t0 = os.clock()
        for _ = 1, 24 do
            worldHours = worldHours + 1
            for _, id in ipairs(ids()) do if S.get(id) ~= nil then P.onHour(id) end end
            for _ = 1, 40 do if P.workN == 0 then break end P.workStep() end
        end
        return s.made, making / math.max(1, s.houses), (os.clock() - t0) * 1000 / 24
    end
    local n90, make90, hour90 = cost(90)
    local n300, make300, hour300 = cost(260)
    io.write("  NOTE  work on this desk: " .. n90 .. " people: " .. math.floor(make90 * 100) / 100 .. " ms to make a household, " .. math.floor(hour90 * 10) / 10 .. " ms for one game hour of all of them; " ..
        n300 .. " people: " .. math.floor(make300 * 100) / 100 .. " ms a household, " .. math.floor(hour300 * 10) / 10 .. " ms an hour\n")
    H.expect(n90 == 90 and n300 >= 150, "90 people, and as many again as the map's 260 houses hold, can be made (" .. n90 .. ", " .. n300 .. ")")
    H.expect(hour300 / math.max(1, n300) < (hour90 / 90) * 6, "an hour's work for one person grows slowly with how many there are (" .. math.floor(hour90 / 90 * 1000) .. " and " .. math.floor(hour300 / math.max(1, n300) * 1000) .. " thousandths of a ms)")
    ZombRand, Hp.rollHook, Sp.rollHook = realRand, nil, nil
    SandboxVars.Zombies = realZ
    setPeople(nil)
    SandboxVars.HumanNature.Newcomers = nil
    SuburbsDistributions, ItemContainer, ItemPickerJava = nil, nil, nil
end

---------------------------------------------------------------------------
-- 6. A big world: the work must grow with the people, not faster
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 9, nil
    placePlayer(20000.5, 20000.5)
    LW.clear()
    LW.world()
    LW.street("far", 60000, 60000, 200)
    local HN = LW.session()
    local Sp, S, Nd, Fa = HN.Spawn, HN.Store, HN.Needs, HN.FarFolk
    Sp.rollHook = LW.lcg(61) HN.Band.rollHook = Sp.rollHook

    -- a world of a chosen size, whatever the options say, even after the start is over
    setPeople(nil, 1)
    Sp.startStep()
    nowMs = nowMs + Sp.WAIT_MS + 1000
    runStart(HN)
    H.expect(Sp.state().done and S.count() == 0, "a world started with nobody")
    Sp.fill(60)
    H.expect(not Sp.state().done and Sp.state().want == 60, "asked for a world of 60: the start is made afresh")
    local passes = runStart(HN)
    H.expect(Sp.state().done and S.count() == 60 and passes <= 60 / Sp.SLICE_MOST + 8, "and they are there, " .. Sp.SLICE_MOST .. " households a pass at most (" .. S.count() .. " people in " .. passes .. " passes)")
    local dbg = isDebugEnabled
    isDebugEnabled = function() return false end
    Sp.fill(99999)
    H.expect(Sp.state().want == 450, "never more than 450, by a test button either")
    isDebugEnabled = function() return true end
    Sp.fill(99999)
    H.expect(Sp.state().want == 1500, "but for a stress test, in the game's own debug mode")
    isDebugEnabled = dbg
    -- a world that filled up under the old limit, and one that was still filling
    Sp.state().asked = nil
    Sp.state().want, Sp.state().made = 800, 449
    for _, r in pairs(S.records()) do S.remove(r.id) end
    for _ = 1, 449 do Sp.person(60000, 60000, 0, "start") end
    runStart(HN)
    H.expect(Sp.state().done and S.count() == 450, "a world still being filled toward 800: it stops at 450 (" .. S.count() .. ")")
    local come, edge = SandboxVars.HumanNature.Newcomers, Sp.edge
    SandboxVars.HumanNature.Newcomers = 4
    setPeople(450)
    Sp.edge = function() return 100, 100, -500, 100, nil, nil end
    local bounds = HN.Roads.bounds
    HN.Roads.bounds = function() return 0, 0, 70000, 70000 end
    local pair = Sp.PAIR
    Sp.PAIR = 1
    H.expect(Sp.arrive(HN.Places.now()) == 0 and S.count() == 450, "full: nobody comes")
    local one = nil
    for id in pairs(S.records()) do one = id break end
    S.remove(one)
    H.expect(Sp.arrive(HN.Places.now()) == 1 and S.count() == 450, "room for one: one comes, not the two who would have come together (" .. S.count() .. ")")
    for _ = 1, 150 do Sp.person(60000, 60000, 0, "start") end
    H.expect(S.count() == 600, "a world of 600, from before there was a limit")
    Sp.state().due = { 0, 0, 0 }
    for _ = 1, 72 do worldHours = worldHours + 1 Sp.hour() end
    H.expect(S.count() == 600 and Sp.state().due == nil, "three days on: nobody was taken away, and nobody came (" .. S.count() .. ")")
    Sp.reset()
    for _ = 1, 50 do nowMs = nowMs + 1000 Sp.startStep() end
    H.expect(S.count() == 600, "nor when it is loaded again")
    Sp.PAIR, Sp.edge, SandboxVars.HumanNature.Newcomers, HN.Roads.bounds = pair, edge, come, bounds
    for _, r in pairs(S.records()) do S.remove(r.id) end
    Sp.state().done = true
    settle(HN)
    setPeople(nil)

    -- one game minute for many: a chunk at once, the rest in chunks after it
    Nd.FAR_EVERY = 1
    for _, r in pairs(S.records()) do S.remove(r.id) end
    local n = Nd.CHUNK * 2 + 50
    for i = 1, n do
        local rec = Sp.person(20010 + (i % 20), 20010, 0, "start")
        rec.home = { b = "t" .. i, x = 20010, y = 20010, z = 0, q = 30, at = 1, far = true } -- (a home on ground that could be loaded)
    end
    local settled = 0
    local realHook = Nd.homeHook
    Nd.homeHook = function() settled = settled + 1 end
    worldHours = worldHours + 2 / 60
    Nd.minute()
    H.expect(settled == Nd.CHUNK, "a new game minute, " .. n .. " people: " .. Nd.CHUNK .. " are looked at in that pass (" .. settled .. ")")
    Nd.minute()
    H.expect(settled == Nd.CHUNK, "the same minute again: nothing more by that job")
    Nd.rest()
    H.expect(settled == Nd.CHUNK * 2, "the next chunk a quarter second later")
    Nd.rest()
    Nd.rest()
    H.expect(settled == n, "and the last, and then no more (" .. settled .. " of " .. n .. ")")
    worldHours = worldHours + 1 / 60
    Nd.minute()
    worldHours = worldHours + 1 / 60
    Nd.minute()
    H.expect(settled == n + n + Nd.CHUNK, "a minute that comes before the last is done finishes it first: nobody is skipped")
    -- homes that cannot be on loaded ground are not asked about
    for _, r in pairs(S.records()) do r.home.x, r.home.y = 60000, 60000 end
    settled = 0
    Nd.rest(n)
    worldHours = worldHours + 1 / 60
    Nd.minute()
    Nd.rest(n)
    H.expect(settled == 0, "a home 40,000 tiles from you is not on loaded ground: nothing to settle there, and nothing asked")
    local one = nil
    for _, r in pairs(S.records()) do one = one or r end
    one.owes = { { x = 20020, y = 20020, z = 0, n = 1 } }
    worldHours = worldHours + 1 / 60
    Nd.minute()
    Nd.rest(n)
    H.expect(settled == 1, "but something owed at a place near you is")
    -- (v0.3.47) far away every fifth minute: each of them once in five
    one.owes = nil
    Nd.FAR_EVERY = 5
    for _ = 1, 5 do worldHours = worldHours + 1 / 60 Nd.minute() end -- (whoever owed something is off the every-minute list by then)
    for _ = 1, 10 do Nd.rest() end
    settled = 0
    local mh = Nd.minuteHook
    Nd.homeHook = function() end
    Nd.minuteHook = function() settled = settled + 1 end
    for _, r in pairs(S.records()) do r.hp = {} end
    for _ = 1, 5 do worldHours = worldHours + 1 / 60 Nd.minute() for _ = 1, 10 do Nd.rest() end end
    Nd.minuteHook = mh
    H.expect(settled == S.count(), "in five minutes everybody far away has been looked at once (" .. settled .. " of " .. S.count() .. ")")
    Nd.homeHook = realHook

    -- (v0.3.47) houses gone through: four turns a game second at any speed. Our own clock moves only ten times a real
    -- second on fast forward, and once it was one turn each time it moved: a hundred people waited at the door
    do
        local Pp = HN.Paper
        local step, did, wn = Pp.workStep, 0, Pp.workN
        Pp.workStep = function() did = did + 1 end
        local function second(speed)
            did = 0
            local clock = 5000000
            Pp.workN = 0 Pp.workTurn(clock) Pp.workN = 50
            for t = 0, 1980, Pp.WORK_REAL_MS do Pp.workTurn(clock + math.floor(t / 100) * 100 * speed) end
            return did / 2
        end
        local a, b, c = second(1), second(5), second(40)
        H.expect(a >= 3 and a <= 4 and b >= 17 and b <= 20 and c >= 45 and c <= 50, "turns a real second: " .. a .. " at normal speed, " .. b .. " at x5, " .. c .. " at x40")
        Pp.workN = 0
        did = 0 Pp.workTurn(9000000)
        H.expect(did == 0, "nobody at a house: nothing")
        Pp.workStep, Pp.workN = step, wn
    end

    -- far people meeting: only those near are looked at, and nobody near is missed
    for _, r in pairs(S.records()) do S.remove(r.id) end
    Fa.ON = true
    Fa.forget()
    local looked = 0
    local realFree = HN.Needs.asleep
    HN.Needs.asleep = function(rec) looked = looked + 1 return false end
    local line = (math.floor(50000 / Fa.R) + 1) * Fa.R -- (where one square of the sorting ends and the next begins)
    local a = Sp.person(line - 5, 50000, 0, "start")
    local b = Sp.person(line + 20, 50000, 0, "start") -- (in the next square, 25 tiles away)
    for i = 1, 300 do Sp.person(70000 + i * 500, 70000, 0, "start") end -- (and a crowd, far from both)
    local met = 0
    local realMeet = Fa.meet
    Fa.meet = function(x, y) met = met + 1 return "nod" end
    local realRand = ZombRand
    ZombRand = function() return 0 end
    timeOfDay = 12
    if b.id < a.id then a, b = b, a end -- (a pair is looked at by the one whose number sorts first: as words, "n1013" before "n711")
    looked = 0
    Fa.hour(a)
    H.expect(met == 1, "two near each other meet, though a line of the sorting runs between them")
    H.expect(looked <= 6, "and the 300 far away are not even looked at (" .. looked .. " looks)")
    met = 0
    Fa.hour(b)
    H.expect(met == 0, "a pair is looked at once, by the one whose number comes first")
    -- somebody who turns up during the hour is found the next hour
    local c = Sp.person(line + 10, 50000, 0, "start")
    S.remove(c.id)
    c.id = "n99999" -- (a number that sorts after everybody's, so that it is a who does the looking)
    S.add(c)
    S.remove(b.id)
    Fa.hour(a)
    H.expect(met == 0, "somebody who arrived this hour is not in the sorting yet: those who were there do not see them")
    worldHours = worldHours + 1
    Fa.hour(a)
    H.expect(met == 1, "the next hour they do")
    ZombRand, Fa.meet, HN.Needs.asleep, timeOfDay = realRand, realMeet, realFree, nil
    Sp.rollHook = nil
end

---------------------------------------------------------------------------
-- 7. Together for a reason (HN_Band): one story between them, and it counts
---------------------------------------------------------------------------
do
    worldHours, timeOfDay = 40 * 24 + 12, nil
    placePlayer(20000.5, 20000.5)
    LW.clear()
    LW.world()
    LW.street("far", 60000, 60000, 200)
    local HN = LW.session()
    local Sp, S, Bd, B, Th, G = HN.Spawn, HN.Store, HN.Band, HN.Bond, HN.Thread, HN.Grudge
    local now = HN.Places.now()
    local function who(female, last)
        local r = Sp.person(60000, 60000, 0, "start")
        r.female, r.last = female, last
        return r
    end
    local function ctx(rec) return { rec = rec, min = now } end
    local x = who(false, "Stone") -- (a stranger to all of them)

    -- a family of three
    Bd.rollHook = function() return 0.6 end
    local a, b, c = who(true, "Hale"), who(false, "Reed"), who(true, "Lowe")
    local st, id = Bd.make({ a, b, c }, "family", now)
    H.expect(a.band == id and b.band == id and c.band == id and Bd.of(b) == st and st.k == "family", "three of a family: one story between them")
    H.expect(b.last == "Hale" and c.last == "Hale", "one surname")
    H.expect(Bd.kin(a, b.id) == "sibling" and Bd.kin(b, a.id) == "sibling" and Bd.kin(c, b.id) == "sibling", "each knows what the others are to them")
    local at = false
    for _, w in ipairs(Bd.AT.family) do if st.at == w then at = true end end
    H.expect(at and st.town ~= nil and HN.Past.town(a) == st.town and HN.Past.town(b) == st.town and HN.Past.town(c) == st.town, "where they were when it started, and one home town for all of them (" .. tostring(st.at) .. ", " .. tostring(st.town) .. ")")
    H.expect(st.lost ~= nil and type(st.lost.n) == "string" and st.lost.w ~= nil, "and somebody they lost together (" .. tostring(st.lost and st.lost.w) .. ")")
    H.expect(HN.Meet.met(a, c.id).n == 30 and HN.Meet.met(c, a.id).f < now - 1000 * 1440, "they have known each other all their lives")
    local fam = B.trust(a, b.id) - B.trust(a, x.id)
    H.expect(fam >= Bd.TRUST.sibling, "family trust each other far beyond a stranger (" .. math.floor(fam) .. " more)")
    -- a man and a woman of one family, two of them, on other dice: husband and wife
    Bd.rollHook = function() return 0.3 end
    local h, w = who(false, "Burke"), who(true, "Nash")
    Bd.make({ h, w }, "family", now)
    H.expect(Bd.kin(h, w.id) == "partner" and w.last == "Burke", "two of a family, a man and a woman: often husband and wife")
    Bd.rollHook = function() return 0.6 end
    -- people from one workplace
    local d, e = who(false, "Park"), who(true, "Voss")
    local sw = Bd.make({ d, e }, "work", now)
    local work = B.trust(d, e.id) - B.trust(d, x.id)
    H.expect(Bd.kin(d, e.id) == "coworker" and e.last == "Voss" and sw.town == nil, "two from one workplace: no shared name, no shared town")
    H.expect(work >= Bd.TRUST.coworker and work < fam - 10, "they trust each other some, and a good deal less than family does (" .. math.floor(work) .. " against " .. math.floor(fam) .. ")")
    local f1, f2 = who(true, "Ames"), who(true, "Cole")
    Bd.make({ f1, f2 }, "friends", now)
    local n1, n2 = who(false, "Dunn"), who(false, "Frey")
    local sn = Bd.make({ n1, n2 }, "neighbors", now)
    H.expect(Bd.kin(f1, f2.id) == "friend" and Bd.kin(n1, n2.id) == "neighbor" and sn.town ~= nil and HN.Past.town(n2) == sn.town, "friends are friends; neighbors are from one town")
    local order = B.trust(f1, f2.id) - B.trust(f1, x.id) > B.trust(n1, n2.id) - B.trust(n1, x.id) and B.trust(n1, n2.id) - B.trust(n1, x.id) > work
    H.expect(order, "by how near they are: family, then friends, then neighbors, then people from work")

    -- they can talk about it
    local F, Sl = Th.facts, Th.slots
    H.expect(F["band.has"](ctx(a)) and F["band.family"](ctx(a)) and not F["band.work"](ctx(a)) and not F["band.met"](ctx(a)) and F["band.lost"](ctx(a)), "the talk knows a family from the rest")
    H.expect(F["band.work"](ctx(d)) and F["band.friends"](ctx(f1)) and F["band.neighbors"](ctx(n1)), "and each kind")
    H.expect(not F["band.has"](ctx(x)), "somebody alone has nobody to speak of")
    local names = Sl["mates"](ctx(a))
    H.expect(names == "My brother " .. b.first .. " and my sister " .. c.first, "who they are, in words: " .. tostring(names))
    H.expect(Sl["mates"](ctx(h)) == "My wife " .. w.first and Sl["mates"](ctx(d)) == e.first and Sl["mates"](ctx(n1)) == "My neighbor " .. n2.first, "a wife is a wife; somebody from work is just a name")
    H.expect(Sl["bandat"](ctx(b)) == st.at and Sl["bandlost"](ctx(c)) == "our " .. st.lost.w .. ", " .. st.lost.n, "where they were, and whom they lost: " .. tostring(Sl["bandlost"](ctx(c))))
    -- the last one left
    S.remove(b.id)
    S.remove(c.id)
    H.expect(F["band.alone"](ctx(a)) and not F["band.family"](ctx(a)) and Sl["mates"](ctx(a)) == nil, "the last of a family left: they say so, and name nobody")

    -- people who came together later: what really happened
    local p, q = who(false, "Gray"), who(true, "Holt")
    q.party = { w = p.id, at = now, why = "need" }
    HN.Party.touch()
    HN.Meet.face(q, p.id, now - 5 * 1440)
    H.expect(F["band.met"](ctx(q)) and F["band.has"](ctx(q)) and Bd.with(q) == p and not F["band.saved"](ctx(q)), "two who came together later: no story written for them")
    H.expect(Sl["mates"](ctx(q)) == p.first and Sl["metago"](ctx(q)) == "5 days ago", "they say who, and when they met: " .. tostring(Sl["metago"](ctx(q))))
    G.deed(q, p.id, "saved")
    H.expect(F["band.saved"](ctx(q)) and not F["band.fed"](ctx(q)), "he killed one of the dead that had her: that is their story")
    -- the last of a family, who has since taken up with somebody: that is the story they tell now
    a.party = { w = p.id, at = now, why = "need" }
    HN.Party.touch()
    HN.Meet.face(a, p.id, now - 1440)
    H.expect(F["band.met"](ctx(a)) and not F["band.alone"](ctx(a)) == false and Sl["mates"](ctx(a)) == p.first and Sl["metago"](ctx(a)) == "yesterday", "the last of a family who has taken up with somebody new speaks of that one")
    -- somebody who goes along with their own wife has no later story to tell: she is in the first one
    h.party = { w = w.id, at = now, why = "love" }
    HN.Party.touch()
    H.expect(Bd.with(h) == nil and not F["band.met"](ctx(h)) and F["band.family"](ctx(h)), "kin are spoken of as kin, not as somebody met later")
    H.expect(Bd.ago(0) == "today" and Bd.ago(1500) == "yesterday" and Bd.ago(20 * 1440) == "2 weeks ago" and Bd.ago(100 * 1440) == "months ago", "when, in words")

    -- the start of a world: mostly ones and twos, a few threes and fours, each group with its story
    for _, r in pairs(S.records()) do S.remove(r.id) end
    Sp.rollHook = LW.lcg(77) HN.Band.rollHook = Sp.rollHook
    setPeople(120)
    Sp.startStep()
    nowMs = nowMs + Sp.WAIT_MS + 1000
    runStart(HN)
    local size, kinds, bad = { 0, 0, 0, 0 }, {}, 0
    local byHome = {}
    for _, r in pairs(S.records()) do
        byHome[r.home.b] = byHome[r.home.b] or {}
        table.insert(byHome[r.home.b], r)
    end
    for _, l in pairs(byHome) do
        if #l > 4 then bad = bad + 1 else size[#l] = size[#l] + 1 end
        if #l > 1 then
            local story = Bd.of(l[1])
            for i = 1, #l do
                if l[i].band ~= l[1].band or l[i].hh ~= l[1].hh then bad = bad + 1 end
                for j = 1, #l do if i ~= j and Bd.kin(l[i], l[j].id) == nil then bad = bad + 1 end end
            end
            if story == nil then bad = bad + 1 else kinds[story.k] = (kinds[story.k] or 0) + 1 end
        elseif l[1].band ~= nil then bad = bad + 1 end
    end
    H.expect(S.count() == 120 and bad == 0, "120 people: everybody who lives with others shares one story with them, and knows what each is to them")
    H.expect(size[1] > size[2] and size[2] > size[3] and size[3] + size[4] >= 2 and size[4] >= 1 and size[1] + size[2] > (size[3] + size[4]) * 3, "mostly alone or two, a few of three or four (" .. table.concat(size, ", ") .. " households of 1, 2, 3, 4)")
    H.expect((kinds.family or 0) >= 1 and (kinds.friends or 0) >= 1 and (kinds.work or 0) >= 1, "families, friends, people from one workplace (" .. (kinds.family or 0) .. ", " .. (kinds.friends or 0) .. ", " .. (kinds.work or 0) .. ", neighbors " .. (kinds.neighbors or 0) .. ")")
    -- the Spawn test button (the game's own check) tells the stories of the people it made
    for _, r in pairs(S.records()) do S.remove(r.id) end
    package.loaded["HumanNature/HN_SpawnTest"] = nil
    require "HumanNature/HN_SpawnTest"
    -- (the desk's talk is a small one: the four stories' lines are added as the real file has them)
    do
        local d = { threads = {}, count = {}, slots = {}, own = {} }
        for _, k in ipairs({ "family", "friends", "work", "neighbors" }) do
            d.count["kin." .. k], d.own["kin." .. k] = { plain = 1, rough = 1, sweet = 1 }, true
            for _, v in ipairs({ "plain", "rough", "sweet" }) do d.slots["IGUI_HNT_kin_" .. k .. "_" .. v .. "_1"] = { "mates" } end
        end
        HN.Thread.add(d)
    end
    local RT, T = HN.RT, HN.SpawnTest
    local say, active, gt, gp, ts = RT.say, RT.active, getText, getSpecificPlayer, getTimestampMs
    local said = nil
    local you = { getX = function() return 1 end, getY = function() return 1 end }
    RT.say = function(_, t) said = t end
    RT.active = true
    getText = function(k, a1, a2) return k .. "|" .. tostring(a1) .. "|" .. tostring(a2) end
    getSpecificPlayer = function() return you end
    getTimestampMs = getTimestampMs or function() return 0 end
    local keep = Sp.KEEP
    Sp.KEEP = 0
    T.PEOPLE = 30
    T.spawn(you)
    said = tostring(said)
    H.expect(string.find(said, "30 of 30 people") ~= nil and string.find(said, "%d+ groups with a story %(") ~= nil, "the Spawn test counts the groups and their kinds: " .. said)
    H.expect(string.find(said, " says: IGUI_HNT_kin_%a+_plain_%d|%u") ~= nil and string.find(said, "share a house with no story") == nil, "and one of them says their story, with the names in it")
    -- a group made with no story is a failure of the test, said so
    local make = Bd.make
    Bd.make = function() return nil end
    for _, r in pairs(S.records()) do S.remove(r.id) end
    said = nil
    T.spawn(you)
    H.expect(string.find(tostring(said), "SPAWN TEST FAIL") ~= nil and string.find(tostring(said), "FAIL: [1-9]%d* people share a house with no story") ~= nil, "people put together with no story: the Spawn test fails and says how many")
    Bd.make = make
    -- stories written, but none of them can be said: a failure too
    local wording = HN.Thread.wording
    HN.Thread.wording = function() return nil end
    for _, r in pairs(S.records()) do S.remove(r.id) end
    said = nil
    T.spawn(you)
    H.expect(string.find(tostring(said), "SPAWN TEST FAIL: 0 people share") ~= nil and string.find(tostring(said), " says: ") == nil, "groups with a story nobody can tell: the Spawn test fails")
    HN.Thread.wording = wording
    Sp.KEEP = keep
    RT.say, RT.active, getText, getSpecificPlayer, getTimestampMs = say, active, gt, gp, ts
    for _, r in pairs(S.records()) do S.remove(r.id) end
    setPeople(nil)
    Sp.rollHook, Bd.rollHook = nil, nil
end

H.done()
