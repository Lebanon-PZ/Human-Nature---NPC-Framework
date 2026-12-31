require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store = HN.RT, HN.Store

local Ease = { ON = true, REFRESH = 30, NEAR_R = 9 }
HN.Ease = Ease

local about = {}
local marked, m = {}, 0
local listening, used = false, false
local function of(p)
    local a = about[p]
    if a == nil then
        a = { near = {}, n = 0, frame = Ease.REFRESH }
        about[p] = a
    end
    return a
end

function Ease.trusts(rec, st, player)
    if rec == nil or rec.dead or st == nil or st.foe ~= nil or st.threat ~= nil or st.warn ~= nil then return false end
    local key = HN.Grudge.key(player)
    if st.away ~= nil and st.away.who == key then return false end
    if HN.Party.kin(rec, key) then return true end
    if rec.grp ~= nil and HN.Group.isYours(rec.grp) then return true end
    if HN.Grudge.holds(rec, key) then return false end
    return HN.Talk.knowsName(rec, player) and HN.Stance.toward(st, key) == "ease"
end

function Ease.off()
    if m == 0 then return end
    local k = m
    m = 0
    for i = 1, k do
        marked[i]:setReanimatedForGrappleOnly(false)
        marked[i] = nil
    end
end
local function onZombie() if m > 0 then HN.tryOnce("ease.off", Ease.off) end end

function Ease.refresh(player)
    local x, y, z = player:getX(), player:getY(), math.floor(player:getZ())
    local r2, k = Ease.NEAR_R * Ease.NEAR_R, 0
    local a = of(player:getPlayerNum())
    local near = a.near
    for id, body in pairs(RT.bodies) do
        if HN.dist2(x, y, body:getX(), body:getY()) <= r2 and math.floor(body:getZ()) == z and Ease.trusts(Store.get(id), RT.walkState(id), player) then
            k = k + 1
            near[k] = body
        end
    end
    for i = k + 1, a.n do near[i] = nil end
    a.n = k
    if listening and not used then
        listening = false
        Events.OnZombieUpdate.Remove(onZombie)
    end
    used = false
end

function Ease.before(player)
    if m > 0 then Ease.off() end
    if not RT.active then return end
    local p = player:getPlayerNum()
    local a = of(p)
    a.frame = a.frame + 1
    if a.frame >= Ease.REFRESH then
        a.frame = 0
        Ease.refresh(player)
    end
    local near, n = a.near, a.n
    if n == 0 or not Ease.ON or HN.disabled["ease.off"] or player:isAiming() or player:isAttacking() then return end
    for i = 1, n do
        local body = near[i]
        local sq = body:getCurrentSquare()
        if sq ~= nil and (sq:isCanSee(p) or body:canSeeHeadSquare(player) or body:getTargetAlpha(p) > 0) then
            m = m + 1
            marked[m] = body
            body:setReanimatedForGrappleOnly(true)
        end
    end
    if m > 0 then
        used = true
        if not listening then
            listening = true
            Events.OnZombieUpdate.Add(onZombie)
        end
    end
end

function Ease.count(p) return of(p or 0).n end
function Ease.listens() return listening end
function Ease.reset()
    Ease.off()
    about = {}
end

Events.OnPlayerUpdate.Add(function(p) HN.tryOnce("ease.before", Ease.before, p) end)
Events.OnTick.Add(function() if m > 0 then HN.tryOnce("ease.off", Ease.off) end end)
Events.OnGameStart.Add(function() HN.tryOnce("ease.reset", Ease.reset) end)

return Ease
