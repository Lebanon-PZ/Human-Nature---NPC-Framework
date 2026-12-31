require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Council"
require "HumanNature/HN_Comfort"

local HN = HumanNature
local RT, Store, Carry, Body, Places, Grudge, Group, Council, Deeds, Comfort, Bury = HN.RT, HN.Store, HN.Carry, HN.Body, HN.Places, HN.Grudge, HN.Group, HN.Council, HN.Deeds, HN.Comfort, HN.Bury

local CT = {}
HN.CommunityTest = CT
CT.MOST_S = 240
CT.HH = "hhcommunitytest"
if HN.Auto ~= nil then for _, k in ipairs({ "comMeet", "comYours", "comBack", "comSeek", "comGrave", "comGift" }) do HN.Auto.LONG[k] = 440 end end
local busy = RT.testBusy
RT.testBusy = function() return CT.running ~= nil or busy() end

local function finish(c, text)
    HN.Feud.testing, HN.Tend.testing, HN.WalkUp.testing, HN.Stance.test, HN.Stance.testYou = nil, nil, false, nil, nil
    HN.Weather.ON, HN.Stock.ON, HN.Chat.ON, HN.WalkUp.ON, Bury.CALM, HN.Forage.ON = c.weather, c.stock, c.chat, c.walkUp, c.calm, c.forage
    HN.Defend.testHostile = nil
    Council.reset()
    Store.houses("council").pend = nil
    for _, vic in ipairs(c.vics) do Deeds.all()[vic] = nil end
    RT.dropPeople(c.made)
    Store.houses("hh")[CT.HH] = nil
    HN.House.touch() Group.touch()
    HN.tryOnce("comtest.sync", Group.sync, Group.now())
    CT.running = nil
    RT.say(c.player, c.title .. " " .. text)
end
local function scene(c, look, most)
    c.start = HN.now()
    local function again()
        for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(r, k, 0) end end end
        local text = look(c)
        if text ~= nil then return finish(c, text) end
        if HN.now() - c.start > (most or CT.MOST_S) * 1000 then return finish(c, "FAIL: " .. tostring(c.at)) end
        RT.after(1, again)
    end
    RT.after(1, again)
end
local function beside(x, y, z, b, other)
    for _ = 1, 80 do
        local sq = Body.findFreeSquare(x, y, z, 1, 3)
        if sq ~= nil and select(2, Places.buildingOf(sq)) == b and HN.Tend.open(getCell():getGridSquare(x, y, z), sq) and (other == nil or HN.Tend.open(other, sq)) then return sq end
    end
    return nil
end
local function begin(player, title, n, live, yours)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return nil end
    local function no(why) RT.say(player, title .. " NOT RUN: " .. why) return nil end
    if CT.running ~= nil or RT.testBusy() then return no("a test is already running") end
    local h = HN.hourOfDay()
    if h < 8 or h > 17 then return no("it wants daylight") end
    local x, y, z = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local _, b = Places.buildingOf(player:getCurrentSquare())
    if b == nil then return no("stand in a house") end
    local c = { player = player, title = title, made = {}, vics = {}, r = {}, x = x, y = y, z = z, b = b, weather = HN.Weather.ON, stock = HN.Stock.ON, chat = HN.Chat.ON, walkUp = HN.WalkUp.ON, forage = HN.Forage.ON, calm = Bury.CALM, at = "nothing happened" }
    if yours then
        if player:isInvisible() then return no("turn Invisible off: they have to see you to come over") end
        local gid = Group.of(Grudge.key(player))
        if gid ~= nil then return no("somebody goes with you or lives with you already") end
    end
    for i = 1, n do
        local sq = beside(x, y, z, b, i == 2 and c.r[1] ~= nil and RT.bodies[c.made[1]]:getCurrentSquare() or nil)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then RT.dropPeople(c.made) return no("no room for people") end
        c.made[i], c.r[i] = rec.id, rec
        for k, v in pairs({ trust = 60, kindness = 60, caution = 30, loner = 45, nerve = 70, temper = 50, pride = 40, honesty = 80, loyalty = 65, ambition = 50 }) do rec.pe[k] = v end
        rec.hp, rec.gr, rec.met, rec.party, rec.inv, rec.tr, rec.gNo, rec.gone, rec.news, rec.grief = nil, nil, nil, nil, nil, {}, nil, nil, nil, nil
        Carry.touch(rec)
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        if i <= live then
            rec.home = { b = b, x = x, y = y, z = z, q = 30, at = Places.now() }
            rec.hh, rec.hhAt = CT.HH, Places.now()
        else rec.home, rec.hh = nil, nil end
        RT.standBy(rec.id)
    end
    Store.houses("hh")[CT.HH] = { b = b, x = x, y = y, z = z, at = Places.now(), you = yours and { [Grudge.key(player)] = true } or nil }
    for i = 1, live do for j = 1, live do if i ~= j then for _ = 1, 2 do Grudge.deed(c.r[i], c.made[j], "saved") end end end end
    HN.House.touch() Group.touch()
    Group.sync(Group.now())
    c.gid = Group.of(c.r[1])
    CT.running = title
    HN.Weather.ON, HN.Stock.ON, HN.Chat.ON, HN.WalkUp.ON, HN.Forage.ON = false, false, false, false, false
    HN.Feud.testing, HN.Defend.testHostile = {}, false
    if c.gid == nil then finish(c, "FAIL: those who live together are no group") return nil end
    return c
end
local function killing(c, own)
    local a, v = c.r[1], c.r[#c.r]
    local body = RT.bodies[v.id]
    if body == nil or RT.bodies[a.id] == nil then return false end
    for i = 2, #c.r - 1 do
        local st, ab = RT.walkState(c.made[i]), RT.bodies[a.id]
        st.ppl = st.ppl or {}
        st.ppl[a.id] = { x = ab:getX(), y = ab:getY(), z = c.z, at = HN.now(), dir = 0 }
    end
    c.vics[1] = v.id
    HN.Feud.struckBy(v.id, v, body, a.id, "cu", 60, "head", true, true, "a blow")
    if own then Deeds.get(v.id).grp = c.gid end
    RT.die(v, "in a test")
    Deeds.get(v.id).at = Places.now() - Council.CALM - 1
    return true
end

local function meeting(player, title, yours)
    local c = begin(player, title, 4, 3, yours)
    if c == nil then return end
    RT.say(c.player, title .. ": hands off the keys, up to four minutes")
    RT.after(4, function()
        if not killing(c, true) then return finish(c, "NOT RUN: they left the ground the game has loaded") end
        local a = c.r[1]
        for i = 2, 3 do if Deeds.knows(c.r[i], c.vics[1]) == nil then return finish(c, "FAIL: " .. Store.fullName(c.r[i]) .. " saw it, and it is no news to them") end end
        local said = 0
        local say = HN.Missed.say
        HN.Missed.say = function(r, t, things) local ok = say(r, t, things) if ok and string.sub(t, 1, 8) == "council." then said = said + 1 end return ok end

        RT.after(8, function()
            Council.hour(Group.now())
            if Council.now == nil and Council.last == nil then HN.Missed.say = say return finish(c, "FAIL: nobody calls a meeting") end
            local met, asked, answered = Council.now, false, false
            c.at = "they never came together"
            scene(c, function()
                if Council.now ~= nil and Council.now.stage ~= "gather" and not c.shot then
                    c.shot, c.at = true, "they came together, and it was never settled"
                    if HN.Auto ~= nil and HN.Auto.run ~= nil then RT.after(6, function() getCore():TakeFullScreenshot("HN_meeting.png") end) end
                end
                if Council.now ~= nil and Council.now.stage == "talk" then
                    for id in pairs(Council.now.ids) do
                        local ob = RT.bodies[id]
                        if ob ~= nil and select(2, Places.buildingOf(ob:getCurrentSquare())) ~= c.b then c.outside = Store.fullName(Store.get(id)) end
                    end
                end
                local p = Store.houses("council").pend
                if yours and p ~= nil and not asked then
                    asked, c.at = true, "nobody came over to ask you"
                    if a.hh == nil then HN.Missed.say = say return "FAIL: sent away without asking you" end
                    HN.Stance.test, HN.WalkUp.ON, HN.WalkUp.testing, HN.WalkUp.at, HN.WalkUp.last = "ease", true, true, nil, nil
                end
                if asked and not answered and HN.WalkUp.last ~= nil and HN.WalkUp.last.thread == "council.judge" then
                    answered = true
                    Council.answer(Grudge.key(c.player), "warn")
                end
                local d = Deeds.get(c.vics[1])
                local what = d ~= nil and d.done ~= nil and d.done[c.gid] or nil
                if what == nil then return nil end
                HN.Missed.say = say
                if c.outside ~= nil then return "FAIL: " .. c.outside .. " stood outside the house" end
                if said < 5 then return "FAIL: only " .. said .. " lines were said" end
                if yours then
                    if not answered then return "FAIL: settled without your answer" end
                    if what ~= "warn" or a.warned == nil or a.hh ~= CT.HH then return "FAIL: you said one warning, and it was " .. what end
                    return "PASS: " .. said .. " lines, they came and asked you, and it is one warning (" .. math.floor((HN.now() - c.start) / 1000) .. " s)"
                end
                if what == "exile" and (a.hh ~= nil or a.exile == nil) then return "FAIL: sent away, and still at home" end
                if what ~= "exile" and a.hh ~= CT.HH then return "FAIL: may stay, and is gone" end
                return "PASS: " .. said .. " lines, settled: " .. what .. " (" .. HN.round(Council.last.avg) .. " points, " .. math.floor((HN.now() - c.start) / 1000) .. " s)"
            end)
        end)
    end)
end
function CT.meet(player) Council.last = nil meeting(player, "MEETING TEST", false) end
function CT.yours(player) Council.last = nil meeting(player, "YOUR-HOUSE TEST", true) end

function CT.seek(player) CT.back(player, true) end
function CT.back(player, outside)
    local c = begin(player, outside and "SEARCH TEST" or "PAYBACK TEST", 4, 3)
    if c == nil then return end
    if outside then
        local sq = nil
        for _ = 1, 40 do local s = Body.findFreeSquare(c.x, c.y, 0, 9, 14) if sq == nil and s ~= nil and s:isOutside() then sq = s end end
        if sq == nil then return finish(c, "NOT RUN: no open ground round this house") end
        local body = RT.bodies[c.made[4]]
        body:setX(sq:getX() + 0.5) body:setY(sq:getY() + 0.5) body:setZ(0)
        body:setLastX(sq:getX() + 0.5) body:setLastY(sq:getY() + 0.5)
    end
    local a, b, o = c.r[4], c.r[1], c.r[2]
    a.pe.temper, a.pe.pride, a.pe.nerve, a.pe.kindness = 85, 80, 95, 15
    Carry.put(a, Carry.read(instanceItem("Base.BaseballBat")))
    a.exile = { at = Places.now() - 4 * 1440, x = c.x, y = c.y, z = c.z, hh = CT.HH, ids = { b.id } }
    Grudge.add(a, b.id, 30, nil, { k = "struck", what = "having them sent away" })
    HN.Travel.thereBy.payback(a, { x = c.x, y = c.y, at = 0 }, Places.now())
    c.at = "they stand there and do nothing"
    local turned = Council.count.turned or 0
    RT.say(c.player, "Payback test: hands off the keys, up to two minutes")
    RT.after(4, function()
        HN.Feud.testing = { [a.id] = true, [b.id] = true }
        scene(c, function()
            local st = RT.walk[a.id]
            if st == nil then return "NOT RUN: they left the ground the game has loaded" end
            if (Council.count.turned or 0) > turned then return "PASS: three against one: they say what they came to say, and go (" .. tostring(a.tv ~= nil and a.tv.why or "no trip") .. ", " .. math.floor((HN.now() - c.start) / 1000) .. " s)" end
            if st.feud ~= nil and st.feud.w == o.id then return "FAIL: they went for somebody who had nothing to do with it" end
            if st.feud ~= nil and st.feud.w == b.id then return "PASS: they face the one who wanted it (" .. tostring(st.feud.mode) .. ", " .. math.floor((HN.now() - c.start) / 1000) .. " s)" end
            return nil
        end, 120)
    end)
end

function CT.grave(player)
    local c = begin(player, "GRAVE-SIDE TEST", 4, 4)
    if c == nil then return end
    local a, d = c.r[1], c.r[4]
    local sq = nil
    for _ = 1, 40 do
        local s = Body.findFreeSquare(c.x, c.y, 0, 9, 16)
        if sq == nil and s ~= nil and s:isOutside() then sq = s end
    end
    if sq == nil then return finish(c, "NOT RUN: no open ground round this house") end
    Bury.CALM = 8
    Carry.put(a, Carry.read(instanceItem("Base.Shovel")))
    local body, did, dn = RT.bodies[d.id], d.id, Store.fullName(d)
    body:setX(sq:getX() + 0.5) body:setY(sq:getY() + 0.5) body:setZ(0)
    body:setLastX(sq:getX() + 0.5) body:setLastY(sq:getY() + 0.5)
    c.at = "nobody came for the body"
    RT.say(c.player, "Grave-side test: hands off the keys, up to seven minutes")
    RT.after(3, function()
        if RT.bodies[did] == nil then return end
        a.gone = { { id = did, name = dn, at = Places.now(), close = true } }
        RT.die(Store.get(did), "in a test")
        for i = 2, 3 do c.r[i].gone = nil end
        HN.Goals.news(a.id)
    end)
    local stood, shot = {}, false
    scene(c, function()
        for i = 2, 3 do
            local st = RT.walk[c.made[i]]
            if st ~= nil and st.goal ~= nil and st.goal.name == "mourn" and st.goal.stood then stood[i] = true end
        end
        local n = (stood[2] and 1 or 0) + (stood[3] and 1 or 0)
        for _, g in ipairs(Bury.graves()) do
            if g.name == dn then
                if not shot then
                    shot = true
                    if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_funeral.png") end
                end
                if n < 2 then return "FAIL: a grave, and only " .. n .. " of 2 others came to it" end
                local w = Bury.now[did]
                if w == nil and (c.spoke or 0) < 2 then return "FAIL: both came, and only " .. tostring(c.spoke or 0) .. " said something" end
                if w == nil then return "PASS: buried with both others beside the grave, " .. tostring(c.spoke or 0) .. " of them spoke (" .. math.floor((HN.now() - c.start) / 1000) .. " s)" end
                c.spoke = w.n
            end
        end
        return nil
    end, 420)
end

function CT.gift(player)
    local c = begin(player, "COMFORT TEST", 2, 2)
    if c == nil then return end
    local a, b = c.r[1], c.r[2]
    for _, t in ipairs({ "Base.Apple", "Base.Apple", "Base.Banana", "Base.Bread", "Base.Bread", "Base.TinnedBeans", "Base.TinnedBeans" }) do Carry.put(a, Carry.read(instanceItem(t))) end
    HN.Mood.grief(b, "Somebody Close")
    local v, n = HN.Mood.grieving(b), Comfort.count.gifts
    HN.Stance.test, HN.Tend.testing = "ease", true
    c.at = "nobody brought anything"
    RT.bodies[a.id]:faceLocationF(RT.bodies[b.id]:getX(), RT.bodies[b.id]:getY())
    RT.say(c.player, "Comfort test: hands off the keys, up to two minutes")
    scene(c, function()
        if RT.bodies[a.id] == nil or RT.bodies[b.id] == nil then return "NOT RUN: they left the ground the game has loaded" end
        if RT.walk[a.id].ppl == nil or RT.walk[a.id].ppl[b.id] == nil then c.at = "they never saw each other"
        elseif RT.walk[a.id].help == nil and c.at == "they never saw each other" then
            local e, why = HN.Give.would(a, RT.walk[a.id], b.id, "food", Comfort.NEED)
            c.at = "nobody brought anything (" .. tostring(e ~= nil and e.d or why) .. ")"
        end
        if RT.walk[a.id].help ~= nil then c.at = "they set out with something, and it never changed hands" end
        if Comfort.count.gifts == n then return nil end
        if #(b.inv or {}) == 0 then return "FAIL: nothing changed hands" end
        if HN.Mood.grieving(b) >= v then return "FAIL: it did not help" end
        return "PASS: " .. tostring(b.inv[1].d) .. " handed over, grief from " .. HN.round(v) .. " to " .. HN.round(HN.Mood.grieving(b)) .. " (" .. math.floor((HN.now() - c.start) / 1000) .. " s)"
    end, 120)
end

return CT
