-- HN_RoleTest.lua (v0.3.6): the one-press test of who does what in a group (test window, Routes
-- page; HN_Role). Debug tool: a player never runs this. Needs a wide open place within 40 tiles.
--
-- Role test. One leads, four follow: a nurse with bandages, a bold one with a bat, a strong one
-- with a big bag, a steady one.
--   1. They walk up and down in file. The bold one must be first behind the leader, the steady one
--      last, the other two between them, in seven of ten looks (the first tiles after a turn do not count:
--      they are getting by each other).
--   2. A halt; the steady one is loaded with tins. They hand things to the strong one.
--   3. The leader is cut. The nurse goes to them, and not another.
--   4. The leader dies. One of the others takes over; two at least go on with them, and follow when
--      they walk.
--  * PASS: all four. FAIL: which. NOT RUN: no open strip.
--
-- Call rate: on command only; a look every quarter second for at most three minutes.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_PeopleTest"
require "HumanNature/HN_ShapeTest"

local HN = HumanNature
local RT, Store, Party, Body, Form, Role, Carry, Walk = HN.RT, HN.Store, HN.Party, HN.Body, HN.Form, HN.Role, HN.Carry, HN.Walk
local PT = HN.PeopleTest

local OT = {}
HN.RoleTest = OT
OT.MOST_S, OT.SHARE = 180, 0.7

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    Form.more, HN.Sound.on, HN.Stance.ON, HN.WalkUp.ON, HN.Chat.ON = c.more, c.soundOn, c.stanceOn, c.walkUp, c.chatOn
    Party.testing, HN.Stance.test = false, nil
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    PT.finish(c, text .. (#c.did > 0 and " (" .. table.concat(c.did, "; ") .. ")" or ""))
end
local function go(c, i, e) Walk.go(RT.bodies[c.made[i]], Store.get(c.made[i]), RT.walkState(c.made[i]), e[1], e[2], c.z, nil, nil, "role test") end
local function name(id) return id ~= nil and Store.get(id) ~= nil and Store.fullName(Store.get(id)) or "nobody" end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "role" then return end
    local now, n = HN.now(), c.n
    local function fail(text) shot("role_fail") return done(c, "ROLE TEST FAIL: " .. text) end
    local function again() RT.after(0.25, step) end
    if now - c.start > OT.MOST_S * 1000 then return fail("still at step " .. n) end
    for i = n >= 7 and 2 or 1, 5 do if RT.bodies[c.made[i]] == nil then return done(c, "ROLE TEST NOT RUN: one of them went away") end end
    local lead = c.made[1]
    if n == 0 then
        if now - c.start < 3000 then return again() end
        c.at, c.legAt, c.looks, c.right = 2, now, 0, 0
        go(c, 1, c.ends[2])
    elseif n == 1 or n == 2 then
        local b, e, o = RT.bodies[lead], c.ends[c.at], c.ends[3 - c.at]
        local x, y = b:getX(), b:getY()
        local gone, there = math.sqrt(HN.dist2(x, y, o[1], o[2])), HN.dist2(x, y, e[1] + 0.5, e[2] + 0.5) <= 2.3
        local g = Form.groups[lead]
        if gone > (n == 1 and 8 or 12) and not there and g ~= nil and g.kind == "file" then
            -- how far back along the way each is
            local l = math.sqrt(HN.dist2(e[1], e[2], o[1], o[2]))
            local hx, hy, back = (e[1] - o[1]) / l, (e[2] - o[2]) / l, {}
            for i = 2, 5 do local q = RT.bodies[c.made[i]] back[i] = (x - q:getX()) * hx + (y - q:getY()) * hy end
            c.looks = c.looks + 1
            local first, lastOne = true, true
            for i = 2, 5 do
                if i ~= 3 and back[i] < back[3] - 0.3 then first = false end
                if i ~= 5 and back[i] > back[5] + 0.3 then lastOne = false end
            end
            if first and lastOne then c.right = c.right + 1 end
            if c.logAt == nil or now - c.logAt > 1500 then
                c.logAt = now
                HN.dlog("role test, leg " .. n .. ", " .. HN.round(gone) .. " on, how far back: nurse " .. HN.round(back[2]) .. ", bold " .. HN.round(back[3]) .. ", strong " .. HN.round(back[4]) .. ", steady " .. HN.round(back[5]))
            end
            if not c.pic and gone > l * 0.5 then c.pic = true shot("role1") end
        end
        if not there then
            if now - c.legAt > 40000 then return done(c, "ROLE TEST NOT RUN: the first one could not walk the strip") end
            if Store.get(lead).goalX == nil and now - c.legAt > 3000 then go(c, 1, e) end
            return again()
        end
        if n == 1 then c.at, c.legAt = 1, now go(c, 1, c.ends[1])
        else
            local by = Role.groups[lead] ~= nil and Role.groups[lead].by or {}
            if c.looks < 6 then return fail("in file for only " .. c.looks .. " looks") end
            if c.right < c.looks * OT.SHARE then return fail("the bold one first and the steady one last in " .. c.right .. " of " .. c.looks .. " looks (point " .. name(by.point) .. ", rear " .. name(by.rear) .. ", medic " .. name(by.medic) .. ", carrier " .. name(by.carrier) .. ")") end
            c.did[#c.did + 1] = "in file, the bold one first and the steady one last in " .. c.right .. " of " .. c.looks .. " looks"
            Form.more = c.more
            local rec = Store.get(c.made[5])
            while Carry.level(rec) < 1 do Carry.put(rec, Carry.read(instanceItem("Base.TinnedSoup"))) end
            c.load, c.strong, c.legAt = Carry.load(rec), Carry.load(Store.get(c.made[4])), now
        end
    elseif n == 3 then
        if Carry.load(Store.get(c.made[5])) >= c.load - 0.01 then
            if now - c.legAt > 45000 then
                local r, s = Store.get(c.made[5]), Store.get(c.made[4])
                local rb, sb, rs, ss = RT.bodies[r.id], RT.bodies[s.id], RT.walkState(r.id), RT.walkState(s.id)
                local g, e = Form.groups[lead], Role.toSpare(r)
                local function what(st) local t = {} for _, k in ipairs({ "talk", "wary", "fetch", "treat", "pwait", "toYou", "help", "tend", "tended", "meal", "stand", "hAway", "hWaitAt", "asleep", "loadNo" }) do if st[k] ~= nil and st[k] ~= false then t[#t + 1] = k end end return #t > 0 and table.concat(t, " ") or "nothing" end
                return fail("nobody took anything off the overloaded one: " .. HN.round(math.sqrt(HN.dist2(rb:getX(), rb:getY(), sb:getX(), sb:getY()))) .. " tiles apart, heavy load " .. Carry.level(r) .. ", would hand on " .. tostring(e and e.d) .. "; the strong one carries " .. HN.round(Carry.load(s)) .. " of " .. Carry.limit(s) .. "; at " .. what(rs) .. " / " .. what(ss) .. "; carrier " .. name(Role.who(lead, "carrier")) .. ", halt " .. tostring(g and g.halt) .. ", alert " .. tostring(g and g.alert))
            end
            return again()
        end
        if Carry.load(Store.get(c.made[4])) <= c.strong then return fail("the overloaded one is lighter, and the strong one has nothing more") end
        shot("role2")
        c.did[#c.did + 1] = "too heavy: the strong one took some after " .. HN.round((now - c.legAt) / 1000) .. " s"
        c.legAt = now
    elseif n == 4 then
        if now - c.legAt < 3000 then return again() end
        HN.Health.wound(Store.get(lead), 2, "cu", nil, nil, "the test")
        c.legAt = now
    elseif n == 5 then
        for i = 2, 5 do
            local st = RT.walkState(c.made[i])
            local tends = st.help ~= nil and st.help.kind == "tend" and st.help.id == lead or st.tend ~= nil and st.tend.id == lead
            if tends and i ~= 2 then return fail("the leader is cut, and " .. name(c.made[i]) .. " goes to them, not the nurse") end
            if tends then c.came = c.came or now end
        end
        local p = Store.get(lead).hp ~= nil and Store.get(lead).hp[2] or nil
        if p == nil or p.ba == nil then
            if now - c.legAt > 40000 then return fail("the leader is cut, and nobody bound it") end
            return again()
        end
        if c.came == nil then return fail("the leader bound it alone") end
        shot("role3")
        c.did[#c.did + 1] = "the leader cut: the nurse was on her way after " .. HN.round((c.came - c.legAt) / 100) / 10 .. " s"
        c.legAt = now
    elseif n == 6 then
        if now - c.legAt < 3000 then return again() end
        RT.die(Store.get(lead), "in the role test")
        c.legAt = now
    elseif n == 7 then
        if now - c.legAt < 1500 then return again() end
        c.second = Role.last ~= nil and Role.last.who or nil
        local k = 0
        for i = 2, 5 do local r = Store.get(c.made[i]) if r.party ~= nil and r.party.w == c.second then k = k + 1 end end
        if c.second == nil or k < 2 then return fail("the leader is dead, and " .. k .. " go on with " .. name(c.second)) end
        c.went = k
        local b = RT.bodies[c.second]
        local far = HN.dist2(b:getX(), b:getY(), c.ends[1][1], c.ends[1][2]) > HN.dist2(b:getX(), b:getY(), c.ends[2][1], c.ends[2][2]) and c.ends[1] or c.ends[2]
        Walk.go(b, Store.get(c.second), RT.walkState(c.second), far[1], far[2], c.z, nil, nil, "role test")
        c.far, c.legAt = far, now
    elseif n == 8 then
        local b = RT.bodies[c.second]
        if HN.dist2(b:getX(), b:getY(), c.far[1] + 0.5, c.far[2] + 0.5) > 6 and now - c.legAt < 25000 then return again() end
        c.legAt = now
    elseif n == 9 then
        if now - c.legAt < 4000 then return again() end
        local b, near = RT.bodies[c.second], 0
        for i = 2, 5 do local q = RT.bodies[c.made[i]] if c.made[i] ~= c.second and HN.dist2(q:getX(), q:getY(), b:getX(), b:getY()) <= 81 then near = near + 1 end end
        shot("role4")
        if near < 2 then return fail(name(c.second) .. " leads now, and only " .. near .. " came along") end
        c.did[#c.did + 1] = "the leader dead: " .. name(c.second) .. " leads, " .. c.went .. " go on with them, " .. near .. " kept up"
        return done(c, "ROLE TEST PASS")
    end
    c.n = n + 1
    again()
end

function OT.role(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Role test: a test is already running") end
    local z = math.floor(player:getZ())
    local s = HN.ShapeTest.strip(math.floor(player:getX()), math.floor(player:getY()), z)
    if s == nil then return RT.say(player, "Role test NOT RUN: no wide open strip within 40 tiles") end
    local c = { kind0 = "role", player = player, made = {}, did = {}, z = z, n = 0, start = HN.now(), ends = { { s[1], s[2] }, { s[3], s[4] } },
        more = Form.more, soundOn = HN.Sound.on, stanceOn = HN.Stance.ON, walkUp = HN.WalkUp.ON, chatOn = HN.Chat.ON }
    if HN.Auto ~= nil and HN.Auto.run ~= nil then
        player:teleportTo((s[1] + s[3]) / 2 + (s[2] ~= s[4] and 6 or 0) + 0.5, (s[2] + s[4]) / 2 + (s[1] ~= s[3] and 6 or 0) + 0.5, z)
    end
    HN.Defend.testHostile, HN.Stance.test, Party.testing, HN.WalkUp.ON = false, "ease", true, false
    local nature = { {}, { nerve = 40, caution = 45 }, { nerve = 92, caution = 30, loyalty = 40 }, { nerve = 40, caution = 35, loyalty = 40 }, { nerve = 68, caution = 85, loyalty = 85 } }
    local things = { {}, { "Base.Bandage", "Base.Bandage", "Base.Bandage", "Base.Bandage" }, { "Base.BaseballBat" }, { "Base.Bag_BigHikingBag" }, {} }
    for i = 1, 5 do
        local sq = i == 1 and getCell():getGridSquare(s[1], s[2], z) or Body.findFreeSquare(s[1], s[2], z, 1, 3)
        local rec, body = nil, nil
        if sq ~= nil then rec, body = RT.newPerson(sq) end
        if body == nil then RT.dropPeople(c.made) HN.WalkUp.ON, Party.testing, HN.Stance.test = c.walkUp, false, nil return RT.say(player, "Role test NOT RUN: no room for five people") end
        c.made[i] = rec.id
        for k, v in pairs({ trust = 50, kindness = 60, caution = 45, loner = 45, nerve = 55, temper = 40, pride = 40, honesty = 50, loyalty = 55, ambition = 50 }) do rec.pe[k] = nature[i][k] or v end
        rec.hp, rec.home, rec.gr, rec.met, rec.party, rec.partyNo, rec.inv, rec.tr = nil, nil, nil, nil, nil, nil, nil, {}
        Carry.touch(rec)
        for k = 1, #things[i] do Carry.put(rec, Carry.read(instanceItem(things[i][k]))) end
        for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
        RT.standBy(rec.id)
        RT.walkState(rec.id).gThinkAt = HN.now() + 300000
        HN.Goals.pending[rec.id] = nil
    end
    HN.tryOnce("roletest.skills", function() for _ = 1, 5 do HN.Skills.levelUp(Store.get(c.made[2]), "Doctor", "the test") HN.Skills.levelUp(Store.get(c.made[4]), "Strength", "the test") end end)
    for i = 1, 5 do for k = 1, 5 do if i ~= k then for _ = 1, 2 do HN.Grudge.deed(Store.get(c.made[i]), c.made[k], "saved") end end end end
    for i = 2, 5 do
        Party.join(Store.get(c.made[i]), c.made[1], "love")
        Store.get(c.made[i]).party.at = HN.Places.now() - Form.PRACTICE_MIN
    end
    HN.Sound.on, HN.Stance.ON, HN.Chat.ON = false, false, false
    local more = Form.more
    Form.more = function(w, kind, g) return (more ~= nil and more(w, kind, g) or 0) + (w == c.made[1] and kind == "file" and 100 or 0) end
    RT.talkTesting = c
    RT.say(player, "Role test: five people, each good at something else; about two minutes")
    RT.after(0.5, step)
end

return OT
