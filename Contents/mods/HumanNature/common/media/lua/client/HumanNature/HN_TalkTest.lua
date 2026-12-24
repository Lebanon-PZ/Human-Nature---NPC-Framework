-- HN_TalkTest.lua (v0.2.105): the Talk test and the Prompt test (test window, People page).
--
-- Talk test. The nearest survivor comes to you, is sent walking, the talk window is opened on them, two
-- things are asked, goodbye is said; then it is opened again and forgotten, as if the window
-- had been lost.
--  * PASS: they stopped and faced you; the window showed, with their portrait; each answer
--    changed what is said; after the goodbye the window was gone, the words were over their
--    own head and went away again; they walked on to where they were going; and the forgotten
--    window let them go by itself.
--  * FAIL: the first of those that did not happen, and what happened instead.
--  * NOT RUN: nobody within 10 tiles, or they can't stop just now.
--
-- Prompt test. Three survivors are made round you: ahead, a little to the side and nearer,
-- and behind you. You are turned to each in turn.
--  * PASS: each time the buttons were for the one you were turned to.
--
-- Call rate: on command only; one look every quarter second for at most TT.TALK_S s.
-- Debug tools: a player never runs this.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"

local HN = HumanNature
local RT, Talk, UI, Store = HN.RT, HN.Talk, HN.TalkUI, HN.Store

local TT = {}
HN.TalkTest = TT

TT.TALK_S = 70       -- the whole test, at most
TT.CALL, TT.NEAR, TT.COME_S = 10, 2, 10 -- somebody within 10 tiles comes this near first, in this many seconds at most
TT.TURN_S = 3        -- to stop and face you
TT.READ_S = 1.5      -- between two answers, so that it can be watched
TT.BUBBLE_S = 15     -- the words over their head are gone by then
TT.FACE_COS = 0.8    -- facing you: within about 35 degrees
TT.STILL = 0.35      -- "stopped": moved less than this many tiles since

local function finish(c, text)
    RT.talkTesting = nil
    UI.testLost = false
    HN.Defend.testHostile = nil
    if UI.open == c.id and c.id ~= nil then UI.close("closed") end
    if c.made ~= nil then RT.dropPeople(c.made) end -- (the Prompt test's three)
    RT.say(c.player, text)
end

-- Called over: to a free square right beside you.
function TT.call(c, body, rec, st)
    local p = c.player
    if HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()) <= TT.NEAR * TT.NEAR then return end
    local near = HN.Body.findFreeSquare(math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), 1, 1)
    if near ~= nil then HN.Walk.go(body, rec, st, near:getX(), near:getY(), near:getZ(), nil, nil, "talk test") end
end

-- Somewhere to walk to: a few tiles off, and on your side of them, so that they are still
-- near when they are asked.
function TT.sendOff(c, body, rec, st)
    local z = math.floor(body:getZ())
    local sq, best = nil, nil
    for _ = 1, 10 do
        local q = HN.Body.findFreeSquare(math.floor(body:getX()), math.floor(body:getY()), z, 3, 5)
        local d2 = q ~= nil and HN.dist2(q:getX() + 0.5, q:getY() + 0.5, c.player:getX(), c.player:getY()) or nil
        if d2 ~= nil and (best == nil or d2 < best) then sq, best = q, d2 end
    end
    if sq == nil then return false end
    c.gx, c.gy = sq:getX(), sq:getY()
    HN.Walk.go(body, rec, st, c.gx, c.gy, z, nil, nil, "talk test")
    return true
end

local function facing(body, player)
    local dx, dy = player:getX() - body:getX(), player:getY() - body:getY()
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.05 then return 1 end
    return (dx * body:getForwardDirectionX() + dy * body:getForwardDirectionY()) / d
end

local function talkStep()
    local c = RT.talkTesting
    if c == nil or c.kind ~= "talk" then return end
    local body, rec = RT.bodies[c.id], Store.get(c.id)
    if body == nil or rec == nil then return finish(c, "TALK TEST NOT RUN: " .. c.name .. " went away") end
    local st = RT.walkState(c.id)
    local now = HN.now()
    local since = (now - c.phaseAt) / 1000
    local function on(phase) c.phase, c.phaseAt = phase, now end
    local function fail(text) return finish(c, "TALK TEST FAIL: " .. text .. " (" .. table.concat(c.did, ", ") .. ")") end
    if (now - c.start) / 1000 > TT.TALK_S then return fail("not done in " .. TT.TALK_S .. " s, at step " .. c.phase) end
    if c.endWhy == "danger" or c.endWhy == "you" or c.endWhy == "wound" then
        return finish(c, "TALK TEST NOT RUN: something broke it off (" .. c.endWhy .. "). Press again")
    end

    if c.phase == "come" then
        -- nearer first, or they are out of reach before they are asked
        local d2 = HN.dist2(body:getX(), body:getY(), c.player:getX(), c.player:getY())
        if d2 > TT.NEAR * TT.NEAR and since < TT.COME_S and (rec.goalX ~= nil or since < 0.5) then return RT.after(0.25, talkStep) end
        RT.standBy(c.id) -- (v0.2.122: no plans of their own meanwhile)
        if st.goal ~= nil then HN.Goals.drop(st, "a test needs them") end
        st.gThinkAt = HN.now() + 120000
        HN.Goals.pending[c.id] = nil
        if HN.PeopleTest ~= nil then HN.PeopleTest.quiet(rec) end
        if not TT.sendOff(c, body, rec, st) then return finish(c, "TALK TEST NOT RUN: no room for them to walk") end
        on("walk")
    elseif c.phase == "walk" then
        if since < 0.5 then return RT.after(0.25, talkStep) end
        c.walked = rec.goalX ~= nil
        HN.Flow.glad[rec.id] = true
        local why = UI.talkTo(c.id)
        if why == "far" and (c.tries or 0) < 3 then
            c.tries = (c.tries or 0) + 1
            TT.call(c, body, rec, st)
            on("come")
            return RT.after(0.25, talkStep)
        end
        if why ~= nil then return finish(c, "TALK TEST NOT RUN: " .. c.name .. " can't talk now (" .. why .. ")") end
        c.x0, c.y0 = nil, nil
        on("turn")
    elseif c.phase == "turn" then
        local cos = facing(body, c.player)
        if since >= 1 and c.x0 == nil then c.x0, c.y0 = body:getX(), body:getY() end
        if c.x0 ~= nil and since >= 1.7 and cos >= TT.FACE_COS then
            local moved = math.sqrt(HN.dist2(body:getX(), body:getY(), c.x0, c.y0))
            if moved > TT.STILL then return fail("they did not stop: " .. HN.round(moved * 100) / 100 .. " tiles further on") end
            if rec.goalX ~= nil then return fail("they still have somewhere to walk to") end
            local w = UI.win
            if w == nil or not w:getIsVisible() or HN.disabled["talkui.draw"] then return fail("the window is not there") end
            if w.faceOf ~= body then return fail("no portrait") end
            c.did[#c.did + 1] = "stopped and faced you"
            HN.log("talk test: they say \"" .. table.concat(w.lines, " ") .. "\"; you notice \"" .. table.concat(w.notes, " ") .. "\"")
            c.n = Talk.view(c.id).n
            on("ask")
        elseif since > TT.TURN_S then
            return fail("they did not turn to you in " .. TT.TURN_S .. " s (facing " .. HN.round(cos * 100) .. " in 100)")
        end
    elseif c.phase == "ask" then
        if since < TT.READ_S then return RT.after(0.25, talkStep) end
        if body:IsSpeaking() then return fail("words over their head while the window is open") end
        c.asked = (c.asked or 0) + 1
        if c.asked > 2 then
            -- (in the middle of a thread there may be an answer or two to give first)
            for _ = 1, 6 do
                local picks = Talk.view(c.id) ~= nil and Talk.view(c.id).picks or {}
                if #picks > 0 then UI.win:pick(#picks) end -- (goodbye is always the last one)
            end
            if UI.open ~= nil or st.talk ~= nil then return fail("goodbye did not close it") end
            c.did[#c.did + 1] = "answered twice"
            on("bubble")
        else
            UI.win:pick(2)
            local v = Talk.view(c.id)
            if v == nil or v.n == c.n then return fail("no answer to the " .. (c.asked == 1 and "first" or "second") .. " question") end
            c.n = v.n
            HN.log("talk test: they say \"" .. table.concat(UI.win.lines, " ") .. "\"")
            c.phaseAt = now
        end
    elseif c.phase == "bubble" then
        if not c.spoke then
            if body:IsSpeaking() then
                c.spoke = now
                c.did[#c.did + 1] = "said goodbye over their own head"
            elseif since > 1.5 then return fail("no words over their head after the goodbye") end
        elseif not body:IsSpeaking() then
            c.spokeS = HN.round((now - c.spoke) / 100) / 10
            on("resume")
        elseif since > TT.BUBBLE_S then return fail("the words over their head never went away") end
    elseif c.phase == "resume" then
        local there = HN.dist2(body:getX(), body:getY(), c.gx + 0.5, c.gy + 0.5) <= 2.25
        if not c.walked then c.did[#c.did + 1] = "(they were not walking to begin with)"
        elseif rec.goalX == c.gx and rec.goalY == c.gy or there then c.did[#c.did + 1] = "went on to where they were going"
        elseif since > 3 then return fail("they did not go on to where they were going")
        else return RT.after(0.25, talkStep) end
        on("again")
    elseif c.phase == "again" then
        -- once more, right next to you, and forgotten
        c.endWhy = nil
        local d2 = HN.dist2(body:getX(), body:getY(), c.player:getX(), c.player:getY())
        if d2 > Talk.REACH * Talk.REACH or rec.goalX ~= nil then
            if since > 8 then return finish(c, "TALK TEST NOT PROVEN: " .. table.concat(c.did, ", ") .. "; but they went too far off to try a lost window") end
            if not c.called then
                c.called = true
                local sq = HN.Body.findFreeSquare(math.floor(c.player:getX()), math.floor(c.player:getY()), math.floor(c.player:getZ()), 1, 2)
                if sq ~= nil then HN.Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "talk test") end
            end
            return RT.after(0.25, talkStep)
        end
        if UI.talkTo(c.id) ~= nil then return finish(c, "TALK TEST NOT RUN: they can't talk a second time just now") end
        UI.testLost = true
        on("lost")
    elseif c.phase == "lost" then
        if st.talk == nil then
            if c.endWhy ~= "lost" then return fail("the second talk ended for another reason: " .. tostring(c.endWhy)) end
            if UI.open ~= nil then return fail("they were let go, but the window stayed") end
            local s = HN.round(since * 10) / 10
            return finish(c, "TALK TEST PASS: " .. c.name .. " " .. table.concat(c.did, ", ") .. " (it showed " .. tostring(c.spokeS) .. " s); a lost window let them go after " .. s .. " s")
        elseif since > Talk.HOLD_MS / 1000 + 2 then
            return fail("a lost window kept them standing")
        end
    end
    RT.after(0.25, talkStep)
end

function TT.talk(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Talk test: a test is already running") end
    local id = RT.nearestRecordWithBody(player:getX(), player:getY())
    if id == nil then return RT.say(player, "Talk test NOT RUN: no survivor nearby") end
    local body, rec, st = RT.bodies[id], Store.get(id), RT.walkState(id)
    local name = Store.fullName(rec)
    if UI.open ~= nil then UI.close("closed") end
    if rec.goalX ~= nil then HN.Walk.halt(body, rec) end
    HN.Defend.testHostile = false -- (1 in 10 are hostile by nature and rightly refuse; not in this test)
    local why = Talk.can(body, rec, st, player, HN.now())
    HN.Defend.testHostile = nil
    if why == "far" and HN.dist2(body:getX(), body:getY(), player:getX(), player:getY()) <= TT.CALL * TT.CALL then why = nil end -- (they are sent to you first)
    if why ~= nil then return RT.say(player, "Talk test NOT RUN: " .. name .. " can't talk now (" .. why .. ")") end
    local now = HN.now()
    HN.Defend.testHostile = false
    RT.talkTesting = { kind = "talk", id = id, name = name, player = player, start = now, phase = "come", phaseAt = now, did = {} }
    TT.call(RT.talkTesting, body, rec, st)
    RT.say(player, "Talk test: stand still and watch " .. name .. " and the window")
    RT.after(0.25, talkStep)
end

-- (the test hears why a talk ended)
local realEnd = Talk.endHook
Talk.endHook = function(id, why)
    local c = RT.talkTesting
    if c ~= nil and c.id == id then c.endWhy = why end
    return realEnd(id, why)
end

---------------------------------------------------------------------------
-- The Prompt test
---------------------------------------------------------------------------

-- How squarely you face this body: 1 straight at it, 0 side on.
function TT.toward(player, body)
    local dx, dy = body:getX() - player:getX(), body:getY() - player:getY()
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 0.05 then return 1 end
    return (dx * player:getForwardDirectionX() + dy * player:getForwardDirectionY()) / d
end

local function promptStep()
    local c = RT.talkTesting
    if c == nil or c.kind ~= "prompt" then return end
    local now = HN.now()
    local i = c.turn
    local body = RT.bodies[c.made[i]]
    if body == nil then return finish(c, "PROMPT TEST NOT RUN: one of the three went away") end
    if c.turnedAt == nil then
        c.turnedAt = now
        c.player:faceLocationF(body:getX(), body:getY())
        return RT.after(1.2, promptStep)
    end
    local d = HN.round(math.sqrt(HN.dist2(body:getX(), body:getY(), c.player:getX(), c.player:getY())) * 10) / 10
    for j = 1, #c.made do
        local b = RT.bodies[c.made[j]]
        if b ~= nil and HN.dist2(b:getX(), b:getY(), c.at[j][1], c.at[j][2]) > 0.36 then return finish(c, "PROMPT TEST NOT RUN: number " .. j .. " did not stay put. Press again") end
    end
    if UI.who ~= c.made[i] then
        local got = "nobody"
        for j = 1, #c.made do
            local b = RT.bodies[c.made[j]]
            if c.made[j] == UI.who and b ~= nil then
                got = "number " .. j .. " (" .. HN.round(math.sqrt(HN.dist2(b:getX(), b:getY(), c.player:getX(), c.player:getY())) * 10) / 10 .. " tiles off, faced " .. HN.round(TT.toward(c.player, b) * 100) .. " in 100)"
            end
        end
        return finish(c, "PROMPT TEST FAIL: turned to number " .. i .. " (" .. d .. " tiles off), the buttons were for " .. got ..
            (UI.seen(body) and "" or "; the game says you can't see them") .. " (you face them " .. HN.round(TT.toward(c.player, body) * 100) .. " in 100)")
    end
    c.did[#c.did + 1] = d .. " tiles"
    c.turn, c.turnedAt = i + 1, nil
    if c.turn > #c.made then
        return finish(c, "PROMPT TEST PASS: turned to three people in turn (" .. table.concat(c.did, ", ") .. " off), and each time the buttons were for that one")
    end
    RT.after(0.25, promptStep)
end

TT.SPOTS = { { { 3, 0 }, { 1, 2 }, { -2, -1 } }, { { 2, 0 }, { 1, 2 }, { -1, 0 } }, { { 2, 0 }, { 1, 1 }, { -1, 0 } } } -- (closer together where there is less room)

-- The three squares, turned a quarter at a time, and mirrored, until all are free and in
-- plain view.
local function promptSquares(x, y, z)
    for set = 1, #TT.SPOTS do
        for turn = 0, 7 do
            local out = {}
            for i = 1, #TT.SPOTS[set] do
                local dx, dy = TT.SPOTS[set][i][1], TT.SPOTS[set][i][2]
                if turn >= 4 then dy = -dy end
                for _ = 1, HN.mod(turn, 4) do dx, dy = -dy, dx end
                local sq = getCell():getGridSquare(x + dx, y + dy, z)
                if sq ~= nil and sq:isFree(false) and sq:isCouldSee(0) then out[#out + 1] = sq end
            end
            if #out == #TT.SPOTS[set] then return out end
        end
    end
    return nil
end

function TT.prompt(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Prompt test: a test is already running") end
    local sqs = promptSquares(math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()))
    if sqs == nil then return RT.say(player, "Prompt test NOT RUN: stand in the open, with 3 free tiles round you") end
    local c = { kind = "prompt", player = player, made = {}, turn = 1, did = {}, at = {} }
    RT.talkTesting = c
    for i = 1, #sqs do
        local rec, body = RT.newPerson(sqs[i])
        if rec ~= nil then c.made[#c.made + 1] = rec.id end
        if body == nil then return finish(c, "PROMPT TEST NOT RUN: a person could not be made") end
        c.at[i] = { body:getX(), body:getY() }
        RT.standBy(rec.id)
        RT.walkState(rec.id).gThinkAt = HN.now() + 60000 -- (no errands of their own meanwhile)
        HN.Goals.pending[rec.id] = nil
    end
    RT.say(player, "Prompt test: three people made round you; you are turned to each")
    RT.after(1.5, promptStep)
end

-- For the self-run's pictures: makes somebody two tiles off and opens the window on them, or says goodbye
-- when it is open.
function TT.show(player)
    if UI.open ~= nil then
        UI.win:pick(#UI.win.picks)
        RT.after(0.5, function() getCore():TakeFullScreenshot("HN_talkBubble.png") end)
        return "said goodbye"
    end
    local rec = RT.spawnInSight(player, 2)
    if rec == nil then return "no room" end
    local id = rec.id
    HN.Defend.testHostile = false
    local why = UI.talkTo(id)
    HN.Defend.testHostile = nil
    return "talk window: " .. tostring(why or "open")
end

return TT
