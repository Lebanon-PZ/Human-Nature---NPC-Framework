require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_BaseTest"

local HN = HumanNature
local RT, Body, Store, House, Group, Party, Carry, Places = HN.RT, HN.Body, HN.Store, HN.House, HN.Group, HN.Party, HN.Carry, HN.Places
local UI, Talk = HN.TalkUI, HN.Talk

local VT = {}
HN.VisitTest = VT
VT.OFF = 28
VT.AWAY = 46
VT.HH = "hhtV"
VT.MINE = "hhtY"

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
if HN.Auto ~= nil and HN.Auto.LONG ~= nil then HN.Auto.LONG.visitcall, HN.Auto.LONG.visitraid, HN.Auto.LONG.visitdoor, HN.Auto.LONG.visitsecond = 1000, 1100, 200, 800 end

local function done(c, text)
    RT.talkTesting = nil
    HN.tryOnce("visittest.back", function()
        local V, P = HN.Visit, HN.Parley
        if UI.open ~= nil then UI.close("closed") end
        for _, v in pairs(V.all()) do if v.from == c.gid then V.over(v, "the test is over") end end
        V.testHome, V.testStore, V.STAY_MS = nil, nil, c.stay
        Store.houses("hh")[VT.HH] = nil
        Store.houses("hh")[VT.MINE] = nil
        Store.houses("grpSign")[c.key] = nil
        if Store.houses("grpKnow")[c.key] ~= nil and c.gid ~= nil then Store.houses("grpKnow")[c.key][c.gid] = nil end
        HN.Feud.testing, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Stance.test = nil, false, c.walkUp, c.chatOn, c.stanceOn, nil
        HN.Defend.testHostile = nil
        RT.dropPeople(c.made)
        House.touch() Group.touch()
        c.player:teleportTo(c.x0, c.y0, c.z0)
    end)
    RT.say(c.player, text)
end

local function person(c, x, y)
    local sq = Body.freeNear(x, y, 0)
    local rec, body = nil, nil
    if sq ~= nil then rec, body = RT.newPerson(sq) end
    if body == nil then return nil end
    c.made[#c.made + 1] = rec.id
    rec.gr, rec.met, rec.party, rec.hh, rec.inv = nil, nil, nil, VT.HH, nil
    rec.home = { b = "hntestV", x = c.ax, y = c.ay, z = 0, q = 50, at = Places.now() }
    for k, v in pairs({ trust = 55, kindness = 50, caution = 45, loner = 40, nerve = 70, temper = 60, pride = 50, honesty = 55 }) do rec.pe[k] = v end
    for _, n in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, n, 0) end
    HN.Meet.face(rec, c.key, Places.now())
    HN.Feud.testing = HN.Feud.testing or {}
    HN.Feud.testing[rec.id] = true
    return rec
end

local function setup(c)
    local p = c.player
    for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }) do
        local sq = getCell():getGridSquare(c.x + d[1] * VT.OFF, c.y + d[2] * VT.OFF, 0)
        local f = c.ax == nil and sq ~= nil and Body.freeNear(sq:getX(), sq:getY(), 0) or nil
        if f ~= nil and f:getRoom() == nil then c.ax, c.ay, c.dx, c.dy = f:getX(), f:getY(), d[1], d[2] end
    end
    if c.ax == nil then return "no room for the other house" end
    Store.houses("hh")[VT.HH] = { b = "hntestV", x = c.ax, y = c.ay, z = 0, at = Places.now() }
    c.A = {}
    for i = 1, 3 do
        c.A[i] = person(c, c.ax + i - 1, c.ay)
        if c.A[i] == nil then return "no room for them" end
    end
    House.touch() Group.touch()
    Group.sync()
    c.gid = c.A[1].grp
    if c.gid == nil then return "the three are no group" end
    local V = HN.Visit
    V.testHome = { x = c.x, y = c.y, z = 0 }
    V.know(c.gid, c.key, V.testHome)
    local sx, sy = V.spot({ x = c.x, y = c.y, z = 0 }, c.ax, c.ay)
    local f = Body.findFreeSquare(sx + c.dx * -1, sy + c.dy * -1, 0, 2, 5)
    if f == nil or f:getRoom() ~= nil then f = Body.freeNear(sx, sy, 0) end
    if f == nil then return "nowhere for you to stand before the house" end
    c.hx, c.hy = f:getX(), f:getY()
    p:teleportTo(c.hx + 0.5, c.hy + 0.5, 0)
    return nil
end

local function speaker(c) return c.v ~= nil and HN.Visit.members(c.v)[1] or nil end
local function where(c)
    local r = speaker(c)
    local b = r ~= nil and RT.bodies[r.id] or nil
    local st = r ~= nil and RT.walkState(r.id) or {}
    return tostring(c.v and c.v.leg) .. ", " .. tostring((st.goal or {}).name) .. (b ~= nil and (", " .. HN.round(math.sqrt(HN.dist2(b:getX(), b:getY(), c.player:getX(), c.player:getY()))) .. " tiles from you") or ", no body")
end
local function begin(kind, n, data)
    return function(c)
        local who = {}
        for i = 1, n do who[i] = c.A[i] end
        local v, why = HN.Visit.start(c.gid, kind, c.key, who, data, Group.now())
        if v == nil then return "nobody set out (" .. tostring(why) .. ")" end
        c.v, c.t0 = v, HN.now()
        return true
    end
end
local function spokenTo(c, since)
    local r = speaker(c)
    local st = r ~= nil and RT.walkState(r.id) or nil
    if st ~= nil and st.toYou ~= nil and st.toYou.saidAt ~= nil then return true end
    if HN.Visit.all()[c.v.id] == nil or c.v.leg == "out" then return "they went home without speaking to you (" .. tostring(c.v.res) .. ")" end
    if since > 170 then return "nobody has come up to you after " .. HN.round(since) .. " s: " .. where(c) end
end
local function answer(step, want, pic)
    return function(c, since)
        if since < 1 then return nil end
        local r = speaker(c)
        shot(pic)
        local why = UI.talkTo(r.id)
        if why ~= nil then return "they came to say something, and the talk does not open (" .. tostring(why) .. ")" end
        if not c.v.said then return "the talk opened with something else: " .. tostring(Talk.view(r.id).line) end
        local at = nil
        for i, pk in ipairs(Talk.view(r.id).picks) do if pk.to == step then at = i end end
        if at == nil then return "the answer '" .. step .. "' is not offered" end
        Talk.choose(r.id, at)
        if UI.refill ~= nil then UI.refill() end
        if c.v.res ~= want then return "answered '" .. step .. "', and it came to " .. tostring(c.v.res) .. " and not " .. want end
        c.did[#c.did + 1] = c.v.k .. ": they came up to you in " .. HN.round((HN.now() - c.t0) / 1000) .. " s; " .. step .. " -> " .. want
        return true
    end
end
local function goesHome(c, since)
    if since < 2 then return nil end
    if UI.open ~= nil then UI.close("closed") end
    if HN.Visit.all()[c.v.id] == nil then return true end
    if since > 15 and c.v.leg ~= "out" then return "you have answered, and they do not go: " .. where(c) end
    if since > 170 then return "they are not home after " .. HN.round(since) .. " s: " .. where(c) end
end

local CALL = {
    begin("ask", 1, { kind = "food" }), spokenTo, answer("none", "none", "visit1"), goesHome,
    function(c)
        for i = 1, 2 do Carry.put(c.A[i], Carry.read(instanceItem("Base.BaseballBat"))) end
        for _ = 1, 3 do c.player:getInventory():AddItem(instanceItem("Base.TinnedBeans")) end
        return true
    end,
    begin("demand", 2, { kind = "food", why = "need" }), spokenTo, answer("pay", "gave", "visit2"),
    function(c)
        local n = 0
        for _, e in ipairs(c.A[1].inv or {}) do if HN.Commons.kind(e) == "food" then n = n + 1 end end
        if n < 3 then return "you paid, and the one who asked has " .. n .. " things to eat" end
        return true
    end,
    goesHome,
    function(c)
        local f = nil
        for _, d in ipairs({ { c.dy, c.dx }, { -c.dy, -c.dx } }) do
            local sq = getCell():getGridSquare(c.x + d[1] * VT.AWAY, c.y + d[2] * VT.AWAY, 0)
            if f == nil and sq ~= nil then f = Body.freeNear(sq:getX(), sq:getY(), 0) end
        end
        if f == nil then return "nowhere to be out to" end
        c.player:teleportTo(f:getX() + 0.5, f:getY() + 0.5, 0)
        HN.Visit.STAY_MS = 15000
        return true
    end,
    begin("ask", 1, { kind = "food" }),
    function(c, since)
        if c.v.leg == "out" or HN.Visit.all()[c.v.id] == nil then
            if c.v.res ~= "nobody" then return "you were out, and it came to " .. tostring(c.v.res) end
            return true
        end
        if since > 230 then return "you are out, and they are still at it after " .. HN.round(since) .. " s: " .. where(c) end
    end,
    function(c)
        local l = HN.Parley.signs(c.key)
        local s = l[#l]
        if s == nil or s.k ~= "note" then return "they left, and there is no note" end
        c.player:teleportTo(s.x + 0.5, s.y + 1.5, 0)
        c.sign = s
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        HN.Parley.seek()
        local sq = getCell():getGridSquare(c.sign.x, c.sign.y, c.sign.z or 0)
        local name = nil
        if sq ~= nil then
            local objs = sq:getWorldObjects()
            for i = 0, objs:size() - 1 do
                local it = objs:get(i):getItem()
                if it ~= nil and string.find(it:getName(), "Note", 1, true) ~= nil then name = it:getName() end
            end
        end
        if name == nil then return "the note does not lie at the door" end
        shot("visit3")
        HN.Parley.seek()
        local k = HN.Parley.knowOf(c.key, c.gid)
        if k == nil or k.log[1] == nil or k.log[1].res ~= "note" then return "you stand by the note, and have not found it" end
        c.did[#c.did + 1] = "out: a note at the door (" .. name .. "), found"
        return true
    end,
    goesHome,
}

local RAID = {
    function(c)
        for i = 1, 3 do
            Carry.put(c.A[i], Carry.read(instanceItem("Base.BaseballBat")))
            HN.Grudge.add(c.A[i], c.key, 60, nil, { k = "struck", what = "the test" })
        end
        for _ = 1, 5 do c.player:getInventory():AddItem(instanceItem("Base.TinnedBeans")) end
        return true
    end,
    begin("raid", 3, { kind = "food", why = "need" }), spokenTo,
    function(c)
        if not c.v.rallied then return "they came up without gathering first" end
        local L = HN.Visit.live[c.v.id]
        if L ~= nil and L.fight ~= nil then return "they want something, and it is a fight already" end
        return true
    end,
    answer("pay", "gave", "raid0"), goesHome,
    begin("raid", 3, { kind = "food", why = "need" }), spokenTo, answer("no", "refused", "raid2"),
    function() if UI.open ~= nil then UI.close("closed") end return true end,
    function(c, since)
        local L = HN.Visit.live[c.v.id]
        if L ~= nil and L.fight ~= nil then
            local foes = 0
            for i = 1, 3 do if RT.walkState(c.A[i].id).foe ~= nil then foes = foes + 1 end end
            if foes == 0 then return "a raid, and none of them is after you" end
            shot("raid1")
            c.did[#c.did + 1] = foes .. " of 3 came at you " .. HN.round((HN.now() - c.t0) / 1000) .. " s after setting out"
            return true
        end
        if HN.Visit.all()[c.v.id] == nil or c.v.leg == "out" then return "they went home without a fight (" .. tostring(c.v.res) .. ")" end
        if since > 200 then return "no raid after " .. HN.round(since) .. " s: " .. where(c) end
    end,
    function(c, since)
        if c.v.leg ~= "door" or HN.Visit.all()[c.v.id] == nil then
            c.did[#c.did + 1] = "they knocked you over after " .. HN.round(since) .. " s"
            return true
        end
        if since < 25 then return nil end
        c.did[#c.did + 1] = "you stood for " .. HN.round(since) .. " s, then left"
        local f = nil
        for _, d in ipairs({ { c.dy, c.dx }, { -c.dy, -c.dx } }) do
            local sq = getCell():getGridSquare(c.x + d[1] * VT.AWAY, c.y + d[2] * VT.AWAY, 0)
            if f == nil and sq ~= nil then f = Body.freeNear(sq:getX(), sq:getY(), 0) end
        end
        if f == nil then return "nowhere to get away to" end
        c.player:teleportTo(f:getX() + 0.5, f:getY() + 0.5, 0)
        return true
    end,
    function(c, since)
        if c.v.leg ~= "door" or HN.Visit.all()[c.v.id] == nil then
            if c.v.res ~= "won" and c.v.res ~= "empty" then return "you left the house to them, and it came to " .. tostring(c.v.res) end
            c.did[#c.did + 1] = "you gone: the house was theirs in " .. HN.round(since) .. " s"
            return true
        end
        if since > 90 then return "you are gone, and the raid goes on: " .. where(c) end
    end,
    function(c, since)
        if HN.Visit.all()[c.v.id] == nil then return true end
        if since > 200 then return "they are not home after " .. HN.round(since) .. " s: " .. where(c) end
    end,
}

local DOOR = {
    function(c)
        for _ = 1, 24 do HN.Commons.put(c.gid, Carry.read(instanceItem("Base.TinnedBeans")), true) end
        Group.note(c.gid, Group.side(c.key), { k = "before", v = 60, what = "the test" }, Group.now())
        local b = RT.bodies[c.A[2].id]
        RT.standBy(c.A[2].id)
        local f = b ~= nil and Body.findFreeSquare(math.floor(b:getX()), math.floor(b:getY()), 0, 1, 2) or nil
        if f == nil then return "nowhere to stand before them" end
        c.player:teleportTo(f:getX() + 0.5, f:getY() + 0.5, 0)
        c.n0 = c.player:getInventory():getItems():size()
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        local id = c.A[2].id
        local why = UI.talkTo(id, "groups.call")
        if why ~= nil then return "the talk does not open (" .. tostring(why) .. ")" end
        for _, step in ipairs({ "need", "asked" }) do
            local at = nil
            for i, pk in ipairs(Talk.view(id).picks) do if at == nil and pk.to == step then at = i end end
            if at == nil then return "'" .. step .. "' is not offered: " .. tostring(Talk.view(id).line) end
            Talk.choose(id, at)
            if UI.refill ~= nil then UI.refill() end
        end
        shot("door1")
        local t = RT.walkState(id).talk
        local res = t ~= nil and t.pres or nil
        local got = c.player:getInventory():getItems():size() - c.n0
        if res ~= "gave" and res ~= "lent" then return "you asked friends with full stores for food, and it came to " .. tostring(res) end
        if got < 1 then return "they said yes, and nothing is in your hands" end
        local k = HN.Parley.knowOf(c.key, c.gid)
        if k == nil or k.log[1] == nil or k.log[1].how ~= "out" then return "you asked, and do not know it" end
        c.did[#c.did + 1] = "you asked for food: " .. res .. ", " .. got .. " thing(s) in your hands"
        return true
    end,
}

local function housemate(c)
    Store.houses("hh")[VT.MINE] = { b = "hntestY", x = c.x, y = c.y, z = 0, at = Places.now(), you = { [c.key] = true } }
    local rec = person(c, c.hx + 1, c.hy)
    if rec == nil then return nil end
    rec.hh = VT.MINE
    rec.home = { b = "hntestY", x = c.x, y = c.y, z = 0, q = 50, at = Places.now() }
    rec.pe.kindness, rec.pe.nerve, rec.pe.ambition = 95, 75, 60
    for _ = 1, 10 do HN.Grudge.deed(rec, c.key, "saved") end
    for _ = 1, 6 do HN.Grudge.deed(rec, c.A[1].id, "saved") end
    for _ = 1, 5 do
        local e = Carry.read(instanceItem("Base.WaterBottle"))
        if e ~= nil then Carry.put(rec, e) end
    end
    House.touch() Group.touch()
    Group.sync()
    return rec
end
local function beside(c)
    local id = c.to.id
    RT.standBy(id)
    local b = RT.bodies[id]
    local f = b ~= nil and Body.findFreeSquare(math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ()), 1, 2) or nil
    if f == nil then return "nowhere to stand beside the one you want to speak to" end
    c.player:teleportTo(f:getX() + 0.5, f:getY() + 0.5, f:getZ())
    return true
end
local function again(c, why)
    if why ~= "far" or c.to == nil or (c.far or 0) >= 3 then return false end
    c.far = (c.far or 0) + 1
    return beside(c) == true
end
local SECOND = {
    function(c)
        c.mine = housemate(c)
        if c.mine == nil then return "no room for somebody of yours" end
        HN.Visit.testStore = { x = c.x, y = c.y, z = 0 }
        c.mygid = Group.of(c.key)
        if c.mygid == nil or c.mine.grp ~= c.mygid then return "the one who lives with you is not of your group" end
        if HN.Lead.of(c.mygid, Group.now()) ~= c.key then return "your own house, and you do not lead it" end
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        local id = c.mine.id
        local why = UI.talkTo(id, "groups.second")
        if why ~= nil then return "you cannot speak to them about who stands in for you (" .. tostring(why) .. ")" end
        local at = nil
        for i, pk in ipairs(Talk.view(id).picks) do if at == nil and pk.to == "you" then at = i end end
        if at == nil then return "'you're in charge' is not offered: " .. tostring(Talk.view(id).line) end
        Talk.choose(id, at)
        if UI.refill ~= nil then UI.refill() end
        shot("second1")
        local t = RT.walkState(id).talk
        local who, how = HN.Lead.second(c.mygid, Group.now())
        if t == nil or t.pres ~= "second" or who ~= id or how ~= "chosen" then return "you asked somebody who trusts you, and it came to " .. tostring(t ~= nil and t.pres) .. " (" .. tostring(how) .. ")" end
        if HN.Others ~= nil and HN.Others.stand ~= nil then
            local line = HN.Others.stand(c.player, Group.now())
            if type(line) ~= "string" or line == "" then return "you have a second, and the base screen has nothing to say of it" end
        end
        c.did[#c.did + 1] = "asked to be your second: yes"
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        if UI.open ~= nil then UI.close("closed") end
        local e = Carry.read(instanceItem("Base.WalkieTalkie4"))
        if e == nil or e.rd == nil then return "a walkie is not read as one" end
        e.rd.on = true
        Carry.put(c.mine, e)
        if HN.Radio.set(c.mine) == nil then return "your second has a walkie, and no set that works" end
        local f = nil
        for _, d in ipairs({ { c.dy, c.dx }, { -c.dy, -c.dx } }) do
            local sq = getCell():getGridSquare(c.x + d[1] * VT.AWAY, c.y + d[2] * VT.AWAY, 0)
            if f == nil and sq ~= nil then f = Body.freeNear(sq:getX(), sq:getY(), 0) end
        end
        if f == nil then return "nowhere to go out to" end
        c.player:teleportTo(f:getX() + 0.5, f:getY() + 0.5, 0)
        HN.Lead.last = nil
        return true
    end,
    begin("ask", 1, { kind = "food" }),
    function(c, since)
        if HN.Visit.all()[c.v.id] == nil or c.v.leg == "out" then
            local L = HN.Lead.last
            if c.v.res ~= "given" then return "your second is kind and likes them, and it came to " .. tostring(c.v.res) end
            if L == nil or L.k ~= "report" or L.who ~= c.mine.id then return "they gave, and nothing was reported (" .. tostring(L ~= nil and L.k) .. ")" end
            if not L.sent then return "your second has a set, and said nothing into it" end
            local told = nil
            for _, s in ipairs(HN.Parley.signs(c.key)) do if s.k == "told" and s.by == c.mine.id then told = s end end
            if L.heard then
                if told ~= nil then return "you heard it over the air, and it still waits to be told" end
                c.did[#c.did + 1] = "out: your second gave food at the door after " .. HN.round((HN.now() - c.t0) / 1000) .. " s, and you heard it on your set"
                c.heard = true
            else
                if told == nil or told.res ~= "given" then return "you did not hear it, and your second has nothing to tell you" end
                c.did[#c.did + 1] = "out: your second gave food at the door after " .. HN.round((HN.now() - c.t0) / 1000) .. " s, and said so into the walkie (no set of yours on that channel: not heard)"
            end
            return true
        end
        if since > 200 then return "nobody has answered the door after " .. HN.round(since) .. " s: " .. where(c) .. ", host " .. tostring((HN.Visit.live[c.v.id] or {}).host) end
    end,
    function(c)
        RT.standBy(c.mine.id)
        local b = RT.bodies[c.mine.id]
        local f = b ~= nil and Body.findFreeSquare(math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ()), 1, 2) or nil
        if f ~= nil then c.player:teleportTo(f:getX() + 0.5, f:getY() + 0.5, f:getZ()) else c.player:teleportTo(c.hx + 0.5, c.hy + 0.5, 0) end
        return true
    end,
    function(c, since)
        if since < 3 then return nil end
        if c.heard then return true end
        local id = c.mine.id
        local why = UI.talkTo(id, "groups.news")
        if why ~= nil then return "back home, your second does not tell you (" .. tostring(why) .. ")" end
        shot("second2")
        local line = tostring(Talk.view(id).line)
        local at = nil
        for i, pk in ipairs(Talk.view(id).picks) do if at == nil and pk.to == "ok" then at = i end end
        if at == nil then return "told, and no way to say all right: " .. line end
        Talk.choose(id, at)
        if UI.refill ~= nil then UI.refill() end
        for _, s in ipairs(HN.Parley.signs(c.key)) do if s.k == "told" then return "you were told, and it is still waiting to be told" end end
        local k = HN.Parley.knowOf(c.key, c.gid)
        if k == nil or k.log[1] == nil or k.log[1].res ~= "given" or k.log[1].how ~= "told" then return "you were told, and do not know what came of it" end
        c.did[#c.did + 1] = "back home they told you"
        return true
    end,
    function(c)
        if UI.open ~= nil then UI.close("closed") end
        local o = person(c, c.hx - 1, c.hy)
        if o == nil then return "no room for another of yours" end
        o.hh = VT.MINE
        o.home = { b = "hntestY", x = c.x, y = c.y, z = 0, q = 50, at = Places.now() }
        for _ = 1, 10 do HN.Grudge.deed(o, c.key, "saved") end
        House.touch() Group.touch()
        Group.sync()
        local q = person(c, c.hx, c.hy + 1)
        if q == nil then return "no room for a third of yours" end
        q.hh = VT.MINE
        q.home = { b = "hntestY", x = c.x, y = c.y, z = 0, q = 50, at = Places.now() }
        q.pe.nerve, q.pe.ambition = 40, 30
        House.touch() Group.touch()
        Group.sync()
        c.other, c.third, c.mygid = o, q, Group.of(c.key)
        if c.mygid == nil or o.grp ~= c.mygid or c.mine.grp ~= c.mygid or q.grp ~= c.mygid then return "the three who live with you are not one group with you" end
        c.to = c.mine
        return true
    end,
    beside,
    function(c, since)
        if since < 3 then return nil end
        local id = c.mine.id
        local why = UI.talkTo(id, "groups.second")
        if again(c, why) then return nil end
        if why ~= nil then return "you cannot speak to your second about it (" .. tostring(why) .. ")" end
        local at = nil
        for i, pk in ipairs(Talk.view(id).picks) do if at == nil and pk.to == "all" then at = i end end
        if at == nil then return "'settle it among yourselves' is not offered: " .. tostring(Talk.view(id).line) end
        Talk.choose(id, at)
        if UI.refill ~= nil then UI.refill() end
        local who, how = HN.Lead.second(c.mygid, Group.now())
        if who == nil or how ~= "voted" then return "you told them to settle it, and it came to " .. tostring(who) .. " (" .. tostring(how) .. ")" end
        if who == c.third.id then return "they settled on the quiet one, whom nobody has cause to pick" end
        c.picked = who
        c.to = who == c.mine.id and c.other or c.mine
        for _ = 1, 8 do HN.Grudge.deed(c.third, who, "saved") end
        c.did[#c.did + 1] = "told them to settle it: they settled on one"
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        if UI.open ~= nil then UI.close("closed") end
        return true
    end,
    beside,
    function(c, since)
        if since < 3 then return nil end
        local id = c.to.id
        local why = UI.talkTo(id, "groups.second")
        if again(c, why) then return nil end
        if why ~= nil then return "you cannot speak to the other one about it (" .. tostring(why) .. ")" end
        local at, key = nil, nil
        for i, pk in ipairs(Talk.view(id).picks) do if at == nil and pk.to == "you" then at, key = i, pk.key end end
        if at == nil then return "naming the other one is not offered: " .. tostring(Talk.view(id).line) end
        if key ~= "IGUI_HNT_you_groups_second_start_2" then return "naming the other one does not say whom they settled on (" .. tostring(key) .. ")" end
        Talk.choose(id, at)
        if UI.refill ~= nil then UI.refill() end
        RT.after(1, function() shot("second3") end)
        local t = RT.walkState(id).talk
        local who, how = HN.Lead.second(c.mygid, Group.now())
        if t == nil or t.pres ~= "second" or who ~= id or how ~= "chosen" then return "you named the other one, and it came to " .. tostring(t ~= nil and t.pres) .. " (" .. tostring(how) .. ")" end
        local o, W = HN.Lead.mine(c.key).over, HN.Ways.last
        if o == nil or o.old ~= c.picked or o.new ~= id or W == nil or W.k ~= "over" then return "you put their pick aside, and nothing remembers it" end
        local old = Store.get(c.picked)
        c.did[#c.did + 1] = "named the other over their pick: accepted; " .. tostring(W.minded) .. " of yours mind (the one passed over holds " .. HN.round(HN.Grudge.level(old, c.key) * 10) / 10 .. " against you)"
        local q = c.third.id
        if o.sore == nil or o.sore[q] == nil or o.sore[q] < HN.Grudge.MIN then return "one of yours owes the one they picked a great deal, and does not mind that you put them aside" end
        if o.tell == nil or o.tell[q] ~= true then return "one of yours minds a great deal (" .. HN.round(o.sore[q] * 10) / 10 .. "), and has nothing to say to you" end
        if not HN.Grudge.holds(c.third, c.key, Group.now()) then return "one of yours minds, and holds nothing against you" end
        c.held = HN.Grudge.level(c.third, c.key, Group.now())
        c.to = c.third
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        if UI.open ~= nil then UI.close("closed") end
        return true
    end,
    beside,
    function(c, since)
        if since < 3 then return nil end
        local id = c.third.id
        local why = UI.talkTo(id, "groups.overruled")
        if again(c, why) then return nil end
        if why ~= nil then return "you cannot speak to the one who minds (" .. tostring(why) .. ")" end
        local at = nil
        for i, pk in ipairs(Talk.view(id).picks) do if at == nil and pk.to == "back" then at = i end end
        if at == nil then return "the one who minds does not bring it up: " .. tostring(Talk.view(id).line) end
        Talk.choose(id, at)
        if UI.refill ~= nil then UI.refill() end
        RT.after(1, function() shot("second4") end)
        local t = RT.walkState(id).talk
        local who, how = HN.Lead.second(c.mygid, Group.now())
        if t == nil or t.pres ~= "glad" then return "you gave the choice back to one who minded, and it came to " .. tostring(t ~= nil and t.pres) end
        if HN.Lead.mine(c.key).over ~= nil then return "you gave the choice back, and the overruling still stands" end
        if how ~= "voted" or who ~= c.picked then return "you gave the choice back, and their pick does not stand in for you (" .. tostring(how) .. ")" end
        local now = HN.Grudge.level(c.third, c.key, Group.now())
        if not (now < c.held) then return "you gave the choice back, and the one who minded holds no less against you (" .. HN.round(now * 10) / 10 .. ")" end
        c.did[#c.did + 1] = "the one who minded said so (held " .. HN.round(c.held * 10) / 10 .. "); you gave the choice back: glad, holds " .. HN.round(now * 10) / 10 .. ", their pick stands in again"
        return true
    end,
    function(c, since)
        if since < 2 then return nil end
        if UI.open ~= nil then UI.close("closed") end
        for hid, o in pairs(Store.houses("hh")) do
            if hid ~= VT.MINE and o.you ~= nil and o.you[c.key] then
                c.did[#c.did + 1] = "(your death left out: a real house is yours here)"
                return true
            end
        end
        for _, b in pairs(Store.houses("base")) do
            if b.who == c.key then
                c.did[#c.did + 1] = "(your death left out: a real base is yours here)"
                return true
            end
        end
        local was = Store.houses("grpYou")[c.key]
        local heir = HN.Lead.youDied(c.key)
        Store.houses("grpYou")[c.key] = was
        local hr = Store.get(c.picked)
        local gid = hr ~= nil and hr.grp or nil
        local lead = gid ~= nil and HN.Lead.of(gid, Group.now()) or nil
        if heir ~= c.picked then return "you are dead, and your people went to " .. tostring(heir) .. " and not to the one who stood in for you" end
        if lead ~= c.picked then return "you are dead, and the one who stood in for you does not lead your people (" .. tostring(lead) .. ")" end
        for _, r in ipairs({ c.mine, c.other, c.third }) do
            if r.grp ~= gid then return "you are dead, and your people did not stay together" end
        end
        if Group.of(c.key) == gid then return "you are dead, and still one of them" end
        c.did[#c.did + 1] = "you die: the one who stood in leads your people now, all three still together"
        return true
    end,
}

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "visit" then return end
    local function fail(text) shot(c.id .. "_fail") return done(c, c.title .. " FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    for k in pairs(HN.disabled) do
        for _, n in ipairs({ "visit", "parley", "door", "envoy", "war.", "talk.", "lead", "air." }) do if string.find(k, n, 1, true) ~= nil then return fail("something failed: " .. k) end end
    end
    local f = c.steps[c.n]
    if f == nil then return done(c, c.title .. " PASS (" .. table.concat(c.did, "; ") .. ")") end
    local ok, r = pcall(f, c, (HN.now() - c.at) / 1000)
    if not ok then return fail("the test itself broke: " .. tostring(r)) end
    if type(r) == "string" then return fail(r) end
    if r == true then c.n, c.at = c.n + 1, HN.now() end
    RT.after(0.5, step)
end

local function go(player, id, title, steps)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, title .. ": a test is already running") end
    local best = HN.BaseTest.house(player)
    if best == nil then return RT.say(player, title .. " NOT RUN: no house near you that could be yours") end
    local c = { kind0 = "visit", id = id, title = title, steps = steps, player = player, key = HN.Grudge.key(player), n = 1, at = HN.now(), did = {}, made = {},
        x = best.x, y = best.y, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON, stanceOn = HN.Stance.ON, stay = HN.Visit.STAY_MS, x0 = player:getX(), y0 = player:getY(), z0 = player:getZ() }
    RT.talkTesting = c
    HN.Defend.testHostile, Party.testing, HN.WalkUp.ON, HN.Chat.ON, HN.Stance.ON, HN.Stance.test = false, true, false, false, false, "ease"
    local why = nil
    local ok, err = pcall(function() why = setup(c) end)
    if not ok then return done(c, title .. " FAIL: could not be set up: " .. tostring(err)) end
    if why ~= nil then return done(c, title .. " NOT RUN: " .. why) end
    RT.say(player, title .. ": hands off, a few minutes")
    RT.after(1.5, step)
end

function VT.call(player) go(player, "visitcall", "CALLER TEST", CALL) end
function VT.raid(player) go(player, "visitraid", "RAID TEST", RAID) end
function VT.door(player) go(player, "visitdoor", "THEIR-DOOR TEST", DOOR) end
function VT.second(player) go(player, "visitsecond", "SECOND TEST", SECOND) end

return VT
