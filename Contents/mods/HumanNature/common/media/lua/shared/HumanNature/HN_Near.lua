local HN = require "HumanNature/HN_Core"
local Flee = require "HumanNature/HN_Flee"
local Sound = require "HumanNature/HN_Sound"
local Fight = require "HumanNature/HN_Fight"
local Body = require "HumanNature/HN_Body"
local Walk = require "HumanNature/HN_Walk"
local Store = require "HumanNature/HN_Store"
local Panic = require "HumanNature/HN_Panic"
local Traits = require "HumanNature/HN_Traits"

local Near = {}
HN.Near = Near

Near.ON = true
Near.KEEP = 30
Near.KEEP_MS = 4000
Near.AHEAD_MS = 1500
Near.OTHERS = 10
Near.PACE = { [0] = 1.3, 3, 4.5 }
Near.HOME_R, Near.HOME_LEAST = 80, 8
Near.HOME_W = 0.8

Near.R, Near.R_FIGHT = 6, 8
Near.TURN_R = 12
Near.HEAR_MS = 30000

function Near.range(rec, st)
    if not Near.ON then return 0 end
    local r = st.stand and Near.R_FIGHT or Near.R
    if Traits.has(rec, "base:keenhearing") then r = r + 2 end
    if Traits.has(rec, "base:hardofhearing") then r = r - 1.5 end
    if Traits.has(rec, "base:deaf") then r = r - 3 end
    if HN.Needs ~= nil then r = r - HN.Needs.weary(rec) end
    return r
end
Flee.nearHook = Near.range

function Near.turns(st, was, d2)
    return not Near.ON or (not was and d2 <= Near.TURN_R * Near.TURN_R)
end
Flee.turnHook = Near.turns

local turnTo = Sound.turnTo
function Near.hears(body, rec, st, what, felt, who)
    if not turnTo(body, rec, st, what, felt, who) then return false end
    if not Near.ON or who ~= nil or (what ~= Sound.WHAT_ZOMBIE and what ~= Sound.WHAT_STEPS) then return true end
    if st.zAware == true then return false end
    local now = HN.now()
    if st.heardAt ~= nil and now >= st.heardAt and now - st.heardAt < Near.HEAR_MS then return false end
    st.heardAt = now
    return true
end
Sound.turnTo = Near.hears

function Near.keep(rec, st, now, radius)
    if not Near.ON or not st.fleeing or st.gapping or st.shelter ~= nil or st.fleeAlly ~= nil or st.asleep then return nil end
    if radius < 1 or st.followedAt == nil or now - st.followedAt > Near.KEEP_MS then return nil end
    return math.max(radius, Near.KEEP)
end
Flee.keepHook = Near.keep

function Near.ends(rec, st, x, y)
    if not Near.ON or st.fleeAlly ~= nil or st.gapping then return false end
    if rec.goalX == nil then return true end
    local r = (Near.PACE[st.fleePace or 0] or 1.3) * Near.AHEAD_MS / 1000 + 1
    return HN.dist2(x, y, rec.goalX + 0.5, rec.goalY + 0.5) <= r * r
end
Flee.endsHook = Near.ends

local careful = Flee.carefulHook
function Near.wise(body, rec, st, now)
    local cap = careful ~= nil and careful(body, rec, st, now) or nil
    if not Near.ON or Panic.level(st) >= 4 then return cap end
    local need = Flee.fastHook ~= nil and Flee.fastHook(rec, st, now) or 0
    if need >= 2 then return cap end
    local n, x, y, k = Flee.zombies(), body:getX(), body:getY(), 0
    if n == 0 then return cap end
    local m, zx, zy = Flee.nearby(st, x, y)
    for i = 1, m do
        if HN.dist2(x, y, zx[i], zy[i]) <= Near.OTHERS * Near.OTHERS then k = k + 1 end
    end
    if k < 2 then return cap end
    return math.min(cap or 1, 1)
end
Flee.carefulHook = Near.wise

local crowd = Flee.crowdHook
function Near.crowd(body, rec, st, now)
    if crowd ~= nil then crowd(body, rec, st, now) end
    local h = rec.home
    if not Near.ON or h == nil or h.x == nil or st.gapping then return end
    local dx, dy = h.x + 0.5 - body:getX(), h.y + 0.5 - body:getY()
    local d2 = dx * dx + dy * dy
    if d2 > Near.HOME_R * Near.HOME_R or d2 < Near.HOME_LEAST * Near.HOME_LEAST then return end
    local d = math.sqrt(d2)
    st.crowdX, st.crowdY = (st.crowdX or 0) + dx / d * Near.HOME_W, (st.crowdY or 0) + dy / d * Near.HOME_W
end
Flee.crowdHook = Near.crowd

Near.FEET_R = 5.5
Near.TOUCH = 1.6
Near.WIDE = 2.3
Near.STOP_R = 3.5
Near.BOTH = 1.25
Near.OUT = 3
Near.OUT_N = 2
Near.GUARD_MS = 4000
Near.STICK = 0.7
local zs, zd, za, gapAt = {}, {}, {}, {}

local function gather(body, rec, st, r)
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local n, zx, zy, zz, zo = Flee.nearby(st, x, y)
    local k = 0
    local out2 = (r + 1.5) * (r + 1.5)
    for i = 1, n do
        if zz[i] == z and HN.dist2(x, y, zx[i], zy[i]) <= out2 then
            local o = zo[i]
            if not o:isDead() and o:getCurrentSquare() ~= nil and not o:isOnFloor() and Fight.after(o, body, rec.id) then
                local ox, oy = o:getX(), o:getY()
                local d = math.sqrt(HN.dist2(x, y, ox, oy))
                if d <= r and (k < 8 or d < zd[8]) then
                    if k < 8 then k = k + 1 end
                    local at = k
                    while at > 1 and zd[at - 1] > d do
                        zs[at], zd[at], za[at] = zs[at - 1], zd[at - 1], za[at - 1]
                        at = at - 1
                    end
                    zs[at], zd[at], za[at] = o, d, math.atan2(oy - y, ox - x)
                end
            end
        end
    end
    for i = k + 1, 8 do zs[i] = nil end
    return k
end
Near.gather = function(body, rec, st, r) return gather(body, rec, st, r), zs, zd, za end

local function widest(n)
    for i = 1, n do gapAt[i] = za[i] end
    for i = 2, n do
        local a, k = gapAt[i], i
        while k > 1 and gapAt[k - 1] > a do gapAt[k] = gapAt[k - 1] k = k - 1 end
        gapAt[k] = a
    end
    local best, mid = 0, 0
    for i = 1, n do
        local nxt = i < n and gapAt[i + 1] or gapAt[1] + 2 * math.pi
        if nxt - gapAt[i] > best then best, mid = nxt - gapAt[i], (nxt + gapAt[i]) / 2 end
    end
    return best, mid
end

local function atWalk(body, st)
    if (Body.paces[body] or 0) == 0 then return end
    Body.setPace(body, 0)
    if st.goal ~= nil and st.goal.pace ~= nil then st.goal.pace = 0 end
end

function Near.feet(body, rec, st, now)
    if not Near.ON or st.finishing or st.backing ~= nil then return false end
    if rec.goalX ~= nil then
        if st.part ~= nil or st.ord ~= nil or HN.Ask.helping(st) then return false end
        if gather(body, rec, st, Near.STOP_R) == 0 then
            if (Body.paces[body] or 0) > 1 then Body.setPace(body, 1) end
            return false
        end
        Walk.halt(body, rec)
    end
    atWalk(body, st)
    local h = Fight.weapon(rec.id, body)
    if h == nil or h.gun then return false end
    if st.outRest ~= st.fightRestAt then st.outRest, st.outN = st.fightRestAt, 0 end
    if (st.outN or 0) >= Near.OUT_N then return false end
    if st.zFast ~= nil and st.zFast >= 1 then return false end
    local n = gather(body, rec, st, Near.FEET_R)
    if n < 2 or zd[2] > Near.FEET_R then return false end
    local gap, mid = widest(n)
    local wide = 2 * math.pi - gap > Near.WIDE
    local close = zd[2] <= Near.TOUCH
    if not close and not (wide and zd[2] <= Near.TOUCH * 2) then return false end
    local resting = st.fightRestAt ~= nil and now < st.fightRestAt
    if not close and not resting and zd[1] <= Fight.reach(rec, h) then return false end
    if not Fight.free(body, st, rec.id) then return false end
    local ux, uy = math.cos(mid), math.sin(mid)
    local x, y = body:getX(), body:getY()
    local bx, by = Fight.backSpot(body, st, x - ux, y - uy, now, nil, Near.OUT, false)
    if bx == nil then return false end
    st.outN = (st.outN or 0) + 1
    st.outs = (st.outs or 0) + 1
    st.backing = { z = zs[1], way = "out", at = now, turned = wide or zd[2] <= Near.BOTH or nil }
    Fight.pose(body, rec, st)
    Walk.go(body, rec, st, bx, by, math.floor(body:getZ()), nil, nil, "out from between them")
    HN.dlog(Store.fullName(rec) .. " steps out from between " .. n .. " zombies")
    return true
end
Fight.footHook = Near.feet

local pick = Fight.pick
function Near.pick(rec, st, a, a2, b, b2)
    if Near.ON then
        local x, y = Fight.bites[a], Fight.bites[b]
        x, y = x ~= nil and not x.hit, y ~= nil and not y.hit
        if x and not y then return a, a2 end
        if y and not x then return b, b2 end
    end
    return pick(rec, st, a, a2, b, b2)
end
Fight.pick = Near.pick

function Near.guard(body, rec, st, x, y)
    if not Near.ON then return nil end
    local n, now = gather(body, rec, st, Near.R_FIGHT), HN.now()
    if n == 0 then
        st.guardZ = nil
        if st.facedAt ~= nil and now >= st.facedAt and now - st.facedAt < Near.GUARD_MS then return false end
        st.facedAt = now
        return nil
    end
    st.facedAt = now
    local k = 1
    for i = 2, n do if zs[i] == st.guardZ and zd[i] - zd[1] < Near.STICK then k = i end end
    st.guardZ = zs[k]
    return zs[k]:getX(), zs[k]:getY()
end
Fight.guardHook = Near.guard

function Near.stick(o, body, z)
    local was = o.faceZ
    if Near.ON and was ~= nil and z ~= nil and was ~= z and not was:isDead() and was:getCurrentSquare() ~= nil and not was:isOnFloor() then
        local x, y = body:getX(), body:getY()
        if math.sqrt(HN.dist2(x, y, was:getX(), was:getY())) - math.sqrt(HN.dist2(x, y, z:getX(), z:getY())) < Near.STICK then return was end
    end
    o.faceZ = z
    return z
end

return Near
