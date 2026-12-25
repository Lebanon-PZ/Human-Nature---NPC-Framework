-- HN_Pass.lua (v0.3.12): two who walk into each other head-on let each other by.
--
-- Our people are solid. Two who come the opposite way along the same line stop breast to breast and
-- push, in a passage for many seconds, till one of the walks counts as stuck. People don't: one of
-- them makes way.
--   * Who? The one with room beside them; if both have it (or neither), always the same one of the two,
--     so they never do that dance of stepping the same way twice. One who runs for their life never does.
--   * How? A step off the other's line. With no room to the side (a hallway) back to the first place
--     that has it.
--   * Then on again by themselves, once the other is past, or after Pass.MOST_MS.
-- The walk they are on is only held (Walk.holdHook), not given up: whatever they were going to do
-- they still do. Doors are HN_Turns' business; you, HN_Way's.
--
-- For the session: st.pass = { who, since, seen, dx, dy }; st.passSee = { who, since, at }.
-- All numbers are Joe's to change.
--
-- Call rate: with every step of a walk, four times a second for somebody who is walking: one compare
-- for each body (where they all are is read once for everybody: HN_Turns). The squares beside them
-- only when two do stand against each other.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Walk = require "HumanNature/HN_Walk"
local Goals = require "HumanNature/HN_Goals"
local Turns = require "HumanNature/HN_Turns"
local Way = require "HumanNature/HN_Way"

local Pass = {}
HN.Pass = Pass

Pass.ON = true
Pass.NEAR = 1.25              -- breast to breast: this near ...
Pass.FACE = 0.25              -- ... the other somewhere before them (1: straight ahead, 0: beside them) ...
Pass.MOVED = 0.25             -- ... and neither further than this in the meantime
Pass.SEE_MS = 450             -- for so long: they are in each other's way
Pass.MOST_MS = 5000           -- nobody waits longer than this
Pass.BACK_MS = 14000          -- ... but down a long hallway and back it takes a while
Pass.CLEAR = 0.7              -- the other is past: this far behind them
Pass.REST_MS = 2500           -- and does not make way for the same one again so soon
Pass.count = { aside = 0, back = 0 }

local function rushed(st) return Goals.urgent(st) or st.fleeing or st.swinging or st.smash ~= nil end
-- Where this one could make way to for somebody at (px, py) going (dx, dy): a square, or nil.
local function room(body, px, py, dx, dy) return Way.sideStep(body, px, py, dx, dy, math.floor(body:getZ())) end

-- True while they make way.
function Pass.step(body, rec, st, now)
    if not Pass.ON or st.turn ~= nil then return false end
    local x, y = body:getX(), body:getY()
    local w = st.pass
    if w ~= nil then
        local o = HN.RT.bodies[w.who]
        if o == nil or now - w.since > (w.back and Pass.BACK_MS or Pass.MOST_MS) or rushed(st) or now - w.seen > math.max(1500, 3 * (HN.watchGap or 0)) then
            st.pass = nil
            return false
        end
        w.seen = now
        -- (past: they are behind the spot where the two met, or well away)
        local ox, oy = o:getX(), o:getY()
        if (ox - w.x) * w.dx + (oy - w.y) * w.dy > Pass.CLEAR or not w.back and HN.dist2(x, y, ox, oy) > 9 then
            st.pass = nil
            return false
        end
        return true
    end
    local s, z = Turns.people(now), math.floor(body:getZ())
    local id, ox, oy = nil, nil, nil
    for i = 1, s.n do
        if s.id[i] ~= rec.id and s.z[i] == z and HN.dist2(x, y, s.x[i], s.y[i]) <= Pass.NEAR * Pass.NEAR then id, ox, oy = s.id[i], s.x[i], s.y[i] break end
    end
    local q = st.passSee
    if id == nil then
        if q ~= nil then st.passSee = nil end
        return false
    end
    local o, ob, ost = Store.get(id), HN.RT.bodies[id], HN.RT.walk[id]
    if o == nil or ob == nil or ost == nil or o.goalX == nil or ost.pass ~= nil or ost.turn ~= nil then return false end
    local fx, fy, gx, gy = body:getForwardDirectionX(), body:getForwardDirectionY(), ob:getForwardDirectionX(), ob:getForwardDirectionY()
    local d = math.max(0.01, math.sqrt(HN.dist2(x, y, ox, oy)))
    local ax, ay = (ox - x) / d, (oy - y) / d
    -- (each has the other before them, more or less: people who push turn this way and that)
    if fx * ax + fy * ay < Pass.FACE or -(gx * ax + gy * ay) < Pass.FACE then
        st.passSee = nil
        return false
    end
    -- (and neither gets anywhere: as long as they slip past each other, let them)
    if q == nil or q.who ~= id or now - q.at > 1500 or HN.dist2(x, y, q.x, q.y) > Pass.MOVED * Pass.MOVED or HN.dist2(ox, oy, q.ox, q.oy) > Pass.MOVED * Pass.MOVED then
        st.passSee = { who = id, since = now, at = now, x = x, y = y, ox = ox, oy = oy }
        return false
    end
    q.at = now
    if now - q.since < Pass.SEE_MS then return false end
    if st.passNo ~= nil and st.passNo.who == id and now < st.passNo.till then return false end
    -- who makes way?
    if rushed(st) then return false end
    local sq, mine = room(body, ox, oy, gx, gy), nil
    local theirs = not rushed(ost) and room(ob, x, y, fx, fy) or nil
    if rushed(ost) then mine = true
    elseif sq ~= nil and theirs == nil then mine = true
    elseif sq == nil and theirs ~= nil then mine = false
    else mine = rec.id > id end
    if not mine then return false end
    local how = "aside"
    if sq == nil then how, sq = "back", Way.goAhead(body, gx, gy, z) end
    st.passSee, st.passNo = nil, { who = id, till = now + (how == "back" and Pass.BACK_MS or Pass.MOST_MS) + Pass.REST_MS }
    if sq == nil then return false end
    st.pass = { who = id, since = now, seen = now, x = x, y = y, dx = gx, dy = gy }
    -- (back to where there is room: the other is past when they are past that place, not where the two met)
    if how == "back" then st.pass.back, st.pass.x, st.pass.y = true, sq:getX() + 0.5, sq:getY() + 0.5 end
    Pass.count[how] = Pass.count[how] + 1
    HN.log(Store.fullName(rec) .. " makes way for " .. Store.fullName(o) .. " (" .. how .. ")")
    body:pathToLocation(sq:getX(), sq:getY(), z)
    body:setVariable("bPathfind", true)
    body:setMoving(false)
    return true
end

local held = Walk.holdHook
Walk.holdHook = function(body, rec, st)
    if HN.tryOnce("pass.step", Pass.step, body, rec, st, HN.now()) == true then return true end
    if held ~= nil then return held(body, rec, st) end
    return false
end
function Pass.reset() Pass.count.aside, Pass.count.back = 0, 0 end

return Pass
