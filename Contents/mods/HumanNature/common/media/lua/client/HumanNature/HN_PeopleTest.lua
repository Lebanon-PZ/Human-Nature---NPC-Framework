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
-- Call rate: on command only; one look every quarter second for at most PT.NOTICE_S s.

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

return PT
