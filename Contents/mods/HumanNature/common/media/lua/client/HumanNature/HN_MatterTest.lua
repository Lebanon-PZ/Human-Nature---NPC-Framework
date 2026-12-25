-- HN_MatterTest.lua (people-plan.md): the one-press tests of people who matter to each other (test
-- window, page "People who matter"). Debug tool: a player never runs this. Stand in the open, by day.
--
-- Matter self-test (matterSelf): the game's own calls, asked for real: the dead on a square, a line of
--   sight to a square, a note on a corpse; every new line in the game's translation; nothing switched off.
-- Missed test (missed): somebody of yours whose friend is a day and a half late comes over to you by
--   themselves and asks about them.
--   PASS: they come and ask. FAIL: they do not, or for something else.
-- Face test (face): somebody dies a few tiles off; another, who was close to them and did not know, is
--   beside you. PASS: they go over, say a word, know from then on, and mourn. FAIL: which was not so.
--
-- Call rate: on command only; a look every quarter second for under a minute.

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
local function done(c, text)
    shot(c.kind0 .. "_end")
    HN.Stock.ON, HN.Home.ON, HN.Chat.ON, HN.WalkUp.testing, HN.Stance.testYou = c.stock, c.home, c.chat, false, nil
    local l = Missed.fallen()
    for i = #l, 1, -1 do if c.dead ~= nil and l[i].id == c.dead then table.remove(l, i) end end
    if c.after ~= nil then HN.tryOnce("matter.after", c.after) end
    PT.finish(c, text)
end
MT.done = done
-- somebody for a test; how far off. nil: no open ground.
local function begin(player, kind, name, offs)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return nil end
    if RT.testBusy() or RT.talkTesting ~= nil then RT.say(player, name .. ": a test is already running") return nil end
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
    local c = { kind0 = kind, player = player, made = ids, l = made, n = 0, at = HN.now(), stock = HN.Stock.ON, home = HN.Home.ON, chat = HN.Chat.ON }
    HN.Stock.ON, HN.Home.ON, HN.Chat.ON, HN.Stance.testYou, HN.Defend.testHostile = false, false, false, {}, false
    RT.talkTesting = c
    return c
end
MT.begin = begin

---------------------------------------------------------------------------
-- The game's own calls
---------------------------------------------------------------------------

MT.FAMILIES = { "missed." }
MT.more = {} -- { what, fn(player) -> true or what is wrong }: a later part adds its own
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
    for i = 1, #MT.more do step(MT.more[i][1], MT.more[i][2]) end
    step("nothing of it is switched off", function()
        for k in pairs(HN.disabled) do if string.find(k, "^missed") or string.find(k, "^bitten") or string.find(k, "^turned") or string.find(k, "^heard") or string.find(k, "^nametag") then return k end end
        return true
    end)
    RT.say(player, "MATTER SELF-TEST: " .. ok .. " of " .. n .. " OK")
end

---------------------------------------------------------------------------
-- Somebody is late
---------------------------------------------------------------------------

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

---------------------------------------------------------------------------
-- A face
---------------------------------------------------------------------------

local function faceStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "face" then return end
    local a, b = c.l[1], c.l[2]
    local since = (HN.now() - c.at) / 1000
    local body, st = RT.bodies[a.id], RT.walkState(a.id)
    if body == nil then return done(c, "FACE TEST NOT RUN: they went away") end
    if c.n == 0 then
        if since < 2 then return RT.after(0.25, faceStep) end
        local witness = HN.World ~= nil and HN.World.WITNESS or nil
        if witness ~= nil then HN.World.WITNESS = 0 end
        c.name, c.dead = Store.fullName(b), b.id
        Store.setPos(b, RT.bodies[b.id]:getX(), RT.bodies[b.id]:getY(), RT.bodies[b.id]:getZ())
        RT.die(b, "of a test")
        if witness ~= nil then HN.World.WITNESS = witness end
        -- (they were looking the other way: they do not know yet)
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

---------------------------------------------------------------------------
-- The test window's page
---------------------------------------------------------------------------

function MT.page(rows, actions)
    for _, r in ipairs(rows) do Win.ROWS[#Win.ROWS + 1] = r end
    for k, v in pairs(actions) do Win.ACTIONS[k] = v end
end
if Win.ACTIONS.matterSelf == nil then
    MT.page({
        { tab = "People who matter", head = "Late, dead, bitten, turned, and the news: stand in the open, by day" },
        { "Matter self-test: the game's own calls", "matterSelf", sp = true },
        { "Missed test: somebody asks you about a friend who is late", "missed", sp = true },
        { "Face test: somebody comes upon a friend's body", "face", sp = true },
    }, {
        matterSelf = function(_, p) MT.self(p) return "Matter self-test: the answer shows over your head; the steps are in the console" end,
        missed = function(_, p) MT.missed(p) return "Missed test: stand still; the answer shows over your head in under a minute" end,
        face = function(_, p) MT.face(p) return "Face test: stand still; the answer shows over your head in under a minute" end,
    })
end

return MT
