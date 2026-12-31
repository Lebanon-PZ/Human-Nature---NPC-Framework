require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_PeopleTest"
require "HumanNature/HN_TestWindow"
require "HumanNature/HN_MatterTest"
require "HumanNature/HN_BaseTest"

local HN = HumanNature
local RT, Store, Up, UI, Talk, Thread, Heart = HN.RT, HN.Store, HN.WalkUp, HN.TalkUI, HN.Talk, HN.Thread, HN.Heart
local PT = HN.PeopleTest

local HT = {}
HN.HeartTest = HT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Heart.suit, Heart.drawn, Heart.never, Heart.widowed, Heart.testing = c.suit, c.drawn, c.never, c.widowed, false
    HN.Stock.ON, HN.Home.ON, HN.Chat.ON, Up.ON = c.stock, c.home, c.chat, c.up
    Up.testing, Up.at, HN.Stance.test, HN.Stance.testYou = false, nil, nil, nil
    for i = 1, #c.made do HN.Flow.glad[c.made[i]] = nil end
    if UI.open ~= nil then UI.close("closed") end
    PT.finish(c, text)
end

local function friend(c, dist, days)
    local r = RT.spawnInSight(c.player, dist)
    if r == nil then return nil end
    r.pe = r.pe or {}
    for k, v in pairs({ trust = 78, kindness = 60, caution = 40, loner = 30, nerve = 85, temper = 30, pride = 30, honesty = 60, loyalty = 60, ambition = 50 }) do r.pe[k] = v end
    r.hp, r.gr, r.met, r.home, r.party, r.tk, r.word, r.grief, r.gone, r.mood, r.kin, r.heart, r.nearAt = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(r, k, 0) end
    local now = HN.Places.now()
    HN.Meet.face(r, c.who, now).f = now - 40 * 1440
    for _ = 1, 4 do HN.Grudge.deed(r, c.who, "saved") end
    r.heart = { d = { [c.who] = days }, day = math.floor(now / 1440) }
    Talk.knowName(r, c.player)
    c.made[#c.made + 1] = r.id
    return r
end
local function pick(id, key)
    for _ = 1, 150 do
        local v = Talk.view(id)
        if v == nil then return false end
        local more = nil
        for i, p in ipairs(v.picks) do
            if string.find(p.key, key, 1, true) ~= nil then
                Talk.choose(id, i)
                UI.refill()
                return true
            end
            if p.act == "more" or p.act == "else" then more = i end
        end
        if more == nil then return false end
        Talk.choose(id, more)
    end
    return false
end
local function said(id, thought) local v = Talk.view(id) return v ~= nil and string.find(v.line, "_heart_" .. thought .. "_", 1, true) ~= nil end

local step
local function nearer(c, r, body, st, now)
    if r.goalX ~= nil or c.walkAt ~= nil and now - c.walkAt < 3000 then return end
    c.walkAt = now
    local x, y = c.player:getX(), c.player:getY()
    local d = math.max(0.1, math.sqrt(HN.dist2(body:getX(), body:getY(), x, y)))
    local sq = HN.Body.findFreeSquare(math.floor(x + (body:getX() - x) / d * 1.6), math.floor(y + (body:getY() - y) / d * 1.6), math.floor(c.player:getZ()), 0, 1)
    if sq ~= nil then HN.Walk.go(body, r, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "for the test") end
end
local function begin(r)
    local raise = Thread.raise
    Thread.raise = function() return nil end
    local why = UI.talkTo(r.id)
    Thread.raise = raise
    return why
end
step = function()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "heart" then return end
    local r, now, n = c.r, HN.now(), c.n
    local body = RT.bodies[r.id]
    if body == nil then return done(c, "HEART TEST NOT RUN: they went away") end
    local since = (now - c.at) / 1000
    local function fail(text) shot("heart_fail") return done(c, "HEART TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    local function wait() return RT.after(0.25, step) end
    c.player:faceLocationF(body:getX(), body:getY())
    local st = RT.walkState(r.id)
    if n == 1 then
        if Heart.last == nil or Heart.last.what ~= "near" then
            if st.goal == nil and st.seesPlayer and now - (c.newsAt or 0) > 3000 then c.newsAt = now HN.Goals.news(r.id) end
            if since > 75 then return fail("fond of you, and they did not come near (" .. tostring(st.goal ~= nil and st.goal.name) .. ", " .. HN.round(Heart.sum(r, c.who)) .. ")") end
            return wait()
        end
        local d = math.sqrt(HN.dist2(body:getX(), body:getY(), c.player:getX(), c.player:getY()))
        if d > 4.5 then return fail("they stopped " .. HN.round(d) .. " tiles off") end
        c.did[1] = "came near you by themselves"
        shot("heart_near")
        Up.ON, Up.testing, Up.last, Up.at, st.upAt, r.upFor = true, true, nil, nil, nil, nil
    elseif n == 2 then
        if Up.last == nil or Up.last.how ~= "waits" then
            if since > 40 then return fail("nothing was said (" .. tostring(Up.last ~= nil and Up.last.how) .. ", " .. tostring(Up.last ~= nil and Up.last.thread) .. ")") end
            return wait()
        end
        local why = UI.talkTo(r.id)
        if why ~= nil then return fail("they came to talk, and can't (" .. why .. ")") end
        if not said(r.id, "tell") then return fail("the talk began with something else: " .. tostring(Talk.view(r.id).line)) end
    elseif n == 3 then
        if since < 2 then return wait() end
        shot("heart_tell")
        if c.shotAt == nil then c.shotAt = now return wait() end
        if not pick(r.id, "heart_tell_start_1") then return fail("you could not say yes") end
        if Heart.with(r) ~= c.who or not said(r.id, "tellyes") then return fail("you said yes, and nothing came of it") end
        c.did[2] = "said they were fond of you; you said yes, and you are together"
        c.shotAt = nil
    elseif n == 4 then
        if since < 2 then return wait() end
        shot("heart_yes")
        if c.shotAt == nil then c.shotAt = now return wait() end
        c.shotAt = nil
        UI.close("closed")
        HN.log("Heart test: the card says " .. tostring(Heart.card(r, c.who)) .. "; " .. Heart.describe(r, c.who))
        Heart.part(r, c.who)
        RT.dropPeople({ r.id })
        c.r = friend(c, 3, 3) or friend(c, 2, 3) or friend(c, 4, 3)
        if c.r == nil then return done(c, "HEART TEST NOT RUN: no open ground for the second one (so far: " .. table.concat(c.did, "; ") .. ")") end
        RT.standBy(c.r.id)
        HN.Flow.glad[c.r.id], Up.ON = true, false
    elseif n == 5 then
        if since < 3 then return wait() end
        local why = begin(r)
        if why == "far" then nearer(c, r, body, st, now) end
        if why ~= nil then if since > 25 then return fail("the second one will not talk (" .. why .. ")") end return wait() end
        if not pick(r.id, "you_heart_say") and not pick(r.id, "heart_say") then return fail("you could not say it to the second one") end
        if not said(r.id, "saysoon") then return fail("a friend of three days answered " .. tostring(Talk.view(r.id).line)) end
        if not Heart.awkward(r, c.who) or Heart.with(r) ~= nil then return fail("a no, and nothing came of it") end
        c.did[3] = "a friend of three days said it is too soon"
    elseif n == 6 then
        if since < 2 then return wait() end
        shot("heart_soon")
        if c.shotAt == nil then c.shotAt = now return wait() end
        c.shotAt = nil
        UI.close("closed")
        RT.dropPeople({ r.id })
        c.r = friend(c, 3, 40)
        if c.r == nil then return fail("no open ground for the third one") end
        RT.standBy(c.r.id)
        HN.Flow.glad[c.r.id] = true
    elseif n == 7 then
        if since < 5 then return wait() end
        local why = UI.talkTo(r.id)
        if why == "far" then nearer(c, r, body, st, now) end
        if why ~= nil then if since > 25 then return fail("the third one will not talk (" .. why .. ")") end return wait() end
        if not said(r.id, "tell") then return fail("the third one began with something else: " .. tostring(Talk.view(r.id).line)) end
        local un = HN.Mood.of(r).un
        if not pick(r.id, "heart_tell_start_3") then return fail("you could not say no") end
        if Heart.with(r) ~= nil or HN.Mood.of(r).un <= un + 5 or not HN.Bond.friend(r, c.who) then return fail("a kind no, and it was not taken as one") end
        c.did[4] = "you turned one down kindly: low, and still your friend"
    elseif n == 8 then
        if since < 2 then return wait() end
        shot("heart_no")
        if c.shotAt == nil then c.shotAt = now return wait() end
        return done(c, "HEART TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n, c.at = n + 1, HN.now()
    RT.after(0.25, step)
end

function HT.go(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Heart test: a test is already running") end
    local c = { kind0 = "heart", player = player, who = HN.Grudge.key(player), made = {}, n = 1, did = {}, at = HN.now(),
        suit = Heart.suit, drawn = Heart.drawn, never = Heart.never, widowed = Heart.widowed, stock = HN.Stock.ON, home = HN.Home.ON, chat = HN.Chat.ON, up = Up.ON }
    c.r = friend(c, 8, 40)
    if c.r == nil then return RT.say(player, "Heart test NOT RUN: no open ground") end
    Heart.suit, Heart.drawn = function() return 70 end, function() return true end
    Heart.never, Heart.widowed = function() return false end, function() return false end
    HN.Stock.ON, HN.Home.ON, HN.Chat.ON, Up.ON, Heart.testing = false, false, false, false, true
    HN.Defend.testHostile, HN.Stance.test, HN.Stance.testYou = false, "ease", {}
    Heart.last = nil
    RT.talkTesting = c
    HN.Goals.news(c.r.id)
    RT.say(player, "Heart test: stand still; somebody is fond of you")
    RT.after(0.5, step)
end
function HT.card(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Card test: a test is already running") end
    local BM, Base = HN.BaseMode, HN.Base
    local best = HN.BaseTest.house(player)
    if best == nil then return RT.say(player, "CARD TEST NOT RUN: no house near you") end
    local c = { kind0 = "heartcard", player = player, made = {}, x = player:getX(), y = player:getY(), z = player:getZ() }
    RT.talkTesting = c
    local function over(text)
        HN.tryOnce("heartcard.back", function()
            BM.close()
            if c.id ~= nil then Base.giveUp(c.id) end
            player:teleportTo(c.x, c.y, c.z)
        end)
        PT.finish(c, text)
    end
    player:teleportTo(best.x + 0.5, best.y + 0.5, 0)
    RT.say(player, "Card test: hands off for ten seconds")
    RT.after(2, function()
        local id, why = Base.here(player)
        if id == nil then return over("CARD TEST NOT RUN: this house can't be it (" .. tostring(why) .. ")") end
        c.id = id
        local sq = HN.Body.findFreeSquare(math.floor(player:getX()), math.floor(player:getY()), 0, 1, 4)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then return over("CARD TEST NOT RUN: no room for anybody") end
        c.made[1] = rec.id
        rec.home, rec.party, rec.kin = nil, nil, nil
        RT.standBy(rec.id)
        local key = HN.Grudge.key(player)
        for _ = 1, 4 do HN.Grudge.deed(rec, key, "saved") end
        local here = HN.House.here(rec, player)
        if here == nil then return over("CARD TEST NOT RUN: they can't live there with you") end
        HN.House.withYou(rec, player, here, "love")
        rec.heart = { w = key, at = HN.Places.now() - 22 * 1440, mine = true }
        BM.tab, BM.person = "people", rec.id
        if not BM.open() then return over("CARD TEST FAIL: the base mode does not open") end
        RT.after(2, function()
            local lines = {}
            for i = 1, #BM.tiles do
                if BM.tiles[i].key == rec.id then BM.tiles[i].card({ title = function() end, need = function() end, line = function(t) lines[#lines + 1] = t end }) end
            end
            shot("heart_card")
            local text = table.concat(lines, " ")
            RT.after(2, function()
                if string.find(text, getText("IGUI_HNB_heart_yousince", "3 weeks ago"), 1, true) == nil then return over("CARD TEST FAIL: they are with you, and their card says: " .. text) end
                over("CARD TEST PASS: " .. text)
            end)
        end)
    end)
end

local Win = HN.TestWindow
Win.ACTIONS.heartcard = function(_, p) HT.card(p) return "Card test: the answer shows over your head in ten seconds" end
if Win.ACTIONS.heart == nil then Win.ROWS[#Win.ROWS + 1] = { "Heart test: one grows fond of you, one it is too soon for, one you turn down", "heart", sp = true }
    Win.ROWS[#Win.ROWS + 1] = { "Card test: does the people page say who is with you? (near a house)", "heartcard", sp = true } end
Win.ACTIONS.heart = function(_, p) HT.go(p) return "Heart test: the answer shows over your head in up to two minutes" end

return HT
