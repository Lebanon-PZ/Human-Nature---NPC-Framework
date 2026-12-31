require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Carry = HN.RT, HN.Store, HN.Carry

local LT = {}
HN.LooksTest = LT
LT.JOBS = { "policeofficer", "policeofficer", "nurse", "chef", "constructionworker", "repairman", "unemployed", "chef", "farmer", "unemployed" }
LT.running = nil
local busy = RT.testBusy
RT.testBusy = function() return LT.running ~= nil or busy() end
local function shot(n) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. n .. ".png") end end

function LT.selfTest(player)
    player = player or getSpecificPlayer(0)
    local ok, n = 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        if good and res == true then ok = ok + 1 end
        HN.log("looks test " .. n .. (good and res == true and " ok: " or good and " FAIL: " or " ERROR: ") .. what .. " (" .. tostring(res == true and detail or res) .. ")")
    end
    local O, A, D, N = HN.Outfit, HN.Armor, HN.Dress, HN.Names
    step("400 new names, no two the same", function()
        local seen = {}
        for i = 1, 400 do
            local r = { female = i % 2 == 0 }
            HN.Look.newName(r)
            local full = r.first .. " " .. r.last
            if seen[full] then return "twice: " .. full end
            seen[full] = true
        end
        N.reset()
        return true, "read afresh"
    end)
    step("the game has every outfit", function()
        local has, c = { m = {}, f = {} }, 0
        for sex, female in pairs({ m = false, f = true }) do
            local l = getAllOutfits(female)
            for i = 0, l:size() - 1 do has[sex][l:get(i)] = true end
        end
        local function all(list)
            for _, o in ipairs(list) do
                c = c + 1
                for _, sex in ipairs(o[2] ~= nil and { o[2] } or { "m", "f" }) do if not has[sex][o[1]] then error(o[1] .. " (" .. sex .. ")") end end
                for _, t in ipairs(o[3] or {}) do if instanceItem(t) == nil then error(t) end end
            end
        end
        for _, l in pairs(O.JOBS) do all(l) end
        all(O.EVERYDAY) all(O.ROADS)
        return true, c .. " of them"
    end)
    step("every job of the game is known, or dressed for every day", function()
        local out = {}
        for _, p in ipairs(HN.Traits.profs) do if O.JOBS[HN.Traits.short(p.id)] == nil then out[#out + 1] = HN.Traits.short(p.id) end end
        return true, "every day: " .. table.concat(out, ", ")
    end)
    step("clothes for the cold", function()
        for _, l in ipairs({ O.TROUSERS, O.SHOES, O.LAYERS[1], O.LAYERS[2], O.LAYERS[3], O.LAYERS[4], O.LAYERS[5] }) do
            for _, t in ipairs(l) do if not D.spot(t) then return "no garment: " .. t end end
        end
        local w = HN.Weather.garment("Base.Trousers_Denim")
        return #w.on >= 4, "trousers cover " .. #w.on .. " parts; the day's mean is " .. HN.round(O.air()) .. " degrees"
    end)
    step("what they find to protect them", function()
        local some = nil
        for _, g in ipairs(A.GEAR) do
            for _, t in ipairs(g[1]) do
                local k = A.kind(t)
                if not k or not k.wear or k.b + k.s <= 0 or #k.on == 0 then return t .. " protects nothing" end
                some = t .. ": bites " .. k.b .. ", scratches " .. k.s .. ", bullets " .. k.g .. ", discomfort " .. HN.round(k.d * 100) .. ", " .. #k.on .. " parts"
            end
        end
        return true, some
    end)
    step("ten hikers begin with plain bags, but for a few (v1.0.0.2)", function()
        local B, ids, fine, none, odd, list = HN.Bag, {}, 0, 0, 0, {}
        for _, t in ipairs(B.PLAIN) do if not B.kind(t) then return "no bag: " .. t end end
        for i = 1, 10 do
            local sq = HN.Body.findFreeSquare(math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()), 2, 8)
            if sq ~= nil then
                local rec = { id = Store.newId() }
                HN.Look.newLook(rec) HN.Look.newName(rec)
                HN.tryOnce("traits.makePerson", HN.Traits.makePerson, rec)
                rec.lk, rec.outfit = 2, "Backpacker"
                rec.x, rec.y, rec.z, rec.born = sq:getX(), sq:getY(), sq:getZ(), math.floor(getGameTime():getWorldAgeHours())
                HN.tryOnce("needs.ensure", HN.Needs.ensure, rec)
                Store.add(rec)
                ids[#ids + 1] = rec.id
                local body = RT.buildBody(rec, true)
                local e = Carry.bag(rec)
                if e == nil then none = none + 1
                else
                    if B.worth(e) >= B.FINE then fine = fine + 1 end
                    list[#list + 1] = (string.gsub(e.t, "^Base%.Bag_", ""))
                    local seen = body ~= nil and B.pictures(body) or {}
                    if #seen ~= 1 or seen[1]:getItemType() ~= e.t then odd = odd + 1 end
                end
            end
        end
        RT.dropPeople(ids)
        local words = table.concat(list, " ") .. "; " .. fine .. " fine, " .. none .. " with none, " .. odd .. " shown wrong"
        if #ids < 8 then return "no room: " .. #ids end
        if fine > 5 or none > 0 or odd > 0 then return words end
        return true, words
    end)
    step("nothing of it has been switched off by an error", function()
        for id in pairs(HN.disabled) do for _, k in ipairs({ "outfit", "armor", "names", "dress" }) do if string.find(id, k, 1, true) ~= nil then return id end end end
        return true
    end)
    RT.say(player, "LOOKS SELF-TEST " .. (ok == n and "PASS: " or "FAIL: ") .. ok .. " of " .. n .. " OK")
end

local function look(rec, body)
    local iv, dirt, holes, bare, list = body:getItemVisuals(), 0, 0, false, {}
    for i = 0, iv:size() - 1 do
        local v = iv:get(i)
        local t = v:getItemType()
        if t ~= nil and HN.Weather.garment(t) then
            local s = HN.Dress.spot(t)
            local n = s and s.n or ""
            if string.find(n, "short", 1, true) and not string.find(n, "shirt", 1, true) then bare = true end
            list[#list + 1] = (string.gsub(t, "^Base%.", ""))
            holes = holes + v:getHolesNumber()
            dirt = dirt + v:getDirt(BloodBodyPartType.Torso_Upper) + v:getDirt(BloodBodyPartType.LowerLeg_L)
        end
    end
    return dirt, holes, bare, table.concat(list, " ")
end

function LT.row(player)
    player = player or getSpecificPlayer(0)
    if LT.running ~= nil then return RT.say(player, "LOOKS TEST NOT RUN: one is still going") end
    local O, x, y, z = HN.Outfit, math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    LT.running = "looks"
    local sums = {}
    local function finish(text) O.daysHook, O.airHook, LT.running = nil, nil, nil RT.say(player, "LOOKS TEST " .. text) end
    local function round(k, days, air, after)
        O.daysHook, O.airHook = function() return days end, function() return air end
        local ids, dirt, holes, bare, alike = {}, 0, 0, 0, {}
        local crew = {}
        for i = 1, #LT.JOBS do
            local sq = getCell():getGridSquare(x - 5 + i, y - 3, z)
            if sq == nil or not sq:isFree(false) then sq = HN.Body.findFreeSquare(x, y, z, 2, 6) end
            if sq ~= nil then
                local rec = { id = Store.newId() }
                HN.Look.newLook(rec) HN.Look.newName(rec)
                HN.tryOnce("traits.makePerson", HN.Traits.makePerson, rec)
                rec.prof = "base:" .. LT.JOBS[i]
                rec.x, rec.y, rec.z, rec.born = sq:getX(), sq:getY(), sq:getZ(), math.floor(getGameTime():getWorldAgeHours())
                HN.tryOnce("needs.ensure", HN.Needs.ensure, rec)
                Store.add(rec)
                ids[#ids + 1] = rec.id
                if i >= 5 and i <= 8 then crew[#crew + 1] = rec end
                if i == 8 then HN.Band.make(crew, "work", HN.Places.now()) end
            end
        end
        for _, id in ipairs(ids) do
            local rec = Store.get(id)
            local body = RT.buildBody(rec, true)
            if body ~= nil then
                local d, h, b, words = look(rec, body)
                dirt, holes = dirt + d, holes + h
                if b then bare = bare + 1 end
                HN.log("LOOKS " .. k .. ": " .. Store.fullName(rec) .. ", " .. (rec.female and "woman, " or "man, ") .. tostring(rec.prof) .. ", " .. tostring(rec.outfit) .. ": " .. words .. "; dirt " .. HN.round(d * 100) .. ", holes " .. h)
                HN.tryOnce("stance.standBy", HN.Stance.standBy, body, rec, RT.walkState(id))
                HN.tryOnce("lookstest.face", function() body:faceLocationF(player:getX(), player:getY()) end)
                for _, c in ipairs(crew) do if c == rec then alike[rec.outfit] = (alike[rec.outfit] or 0) + 1 end end
            end
        end
        local most = 0
        for _, v in pairs(alike) do most = math.max(most, v) end
        sums[k] = { dirt = dirt, holes = holes, bare = bare, alike = most, n = #ids }
        RT.after(5, function() shot("looks" .. k) end)
        RT.after(9, function() RT.dropPeople(ids) after() end)
    end
    round(1, 3, 26, function() round(2, 180, -6, function()
        local a, b = sums[1], sums[2]
        local words = "in July " .. a.bare .. " in shorts, " .. a.holes .. " holes; in January " .. b.bare .. " in shorts, " .. b.holes .. " holes; " .. b.alike .. " of 4 coworkers alike"
        if a.n < 8 or b.n < 8 then return finish("NOT RUN: no room here for ten people") end
        if b.bare > 0 then return finish("FAIL: bare legs in the frost. " .. words) end
        if b.dirt <= a.dirt or b.holes <= a.holes then return finish("FAIL: the weeks do not show. " .. words) end
        finish("PASS: " .. words)
    end) end)
end

LT.KIT = { "Base.VambraceMagazine_Left", "Base.VambraceMagazine_Right", "Base.Hat_BaseballHelmet", "Base.Gloves_IceHockeyGloves" }
function LT.armor(player)
    player = player or getSpecificPlayer(0)
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "ARMOR TEST NOT RUN: no survivor nearby") end
    if LT.running ~= nil then return RT.say(player, "ARMOR TEST NOT RUN: one is still going") end
    local rec, body, st, O = Store.get(id), RT.bodies[id], RT.walkState(id), HN.Outfit
    LT.running = "armor"
    O.daysHook = function() return 60 end
    HN.Stock.standBy(rec, st, body)
    local function stops() local v = 0 for i = 0, 7 do v = v + body:getBodyPartClothingDefense(i, true, false) end return HN.round(v / 8) end
    local before, mine, t0 = stops(), {}, HN.now()
    local wore, bare, had = {}, {}, rec.bare ~= nil
    for i, e in ipairs(rec.wear or {}) do wore[i] = e end
    for t in pairs(rec.bare or {}) do bare[t] = true end
    for _, t in ipairs(LT.KIT) do
        local e = Carry.read(instanceItem(t))
        mine[e] = true
        Carry.put(rec, e)
    end
    HN.log("ARMOR TEST: " .. Store.fullName(rec) .. " is given " .. #LT.KIT .. " things; their clothes stop " .. before .. " bites in 100 now")
    local function finish(text)
        O.daysHook, LT.running = nil, nil
        for e in pairs(mine) do Carry.drop(rec, e) end
        rec.wear, rec.bare = wore, had and bare or nil
        if RT.bodies[id] == body then RT.parkBody(id, rec) RT.buildBody(rec, false) end
        RT.say(player, "ARMOR TEST " .. text)
    end
    local last, seen = 0, 0
    local function again()
        if Store.get(id) == nil then return finish("FAIL: they died") end
        if RT.bodies[id] ~= body then return finish("NOT RUN: they left the ground the game has loaded") end
        local on = 0
        for _, e in ipairs(rec.wear or {}) do if mine[e] then on = on + 1 end end
        if on > last then last, seen = on, HN.now() end
        if on >= 2 and HN.now() - seen > 8000 or on == #LT.KIT then
            local after = stops()
            local words = on .. " of " .. #LT.KIT .. " things put on; clothes stopped " .. before .. " bites in 100, now " .. after .. "; clothes this uncomfortable: " .. HN.round(100 * HN.Armor.clothes(rec, HN.Armor.on(rec)))
            shot("armor1")
            return RT.after(3, function() finish((after > before + 10 and "PASS: " or "FAIL: the game does not count it. ") .. words) end)
        end
        if HN.now() - t0 > 90000 then return finish("FAIL: put on " .. on .. " of " .. #LT.KIT .. " in a minute and a half") end
        RT.after(1, again)
    end
    RT.after(1, again)
end

return LT
