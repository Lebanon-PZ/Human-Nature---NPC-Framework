-- HN_Cover.lua (tactics-plan.md stage T7): what stops a look or a bullet, and where to stand behind it.
--
-- What counts as cover is what the game's own line test says, the one every shot of ours goes by
-- (HN_Gun.line, LosUtil.lineClear): a wall, a shut door, a corner. A window is no cover. A car stops no
-- look, but somebody right behind one is hard to hit: half the shots end in the car (Cover.CAR).
--
-- Cover.find looks for the best place near by, against where somebody was last seen (nobody knows more
-- than that): a square they can't be seen on from there, with one next to it they can shoot from
-- (step out, shoot, step back). Behind a car both are the same square. It counts against a place that it
-- is far, that others of the enemy they know of look at it, that a friend has it, and that it is much
-- nearer to or further from the enemy than they want to be.
--
-- st.cov = the place in hand: { x, y (behind it), px, py (to shoot from), car, at, phase } (HN_Skirmish).
-- All numbers are Joe's to change.
--
-- Call rate: on demand, every few seconds at most for somebody who is being shot at or shoots: about 150
-- squares, four or five reads each for those with something solid beside them, and at most Cover.LINES
-- line tests. Nobody in a fight with guns: nothing.
--
-- Game calls (javap, 42.23): LosUtil.lineClear; IsoGridSquare.isBlockedTo, isVehicleIntersecting.

local HN = require "HumanNature/HN_Core"
local Body = require "HumanNature/HN_Body"
local Goals = require "HumanNature/HN_Goals"
local Gun = require "HumanNature/HN_Gun"

local Cover = {}
HN.Cover = Cover

Cover.ON = true
Cover.R = 7                -- looked for this far around them
Cover.LINES = 24           -- line tests for one search, at most
Cover.FAR, Cover.OFF = 0.55, 0.2 -- points against: each tile they have to go; each tile nearer or further than they want to be
Cover.SEEN = 5             -- against: one more of them looks at it
Cover.MATE = 3             -- against: a friend this near has it (within 1.5 tiles: not at all)
Cover.CARSIDE = 2.5        -- against: only a car
Cover.OPEN = 0.35          -- against: each tile of the way there in plain view (four looks along it)
Cover.DEAD = 5             -- no place with one of the dead this near
Cover.CAR = 0.5            -- so many of the shots at somebody behind a car hit the car
Cover.count = { asked = 0, lines = 0, car = 0 }

-- Could one be shot from the other? Squares, on one floor.
function Cover.clear(x0, y0, x1, y1, z)
    Cover.count.lines = Cover.count.lines + 1
    local r = tostring(LosUtil.lineClear(getCell(), math.floor(x0), math.floor(y0), z, math.floor(x1), math.floor(y1), z, false))
    return r ~= "Blocked" and r ~= "ClearThroughClosedDoor"
end

local AX, AY = { 1, -1, 0, 0 }, { 0, 0, 1, -1 }
-- Something solid on that side of this square: a wall, a shut door, furniture? Or a car.
local function solid(cell, sq, x, y, z, dx, dy)
    local o = cell:getGridSquare(x + dx, y + dy, z)
    if o == nil then return false, false end
    if o:isVehicleIntersecting() == true then return false, true end
    return sq:isBlockedTo(o) == true or not Body.isStandable(o), false
end

-- foes: { { x, y } ... }, the first is the one it is about. want: how far from them they would like to be.
-- o: { r = how far to look, mates = { { x, y } ... }, hide = true: only out of sight, nothing to shoot from }.
-- Returns a place, or nil.
function Cover.find(body, rec, st, foes, want, now, o)
    if not Cover.ON or foes[1] == nil then return nil end
    o = o or {}
    Cover.count.asked = Cover.count.asked + 1
    local cell, z = getCell(), math.floor(body:getZ())
    local bx, by = body:getX(), body:getY()
    local fx, fy = math.floor(bx), math.floor(by)
    local ex, ey, r = foes[1].x, foes[1].y, o.r or Cover.R
    local list = {}
    for ox = -r, r do
        for oy = -r, r do
            local d = math.sqrt(ox * ox + oy * oy)
            if d <= r then
                local x, y = fx + ox, fy + oy
                local sq = cell:getGridSquare(x, y, z)
                if sq ~= nil and Body.isStandable(sq) then
                    -- (the side, or the two sides, the enemy is on)
                    local dx, dy = ex - x - 0.5, ey - y - 0.5
                    local l = math.max(0.1, math.sqrt(dx * dx + dy * dy))
                    local wall, car = false, false
                    if l > 2.5 then
                        for i = 1, 4 do
                            if (AX[i] * dx + AY[i] * dy) / l > 0.35 then
                                local s, c = solid(cell, sq, x, y, z, AX[i], AY[i])
                                wall, car = wall or s, car or c
                            end
                        end
                    end
                    if wall or car then
                        local v = -d * Cover.FAR - math.abs(l - want) * Cover.OFF - (wall and 0 or Cover.CARSIDE)
                        for i = 1, o.mates ~= nil and #o.mates or 0 do
                            local m = HN.dist2(x + 0.5, y + 0.5, o.mates[i].x, o.mates[i].y)
                            if m < 2.25 then v = nil break elseif m < 9 then v = v - Cover.MATE end
                        end
                        if v ~= nil and Goals.zombieNear(st, now, x, y, Cover.DEAD) then v = nil end
                        if v ~= nil and st.covBad ~= nil and now < st.covBad.till and HN.dist2(x, y, st.covBad.x, st.covBad.y) < 4 then v = nil end
                        if v ~= nil then list[#list + 1] = { x = x, y = y, v = v, car = not wall, sq = sq } end
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b) if a.v ~= b.v then return a.v > b.v end if a.x ~= b.x then return a.x < b.x end return a.y < b.y end)
    local best, left = nil, Cover.LINES
    for i = 1, #list do
        local c = list[i]
        if left <= 0 or best ~= nil and c.v <= best.v then break end -- (none of the rest can be better)
        if not c.car then
            left = left - 1
            if Cover.clear(ex, ey, c.x, c.y, z) then c.v = nil end
        else c.px, c.py = c.x, c.y end
        -- (from where do they shoot? A step to the side of it)
        if c.v ~= nil and not c.car and not o.hide then
            local pv = nil
            for k = 1, 4 do
                local px, py = c.x + AX[k], c.y + AY[k]
                local p = cell:getGridSquare(px, py, z)
                if left > 0 and p ~= nil and Body.isStandable(p) and not c.sq:isBlockedTo(p) then
                    left = left - 1
                    if Cover.clear(px, py, ex, ey, z) then
                        local v = -math.sqrt(HN.dist2(px + 0.5, py + 0.5, ex, ey)) * 0.05
                        if pv == nil or v > pv then pv, c.px, c.py = v, px, py end
                    end
                end
            end
            if pv == nil then c.v = nil end -- (well hidden, and of no use to shoot from: whoever asks wants to shoot)
        end
        if c.v ~= nil then
            for k = 2, math.min(#foes, 4) do
                if left > 0 then
                    left = left - 1
                    if Cover.clear(foes[k].x, foes[k].y, c.x, c.y, z) then c.v = c.v - Cover.SEEN end
                end
            end
            -- (how much of the way there is in plain view?)
            local far = math.sqrt(HN.dist2(bx, by, c.x + 0.5, c.y + 0.5))
            if far > 2 then
                for k = 1, 3 do
                    if left > 0 then
                        left = left - 1
                        if Cover.clear(ex, ey, bx + (c.x + 0.5 - bx) * k / 4, by + (c.y + 0.5 - by) * k / 4, z) then c.v = c.v - far / 3 * Cover.OPEN end
                    end
                end
            end
            if best == nil or c.v > best.v then best = c end
        end
    end
    if best == nil then return nil end
    return { x = best.x + 0.5, y = best.y + 0.5, z = z, px = best.px ~= nil and best.px + 0.5 or nil, py = best.py ~= nil and best.py + 0.5 or nil, car = best.car or nil, v = best.v, at = now, phase = "to" }
end

-- A car between the two, right in front of the one shot at?
function Cover.behindCar(x0, y0, x1, y1, z)
    local dx, dy = x0 - x1, y0 - y1
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 2.5 then return false end
    local cell = getCell()
    for k = 1, 2 do
        local sq = cell:getGridSquare(math.floor(x1 + dx / l * k), math.floor(y1 + dy / l * k), z)
        if sq ~= nil and sq:isVehicleIntersecting() == true then return true end
    end
    return false
end
-- A shot at a person that would hit: does it end in the car? (HN_Gun, once a shot)
Gun.stopHook = function(body, target)
    if not Cover.ON or not Cover.behindCar(body:getX(), body:getY(), target:getX(), target:getY(), math.floor(target:getZ())) then return nil end
    if ZombRand(1000) >= Cover.CAR * 1000 then return nil end
    Cover.count.car = Cover.count.car + 1
    return "it hits the car"
end

function Cover.reset() for k in pairs(Cover.count) do Cover.count[k] = 0 end end

return Cover
