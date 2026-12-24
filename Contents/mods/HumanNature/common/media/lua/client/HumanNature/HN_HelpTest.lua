-- HN_HelpTest.lua (v0.2.112): the one-press tests of giving and treating (test window, People
-- page). Debug tools: a player never runs this. Whatever they put in your pockets, or do to you,
-- is taken back at the end.
--
-- Give test. Somebody hungry is made beside you, and bread, a pencil and more bread are put in
--   your pockets. Through the real windows: bread to them hungry, bread to them with a full
--   pack, the pencil; then you ask them for food.
--  * PASS: each thing really changed pockets; the first loaf counted for at least three times the
--    second; the pencil was refused and stayed yours; food you asked for came to you.
-- (God mode is off while your arm is cut, and back on after.)
-- Tend test. Somebody with a scratch who does not know you refuses. The same person, saved by you
--   twice (put into their memory) and with a deep wound: the medical panel opens and you do what
--   it offers till nothing is left. Then a cut is put on your arm, and they see to it.
--  * PASS: refused, then let you; the wound disinfected, stitched and bandaged with your things,
--    and it counted; your arm bandaged with their bandage, their own move shown.
-- Kin test. Two people are made a few tiles apart: one cut and bleeding with nothing to bind it,
--   one kind with bandages and bread. Then the first is hungry instead.
--  * PASS: the second walked over, bound the wound, later handed over bread, and both were
--    remembered.
--  * FAIL: which did not happen. NOT RUN: no open ground beside you.
--
-- Call rate: on command only; a look every quarter second for at most a minute and a half.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_SidePanel"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Talk, UI, Side, Tend, Give, Carry, Grudge, Needs, Health = HN.RT, HN.Store, HN.Talk, HN.TalkUI, HN.SidePanel, HN.Tend, HN.Give, HN.Carry, HN.Grudge, HN.Needs, HN.Health
local PT = HN.PeopleTest

local HT = {}
HN.HelpTest = HT
HT.MOST_S = 90

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end

-- Yours for the test: taken back at the end, whatever became of it.
local function lend(c, t)
    local item = instanceItem(t)
    c.player:getInventory():AddItem(item)
    c.lent[#c.lent + 1] = item
    return item
end
local function has(c, item) return c.player:getInventory():containsRecursive(item) end

local function done(c, text)
    HN.Stance.test, HN.Stance.testYou, Tend.testing = nil, nil, nil
    if UI.open ~= nil then UI.close("closed") end
    HN.tryOnce("helptest.back", function()
        for i = 1, #c.lent do
            local at = c.lent[i]:getContainer()
            if at ~= nil and has(c, c.lent[i]) then at:Remove(c.lent[i]) end
        end
        if c.arm ~= nil then
            c.player:getBodyDamage():SetBandaged(c.arm:getIndex(), false, 0, false, nil)
            c.arm:RestoreToFullHealth()
        end
        if c.god then c.player:setGodMod(true) end
        if c.hunger ~= nil then c.player:getStats():set(CharacterStat.HUNGER, c.hunger) end
    end)
    PT.finish(c, text)
end

local function begin(kind, player, dist, step, text)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, text .. ": a test is already running") end
    local rec = RT.spawnInSight(player, dist)
    if rec == nil then return RT.say(player, text .. " NOT RUN: no open ground beside you") end
    for k, v in pairs({ trust = 50, kindness = 55, caution = 45, loner = 40, nerve = 50, temper = 40, pride = 40, honesty = 50, loyalty = 50 }) do rec.pe[k] = v end
    rec.hp, rec.home, rec.gr, rec.met, rec.inv, rec.tk = nil, nil, nil, nil, nil, nil
    Carry.touch(rec)
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 200000
    HN.Goals.pending[rec.id] = nil
    HN.Defend.testHostile, HN.Stance.test, HN.Stance.testYou = false, "ease", {}
    local c = { kind0 = kind, player = player, made = { rec.id }, id = rec.id, n = 0, did = {}, lent = {}, start = HN.now(), at = HN.now() }
    RT.talkTesting = c
    RT.after(0.5, step)
    return c, rec
end

-- The person, or nil when the test is over (and said so).
local function look(kind, step, NAME)
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= kind then return nil end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    if rec == nil or body == nil then done(c, NAME .. " NOT RUN: they went away") return nil end
    if HN.now() - c.start > HT.MOST_S * 1000 then done(c, NAME .. " FAIL: still not through step " .. c.n .. " after " .. HT.MOST_S .. " s (so far: " .. table.concat(c.did, "; ") .. ")") return nil end
    return c, rec, body, RT.walkState(c.id), Grudge.key(c.player)
end
local function row(what)
    for i, r in ipairs(Side.win.rows) do if r.t == "do" and what(r) then return i end end
    return nil
end
local function rowOf(item) return row(function(r) return r.item ~= nil and r.item:getFullType() == item:getFullType() end) end

---------------------------------------------------------------------------
-- Give
---------------------------------------------------------------------------

local function giveStep()
    local c, rec, body, st, who = look("give", giveStep, "GIVE TEST")
    if c == nil then return end
    local function fail(text) return done(c, "GIVE TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    local now = HN.now()
    local n = c.n
    if n == 0 then
        c.bread, c.pencil, c.more = lend(c, "Base.Bread"), lend(c, "Base.Pencil"), lend(c, "Base.Bread")
        Needs.set(rec, "hunger", 0.6)
        local why = UI.talkTo(c.id)
        if why ~= nil then return done(c, "GIVE TEST NOT RUN: they can't talk now (" .. why .. ")") end
        Talk.bring(c.id, "help.give")
        UI.refill()
        if Side.open == nil or Side.open.kind ~= "give" then return fail("the panel did not open") end
    elseif n == 1 then
        if now - c.at < 1200 then return RT.after(0.25, giveStep) end
        shot("give")
        local i = rowOf(c.bread)
        if i == nil then return fail("bread on you is not in the list") end
        Side.click(i)
    elseif n == 2 or n == 4 or n == 6 then
        if Side.open == nil then return fail("the panel went away (" .. tostring(Give.last and Give.last.why) .. ")") end
        if Side.open.doing ~= nil then
            if now - c.at > 12000 then return fail("the handing over never ended") end
            return RT.after(0.25, giveStep)
        end
        if n == 2 then
            if Carry.count(rec, "Base.Bread") ~= 1 or (has(c, c.bread) and has(c, c.more)) then return fail("the bread did not change pockets") end
            c.first = Grudge.goodLevel(rec, who)
            if Talk.view(c.id).line == nil or string.find(Talk.view(c.id).line, "gift", 1, true) == nil then return fail("no thanks for it") end
            c.did[1] = "hungry, they took bread and said \"" .. table.concat(UI.win.lines, " ") .. "\""
            rec.gr = nil
            Needs.set(rec, "hunger", 0)
            for _ = 1, 12 do Carry.put(rec, Carry.read(instanceItem("Base.Crisps"))) end
        elseif n == 4 then
            local second = Grudge.goodLevel(rec, who)
            if Carry.count(rec, "Base.Bread") ~= 2 then return fail("with a full pack they would not take it (" .. tostring(Give.last and Give.last.why) .. ")") end
            if c.first < second * 3 then return fail("bread counted for " .. HN.round(c.first * 10) / 10 .. " hungry and " .. HN.round(second * 10) / 10 .. " with plenty") end
            c.did[2] = "it counted " .. HN.round(c.first / math.max(0.1, second)) .. " times what it did with a full pack"
        else
            if not has(c, c.pencil) then return fail("they took a pencil") end
            if string.find(Talk.view(c.id).line, "nouse", 1, true) == nil then return fail("a pencil, and they said: " .. Talk.view(c.id).line) end
            c.did[3] = "a pencil: \"" .. table.concat(UI.win.lines, " ") .. "\""
            for _ = 1, 2 do Grudge.deed(rec, who, "saved") end
            c.hunger = c.player:getStats():get(CharacterStat.HUNGER)
            c.player:getStats():set(CharacterStat.HUNGER, 0.3)
        end
    elseif n == 3 or n == 5 then
        if now - c.at < 1200 then return RT.after(0.25, giveStep) end
        local i = rowOf(n == 3 and c.more or c.pencil)
        if i == nil then return fail((n == 3 and "the second loaf" or "the pencil") .. " is not in the list") end
        Side.click(i)
    elseif n == 7 then
        if now - c.at < 1200 then return RT.after(0.25, giveStep) end
        local before = c.player:getInventory():getItems():size()
        Give.last = nil
        Talk.bring(c.id, "help.askfood")
        UI.refill()
        if c.player:getInventory():getItems():size() ~= before + 1 then return fail("asked for food, a friend with twelve bags of crisps: " .. table.concat(UI.win.lines, " ")) end
        c.lent[#c.lent + 1] = c.player:getInventory():getItems():get(before)
        c.did[4] = "asked for food: \"" .. table.concat(UI.win.lines, " ") .. "\" and " .. tostring(Give.last.d) .. " is yours"
        return done(c, "GIVE TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n, c.at = n + 1, now
    RT.after(0.25, giveStep)
end
function HT.give(player)
    if begin("give", player, 1, giveStep, "Give test") then RT.say(getSpecificPlayer(0), "Give test: stand still; you hand things over by yourself. Under half a minute") end
end

---------------------------------------------------------------------------
-- Tend
---------------------------------------------------------------------------

local function tendStep()
    local c, rec, body, st, who = look("tend", tendStep, "TEND TEST")
    if c == nil then return end
    local function fail(text) return done(c, "TEND TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    local now, n = HN.now(), c.n
    local mins = Health.now()
    if n == 0 then
        c.kit = { lend(c, "Base.AlcoholWipes"), lend(c, "Base.SutureNeedle"), lend(c, "Base.Bandage") }
        rec.hp, rec.hpAt = { [4] = { sc = { at = mins, t = 8 } } }, mins
        Carry.put(rec, Carry.read(instanceItem("Base.Bandage")))
        local why = UI.talkTo(c.id, "help.tend")
        if why ~= nil then return done(c, "TEND TEST NOT RUN: they can't talk now (" .. why .. ")") end
        if string.find(Talk.view(c.id).line, "noletyou", 1, true) == nil then return fail("a scratch, and somebody they don't know: " .. table.concat(UI.win.lines, " ")) end
        c.did[1] = "a stranger with a scratch: \"" .. table.concat(UI.win.lines, " ") .. "\""
    elseif n == 1 then
        if now - c.at < 1500 then return RT.after(0.25, tendStep) end
        for _ = 1, 2 do Grudge.deed(rec, who, "saved") end
        rec.inv = nil
        Carry.touch(rec)
        rec.hp, rec.hpAt = { [4] = { dw = { at = mins, t = 15 }, bl = { at = mins, t = 5 }, h = 80 }, [9] = { cu = { at = mins, t = 12 }, h = 90 } }, mins
        c.good = Grudge.goodLevel(rec, who)
        Talk.bring(c.id, "help.tend")
        UI.refill()
        if string.find(Talk.view(c.id).line, "letyou", 1, true) == nil then return fail("a deep wound, and somebody who saved their life: " .. table.concat(UI.win.lines, " ")) end
        c.did[2] = "the one who saved them: \"" .. table.concat(UI.win.lines, " ") .. "\""
    elseif n == 2 then
        if Side.open == nil then
            if now - c.at > 10000 then return fail("the medical panel never opened") end
            return RT.after(0.25, tendStep)
        end
    elseif n == 3 then
        if now - c.at < 800 then return RT.after(0.25, tendStep) end
        if not c.pictured then
            c.pictured = true
            shot("medical")
        end
        if Side.open == nil then return fail("the medical panel went away") end
        if Side.open.doing == nil then
            if Side.open.part ~= 4 then for i, r in ipairs(Side.win.rows) do if r.t == "part" and r.i == 4 then Side.click(i) break end end end
            local p = rec.hp ~= nil and rec.hp[4] or {}
            local i = row(function(r) return r.a.i == 4 and r.a.kind ~= "unbandage" end)
            if p.ba == nil then
                if i == nil then return fail("nothing on offer for a deep wound, with a needle, wipes and a bandage on you") end
                Side.click(i)
                c.acts = (c.acts or 0) + 1
                if c.acts > 5 then return fail("five treatments, and it is still not bound") end
            else
                if p.al == nil or p.st == nil or has(c, c.kit[3]) or has(c, c.kit[2]) then return fail("disinfected " .. tostring(p.al ~= nil) .. ", stitched " .. tostring(p.st ~= nil) .. ", your bandage used " .. tostring(not has(c, c.kit[3]))) end
                if Grudge.goodLevel(rec, who) < c.good + 6 then return fail("it hardly counted (" .. HN.round(Grudge.goodLevel(rec, who) - c.good) .. ")") end
                c.did[3] = "in " .. c.acts .. " steps it was clean, stitched and bound with your things, and they think better of you"
                shot("medical2")
                UI.close("closed")
                c.n, c.at = 4, now
            end
        end
        return RT.after(0.5, tendStep)
    elseif n == 4 then
        if now - c.at < 1500 then return RT.after(0.25, tendStep) end
        local parts = c.player:getBodyDamage():getBodyParts()
        local b = parts:get(2)
        if b:HasInjury() or b:bandaged() then return done(c, "TEND TEST PASS: " .. table.concat(c.did, "; ") .. " (your own arm is hurt already: they were not tried on you)") end
        if c.player:isGodMod() then -- (it would heal the cut at once)
            c.god = true
            c.player:setGodMod(false)
        end
        b:setCut(true)
        c.arm = b
        rec.hp, rec.tk = nil, nil
        Carry.put(rec, Carry.read(instanceItem("Base.Bandage")))
        local why = UI.talkTo(c.id)
        if why ~= nil then return fail("they can't talk a second time (" .. why .. ")") end
        local line = Talk.view(c.id).line
        if string.find(line, "help_youhurt", 1, true) == nil and string.find(line, "help_youbleed", 1, true) == nil then return fail("you are cut, and they open with: " .. table.concat(UI.win.lines, " ")) end
        c.did[4] = "your arm cut: \"" .. table.concat(UI.win.lines, " ") .. "\""
        c.hadIt = Carry.count(rec, "Base.Bandage")
    elseif n == 5 then
        if now - c.at < 1500 then return RT.after(0.25, tendStep) end
        UI.win:pick(1)
        if st.tend == nil then return fail("they said they would, and did not begin") end
    elseif n == 6 then
        if st.tend ~= nil then
            if now - c.at > 800 and not c.shown then
                c.shown = true
                c.played = body:getVariableBoolean(HN.Meal.PLAYED_VAR) == true
                shot("tended")
            end
            c.played = c.played or body:getVariableBoolean(HN.Meal.PLAYED_VAR) == true
            return RT.after(0.25, tendStep)
        end
        if not c.arm:bandaged() then return fail("they are done, and your arm is not bandaged (" .. tostring(Tend.last and Tend.last.why) .. ")") end
        if Carry.count(rec, "Base.Bandage") ~= c.hadIt - 1 then return fail("your arm is bandaged, and not with theirs") end
        if not c.played then return fail("your arm is bandaged, and their body did not show it") end
        c.did[5] = "bandaged with theirs, and they said \"" .. table.concat(UI.win.lines, " ") .. "\""
    elseif n == 7 then
        if now - c.at < 1500 then return RT.after(0.25, tendStep) end
        return done(c, "TEND TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n, c.at = n + 1, now
    RT.after(0.25, tendStep)
end
function HT.tend(player)
    if begin("tend", player, 1, tendStep, "Tend test") then RT.say(getSpecificPlayer(0), "Tend test: stand still; you treat them by yourself, then they treat you. Under a minute") end
end

---------------------------------------------------------------------------
-- One another
---------------------------------------------------------------------------

local function kinStep()
    local c, rec, body, st = look("kin", kinStep, "KIN TEST")
    if c == nil then return end
    local function fail(text) return done(c, "KIN TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    local o, ob = Store.get(c.oid), RT.bodies[c.oid]
    if o == nil or ob == nil then return done(c, "KIN TEST NOT RUN: one of the two went away") end
    local now, n, ost = HN.now(), c.n, RT.walkState(c.oid)
    HN.Stance.entry(ost, c.id).k = "ease"
    if n == 0 then
        local mins = Health.now()
        o.hp, o.hpAt = { [4] = { cu = { at = mins, t = 12 }, bl = { at = mins, t = 4 }, h = 85 } }, mins
        for _ = 1, 2 do Carry.put(rec, Carry.read(instanceItem("Base.Bandage"))) end
        for _ = 1, 8 do Carry.put(rec, Carry.read(instanceItem("Base.Bread"))) end
    elseif n == 1 then
        if st.tend ~= nil and not c.pictured then
            c.pictured = true
            shot("kin")
        end
        if o.hp == nil or o.hp[4] == nil or o.hp[4].ba == nil or st.help ~= nil then
            if now - c.at > 35000 then return fail("a kind one with bandages, somebody bleeding " .. PT.APART .. " tiles off, and nothing in 35 s (sees them: " .. tostring(HN.Meet.sees(st, c.oid, now)) .. ", on the way: " .. tostring(st.help ~= nil) .. ")") end
            return RT.after(0.25, kinStep)
        end
        if Grudge.goodLevel(o, c.id) <= 0 then return fail("bandaged, and it counted for nothing") end
        c.did[1] = "one saw the other bleeding, went over and bound it"
        o.hp = nil
        Needs.set(o, "hunger", 0.5)
        if st.ppl ~= nil and st.ppl[c.oid] ~= nil then st.ppl[c.oid].noHelp = nil end
    elseif n == 2 then
        if Carry.count(o, "Base.Bread") < 1 then
            if now - c.at > 30000 then return fail("hungry beside somebody with eight loaves, and nothing in 30 s") end
            return RT.after(0.25, kinStep)
        end
        c.did[2] = "hungry, they were handed bread"
        return done(c, "KIN TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n, c.at = n + 1, now
    RT.after(0.25, kinStep)
end
function HT.kin(player)
    local c, rec = begin("kin", player, 2, kinStep, "Kin test")
    if c == nil then return end
    for k, v in pairs({ kindness = 90, trust = 70 }) do rec.pe[k] = v end
    local body = RT.bodies[c.id]
    local sq = HN.Body.findFreeSquare(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()), 3, 4)
    local other, ob = nil, nil
    if sq ~= nil then other, ob = PT.stand(c, sq, body:getX(), body:getY()) end
    if ob == nil then return done(c, "KIN TEST NOT RUN: no room for a second one") end
    for k, v in pairs({ trust = 60, kindness = 50, pride = 30, loner = 40, caution = 40, nerve = 50 }) do other.pe[k] = v end
    other.hp, other.home, other.gr, other.met, other.inv = nil, nil, nil, nil, nil
    Carry.touch(other)
    c.oid = other.id
    body:faceLocationF(ob:getX(), ob:getY())
    Tend.testing = true
    RT.say(getSpecificPlayer(0), "Kin test: watch the two beside you; about half a minute")
end

return HT
