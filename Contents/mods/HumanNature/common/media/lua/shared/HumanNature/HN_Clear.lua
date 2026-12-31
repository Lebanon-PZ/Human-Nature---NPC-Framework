local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Roads = require "HumanNature/HN_Roads"
local Body = require "HumanNature/HN_Body"
local Sched = require "HumanNature/HN_Sched"

local Clear = {}
HN.Clear = Clear

Clear.ON = true
Clear.AREA = 128
Clear.FULL = 0.95
Clear.EDGE = 15
Clear.MERGE = 48
Clear.SAME = 3
Clear.KEEP = 4
Clear.REACH = 120
Clear.THIN = 0.0005
Clear.BODIES = 30
Clear.LAND = 25
Clear.MOST = 600
Clear.DRIFT = 0.02
Clear.DRAWN = 4
Clear.HURT = 0.5
Clear.FAR = 45
Clear.CLOSE = 8
Clear.LOADED = 78
Clear.LOOK = 60
Clear.densityHook, Clear.settingsHook = nil, nil
Clear.rollHook = nil
Clear.count = { won = 0, put = 0, gone = 0, laid = 0 }

local floor, max, min, sqrt, PI = math.floor, math.max, math.min, math.sqrt, math.pi

local function store()
    local t = Store.houses("cleared")
    if t.sq == nil then t.sq, t.n = {}, 0 end
    return t
end
local function key(ax, ay) return ax * 4096 + ay end

function Clear.settings()
    if Clear.settingsHook ~= nil then return Clear.settingsHook() end
    local zc = SandboxVars ~= nil and SandboxVars.ZombieConfig or nil
    if zc == nil then return 0, 0, 0, 0 end
    return tonumber(zc.RespawnHours) or 0, tonumber(zc.RespawnMultiplier) or 0, tonumber(zc.RedistributeHours) or 0,
        tonumber(SandboxVars.HoursForCorpseRemoval) or 0
end

function Clear.density(x, y)
    local zc = SandboxVars ~= nil and SandboxVars.ZombieConfig or nil
    local d = Roads.wanted(x, y) * (zc ~= nil and tonumber(zc.PopulationMultiplier) or 1) / 64
    if Clear.densityHook ~= nil then d = Clear.densityHook(x, y, d) or d end
    return max(Clear.THIN, d)
end

local function size(c)
    c.r = min(Clear.REACH, sqrt(max(0, c.n) / (PI * c.d)))
end
local function room(c) return PI * Clear.REACH * Clear.REACH * c.d end

local function settle(c, now)
    local h = (now - c.at) / 60
    if h < 0.15 then return end
    local rh, rm, dh, bh = Clear.settings()
    local keep = 1
    if rh > 0 and rm > 0 then keep = keep * (1 - min(1, rm)) ^ (h / rh) end
    if dh > 0 then keep = keep * (1 - Clear.DRIFT) ^ (h / dh) end
    c.n, c.owed, c.at = c.n * keep, c.owed * keep, now
    if bh > 0 then
        if c.bod > 0 and now - (c.bat or now) > bh * 60 then c.bod = 0 end
        if c.laid > 0 and now - (c.lat or now) > bh * 60 then c.laid = 0 end
    end
    size(c)
end

local function nearest(x, y, reach, now)
    local t = store()
    if t.n <= 0 then return nil end
    local ax, ay = floor(x / Clear.AREA), floor(y / Clear.AREA)
    local best, bd = nil, reach * reach
    for dx = -1, 1 do
        for dy = -1, 1 do
            local l = t.sq[key(ax + dx, ay + dy)]
            if l ~= nil then
                for i = 1, #l do
                    local d2 = HN.dist2(x, y, l[i].x, l[i].y)
                    if d2 <= bd then best, bd = l[i], d2 end
                end
            end
        end
    end
    if best ~= nil and now ~= nil then settle(best, now) end
    return best, best ~= nil and sqrt(bd) or nil
end
function Clear.near(x, y, now) return nearest(x, y, Clear.MERGE, now) end

function Clear.forget(c)
    local t = store()
    for k, l in pairs(t.sq) do
        for i = #l, 1, -1 do
            if l[i] == c then
                table.remove(l, i)
                t.n = t.n - 1
            end
        end
    end
end

function Clear.list()
    local out = {}
    for _, l in pairs(store().sq) do
        for i = 1, #l do out[#out + 1] = l[i] end
    end
    return out
end

function Clear.won(rec, x, y, n, now, own)
    if not Clear.ON or x == nil or n == nil or n <= 0 or not Store.ready() then return nil end
    now = now or HN.worldMinutes()
    local c = nearest(x, y, own and Clear.SAME or Clear.MERGE, now)
    if c == nil then
        local t = store()
        c = { x = floor(x), y = floor(y), n = 0, owed = 0, at = now, d = Clear.density(x, y), r = 0, bod = 0, laid = 0, tot = 0 }
        local k = key(floor(c.x / Clear.AREA), floor(c.y / Clear.AREA))
        if t.sq[k] == nil then t.sq[k] = {} end
        t.sq[k][#t.sq[k] + 1] = c
        t.n = t.n + 1
    end
    local add = min(n, max(0, room(c) - c.n))
    c.n, c.owed, c.tot = c.n + add, c.owed + add, c.tot + n
    c.bod, c.bat = min(Clear.BODIES, c.bod + n), now
    if rec ~= nil then c.who, c.hh = Store.fullName(rec), rec.hh end
    size(c)
    Clear.count.won, Clear.count.put = Clear.count.won + 1, Clear.count.put + n
    return c
end

function Clear.burnt(x, y, now, keep, own)
    local c = nearest(x, y, own and Clear.SAME or Clear.MERGE, now)
    keep = max(0, keep or 0)
    if c == nil or c.bod <= keep then return nil end
    c.burnt, c.bod = (c.burnt or 0) + c.bod - keep, keep
    return c
end

function Clear.noise(x, y, by, now)
    if by == nil or by <= 0 then return end
    local c, d = nearest(x, y, Clear.REACH + Clear.EDGE, now)
    if c == nil or d > c.r + Clear.EDGE then return end
    local back = min(c.n, by * Clear.DRAWN)
    c.n, c.owed = c.n - back, max(0, c.owed - back)
    size(c)
end

function Clear.share(x, y, now)
    if not Clear.ON then return 0 end
    local t = store()
    if t.n <= 0 then return 0 end
    now = now or HN.worldMinutes()
    local ax, ay = floor(x / Clear.AREA), floor(y / Clear.AREA)
    local best = 0
    for dx = -1, 1 do
        for dy = -1, 1 do
            local l = t.sq[key(ax + dx, ay + dy)]
            if l ~= nil then
                for i = 1, #l do
                    local c = l[i]
                    settle(c, now)
                    local d = sqrt(HN.dist2(x, y, c.x, c.y))
                    if Clear.from ~= nil and d < Clear.from then d = Clear.from end
                    local s = 0
                    if c.n >= 0.5 then
                        if d <= c.r then s = Clear.FULL
                        elseif d < c.r + Clear.EDGE then s = Clear.FULL * (1 - (d - c.r) / Clear.EDGE) end
                    end
                    if s > best then best = s end
                end
            end
        end
    end
    return best
end

function Clear.tidy(now)
    local t = store()
    if t.n <= 0 then return end
    local empty = {}
    for k, l in pairs(t.sq) do
        for i = #l, 1, -1 do
            local c = l[i]
            settle(c, now)
            if c.n < 0.5 then
                table.remove(l, i)
                t.n = t.n - 1
            end
        end
        if #l == 0 then empty[#empty + 1] = k end
    end
    for i = 1, #empty do t.sq[empty[i]] = nil end
    if t.n > Clear.MOST then
        local all = Clear.list()
        table.sort(all, function(a, b) return a.n < b.n end)
        for i = 1, #all - Clear.MOST do Clear.forget(all[i]) end
    end
end

local cursor = 0
local near = {}
Clear.told = {}

local function rnd(n)
    if Clear.rollHook ~= nil then return Clear.rollHook(n) end
    return ZombRand(n)
end
local function wild(z)
    if z == nil or z:isDead() or Body.isNpcBody(z) or z:isUseless() or z:isReanimatedPlayer() or z:getTarget() ~= nil then return false end
    if HN.Chase ~= nil and HN.Chase.isChasing(z) then return false end
    if z:hasModData() and z:getModData().HNTurned ~= nil then return false end
    if HN.Turned ~= nil and HN.Turned.who(z) ~= nil then return false end
    return true
end
local function theirs(zx, zy)
    local RT = HN.RT
    if RT == nil or RT.bodies == nil then return false end
    for _, b in pairs(RT.bodies) do
        if HN.dist2(zx, zy, b:getX(), b:getY()) <= Clear.KEEP * Clear.KEEP then return true end
    end
    return false
end
local function fell(z, sq)
    z:setHealth(0)
    z:Kill(nil)
    addBloodSplat(sq, 6 + rnd(8))
    return true
end
local function away(z)
    z:removeFromWorld()
    z:removeFromSquare()
    return true
end

local function about(px, py, now)
    local t = store()
    local ax, ay = floor(px / Clear.AREA), floor(py / Clear.AREA)
    local n = 0
    for dx = -2, 2 do
        for dy = -2, 2 do
            local l = t.sq[key(ax + dx, ay + dy)]
            if l ~= nil then
                for i = 1, #l do
                    local c = l[i]
                    settle(c, now)
                    local reach = c.r + Clear.LOADED
                    if c.owed >= 1 and HN.dist2(px, py, c.x, c.y) <= reach * reach then
                        n = n + 1
                        near[n] = c
                    end
                end
            end
        end
    end
    for i = n + 1, #near do near[i] = nil end
    return n
end

function Clear.step()
    if not Clear.ON or not Store.ready() then return 0 end
    if store().n <= 0 then return 0 end
    local p = getSpecificPlayer(0)
    if p == nil then return 0 end
    local px, py, now = p:getX(), p:getY(), HN.worldMinutes()
    local n = about(px, py, now)
    if n == 0 then return 0 end
    local zl = getCell():getZombieList()
    local done = 0
    for _ = 1, min(zl:size(), Clear.LOOK) do
        if cursor >= zl:size() then cursor = 0 end
        local z = zl:get(cursor)
        cursor = cursor + 1
        if wild(z) then
            local zx, zy = z:getX(), z:getY()
            local d2 = HN.dist2(zx, zy, px, py)
            local sq = z:getCurrentSquare()
            if sq ~= nil and d2 >= Clear.CLOSE * Clear.CLOSE and (d2 >= Clear.FAR * Clear.FAR or not sq:isCouldSee(0)) then
                for i = 1, n do
                    local c = near[i]
                    if c.owed >= 1 and HN.dist2(zx, zy, c.x, c.y) <= c.r * c.r then
                        if theirs(zx, zy) then break end
                        local body = c.bod >= 1 and c.laid < Clear.BODIES and d2 >= Clear.FAR * Clear.FAR
                        local ok
                        if body then ok = HN.tryOnce("clear.fell", fell, z, sq) else ok = HN.tryOnce("clear.away", away, z) end
                        if ok then
                            c.owed = c.owed - 1
                            done = done + 1
                            if body then
                                c.bod, c.laid, c.lat = c.bod - 1, c.laid + 1, now
                                Clear.count.laid = Clear.count.laid + 1
                            else
                                Clear.count.gone = Clear.count.gone + 1
                                cursor = max(0, cursor - 1)
                            end
                            if not Clear.told[c] then
                                Clear.told[c] = true
                                HN.log("the ground " .. tostring(c.who or "somebody") .. " cleared at " .. c.x .. "," .. c.y .. " is being made real: " .. floor(c.owed + 1.5) .. " of the dead to go, out to " .. floor(c.r + 0.5) .. " tiles")
                            end
                        end
                        break
                    end
                end
            end
        end
    end
    return done
end

function Clear.land(rec)
    local m = rec ~= nil and rec.hh ~= nil and HN.House ~= nil and #HN.House.members(rec.hh) or 1
    return Clear.LAND * sqrt(max(1, m))
end

function Clear.hookRound()
    local Cull = HN.Cull
    if Cull == nil or Cull.paper == nil or Clear.rounds then return false end
    Clear.rounds = true
    local paper = Cull.paper
    Cull.paper = function(id)
        local Pyre = HN.Pyre
        local burnt = Pyre ~= nil and Pyre.count ~= nil and Pyre.count.paper or 0
        Clear.from = Clear.land(Store.get(id))
        local ok, n = pcall(paper, id)
        Clear.from = nil
        if not ok then error(n, 0) end
        if n ~= nil and n > 0 then
            local rec = Store.get(id)
            if rec ~= nil and rec.home ~= nil then
                local now = HN.worldMinutes()
                Clear.won(rec, rec.home.x, rec.home.y, n, now, true)
                if Pyre ~= nil and Pyre.count ~= nil and (Pyre.count.paper or 0) > burnt then Clear.burnt(rec.home.x, rec.home.y, now, n, true) end
            end
        end
        return n
    end
    return true
end

Sched:add({ name = "clear.step", every = 2000, clock = "real", perNpc = false,
    fn = function() Clear.step() end, why = "the dead on ground somebody cleared far away are taken out as it loads, out of your sight; one compare while nothing is cleared" })
Events.OnGameStart.Add(function()
    Clear.told, cursor = {}, 0
    Clear.hookRound()
end)

return Clear
