require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "HumanNature/HN_TestWindow"

local HN = HumanNature
local RT, Store, Missed, Grudge, Goals, Needs, Party, PT, Win = HN.RT, HN.Store, HN.Missed, HN.Grudge, HN.Goals, HN.Needs, HN.Party, HN.PeopleTest, HN.TestWindow

local MT = {}
HN.MatterTest = MT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local STEADY = { trust = 60, kindness = 65, caution = 50, loner = 30, nerve = 70, temper = 30, pride = 40, loyalty = 60, honesty = 70 }
local function steady(r, pe)
    r.pe = r.pe or {}
    for k, v in pairs(STEADY) do r.pe[k] = pe ~= nil and pe[k] or v end
    r.hp, r.inf, r.gr, r.met, r.home, r.hh, r.party, r.mood, r.grief, r.gone, r.news, r.with, r.chat, r.tk, r.upFor, r.tw = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do Needs.set(r, k, 0) end
    Party.touch()
    HN.House.touch()
end
MT.steady = steady
local KEEP = { "sawDeath", "sawTurn", "mood", "grief", "gone", "news", "newsN", "with", "gr" }
local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end
local function done(c, text)
    if c.world ~= nil and HN.World ~= nil then HN.World.WITNESS = c.world end
    for id, was in pairs(c.heads or {}) do
        local r = Store.get(id)
        if r ~= nil then for i = 1, #KEEP do r[KEEP[i]] = was[KEEP[i]] end end
    end
    shot(c.kind0 .. "_end")
    HN.Stock.ON, HN.Home.ON, HN.Chat.ON, HN.WalkUp.testing, HN.Stance.testYou = c.stock, c.home, c.chat, false, nil
    local l = Missed.fallen()
    for i = #l, 1, -1 do if c.dead ~= nil and l[i].id == c.dead then table.remove(l, i) end end
    if c.after ~= nil then HN.tryOnce("matter.after", c.after) end
    PT.finish(c, text)
end
MT.done = done
local function begin(player, kind, name, offs)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return nil end
    if RT.testBusy() or RT.talkTesting ~= nil then RT.say(player, name .. ": a test is already running") return nil end
    local heads = {}
    for id, r in pairs(Store.records()) do
        local was = {}
        for i = 1, #KEEP do was[KEEP[i]] = copy(r[KEEP[i]]) end
        heads[id] = was
    end
    local made = {}
    for i = 1, #offs do
        local r = RT.spawnInSight(player, offs[i]) or RT.spawnInSight(player, offs[i] - 1)
        if r == nil then
            RT.say(player, name .. " NOT RUN: no open ground")
            for j = 1, #made do Store.remove(made[j].id) end
            return nil
        end
        made[i] = r
        steady(r)
        RT.standBy(r.id)
    end
    local ids = {}
    for i = 1, #made do ids[i] = made[i].id end
    local c = { kind0 = kind, player = player, made = ids, l = made, n = 0, at = HN.now(), stock = HN.Stock.ON, home = HN.Home.ON, chat = HN.Chat.ON, heads = heads }
    HN.Stock.ON, HN.Home.ON, HN.Chat.ON, HN.Stance.testYou, HN.Defend.testHostile = false, false, false, {}, false
    RT.talkTesting = c
    return c
end
MT.begin = begin
local function unseen(player, name)
    player = player or getSpecificPlayer(0)
    if player == nil or player:isInvisible() ~= true then return false end
    RT.say(player, name .. " NOT RUN: turn Invisible off first")
    return true
end

MT.FAMILIES = { "missed.", "bitten.", "youbit.", "turned.", "heard." }
MT.more = {}
function MT.self(player)
    local ok, n = 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, more = pcall(fn, player)
        if good and res == true then ok = ok + 1 end
        HN.log("matter self-test " .. n .. (good and res == true and " ok: " or good and " FAIL: " or " ERROR: ") .. what .. (more ~= nil and " (" .. tostring(more) .. ")" or res ~= true and " (" .. tostring(res) .. ")" or ""))
    end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    step("the dead on a square can be asked for", function() local l = getCell():getGridSquare(x, y, z):getDeadBodys() return l ~= nil and l:size() >= 0 end)
    step("a line of sight to a square", function() local t = tostring(LosUtil.lineClear(getCell(), x, y, z, x, y, z, false)) return t ~= "nil", t end)
    step("can you see your own square", function() return getCell():getGridSquare(x, y, z):isCanSee(0) == true end)
    step("the trips of people far away are listened to", function() return HN.Travel ~= nil and HN.Travel.__missed == true and HN.Trace.__missed == true end)
    step("where you are, in words", function() local t = HN.Air.spot(x, y) return string.find(t, "IGUI", 1, true) == nil or t, t end)
    step("the shops about you, each by its own name", function()
        local all, l, n = ArrayList.new(), {}, 0
        getWorld():getMetaGrid():getBuildingsIntersecting(x - 150, y - 150, 301, 301, all)
        for i = 0, all:size() - 1 do
            local def = all:get(i)
            local rooms, had = def:getRooms(), {}
            for j = 0, rooms:size() - 1 do
                local r = rooms:get(j)
                if r:isInside(r:getX(), r:getY(), 0) then
                    local k = HN.Where.kindAt(def, r:getX(), r:getY())
                    if not HN.Where.DULL[k] and not had[k] then had[k], n = true, n + 1 l[#l + 1] = tostring(r:getName()) .. " = " .. k .. " (" .. HN.Scout.kind(def) .. ")" end
                end
            end
        end
        return n > 0 or all:size() == 0 or "none of " .. all:size() .. " buildings", table.concat(l, "; ")
    end)
    step("your own bites can be counted, and how ill you look", function()
        local bd = player:getBodyDamage()
        local a, b, c = bd:getNumPartsBitten(), bd:isInfected(), bd:getApparentInfectionLevel()
        return type(a) == "number" and type(b) == "boolean" and type(c) == "number", tostring(a) .. ", " .. tostring(b) .. ", " .. tostring(c) .. ", " .. HN.YouBit.first()
    end)
    step("every new line is there", function()
        local c = 0
        for thought, voices in pairs(HN.Thread.data.count) do
            for i = 1, #MT.FAMILIES do
                if string.sub(thought, 1, #MT.FAMILIES[i]) == MT.FAMILIES[i] then
                    for v, most in pairs(voices) do
                        for j = 1, most do
                            local key = "IGUI_HNT_" .. string.gsub(thought, "%.", "_") .. "_" .. v .. "_" .. math.floor(j)
                            if getText(key) == key then return key end
                            c = c + 1
                        end
                    end
                end
            end
        end
        return c > 100, c
    end)
    step("somebody who got up again is known by the note alone, as after a save", function()
        local T = HN.Turned
        T.add({ id = "matterProbe", n = "Probe", f = "Probe", x = 0, y = 0, z = 0, o = 1, seen = {} })
        local z = { hasModData = function() return true end, getModData = function() return { HNTurned = "matterProbe" } end, getPersistentOutfitID = function() return 0 end, getX = function() return 9 end, getY = function() return 9 end }
        local e = T.who(z)
        for _, l in ipairs(T.list()) do if l.id == "matterProbe" then T.drop(l) break end end
        return e ~= nil and e.id == "matterProbe"
    end)
    for i = 1, #MT.more do step(MT.more[i][1], MT.more[i][2]) end
    step("nothing of it is switched off", function()
        for k in pairs(HN.disabled) do if string.find(k, "^missed") or string.find(k, "^bitten") or string.find(k, "^turned") or string.find(k, "^heard") or string.find(k, "^nametag") then return k end end
        return true
    end)
    RT.say(player, "MATTER SELF-TEST: " .. ok .. " of " .. n .. " OK")
end

local function missedStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "missed" then return end
    local a = c.l[1]
    local body, st = RT.bodies[a.id], RT.walkState(a.id)
    if body == nil then return done(c, "MISSED TEST NOT RUN: they went away") end
    local since = (HN.now() - c.at) / 1000
    local up = HN.WalkUp.last
    if c.n == 0 then
        if up ~= nil and up.id == a.id then
            if up.thread ~= "missed.ask" then return done(c, "MISSED TEST FAIL: they came over, but for something else (" .. tostring(up.thread) .. ")") end
            if up.how == "waits" then
                c.n, c.at = 1, HN.now()
                HN.Talk.begin(a.id, c.player)
            end
        end
        if c.n == 0 and since > 40 then return done(c, "MISSED TEST FAIL: a friend a day and a half late, and they say nothing to you in 40 s (" .. tostring(up ~= nil and up.how or "did not come") .. ")") end
    elseif since > 1 then
        local v = HN.Talk.view(a.id)
        if v == nil then return done(c, "MISSED TEST FAIL: they came over, and the talk did not open") end
        local text = HN.Talk.text(v.line, v.args)
        shot("missed1")
        if string.find(text, c.first, 1, true) == nil then return done(c, "MISSED TEST FAIL: they ask, but not about their friend: \"" .. text .. "\"") end
        HN.Talk.finish(a.id, "closed")
        return done(c, "MISSED TEST PASS: they came to you by themselves: \"" .. text .. "\"")
    end
    RT.after(0.25, missedStep)
end
function MT.missed(player)
    if unseen(player, "Missed test") then return end
    local c = begin(player, "missed", "Missed test", { 6 })
    if c == nil then return end
    local a, key, now = c.l[1], Grudge.key(c.player), HN.Places.now()
    for _ = 1, 3 do Grudge.deed(a, key, "saved") end
    Party.join(a, key, "love")
    Party.stay(a, a.x, a.y, a.z)
    c.first = "Marlene"
    a.with = { matterTest = { n = "Marlene Test", f = c.first, at = now - 2200, x = a.x, y = a.y, tx = a.x + 200, ty = a.y, why = "food", nb = 0, lv = 1, v = 30, away = true } }
    HN.WalkUp.testing, HN.WalkUp.last = true, nil
    HN.Flow.glad[a.id] = true
    c.after = function() HN.Flow.glad[a.id] = nil end
    RT.say(c.player, "Missed test: stand still; under a minute")
    RT.after(0.5, missedStep)
end

local function faceStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "face" then return end
    local a, b = c.l[1], c.l[2]
    local since = (HN.now() - c.at) / 1000
    local body, st = RT.bodies[a.id], RT.walkState(a.id)
    if body == nil then return done(c, "FACE TEST NOT RUN: they went away") end
    if c.n == 0 then
        if since < 2 then return RT.after(0.25, faceStep) end
        c.name, c.dead = Store.fullName(b), b.id
        if HN.World ~= nil then c.world = HN.World.WITNESS HN.World.WITNESS = 0 end
        Store.setPos(b, RT.bodies[b.id]:getX(), RT.bodies[b.id]:getY(), RT.bodies[b.id]:getZ())
        RT.die(b, "of a test")
        a.gone, a.news, a.grief = nil, nil, nil
        a.with = { [b.id] = { n = c.name, f = tostring(b.first), at = HN.Places.now(), x = a.x, y = a.y, nb = 0, away = true } }
        c.n, c.at = 1, HN.now()
    elseif c.n == 1 then
        local e = Missed.lies(c.dead)
        if e == nil then return done(c, "FACE TEST FAIL: they died, and nobody lies there as far as the mod knows") end
        if st.goal ~= nil and st.goal.name == "farewell" and st.goal.there ~= nil then
            c.far = math.sqrt(HN.dist2(body:getX(), body:getY(), e.x + 0.5, e.y + 0.5))
            c.n, c.at = 2, HN.now()
            shot("face1")
        elseif since > 35 then
            local there = Missed.corpse(e)
            return done(c, "FACE TEST FAIL: 35 s, and they did not go to " .. c.name .. (there == nil and " (no corpse of theirs was found there)" or " (the corpse is there)"))
        end
    elseif since > 4 then
        local knows = false
        for _, g in ipairs(a.gone or {}) do if g.id == c.dead and g.close then knows = true end end
        if not knows or a.grief == nil then return done(c, "FACE TEST FAIL: they stood by " .. c.name .. ", and do not seem to know it") end
        return done(c, "FACE TEST PASS: they knew " .. c.name .. ", went over (" .. HN.round(c.far * 10) / 10 .. " tiles), and mourn")
    end
    RT.after(0.25, faceStep)
end
function MT.face(player)
    local c = begin(player, "face", "Face test", { 3, 7 })
    if c == nil then return end
    HN.Mood.of(c.l[1])
    RT.say(c.player, "Face test: stand still and watch; under a minute")
    RT.after(0.5, faceStep)
end

local function bittenStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "bitten" then return end
    local x, o = c.l[1], c.l[2]
    local key = Grudge.key(c.player)
    if RT.bodies[x.id] == nil or RT.bodies[o.id] == nil or c.bit and x.bite == nil then return done(c, "BITTEN TEST NOT RUN: one of them went away") end
    local since = (HN.now() - c.at) / 1000
    if not c.bit then
        if RT.walkState(x.id).seesPlayer == true then
            c.bit, c.at = true, HN.now()
            if c.bite() == false then return done(c, "BITTEN TEST FAIL: a zombie's bite, and nobody thinks anything of it") end
        elseif since > 15 then return done(c, "BITTEN TEST NOT RUN: in 15 s they did not see you")
        elseif c.turnAt == nil or HN.now() - c.turnAt > 1000 then
            c.turnAt = HN.now()
            HN.tryOnce("matter.turn", function() RT.bodies[x.id]:faceLocationF(c.player:getX(), c.player:getY()) end)
        end
        return RT.after(0.25, bittenStep)
    end
    local up, g = HN.WalkUp.last, RT.walkState(o.id).goal
    if g ~= nil and g.name == "sitwith" and g.there ~= nil and not c.sat then c.sat = HN.round(since) shot("bitten_sit") end
    if c.said == nil and up ~= nil and up.id == x.id and up.how == "waits" then
        if up.thread ~= "bitten.tell" then return done(c, "BITTEN TEST FAIL: they came over, but for something else (" .. tostring(up.thread) .. ")") end
        HN.Talk.begin(x.id, c.player)
        c.said, c.saidAt = true, HN.now()
    elseif c.text == nil and c.said and HN.now() - c.saidAt > 1200 then
        local v = HN.Talk.view(x.id)
        c.text = v ~= nil and HN.Talk.text(v.line, v.args) or "(no window)"
        shot("bitten_tell")
        HN.Talk.finish(x.id, "closed")
    end
    if c.text ~= nil and c.sat ~= nil then
        if x.bite.told[key] == nil then return done(c, "BITTEN TEST FAIL: they said \"" .. c.text .. "\", and you are not counted as knowing it") end
        return done(c, "BITTEN TEST PASS: \"" .. c.text .. "\"; the other went to sit with them after " .. c.sat .. " s")
    end
    if since > 75 then
        return done(c, "BITTEN TEST FAIL: in 75 s " .. (c.text == nil and "they did not tell you (" .. tostring(up ~= nil and up.how or "did not come") .. ")" or "they told you") .. ", and the other " ..
            (c.sat ~= nil and "sat with them" or "did not go to them (thinks: " .. tostring(x.bite.told[o.id] ~= nil and x.bite.told[o.id].v or "does not know") .. "; does: " .. tostring(g ~= nil and g.name or "nothing") .. ")"))
    end
    RT.after(0.25, bittenStep)
end
function MT.bitten(player)
    if unseen(player, "Bitten test") then return end
    if HN.Health.infectChance({ id = "probe" }, "bi") <= 0 then return RT.say(player, "Bitten test NOT RUN: this world has no infection") end
    local c = begin(player, "bitten", "Bitten test", { 5, 8 })
    if c == nil then return end
    local x, o, key = c.l[1], c.l[2], Grudge.key(c.player)
    for _ = 1, 4 do Grudge.deed(x, key, "saved") Grudge.deed(o, x.id, "saved") Grudge.deed(x, o.id, "saved") end
    for k, v in pairs({ kindness = 90, loyalty = 90, honesty = 90 }) do o.pe[k], x.pe[k] = v, v end
    local h = Store.houses("hh")
    h.matterTest = { b = "matterTest", x = x.x, y = x.y, z = 0, at = HN.Places.now(), you = { [key] = true } }
    x.hh, o.hh = "matterTest", "matterTest"
    HN.House.touch()
    local may = HN.WalkUp.mayHook
    HN.WalkUp.mayHook = function(rec) return c.bit == true and rec.id == x.id end
    c.after = function() Store.houses("hh").matterTest = nil HN.House.touch() HN.Flow.glad[x.id] = nil HN.WalkUp.mayHook = may end
    c.bite = function()
        HN.Health.wound(x, 3, "bi", HN.Health.now(), nil, "a zombie")
        HN.Health.zombieWound(x, "bi", HN.Health.now(), function() return 0 end)
        if x.hp ~= nil and x.hp[3] ~= nil then x.hp[3].bl = nil end
        if x.bite == nil then return false end
        x.bite.told[o.id] = nil
        HN.Bitten.learn(o, x, "told")
        HN.WalkUp.testing, HN.WalkUp.last = true, nil
        HN.Flow.glad[x.id] = true
    end
    RT.say(c.player, "Bitten test: stand still; about a minute")
    RT.after(0.5, bittenStep)
end

local ARM = 2
local function heal(c)
    HN.tryOnce("matter.heal", function()
        local b = c.player:getBodyDamage():getBodyParts():get(ARM)
        b:SetBitten(false, false) b:setBiteTime(0) b:setBleeding(false) b:setBleedingTime(0)
    end)
end
local function youbitStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "youbit" then return end
    local a, b, You = c.l[1], c.l[2], HN.YouBit
    local ab, bb = RT.bodies[a.id], RT.bodies[b.id]
    if ab == nil or bb == nil then return done(c, "YOU-BITTEN TEST NOT RUN: one of them went away") end
    local since, D = (HN.now() - c.at) / 1000, You.of()
    local function off() return math.sqrt(HN.dist2(bb:getX(), bb:getY(), c.player:getX(), c.player:getY())) end
    if c.well then
        if D ~= nil and since < 12 then return RT.after(0.25, youbitStep) end
        return done(c, "YOU-BITTEN TEST " .. (D == nil and "PASS" or "FAIL: the bite is gone, and they still count you as bitten") .. ": they saw it; one sat with you after " .. c.sat .. " s, the other went from " .. c.from .. " to " .. c.far .. " tiles off")
    end
    if D ~= nil and c.seen == nil and D.told[a.id] ~= nil and D.told[b.id] ~= nil then
        c.seen, c.from, c.far = true, HN.round(off() * 10) / 10, 0
        shot("youbit_seen")
        if D.told[a.id].v ~= "stay" or D.told[b.id].v ~= "apart" then return done(c, "YOU-BITTEN TEST NOT RUN: they think otherwise of it (" .. D.told[a.id].v .. ", " .. D.told[b.id].v .. ")") end
    end
    if c.seen then
        c.far = math.max(c.far, HN.round(off() * 10) / 10)
        local g = RT.walkState(a.id).goal
        if g ~= nil and g.name == "sitwith" and g.there ~= nil and c.sat == nil then c.sat = HN.round(since) shot("youbit_sit") end
        if c.sat ~= nil and c.far >= c.from + 1 then
            heal(c)
            c.well, c.at = true, HN.now()
            return RT.after(0.25, youbitStep)
        end
    end
    if since > 90 then
        return done(c, "YOU-BITTEN TEST FAIL: in 90 s " .. (D == nil and "nobody noticed that you are bitten" or c.seen == nil and "they did not both see it" or (c.sat == nil and "nobody sat with you" or "one sat with you") .. ", and the careful one is " .. c.far .. " tiles off"))
    end
    RT.after(0.25, youbitStep)
end
function MT.youbit(player)
    if HN.Health.infectChance({ id = "probe" }, "bi") <= 0 then return RT.say(player, "You-bitten test NOT RUN: this world has no infection") end
    if player ~= nil and HN.YouBit.of() ~= nil then return RT.say(player, "You-bitten test NOT RUN: you are bitten already") end
    local c = begin(player, "youbit", "You-bitten test", { 4, 1 })
    if c == nil then return end
    local a, b, key = c.l[1], c.l[2], Grudge.key(c.player)
    for _ = 1, 4 do Grudge.deed(a, key, "saved") end
    for k, v in pairs({ kindness = 95, loyalty = 95 }) do a.pe[k] = v end
    for k, v in pairs({ caution = 95, nerve = 25, loyalty = 20, trust = 50, kindness = 50 }) do b.pe[k] = v end
    local h = Store.houses("hh")
    h.matterTest = { b = "matterTest", x = a.x, y = a.y, z = 0, at = HN.Places.now(), you = { [key] = true } }
    a.hh, b.hh = "matterTest", "matterTest"
    HN.House.touch()
    local may, god = HN.WalkUp.mayHook, c.player:isGodMod() == true
    HN.WalkUp.mayHook = function() return false end
    if god then c.player:setGodMod(false) end
    c.after = function()
        heal(c)
        if god then c.player:setGodMod(true) end
        c.player:getModData().HumanNatureBit = nil
        Store.houses("hh").matterTest = nil HN.House.touch() HN.WalkUp.mayHook = may
    end
    local p = c.player:getBodyDamage():getBodyParts():get(ARM)
    p:SetBitten(true, false) p:setBiteTime(50) p:setBleeding(false) p:setBleedingTime(0)
    RT.say(c.player, "You-bitten test: stand still; about a minute")
    RT.after(0.5, youbitStep)
end

local function promiseStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "promise" then return end
    local a, b, You = c.l[1], c.l[2], HN.YouBit
    local since, p = (HN.now() - c.at) / 1000, c.player
    local ab, bb = RT.bodies[a.id], RT.bodies[b.id]
    if c.n == 0 then
        if You.of() == nil or since < 4 then
            if since > 20 then return done(c, "PROMISE TEST NOT RUN: the bite was not noticed") end
            return RT.after(0.25, promiseStep)
        end
        local D = You.of()
        for i = 1, 2 do if D.told[c.l[i].id] == nil then You.learn(c.l[i], "told") end end
        D.told[a.id].yes = true
        D.told[b.id].v, D.told[b.id].yes, D.told[b.id].said = "stay", nil, nil
        p:getStats():set(CharacterStat.ZOMBIE_INFECTION, 50)
        p:getBodyDamage():setInfected(true)
        c.n, c.at = 1, HN.now()
        shot("promise_before")
        p:getBodyDamage():ReduceGeneralHealth(200)
    elseif c.n == 1 then
        local R = You.rest
        if R ~= nil and R.corpse ~= nil then
            c.corpse = R.corpse
            if c.held == nil then c.held = HN.round(since) shot("promise_corpse") end
        end
        local g = ab ~= nil and RT.walkState(a.id).goal or nil
        if g ~= nil and g.name == "putrest" and g.there ~= nil and c.there == nil then c.there = HN.round(since) shot("promise_there") end
        if g ~= nil and g.landed ~= nil and c.did == nil then
            c.did = HN.round(since)
            c.alpha = HN.round((HN.tryOnce("matter.alpha", function() return ab:getAlpha(0) end) or 0) * 100)
            shot("promise_done")
        end
        if You.count.rested > c.rested then
            c.n, c.at = 2, HN.now()
            c.off = ab ~= nil and HN.round(math.sqrt(HN.dist2(ab:getX(), ab:getY(), c.corpse:getX(), c.corpse:getY())) * 10) / 10 or 0
            if bb ~= nil then HN.Walk.go(bb, b, RT.walkState(b.id), math.floor(bb:getX()) + 4, math.floor(bb:getY()), 0, nil, nil, "test") c.bx, c.by = bb:getX(), bb:getY() end
        elseif since > 60 then
            return done(c, "PROMISE TEST FAIL: in 60 s " .. (not p:isDead() and "you did not die" or c.corpse == nil and "your body was not found" .. (p:getReanimatedCorpse() ~= nil and " (you are up already)" or "") or c.there == nil and "they did not get to you" or "they stood there, and did nothing"))
        end
    elseif since > 20 then
        local up = c.corpse:getStaticMovingObjectIndex() < 0 or p:getReanimatedCorpse() ~= nil or c.corpse:getReanimateTime() > 0
        local moved = bb ~= nil and c.bx ~= nil and HN.round(math.sqrt(HN.dist2(bb:getX(), bb:getY(), c.bx, c.by)) * 10) / 10 or 0
        if up then return done(c, "PROMISE TEST FAIL: they did it, and you got up all the same") end
        if c.alpha ~= nil and c.alpha < 50 then return done(c, "PROMISE TEST FAIL: they did it, and you could not see them (" .. c.alpha .. " of 100)") end
        return done(c, "PROMISE TEST " .. (moved >= 1 and "PASS" or "FAIL: the others stand still once you are dead") .. ": your body was held after " .. tostring(c.held) .. " s, they stood by you after " .. tostring(c.there) .. " s, " .. c.off .. " tiles off, and did it after " .. tostring(c.did) .. " s; the other one walked on (" .. moved .. " tiles)")
    end
    RT.after(0.25, promiseStep)
end
function MT.promise(player)
    if HN.Health.infectChance({ id = "probe" }, "bi") <= 0 then return RT.say(player, "Promise test NOT RUN: this world has no infection") end
    if player ~= nil and (HN.YouBit.of() ~= nil or player:isDead()) then return RT.say(player, "Promise test NOT RUN: you are bitten already") end
    local c = begin(player, "promise", "Promise test", { 7, 4 })
    if c == nil then return end
    for i = 1, 2 do for _ = 1, 3 do Grudge.deed(c.l[i], Grudge.key(c.player), "saved") end end
    c.may = HN.WalkUp.mayHook
    HN.WalkUp.mayHook, c.after = function() return false end, function() HN.WalkUp.mayHook = c.may end
    c.rested = HN.YouBit.count.rested
    c.player:setGodMod(false)
    local p = c.player:getBodyDamage():getBodyParts():get(ARM)
    p:SetBitten(true, true) p:setBiteTime(50)
    RT.say(c.player, "Promise test: you die now")
    RT.after(0.5, promiseStep)
end

local function turnedStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "turned" then return end
    local a, b = c.l[1], c.l[2]
    local since = (HN.now() - c.at) / 1000
    local body = RT.bodies[a.id]
    if body == nil then return done(c, "TURNED TEST NOT RUN: the friend went away") end
    if c.n == 0 then
        if since < 2 then return RT.after(0.25, turnedStep) end
        c.name, c.dead = Store.fullName(b), b.id
        if HN.World ~= nil then c.world = HN.World.WITNESS HN.World.WITNESS = 0 end
        RT.riseNow = b.id
        if b.inf ~= nil then b.inf.at = HN.Health.now() - (b.inf.d + 1) * 60 end
        if not b.dead then HN.Health.checkDeath(b) end
        a.gone, a.news, a.grief = nil, nil, nil
        c.n, c.at = 1, HN.now()
        return RT.after(0.25, turnedStep)
    end
    local z = HN.Turned.found[c.dead]
    if z ~= nil and not c.up then c.up = HN.round(since) shot("turned1") end
    local last = HN.Turned.last
    if c.up ~= nil and last ~= nil and last.id == a.id and last.what == "face" and last.who == c.dead then
        local cant = RT.walkState(a.id).cant
        local ms = cant ~= nil and cant.till - HN.now() or 0
        local note = HN.tryOnce("matter.note", function() return z ~= nil and z:getModData().HNTurned == c.dead end)
        if ms <= 0 then return done(c, "TURNED TEST FAIL: they knew " .. c.name .. ", and would strike at once") end
        return done(c, "TURNED TEST PASS: " .. c.name .. " got up after " .. c.up .. " s, their friend knew them and holds back for " .. HN.round(ms / 100) / 10 .. " s; the note on the corpse " .. (note and "came along" or "was lost (known by the clothes)"))
    end
    if since > 45 then
        local l = HN.Turned.list()
        return done(c, "TURNED TEST FAIL: in 45 s " .. (Store.get(c.dead) ~= nil and c.name .. " did not die" or #l == 0 and "no corpse of theirs was found" or c.up == nil and "nobody of that name got up" or "their friend did not know them"))
    end
    RT.after(0.25, turnedStep)
end
function MT.turned(player)
    player = player or getSpecificPlayer(0)
    if HN.Health.infectChance({ id = "probe" }, "bi") <= 0 then return RT.say(player, "Turned test NOT RUN: this world has no infection") end
    if not player:isInvisible() then return RT.say(player, "Turned test NOT RUN: turn Invisible on first (debug menu), or whoever gets up goes for you") end
    local c = begin(player, "turned", "Turned test", { 3, 7 })
    if c == nil then return end
    local a, b = c.l[1], c.l[2]
    for _ = 1, 5 do Grudge.deed(a, b.id, "saved") end
    a.pe.nerve = 45
    HN.Health.infect(b, HN.Health.now(), nil, "a zombie")
    HN.Turned.last = nil
    c.after = function()
        RT.riseNow = nil
        for i = 0, getCell():getZombieList():size() - 1 do
            local z = getCell():getZombieList():get(i)
            local e = z ~= nil and not z:isDead() and not HN.Body.isNpcBody(z) and HN.Turned.who(z) or nil
            if e ~= nil and e.id == c.dead then HN.Body.remove(z) HN.Turned.drop(e) return end
        end
        for _, e in ipairs(HN.Turned.list()) do if e.id == c.dead then HN.Turned.drop(e) return end end
    end
    RT.say(c.player, "Turned test: stand back and watch; under a minute")
    RT.after(0.5, turnedStep)
end

local function newsStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "news" then return end
    local a = c.l[1]
    if RT.bodies[a.id] == nil then return done(c, "NEWS TEST NOT RUN: they went away") end
    local v = HN.Talk.view(a.id)
    if v == nil then
        if (HN.now() - c.at) / 1000 > 20 then return done(c, "NEWS TEST NOT RUN: they would not talk (" .. tostring(c.why) .. ")") end
        c.why = HN.Talk.begin(a.id, c.player)
        return RT.after(0.5, newsStep)
    end
    HN.Talk.bring(a.id, "asking.news")
    v = HN.Talk.view(a.id)
    local text = HN.Talk.text(v.line, v.args)
    shot("news1")
    local spot = HN.Air.spot(c.x, c.y)
    if string.find(text, spot, 1, true) == nil then
        HN.Talk.finish(a.id, "closed")
        return done(c, "NEWS TEST FAIL: they know that " .. spot .. " is full of the dead, and say \"" .. text .. "\"")
    end
    local how = nil
    for i, p in ipairs(v.picks or {}) do if p.to == "how" then how = i end end
    if how == nil then
        HN.Talk.finish(a.id, "closed")
        return done(c, "NEWS TEST FAIL: \"" .. text .. "\", and you can't ask how they know")
    end
    HN.Talk.choose(a.id, how)
    v = HN.Talk.view(a.id)
    local know = HN.Talk.text(v.line, v.args)
    shot("news2")
    HN.Talk.finish(a.id, "closed")
    local on = false
    for _, m in ipairs(HN.Air.marked) do if m[1] == "dead" and HN.dist2(m[2], m[3], c.x, c.y) < 200 * 200 then on = true end end
    return done(c, "NEWS TEST " .. (on and "PASS" or "FAIL: nothing on your map") .. ": \"" .. text .. "\" - \"" .. know .. "\"")
end
function MT.news(player)
    local c = begin(player, "news", "News test", { 2 })
    if c == nil then return end
    local a, key = c.l[1], Grudge.key(c.player)
    for _ = 1, 4 do Grudge.deed(a, key, "saved") end
    c.x, c.y = math.floor(c.player:getX()) + 420, math.floor(c.player:getY())
    if HN.News == nil then return done(c, "NEWS TEST NOT RUN: nobody knows of anything here") end
    local roll = HN.News.rollHook
    HN.News.rollHook = function() return 0.99 end
    HN.News.note(a, "thick", c.x, c.y, { n = 3 })
    HN.Flow.glad[a.id] = true
    c.after = function() HN.News.rollHook = roll HN.Flow.glad[a.id] = nil end
    RT.say(c.player, "News test: stand still; a few seconds")
    RT.after(0.5, newsStep)
end

function MT.page(rows, actions)
    for _, r in ipairs(rows) do Win.ROWS[#Win.ROWS + 1] = r end
    for k, v in pairs(actions) do Win.ACTIONS[k] = v end
end
if Win.ACTIONS.matterSelf == nil then
    MT.page({
        { tab = "Bonds", head = "Late, dead, bitten, turned, and the news: stand in the open, by day" },
        { "Matter self-test: the game's own calls", "matterSelf", sp = true },
        { "Missed test: somebody asks you about a friend who is late", "missed", sp = true },
        { "Face test: somebody comes upon a friend's body", "faceBody", sp = true },
        { "Bitten test: one tells you, another sits with them", "bitten", sp = true },
        { "You-bitten test: what yours make of a bite of your own", "youbit", sp = true },
        { "Promise test: YOUR CHARACTER DIES (only in a world to throw away)", "promise", sp = true },
        { "Turned test: a friend gets up again (Invisible on)", "turned", sp = true },
        { "News test: ask somebody for the news", "news", sp = true },
    }, {
        matterSelf = function(_, p) MT.self(p) return "Matter self-test: the answer shows over your head; the steps are in the console" end,
        missed = function(_, p) MT.missed(p) return "Missed test: stand still; the answer shows over your head in under a minute" end,
        bitten = function(_, p) MT.bitten(p) return "Bitten test: stand still; the answer shows over your head in about a minute" end,
        youbit = function(_, p) MT.youbit(p) return "You-bitten test: stand still; the answer shows over your head in about a minute" end,
        promise = function(_, p) MT.promise(p) return "Promise test: you die, and a friend keeps a promise; the answer is in the console after about a minute" end,
        news = function(_, p) MT.news(p) return "News test: stand still; the answer shows over your head in a few seconds" end,
        turned = function(_, p) MT.turned(p) return "Turned test: stand back; the answer shows over your head in under a minute" end,
        faceBody = function(_, p) MT.face(p) return "Face test: stand still; the answer shows over your head in under a minute" end,
    })
end

return MT
