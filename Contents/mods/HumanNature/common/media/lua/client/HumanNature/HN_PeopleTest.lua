-- HN_PeopleTest.lua (v0.2.106): one-press tests of survivors and other people (test window,
-- People page). Debug tools: a player never runs this.
--
-- Notice test (P1). Pairs of survivors are made in the open near you, one pair at a time, and
-- kept standing as they are put:
--   1. face to face, 5 tiles apart: both must see each other;
--   2. back to back, 5 tiles apart: neither may;
--   3. face to face with a wall between, if there is one near: neither may;
--   4. one of the first kind takes fright and runs: the other must be frightened by it.
--  * PASS when each came out right (said, too, when no wall was near and 3 was left out).
--  * FAIL: which pair, and who saw whom.
--  * NOT RUN: no open ground near you.
--
-- Stranger test (P2). Three people of a fixed nature are made two tiles from you, one
-- after another: an open one, one from the middle of the road, one who wants nothing to do with
-- strangers. For each, first with your hands empty, then as if you held a gun on them (the test
-- stands in for what shows of you).
--  * PASS: hands empty, the first is at ease and says hey, the second is wary and watches you,
--    keeps a few tiles or tells you to stop, the third moves off; with the gun each is worse by a step.
--  * FAIL: who, and what they did instead. NOT RUN: they can't see you (Invisible off), or no
--    open ground.
--
-- Call rate: on command only; one look every quarter second for at most a minute.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Meet, Store, Body = HN.RT, HN.Meet, HN.Store, HN.Body

local PT = {}
HN.PeopleTest = PT

PT.NOTICE_S = 60
PT.PAIR_S = 5     -- a near pair is looked at every 2 s: twice, and a bit
PT.APART = 5
PT.WALL_R = 14    -- a wall is looked for this far round you

local function finish(c, text)
    RT.talkTesting = nil -- (the one lock of all tests of this kind)
    RT.dropPeople(c.made)
    HN.Defend.testHostile = nil
    RT.say(c.player, text)
end
PT.finish = finish

-- Stand here, face there, and have nothing of your own to do.
function PT.stand(c, sq, fx, fy)
    local rec, body = RT.newPerson(sq)
    if rec ~= nil then c.made[#c.made + 1] = rec.id end
    if body == nil then return nil end
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 120000
    HN.Goals.pending[rec.id] = nil
    body:faceLocationF(fx, fy)
    return rec, body
end

-- Two free squares PT.APART apart, in plain view of each other (open), or with something
-- solid between them. Nearest first. Up to a few hundred square reads, once per pair.
local function twoSquares(px, py, z, open, r0)
    local cell = getCell()
    for r = r0, PT.WALL_R do
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then
                    local a = cell:getGridSquare(px + dx, py + dy, z)
                    if a ~= nil and a:isFree(false) then
                        for k = 1, 2 do
                            local bx, by = px + dx + (k == 1 and PT.APART or 0), py + dy + (k == 2 and PT.APART or 0)
                            local b = cell:getGridSquare(bx, by, z)
                            if b ~= nil and b:isFree(false) then
                                -- (what the game's own CanSee goes by)
                                local clear = tostring(LosUtil.lineClear(cell, a:getX(), a:getY(), z, bx, by, z, false))
                                if (open and clear == "Clear") or (not open and clear == "Blocked") then return a, b end
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function put(c, kind)
    RT.dropPeople(c.made)
    c.made = {}
    local a, b = twoSquares(c.px, c.py, c.pz, kind ~= "wall", kind == "wall" and 1 or 2)
    if a == nil then return false end
    local ax, ay, bx, by = a:getX() + 0.5, a:getY() + 0.5, b:getX() + 0.5, b:getY() + 0.5
    local away = kind == "backs"
    c.a, c.ab = PT.stand(c, a, away and ax * 2 - bx or bx, away and ay * 2 - by or by)
    c.b, c.bb = PT.stand(c, b, away and bx * 2 - ax or ax, away and by * 2 - ay or ay)
    c.kind, c.at = kind, HN.now()
    return c.ab ~= nil and c.bb ~= nil
end

local function noticeStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "notice" then return end
    local now = HN.now()
    local since = (now - c.at) / 1000
    if RT.bodies[c.a.id] == nil or RT.bodies[c.b.id] == nil then return finish(c, "NOTICE TEST NOT RUN: one of the two went away") end
    local sa, sb = RT.walkState(c.a.id), RT.walkState(c.b.id)
    local ab, ba = Meet.sees(sa, c.b.id, now), Meet.sees(sb, c.a.id, now)
    if c.kind == "faces" then
        if ab and ba then
            c.did[#c.did + 1] = "face to face they saw each other in " .. HN.round(since * 10) / 10 .. " s"
            -- the fright: as if b had just begun to run from zombies
            c.kind, c.at, c.panic0 = "fright", now, sa.panic or 0
            sb.fleeing, sb.fleeFrom = true, now
            Body.paces[c.bb] = 1
        elseif since > PT.PAIR_S + 2 then
            return finish(c, "NOTICE TEST FAIL: face to face " .. PT.APART .. " tiles apart, " .. (ab and "only one" or (ba and "only one" or "neither")) .. " saw the other in " .. PT.PAIR_S + 2 .. " s")
        end
    elseif c.kind == "fright" then
        sb.fleeing = true -- (they feel safe at once otherwise: there is no zombie)
        Body.paces[c.bb] = 1
        if sa.ppl[c.b.id].fled ~= nil then
            c.did[#c.did + 1] = "one took fright at the other's running (panic " .. HN.round(c.panic0) .. " to " .. HN.round(sa.panic or 0) .. ")"
            if not put(c, "backs") then return finish(c, "NOTICE TEST NOT RUN: no room for the second pair") end
        elseif since > PT.PAIR_S + 2 then
            return finish(c, "NOTICE TEST FAIL: somebody running for their life was not noticed by the one watching")
        end
    elseif c.kind == "backs" or c.kind == "wall" then
        if ab or ba then
            return finish(c, "NOTICE TEST FAIL: " .. (c.kind == "wall" and "through a wall" or "back to back") .. ", " .. (ab and ba and "both" or "one") .. " saw the other")
        end
        if since >= PT.PAIR_S then
            if c.kind == "backs" then
                c.did[#c.did + 1] = "back to back neither did"
                if not put(c, "wall") then return finish(c, "NOTICE TEST PASS: " .. table.concat(c.did, "; ") .. " (no wall near enough to try one)") end
            else
                c.did[#c.did + 1] = "with a wall between neither did"
                return finish(c, "NOTICE TEST PASS: " .. table.concat(c.did, "; "))
            end
        end
    end
    if (now - c.start) / 1000 > PT.NOTICE_S then return finish(c, "NOTICE TEST FAIL: no answer in " .. PT.NOTICE_S .. " s") end
    RT.after(0.25, noticeStep)
end

function PT.notice(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Notice test: a test is already running") end
    local c = { kind0 = "notice", player = player, made = {}, did = {}, start = HN.now(),
        px = math.floor(player:getX()), py = math.floor(player:getY()), pz = math.floor(player:getZ()) }
    RT.talkTesting = c
    HN.Defend.testHostile = false
    if not put(c, "faces") then return finish(c, "NOTICE TEST NOT RUN: stand near open ground") end
    RT.say(player, "Notice test: pairs of survivors are made near you, one pair after another; under half a minute")
    RT.after(0.25, noticeStep)
end

---------------------------------------------------------------------------
-- The Stranger test
---------------------------------------------------------------------------

PT.PEOPLE = {
    { name = "an open one", pe = { trust = 80, kindness = 70, caution = 40, loner = 30, nerve = 45, temper = 40 }, k = "ease", did = { greet = true }, gun = { wary = true } },
    { name = "one from the middle of the road", pe = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 45, temper = 50 }, k = "wary", did = { room = true, challenge = true, watch = true }, gun = { shun = true } },
    { name = "one who wants nothing to do with strangers", pe = { trust = 35, kindness = 45, caution = 60, loner = 65, nerve = 45, temper = 50 }, k = "shun", did = { off = true }, gun = { afraid = true, against = true } },
}
PT.STRANGER_S = 9 -- for each half

local function strangerEnd(c, text)
    HN.Stance.testYou = nil
    finish(c, text)
end

local function next1(c)
    c.i = c.i + 1
    RT.dropPeople(c.made)
    c.made = {}
    local want = PT.PEOPLE[c.i]
    if want == nil then
        strangerEnd(c, "STRANGER TEST PASS: " .. table.concat(c.did, "; "))
        return false
    end
    local rec = RT.spawnInSight(c.player, 2)
    if rec == nil then
        strangerEnd(c, "STRANGER TEST NOT RUN: no open ground beside you")
        return false
    end
    c.made[1] = rec.id
    for k, v in pairs(want.pe) do rec.pe[k] = v end
    rec.hp, rec.home = nil, nil
    c.rec, c.want, c.half, c.at, c.seenAt = rec, want, 1, HN.now(), nil
    HN.Stance.testYou = {}
    HN.Stance.last = nil
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 120000
    HN.Goals.pending[rec.id] = nil
    return true
end

local function strangerStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "stranger" then return end
    local body = RT.bodies[c.rec.id]
    if body == nil then return strangerEnd(c, "STRANGER TEST NOT RUN: they went away") end
    local st, now = RT.walkState(c.rec.id), HN.now()
    local since = (now - c.at) / 1000
    local k, e = HN.Stance.toward(st, HN.Grudge.key(c.player))
    if k == nil then
        if since > 5 then return strangerEnd(c, "STRANGER TEST NOT RUN: they do not see you. Turn Invisible off") end
        return RT.after(0.25, strangerStep)
    end
    local last = HN.Stance.last
    if c.half == 1 then
        local d = last ~= nil and last.id == c.rec.id and last.did or nil
        if k == c.want.k and d ~= nil and c.want.did[d] then
            local words = { greet = "said hey", room = "gave you room", challenge = "told you to stop", watch = "stopped to watch you", off = "moved off" }
            c.said = c.want.name .. " was " .. k .. " and " .. words[d]
            c.half, c.at = 2, now
            HN.Stance.testYou = { weapon = "gun", raised = true }
            st.chal, st.stance = nil, nil
        elseif since > PT.STRANGER_S then
            return strangerEnd(c, "STRANGER TEST FAIL: your hands empty, " .. c.want.name .. " was " .. tostring(k) .. " (" .. HN.round(e.v or 0) .. ") and did \"" .. tostring(d) .. "\"")
        end
    else
        if c.want.gun[k] then
            c.did[#c.did + 1] = c.said .. "; a gun on them: " .. k
            if not next1(c) then return end
        elseif since > PT.STRANGER_S then
            return strangerEnd(c, "STRANGER TEST FAIL: a gun held on them, " .. c.want.name .. " was " .. tostring(k) .. " (" .. HN.round(e.v or 0) .. ": " .. tostring(e.why) .. ")")
        end
    end
    RT.after(0.25, strangerStep)
end

function PT.stranger(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Stranger test: a test is already running") end
    local c = { kind0 = "stranger", player = player, made = {}, did = {}, i = 0 }
    RT.talkTesting = c
    HN.Defend.testHostile = false
    if not next1(c) then return end
    RT.say(player, "Stranger test: three strangers, one after another; stand still. Under a minute")
    RT.after(0.25, strangerStep)
end

---------------------------------------------------------------------------
-- Name test (v0.2.108, U2). Somebody is made right beside you and the mouse is put on them (a
-- stand-in for yours): "Stranger". The mouse beside them: nothing. They tell you their name (by
-- the talk window's own line): their name, there and in the window. Sent 8 tiles off: the name
-- still, and "Stranger" for one there whose name you do not know: nothing.
--  * PASS when each came out right. FAIL: which did not. NOT RUN: no open ground.
---------------------------------------------------------------------------

local function nameStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "name" then return end
    local Tag, Talk, UI = HN.NameTag, HN.Talk, HN.TalkUI
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    local function stop(text)
        Tag.testMouse, HN.Stance.test = nil, nil
        if UI.open ~= nil then UI.close("closed") end
        finish(c, text)
    end
    if body == nil then return stop("NAME TEST NOT RUN: they went away") end
    local sx, sy, size = Tag.onScreen(body)
    local stranger, name = getText("IGUI_HNT_stranger"), Store.fullName(rec)
    c.n = c.n + 1
    -- (a self-run takes pictures, for whoever looks at it afterwards)
    if (c.n == 2 or c.n == 12) and HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_name" .. c.n .. ".png") end
    if c.n == 1 then Tag.testMouse = { x = sx, y = sy - 60 * size }
    elseif c.n == 3 then
        if Tag.who ~= c.id or Tag.text ~= stranger then return stop("NAME TEST FAIL: pointing at a stranger beside you shows " .. tostring(Tag.text)) end
        Tag.testMouse = { x = sx + 200 * size, y = sy }
    elseif c.n == 5 then
        if Tag.who ~= nil then return stop("NAME TEST FAIL: the mouse is off them and \"" .. tostring(Tag.text) .. "\" still shows") end
        local why = UI.talkTo(c.id)
        if why ~= nil then return stop("NAME TEST NOT RUN: they can't talk now (" .. why .. ")") end
        local i = nil
        for _ = 1, 8 do -- (among the first things on offer, or a leaf or two on)
            local more = nil
            for k, p in ipairs(Talk.view(c.id).picks) do if p.thread == "meeting.name" then i = k elseif p.act == "more" then more = k end end
            if i ~= nil or more == nil then break end
            Talk.choose(c.id, more)
            UI.refill()
        end
        if i == nil then return stop("NAME TEST FAIL: you can't ask a stranger their name") end
        UI.win:pick(i)
        if UI.win.title ~= name or string.find(table.concat(UI.win.lines, " "), rec.last, 1, true) == nil then
            return stop("NAME TEST FAIL: they were asked, and the window says \"" .. tostring(UI.win.title) .. "\": \"" .. table.concat(UI.win.lines, " ") .. "\"")
        end
        c.line = table.concat(UI.win.lines, " ")
    elseif c.n == 11 then
        UI.close("closed")
        Tag.testMouse = { x = sx, y = sy - 60 * size }
    elseif c.n == 13 then
        if Tag.text ~= name then return stop("NAME TEST FAIL: you know them now, and pointing at them shows " .. tostring(Tag.text)) end
        -- further off than a stranger's tag goes
        c.near, Tag.NEAR = Tag.NEAR, 1
    elseif c.n == 15 then
        local far = Tag.text
        rec.told = nil
        c.far = far
    elseif c.n == 17 then
        local gone = Tag.who == nil
        Tag.NEAR = c.near
        if c.far ~= name then return stop("NAME TEST FAIL: somebody you know, further off, shows " .. tostring(c.far)) end
        if not gone then return stop("NAME TEST FAIL: a stranger further off shows " .. tostring(Tag.text)) end
        return stop("NAME TEST PASS: a stranger beside you is \"" .. stranger .. "\"; asked, they said \"" .. c.line .. "\"; from then on they are " .. name .. ", near and far; a stranger further off shows nothing")
    end
    RT.after(0.35, nameStep)
end

-- Nothing of their own to bring up (a test about something else). (v0.2.122)
function PT.quiet(rec)
    rec.tk, rec.cut = rec.tk or {}, nil
    HN.Flow.glad[rec.id] = true
    for id, t in pairs(HN.Thread.data.threads) do if t.raise ~= nil then rec.tk[id] = HN.Places.now() end end
end
function PT.name(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Name test: a test is already running") end
    local rec = RT.spawnInSight(player, 1)
    if rec == nil then return RT.say(player, "Name test NOT RUN: no open ground beside you") end
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 120000
    HN.Goals.pending[rec.id] = nil
    HN.Defend.testHostile, HN.Stance.test = false, "ease"
    player:faceLocationF(RT.bodies[rec.id]:getX(), RT.bodies[rec.id]:getY())
    PT.quiet(rec)
    RT.talkTesting = { kind0 = "name", player = player, made = { rec.id }, id = rec.id, n = 0 }
    RT.say(player, "Name test: stand still; the mouse is not needed")
    RT.after(1, nameStep)
end

---------------------------------------------------------------------------
-- Trust test (v0.2.109, P3). Somebody from the middle of the road is made two tiles from you.
--   1. With a weapon held up (a stand-in for what shows of you) they want you gone.
--   2. A real zombie is made and set on them, and killed by your hand, where they see it: they
--      think better of you. (The game tells the mod who killed it, as when you do it yourself.)
--   3. The same behind their back: nothing.
--   4. Twice more, and the weapon again: now they let you be. They would run to you, and stay
--      with you out of fondness.
--   5. A blow: less fond of you, and a little afraid.
--  * PASS when each came out right. FAIL: which did not. NOT RUN: no open ground, or they do
--    not see you (Invisible off).
---------------------------------------------------------------------------

local function trustStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "trust" then return end
    local Bond, Grudge, Stance = HN.Bond, HN.Grudge, HN.Stance
    local rec, body, st = Store.get(c.id), RT.bodies[c.id], RT.walkState(c.id)
    local who, player = c.who, c.player
    local function stop(text)
        Stance.testYou = nil
        if c.z ~= nil and not c.z:isDead() then c.z:removeFromWorld(); c.z:removeFromSquare() end
        finish(c, text)
    end
    local function fail(text) return stop("TRUST TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    if body == nil then return stop("TRUST TEST NOT RUN: they went away") end
    c.n = c.n + 1
    if c.n > 160 then return fail("no answer at step " .. c.step) end
    local function kill(seen)
        -- a zombie of the game's own, after them, dead by your hand
        local z = createZombie(body:getX() + 1, body:getY(), body:getZ(), nil, 0, IsoDirections.S)
        c.z = z
        z:setTarget(body)
        st.seesPlayer = seen
        z:setAttackedBy(player)
        z:setHealth(0)
        z:Kill(player)
        st.seesPlayer = true
    end
    if c.step == "sees" then
        if st.seesPlayer then c.step = "wary" elseif c.n > 20 then return stop("TRUST TEST NOT RUN: they do not see you. Turn Invisible off") end
    elseif c.step == "wary" then
        Stance.testYou = { weapon = "melee", raised = true }
        local k = Stance.toward(st, who)
        if k == "shun" then
            c.did[1] = "a stranger wanted you gone with that weapon up"
            c.step, Stance.testYou = "saved", {}
            c.g0 = Grudge.goodLevel(rec, who)
        elseif c.n > 40 then return fail("a stranger, and you with a weapon held up: " .. tostring(k)) end
    elseif c.step == "saved" then
        kill(true)
        c.step, c.at = "saved2", c.n
    elseif c.step == "saved2" then
        local g = Grudge.goodLevel(rec, who)
        if g > c.g0 + 5 then
            c.did[#c.did + 1] = "you killed a zombie after them and they think better of you"
            c.g0 = g
            kill(false)
            c.step, c.at = "unseen", c.n
        elseif c.n - c.at > 6 then return fail("you killed a zombie after them, and it did not count") end
    elseif c.step == "unseen" then
        if c.n - c.at < 4 then return RT.after(0.25, trustStep) end
        if Grudge.goodLevel(rec, who) > c.g0 + 0.5 then return fail("a deed behind their back counted") end
        c.did[#c.did + 1] = "one they could not see counted for nothing"
        for _ = 1, 2 do Bond.deed(rec, who, "saved", "you", body, st) end
        st.stance = nil
        Stance.testYou = { weapon = "melee", raised = true }
        c.step, c.at = "friend", c.n
    elseif c.step == "friend" then
        local k = Stance.toward(st, who)
        if k == "ease" then
            local friends = 0
            HN.Flee.alliesHook(rec, st, HN.now(), function() friends = friends + 1 end)
            local why = Bond.why(rec, who)
            if friends ~= 1 or why ~= "love" then return fail("three times saved, and they would " .. (friends == 1 and "" or "not ") .. "run to you, and would stay for " .. tostring(why)) end
            c.did[#c.did + 1] = "saved twice more, they were at ease with the same weapon up, would run to you, and would stay out of fondness"
            local love, fear = Bond.love(rec, who), Bond.fear(rec, who)
            local realNear, realStruck = RT.zombieRightThere, HN.Defend.struck
            RT.zombieRightThere, HN.Defend.struck = function() return false end, function() end
            local ok, err = pcall(RT.struckBy, c.id, rec, body, player, "cu", 8, "left forearm", false, false)
            RT.zombieRightThere, HN.Defend.struck = realNear, realStruck
            if not ok then return fail("the blow: " .. tostring(err)) end
            if not (Bond.love(rec, who) < love and Bond.fear(rec, who) > fear) then return fail("a blow changed nothing") end
            c.did[#c.did + 1] = "a blow made them less fond of you, and a little afraid"
            return stop("TRUST TEST PASS: " .. table.concat(c.did, "; "))
        elseif c.n - c.at > 80 or (k ~= nil and c.n - c.at > 16) then
            -- (the dead zombie may have given them a fright: they have to feel safe first)
            if k == nil then return stop("TRUST TEST NOT PROVEN: " .. table.concat(c.did, "; ") .. "; then something kept them busy (" .. (st.fleeing and "running" or "not running") .. "). Press again") end
            return fail("three times saved, and with a weapon up you still make them " .. tostring(k))
        end
    end
    RT.after(0.25, trustStep)
end

function PT.trust(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Trust test: a test is already running") end
    local rec = RT.spawnInSight(player, 2)
    if rec == nil then return RT.say(player, "Trust test NOT RUN: no open ground beside you") end
    for k, v in pairs(PT.PEOPLE[2].pe) do rec.pe[k] = v end
    rec.pe.nerve, rec.pe.loyalty, rec.tr = 50, 50, {}
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 120000
    HN.Goals.pending[rec.id] = nil
    HN.Defend.testHostile, HN.Stance.testYou = false, {}
    RT.talkTesting = { kind0 = "trust", player = player, made = { rec.id }, id = rec.id, who = HN.Grudge.key(player), n = 0, step = "sees", did = {} }
    RT.say(player, "Trust test: stand still; under half a minute")
    RT.after(0.5, trustStep)
end

---------------------------------------------------------------------------
-- Thread test (v0.2.110, dialogue D2). Somebody is made right beside you and made Hungry.
--   1. Every line of every thread is there in the game's own translation, with nothing left
--      unfilled that has a real thing to fill it.
--   2. The window opens: how they are holding up comes first. Asked, they say they are hungry,
--      and there are answers to that.
--   3. The thread is played to its end, and is not on offer again.
--   4. Fed, the same question no longer comes first.
--   5. A broken thread is handed to the engine: refused.
--  * PASS / FAIL: which. NOT RUN: no open ground, or they can't talk just now.
---------------------------------------------------------------------------

local function threadStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "thread" then return end
    local Thread, Talk, UI = HN.Thread, HN.Talk, HN.TalkUI
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    local function stop(text)
        HN.Stance.test, HN.Stance.testYou = nil, nil
        if UI.open ~= nil then UI.close("closed") end
        finish(c, text)
    end
    local function fail(text) return stop("THREAD TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    if body == nil then return stop("THREAD TEST NOT RUN: they went away") end
    local function shown() return table.concat(UI.win.lines, " ") end
    local function has(id)
        for _ = 1, 12 do -- (v0.2.120: there is a great deal to talk about: leaf through it)
            local more = nil
            for k, p in ipairs(Talk.view(c.id).picks) do if p.thread == id and p.to == nil then return k elseif p.act == "more" then more = k end end
            if more == nil then return nil end
            Talk.choose(c.id, more)
            UI.refill()
        end
        return nil
    end
    -- (what they would bring up themselves is another test's: the Walk-up test)
    local function quiet()
        rec.tk = {}
        HN.Flow.glad[rec.id] = true
        for id, t in pairs(Thread.data.threads) do if t.raise ~= nil then rec.tk[id] = HN.Places.now() end end
    end
    c.n = c.n + 1
    if (c.n == 3 or c.n == 7) and HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_thread" .. c.n .. ".png") end
    if c.n == 1 then
        local n, miss = 0, nil
        for thought, voices in pairs(Thread.data.count) do
            for voice, most in pairs(voices) do
                for k = 1, most do
                    local key = "IGUI_HNT_" .. string.gsub(thought, "%.", "_") .. "_" .. voice .. "_" .. k
                    local slots = Thread.data.slots[key]
                    local text = Talk.text(key, slots ~= nil and { "xx", "yy" } or nil)
                    if text == key or string.find(string.lower(text), "igui_", 1, true) ~= nil or string.find(text, "%%%d") ~= nil then miss = key .. ": " .. text end
                    n = n + 1
                end
            end
        end
        if miss ~= nil then return fail("a line is not in the game's translation: " .. miss) end
        c.did[1] = "all " .. n .. " lines are there"
        HN.Needs.set(rec, "hunger", 0.5)
        quiet()
        local why = UI.talkTo(c.id)
        if why ~= nil then return stop("THREAD TEST NOT RUN: they can't talk now (" .. why .. ")") end
    elseif c.n == 4 then
        local k = has("now.holding")
        if k == nil then return fail("somebody hungry, and you can't ask how they are holding up") end
        UI.win:pick(k)
        local v = Talk.view(c.id)
        if string.find(v.line, "IGUI_HNT_now_hungry_", 1, true) == nil then return fail("somebody hungry says \"" .. shown() .. "\"") end
        if #v.picks < 2 then return fail("nothing to answer somebody hungry with") end
        c.did[#c.did + 1] = "asked first how they are, somebody hungry said \"" .. shown() .. "\""
    elseif c.n == 8 then
        local said = UI.win.picks[1]
        UI.win:pick(1)
        c.did[#c.did + 1] = "\"" .. said .. "\" got \"" .. shown() .. "\""
        for _ = 1, 5 do
            local v = Talk.view(c.id)
            if v == nil or v.picks[#v.picks].act == "bye" then break end
            UI.win:pick(1)
        end
        if Talk.view(c.id) == nil then return fail("the talk ended by itself") end
        if has("now.holding") ~= nil then return fail("the same question is offered again straight away") end
    elseif c.n == 12 then
        UI.close("closed")
        quiet()
        HN.Needs.set(rec, "hunger", 0)
        local why = UI.talkTo(c.id)
        if why ~= nil then return stop("THREAD TEST NOT RUN: they can't talk a second time (" .. why .. ")") end
        local all = #Thread.gather(Thread.context(c.id, rec, RT.walkState(c.id), body, c.player), {})
        if all < 15 then return fail("only " .. all .. " things to talk about with a stranger") end
        c.did[#c.did + 1] = all .. " things to talk about; a " .. tostring(rec.voice) .. " voice"
        local before = HN.Thread.data.threads["test.broken"]
        local _, nb = Thread.add({ threads = { ["test.broken"] = { id = "test.broken", ask = "x", press = {}, again = 0, start = "s", steps = { s = { they = { { t = "test.nothing" } } } } } } })
        if nb ~= 1 or before ~= nil or Thread.data.threads["test.broken"] ~= nil then return fail("a broken thread was let in") end
        c.did[#c.did + 1] = "a broken thread was refused"
        return stop("THREAD TEST PASS: " .. table.concat(c.did, "; "))
    end
    RT.after(0.5, threadStep)
end

function PT.thread(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Thread test: a test is already running") end
    local rec = RT.spawnInSight(player, 1)
    if rec == nil then return RT.say(player, "Thread test NOT RUN: no open ground beside you") end
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 120000
    HN.Goals.pending[rec.id] = nil
    HN.Defend.testHostile, HN.Stance.test, HN.Stance.testYou = false, "ease", {}
    RT.talkTesting = { kind0 = "thread", player = player, made = { rec.id }, id = rec.id, n = 0, did = {} }
    RT.say(player, "Thread test: stand still and read along; about 10 seconds")
    RT.after(1, threadStep)
end

---------------------------------------------------------------------------
-- Sign test (v0.2.111, P4). Somebody from the middle of the road is made three tiles from you.
-- You sign with the game's own wheel (the test picks for you):
--   1. a wave behind their back: nothing;
--   2. a wave they see: they are a little easier with you, and wave back (kind enough to);
--   3. thumbs up: a little for you. An insult: a little against you;
--   4. they walk, and you sign stop: they stop;
--   5. come here: they do not know you well enough. After you have saved their life twice (put
--      into their memory by the test): they come over;
--   6. somebody who has turned on you sees your hands go up: they stop.
--  * PASS when each came out right, and their own sign really played on their body.
--  * FAIL: which did not. NOT RUN: no open ground, or they can't see you (Invisible off).
---------------------------------------------------------------------------

local function signStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "sign" then return end
    local Signs, Grudge, Bond = HN.Signs, HN.Grudge, HN.Bond
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    local p = c.player
    local function stop(text)
        HN.Stance.testYou = nil
        p:setVariable("EmotePlaying", false)
        finish(c, text)
    end
    local function fail(text) return stop("SIGN TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    if body == nil then return stop("SIGN TEST NOT RUN: they went away") end
    local st, who, now = RT.walkState(c.id), Grudge.key(p), HN.now()
    local function sign(what)
        Signs.last = nil
        p:faceLocationF(body:getX(), body:getY())
        ISEmoteRadialMenu:new(p):emote(what)
    end
    local function did() return Signs.last ~= nil and Signs.last.id == c.id and Signs.last.did or nil end
    local function facing() body:faceLocationF(p:getX(), p:getY()) end
    if c.wait ~= nil and now < c.wait then return RT.after(0.25, signStep) end
    c.wait = nil
    local n = c.n
    if n == 0 then
        if not st.seesPlayer then
            if now - c.start > 8000 then return stop("SIGN TEST NOT RUN: they do not see you. Turn Invisible off") end
            facing()
            return RT.after(0.25, signStep)
        end
        body:faceLocationF(body:getX() * 2 - p:getX(), body:getY() * 2 - p:getY())
        c.wait = now + 700
    elseif n == 1 then
        if Signs.inView(body, p:getX(), p:getY()) then
            -- (they have just noticed you, and look round: turned about again)
            c.tries = (c.tries or 0) + 1
            if c.tries > 6 then return stop("SIGN TEST NOT RUN: they would not turn their back") end
            c.n = 0
            c.wait = now + 1500
            return RT.after(0.25, signStep)
        end
        sign("wavehi")
        if did() ~= nil then return fail("they read a sign behind their back") end
        c.did[1] = "a wave behind their back said nothing"
        facing()
        c.wait = now + 1800
    elseif n == 2 then
        sign("wavehi")
        if did() ~= "waves" then return fail("they saw you wave, and: " .. tostring(did()) .. " (sees you: " .. tostring(st.seesPlayer) .. ")") end
        c.wait = now + 1900
    elseif n == 3 then
        if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_sign.png") end
        if body:getVariableBoolean(Signs.PLAYED) ~= true then return fail("they meant to wave back, and their body did not") end
        c.did[2] = "one they saw was waved back"
        c.wait = now + 1500
    elseif n == 4 then
        local good = Grudge.goodLevel(rec, who)
        sign("thumbsup")
        if Grudge.goodLevel(rec, who) <= good then return fail("thumbs up counted for nothing (" .. tostring(did()) .. ")") end
        sign("insult")
        if Grudge.level(rec, who) <= 0 then return fail("an insult counted for nothing (" .. tostring(did()) .. ")") end
        c.did[3] = "thumbs up counted for you, an insult against you"
        rec.gr = nil
        c.wait = now + 3500
    elseif n == 5 then
        if st.wary ~= nil then HN.Stance.drop(body, rec, st, now) end
        local x, y = p:getX(), p:getY()
        local sq = Body.findFreeSquare(math.floor(x + (body:getX() - x) * 3), math.floor(y + (body:getY() - y) * 3), math.floor(p:getZ()), 0, 3)
        if sq == nil then return stop("SIGN TEST NOT RUN: no room for them to walk") end
        HN.Walk.go(body, rec, st, sq:getX(), sq:getY(), sq:getZ(), nil, nil, "for the sign test")
        c.wait = now + 1000
    elseif n == 6 then
        if rec.goalX == nil then return stop("SIGN TEST NOT RUN: they got where they were going too soon") end
        st.seesPlayer = true
        facing() -- (they look round at you; nothing stops their legs but the sign)
        sign("stop")
        if did() ~= "halts" or rec.goalX ~= nil then return fail("told to stop, they did not: " .. tostring(did())) end
        c.did[4] = "told to stop, they stopped"
        c.wait = now + 1000
    elseif n == 7 then
        facing()
        sign("comehere")
        if did() ~= "refuses" then return fail("beckoned by somebody they hardly know: " .. tostring(did())) end
        for _ = 1, 2 do Grudge.deed(rec, who, "saved") end
        c.wait = now + 3000
    elseif n == 8 then
        facing()
        sign("comehere")
        if did() ~= "comes" then return fail("beckoned by somebody who saved their life: " .. tostring(did()) .. " (trust " .. HN.round(Bond.trust(rec, who)) .. ")") end
        c.at = now
    elseif n == 9 then
        local d = math.sqrt(HN.dist2(body:getX(), body:getY(), p:getX(), p:getY()))
        if d > 2.2 then
            if now - c.at > 12000 then return fail("they set out to you and never came (" .. HN.round(d * 10) / 10 .. " tiles off)") end
            return RT.after(0.25, signStep)
        end
        c.did[5] = "come here: a stranger shook their head, a friend came"
    elseif n == 10 then
        if st.wary ~= nil then HN.Stance.drop(body, rec, st, now) end
        rec.gr = nil
        Grudge.add(rec, who, 20, nil, { k = "struck", what = "a blow" })
        st.foe = { who = who, at = now, armed = false }
        facing()
        sign("surrender")
        if did() ~= "stops" or st.foe ~= nil then return fail("they had turned on you, saw your hands up, and: " .. tostring(did())) end
        c.wait = now + 1800
    elseif n == 11 then
        if not Signs.handsUp(p, now) then return fail("your hands are up, and it is not seen") end
        p:setVariable("EmotePlaying", false)
        c.wait = now + 700
    elseif n == 12 then
        if Signs.handsUp(p, now) then return fail("your hands are down, and count as up") end
        c.did[6] = "hands up ended a fight"
        return stop("SIGN TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n = n + 1
    RT.after(0.25, signStep)
end

function PT.sign(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Sign test: a test is already running") end
    if ISEmoteRadialMenu == nil or not ISEmoteRadialMenu.hnWrapped then return RT.say(player, "SIGN TEST FAIL: the game's wheel is not listened to") end
    local rec = RT.spawnInSight(player, 3)
    if rec == nil then return RT.say(player, "Sign test NOT RUN: no open ground beside you") end
    for k, v in pairs({ trust = 55, kindness = 75, caution = 45, loner = 40, nerve = 45, temper = 40 }) do rec.pe[k] = v end
    rec.hp, rec.home, rec.gr, rec.met = nil, nil, nil, nil
    RT.standBy(rec.id)
    RT.walkState(rec.id).gThinkAt = HN.now() + 120000
    HN.Goals.pending[rec.id] = nil
    HN.Defend.testHostile, HN.Stance.testYou = false, {}
    RT.talkTesting = { kind0 = "sign", player = player, made = { rec.id }, id = rec.id, n = 0, did = {}, start = HN.now() }
    RT.say(player, "Sign test: stand still; you sign by yourself. Under half a minute")
    RT.after(0.5, signStep)
end

return PT
