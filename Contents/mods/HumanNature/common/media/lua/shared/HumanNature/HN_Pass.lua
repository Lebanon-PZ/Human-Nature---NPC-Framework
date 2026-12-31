local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Walk = require "HumanNature/HN_Walk"
local Goals = require "HumanNature/HN_Goals"
local Turns = require "HumanNature/HN_Turns"
local Way = require "HumanNature/HN_Way"

local Pass = {}
HN.Pass = Pass

Pass.ON = true
Pass.NEAR = 1.25
Pass.FACE = 0.25
Pass.MOVED = 0.25
Pass.SEE_MS = 450
Pass.MOST_MS = 5000
Pass.BACK_MS = 14000
Pass.CLEAR = 0.7
Pass.REST_MS = 2500
Pass.count = { aside = 0, back = 0 }

local function rushed(st) return Goals.urgent(st) or st.fleeing or st.swinging or st.smash ~= nil end
local function room(body, px, py, dx, dy) return Way.sideStep(body, px, py, dx, dy, math.floor(body:getZ())) end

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
    if fx * ax + fy * ay < Pass.FACE or -(gx * ax + gy * ay) < Pass.FACE then
        st.passSee = nil
        return false
    end
    if q == nil or q.who ~= id or now - q.at > 1500 or HN.dist2(x, y, q.x, q.y) > Pass.MOVED * Pass.MOVED or HN.dist2(ox, oy, q.ox, q.oy) > Pass.MOVED * Pass.MOVED then
        st.passSee = { who = id, since = now, at = now, x = x, y = y, ox = ox, oy = oy }
        return false
    end
    q.at = now
    if now - q.since < Pass.SEE_MS then return false end
    if st.passNo ~= nil and st.passNo.who == id and now < st.passNo.till then return false end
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
