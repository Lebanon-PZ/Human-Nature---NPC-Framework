-- HN_Bury.lua (land-and-graves-plan.md): they bury their own.
--
-- Joe (2026-12-25): "bury dead survivors". When somebody dies, those who were close to them, or who lived
-- with them, do not leave them lying.
--
--  * Who (Bury.cares): those who know of the death (HN_Folk: they saw it, were near, or heard) and were
--    close, or shared a home. Never a stranger, never somebody who held a lot against them.
--  * When: by day, sound enough, a while after it happened (Bury.CALM), no zombies about where they
--    lie or where the grave is to be, no hunger or thirst that presses.
--  * A grave is the game's own (ISEmptyGraves: two squares of natural ground outside, nothing on them; the
--    same pictures and data, so you can open or use it like yours). It wants something to dig a grave with (the
--    game's DIG_GRAVE tag). Who has none looks for one while stocking up (HN_Stock).
--  * Where (Bury.site): beside an earlier grave of theirs; else near home, not against the house;
--    else near where they lie.
--  * Digging 150 ticks, lowering them in 300, filling it in 150 (the game's). The body is dragged, as
--    HN_Zone does it on its way to the dump. What they had on them, but for their clothes, is laid
--    beside the grave: nobody buries a rifle, and you may want it.
--  * Others who cared and are near come and stand there ("mourn"), and one of them says a few words.
--  * Your friends do it while you stay near; walk on, and they come with you.
--  * After Bury.DAYS days they let it be. A body that is gone (you took it, it got up) is no longer looked for.
--  * Far away (Bury.paper): the trace of a body (HN_Trace) becomes the trace of a grave, by somebody who
--    cared and is at home within reach.
--
-- For HN_Zone (the dump): HN.Bury.keeps(corpse) says that somebody means to bury this one.
--
-- Where it lives: the save root's "unburied" (list: { id, name, x, y, z, at, skin, hair, hh, hx, hy,
-- g = { x, y, n } the grave dug for them }) and "graves" (list: { x, y, n, name, at }). On the corpse: its
-- ModData HNDead = their id. On an entry of what they carry: gv = true (it digs a grave).
--
-- Call rate: the score when the picker thinks (on news, every 10 game minutes): one compare while
-- nobody lies unburied; else a few for each. Choosing the ground: once a grave, at most 29 x 29
-- squares near home. At it: one step a game second; dragging: four times a second. Far away: once a game hour one
-- compare, and a pass over the traces while somebody lies unburied out there.
--
-- Game calls (javap, 42.23): IsoGridSquare.getDeadBodys, removeCorpse, addCorpse, getSpecialObjects;
-- IsoDeadBody.getHumanVisual, setX, setY, invalidateRenderChunkLevel; ISEmptyGraves.setInfo,
-- shovelledFloorCanDig; GraveHelper.updateGrave; ISFillGrave.changeSprite.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local RT = require "HumanNature/HN_Runtime"
local Sched = require "HumanNature/HN_Sched"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Places = require "HumanNature/HN_Places"
local Carry = require "HumanNature/HN_Carry"
local Pack = require "HumanNature/HN_Pack"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Flee = require "HumanNature/HN_Flee"
local Meal = require "HumanNature/HN_Meal"
local Bond = require "HumanNature/HN_Bond"
local Party = require "HumanNature/HN_Party"
local Talk = require "HumanNature/HN_Talk"
local Trace = require "HumanNature/HN_Trace"
local Fire = require "HumanNature/HN_Fire"
local Cull = require "HumanNature/HN_Cull"

local Bury = {}
HN.Bury = Bury

Bury.ON = true
Bury.CALM = 30             -- game minutes after it happened
Bury.DAYS = 4
Bury.MOST = 30             -- kept, at most
Bury.SCORE = 24            -- under Peckish (30), over stocking up without a rush
Bury.MOURN = 25
Bury.R = 70                -- they lie this near, or it is left
Bury.HOME_R = 60           -- home this near to where they lie: buried at home
Bury.DAY = { 7, 20 }
Bury.HP = 60
Bury.HATED = -10           -- trust under this: not by them, whoever they lived with
Bury.TICKS = { dig = 150, lower = 300, fill = 150 }
Bury.WORDS_MS = 12000
Bury.REST_MIN = 90
Bury.NEAR = 6              -- a home grave is dug this far from home, or further ...
Bury.FAR = 14              -- ... to this
Bury.DIRTY = 2             -- (the game's FBORenderChunk.DIRTY_CORPSE)
Bury.PAPER_R = 200
Bury.SPRITE = { "location_community_cemetary_01_33", "location_community_cemetary_01_32", "location_community_cemetary_01_34", "location_community_cemetary_01_35" } -- (ISWorldObjectContextMenu.onDigGraves)
Bury.drag = {}             -- id -> { body, dead, e, at }
Bury.now = {}              -- dead id -> { x, y, by, words } a grave people stand at
Bury.count = { dug = 0, buried = 0, mourned = 0, paper = 0 }
Stock.PULL.shovel, Stock.WORDS.shovel, Stock.ENOUGH.shovel = 0.6, "a shovel for a grave", 1
Stock.KINDS[#Stock.KINDS + 1] = "shovel"

local floor = math.floor
local function name(rec) return Store.fullName(rec) end
local function list(k) local t = Store.houses(k) if t.list == nil then t.list = {} end return t.list end
function Bury.dead() return list("unburied") end
function Bury.graves() return list("graves") end
local function rest(rec, min) rec.gNo = rec.gNo or {} rec.gNo.bury = Places.now() + min end
local function away(rec) return rec.party ~= nil and rec.party.lost == nil end

---------------------------------------------------------------------------
-- Who lies there, and who cares
---------------------------------------------------------------------------

function Bury.fell(rec, x, y, z)
    local l = Bury.dead()
    for i = 1, #l do if l[i].id == rec.id then return end end
    l[#l + 1] = { id = rec.id, name = name(rec), x = floor(x), y = floor(y), z = z, at = Places.now(), skin = rec.skin, hair = rec.hair, hh = rec.hh,
        hx = rec.home ~= nil and rec.home.x or nil, hy = rec.home ~= nil and rec.home.y or nil }
    while #l > Bury.MOST do table.remove(l, 1) end
end
local die = RT.die
RT.die = function(rec, why)
    local body = RT.bodies[rec.id]
    if Bury.ON and body ~= nil and body:getCurrentSquare() ~= nil then HN.tryOnce("bury.fell", Bury.fell, rec, body:getX(), body:getY(), floor(body:getZ())) end
    return die(rec, why)
end
-- Lying somewhere for another reason: HN_Trace made the body, or they had got up and were put down.
function Bury.lies(id, n, skin, hair, hh, home, x, y, z)
    local l = Bury.dead()
    for i = #l, 1, -1 do if l[i].id == id then table.remove(l, i) end end
    l[#l + 1] = { id = id, name = n, x = floor(x), y = floor(y), z = floor(z or 0), at = Places.now(), skin = skin, hair = hair, hh = hh, hx = home ~= nil and home.x or nil, hy = home ~= nil and home.y or nil }
    while #l > Bury.MOST do table.remove(l, 1) end
end
function Bury.drop(e, why)
    local l = Bury.dead()
    for i = #l, 1, -1 do if l[i] == e then table.remove(l, i) end end
    if why ~= nil then HN.log(e.name .. " will not be buried: " .. why) end
end

function Bury.cares(rec, e)
    local knows, close = false, false
    for _, g in ipairs(rec.gone or {}) do if g.id == e.id then knows, close = true, g.close == true end end
    if not knows then return false end
    return (close or e.hh ~= nil and e.hh == rec.hh) and Bond.trust(rec, e.id) > Bury.HATED
end

-- Their corpse, looked for where it should be: nil when it is not there, and whether the ground is loaded.
function Bury.corpse(e)
    local best, loaded = nil, true
    for dx = -2, 2 do
        for dy = -2, 2 do
            local sq = getCell():getGridSquare(e.x + dx, e.y + dy, e.z)
            if sq == nil then loaded = false else
                local l = sq:getDeadBodys()
                for i = 0, l:size() - 1 do
                    local d = l:get(i)
                    local id = d:hasModData() and d:getModData().HNDead or nil
                    if id == e.id then return d, true end
                    if best == nil and id == nil and not d:isAnimal() then
                        local v = d:getHumanVisual()
                        if v ~= nil and v:getSkinTexture() == e.skin and (e.hair == nil or v:getHairModel() == e.hair) then best = d end
                    end
                end
            end
        end
    end
    if best ~= nil then best:getModData().HNDead = e.id end
    return best, loaded
end
-- Does somebody mean to bury this one? (for whoever clears bodies away)
function Bury.keeps(corpse)
    local l = Bury.ON and Bury.dead() or {}
    if #l == 0 then return false end
    for i = 1, #l do
        local e = l[i]
        if math.abs(corpse:getX() - e.x) <= 3 and math.abs(corpse:getY() - e.y) <= 3 and Bury.corpse(e) == corpse then
            for _, r in pairs(Store.records()) do if Bury.cares(r, e) then return true end end
        end
    end
    return false
end

-- The one this person would see to now, or nil.
function Bury.whom(rec, st, x, y)
    local now, best, bestD = Places.now(), nil, nil
    for _, e in ipairs(Bury.dead()) do
        local d = HN.dist2(x, y, e.x, e.y)
        if now - e.at >= Bury.CALM and d <= Bury.R * Bury.R and (e.by == nil or e.by == rec.id or now - (e.byAt or 0) > 20) and Bury.cares(rec, e)
            and Flee.dangerOn(rec, st, Flee.worldMinutes(), e.z, e.x, e.y, e.x, e.y, 10) == nil and (bestD == nil or d < bestD) then best, bestD = e, d end
    end
    return best
end
-- Once a game day's worth of waiting is enough: old ones are let go of.
function Bury.tidy()
    local l, now = Bury.dead(), Places.now()
    for i = #l, 1, -1 do if now - l[i].at > Bury.DAYS * 1440 then table.remove(l, i) end end
end

---------------------------------------------------------------------------
-- The shovel
---------------------------------------------------------------------------

local readHook = Carry.readHook
Carry.readHook = function(item, e)
    readHook(item, e)
    if Bury.ON and item:hasTag(ItemTag.DIG_GRAVE) then e.gv = true end
end
local spare = Fire.spare
Fire.spare = function(e) return not e.gv and spare(e) end
function Bury.shovel(rec) return Carry.best(rec, function(e) return e.gv and 1 or nil end) end
local function mournsAny(rec)
    for _, e in ipairs(Bury.dead()) do if Bury.cares(rec, e) then return true end end
    return false
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Bury.ON or #Bury.dead() == 0 or not item:hasTag(ItemTag.DIG_GRAVE) or Bury.shovel(rec) ~= nil or not mournsAny(rec) then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    return not (sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil) -- (a player's own house: theirs)
end
local have = Stock.have
Stock.have = function(rec)
    local h = have(rec)
    if Bury.ON and #Bury.dead() > 0 and mournsAny(rec) then h.shovel = Bury.shovel(rec) ~= nil and 5 or 0 end
    return h
end

---------------------------------------------------------------------------
-- The grave
---------------------------------------------------------------------------

-- On something you marked in a base, or so near the dump that it could not be burnt any more?
local function marked(x, y)
    for _, b in pairs(HN.Base ~= nil and HN.Base.all() or {}) do
        for _, p in ipairs(b.parts or {}) do
            if p.k == "dump" and math.abs(p.x - x) <= 9 and math.abs(p.y - y) <= 9 then return true end
            if p.x2 ~= nil and x >= p.x and x <= p.x2 and y >= p.y and y <= p.y2 then return true end
        end
    end
    return false
end
local function natural(sq)
    local f = sq:getFloor()
    local t = f ~= nil and f:getTextureName() or nil
    return t ~= nil and (string.find(t, "floors_exterior_natural", 1, true) == 1 or string.find(t, "blends_natural_01", 1, true) == 1)
end
local function good(sq)
    return sq ~= nil and sq:getZ() == 0 and sq:isOutside() and HN.Body.isStandable(sq) and natural(sq) and sq:getSpecialObjects():size() == 0 and sq:getDeadBodys():size() == 0
        and not sq:isVehicleIntersecting() and ISEmptyGraves.shovelledFloorCanDig(sq) and (SFarmingSystem == nil or SFarmingSystem.instance:getLuaObjectAt(sq:getX(), sq:getY(), 0) == nil)
end
-- The two squares of a grave: the one it is named by, and the one north or west of it.
function Bury.squares(g)
    local c = getCell()
    return c:getGridSquare(g.x, g.y, 0), c:getGridSquare(g.n and g.x or g.x - 1, g.n and g.y - 1 or g.y, 0)
end
local function fits(g)
    local a, b = Bury.squares(g)
    if not good(a) or not good(b) then return false end
    for dx = -2, 1 do -- (not right against a house)
        for dy = -2, 1 do
            local s = getCell():getGridSquare(g.x + dx, g.y + dy, 0)
            if s == nil or s:isInARoom() then return false end
        end
    end
    return true
end
-- Where to dig: { x, y, n } or nil.
function Bury.site(rec, e)
    local hx, hy = e.hx or rec.home ~= nil and rec.home.x or nil, e.hy or rec.home ~= nil and rec.home.y or nil
    local home = hx ~= nil and HN.dist2(hx, hy, e.x, e.y) <= Bury.HOME_R * Bury.HOME_R
    local cx, cy, from, to = e.x, e.y, 2, 10
    if home then cx, cy, from, to = hx, hy, Bury.NEAR, Bury.FAR end
    local by = nil
    for _, g in ipairs(Bury.graves()) do if HN.dist2(g.x, g.y, cx, cy) <= (to + 8) * (to + 8) then by = g end end
    if by ~= nil then cx, cy, from, to = by.x, by.y, 2, 8 end
    local best, bestV = nil, nil
    for dx = -to, to do
        for dy = -to, to do
            local far = math.max(math.abs(dx), math.abs(dy))
            if far >= from then
                local d = dx * dx + dy * dy
                if bestV == nil or d < bestV then
                    local want = by ~= nil and by.n == true
                    for k = 1, 2 do
                        local g = { x = cx + dx, y = cy + dy, n = (k == 1) == want or nil }
                        if not marked(g.x, g.y) and not marked(g.n and g.x or g.x - 1, g.n and g.y - 1 or g.y) and fits(g) then best, bestV = g, d break end
                    end
                end
            end
        end
    end
    return best
end

-- A grave dug there: the game's own two halves.
function Bury.dig(g, tool)
    local a, b = Bury.squares(g)
    if not fits(g) then return false end
    local bo = ISEmptyGraves:new(Bury.SPRITE[1], Bury.SPRITE[2], Bury.SPRITE[3], Bury.SPRITE[4], tool)
    bo:setInfo(a, g.n == true, Bury.SPRITE[g.n and 3 or 1], getWorld():getCell(), "sprite1")
    bo:setInfo(b, g.n == true, Bury.SPRITE[g.n and 4 or 2], getWorld():getCell(), "sprite2")
    Bury.count.dug = Bury.count.dug + 1
    return Bury.half(a) ~= nil
end
function Bury.half(sq)
    local l = sq ~= nil and sq:getSpecialObjects() or nil
    for i = 0, l ~= nil and l:size() - 1 or -1 do if l:get(i):getName() == "EmptyGraves" then return l:get(i) end end
    return nil
end
function Bury.fill(g)
    local a, b = Bury.squares(g)
    if a == nil or b == nil then return false end
    ISFillGrave.changeSprite(ISFillGrave, a)
    ISFillGrave.changeSprite(ISFillGrave, b)
    return true
end

---------------------------------------------------------------------------
-- The body
---------------------------------------------------------------------------

-- (A corpse knows two squares: "current", which getSquare gives, and "square", off whose list it is taken
-- when it is moved. addCorpse sets neither. With only the first set it stays listed on every square of
-- the way, and the save makes a corpse of each.)
local function move(dead, sq, x, y)
    if dead:getSquare() ~= sq then
        dead:getSquare():removeCorpse(dead, true)
        dead:setX(x) dead:setY(y) dead:setZ(sq:getZ())
        sq:addCorpse(dead, true)
        if HN.Missed ~= nil then HN.Missed.moved(dead, x, y, sq:getZ()) end
        dead:setCurrent(sq)
        dead:setSquare(sq)
    else
        dead:setX(x) dead:setY(y)
        dead:invalidateRenderChunkLevel(Bury.DIRTY)
    end
end
Bury.move = move -- (HN_Pyre)
-- Four times a second while somebody drags one: it comes after them.
function Bury.pull(now)
    for id, q in pairs(Bury.drag) do
        local b, dead = q.body, q.dead
        if HN.RT.bodies[id] ~= b or dead:getSquare() == nil then Bury.drag[id] = nil
        elseif now - q.at >= 250 then
            q.at = now
            local dx, dy = dead:getX() - b:getX(), dead:getY() - b:getY()
            local d = math.sqrt(dx * dx + dy * dy)
            if d > 0.95 then
                local x, y = b:getX() + dx / d * 0.9, b:getY() + dy / d * 0.9
                local sq = getCell():getGridSquare(floor(x), floor(y), floor(b:getZ()))
                if sq ~= nil then
                    move(dead, sq, x, y)
                    q.e.x, q.e.y, q.e.z = floor(x), floor(y), floor(b:getZ())
                end
            end
        end
    end
end
-- What they had on them, but for their clothes, beside the grave. How many things.
function Bury.things(dead, sq)
    local c = dead:getContainer()
    local l, out = c ~= nil and c:getItems() or nil, {}
    for i = 0, l ~= nil and l:size() - 1 or -1 do
        local item = l:get(i)
        if not instanceof(item, "Clothing") then out[#out + 1] = item end
    end
    for i = 1, #out do
        c:DoRemoveItem(out[i])
        sq:AddWorldInventoryItem(out[i], 0.2 + 0.15 * HN.mod(i, 5), 0.2 + 0.12 * HN.mod(i, 6), 0)
    end
    return #out
end

---------------------------------------------------------------------------
-- The goal
---------------------------------------------------------------------------

local function day() local h = HN.hourOfDay() return h >= Bury.DAY[1] and h < Bury.DAY[2] end
function Bury.score(rec, st, nowMin, x, y)
    if not Bury.ON or st == nil or st.asleep or #Bury.dead() == 0 or not day() then return 0 end
    if rec.gNo ~= nil and rec.gNo.bury ~= nil and nowMin < rec.gNo.bury then return 0 end
    if Bury.shovel(rec) == nil or Health.overall(rec) < Bury.HP or HN.Form.bad(rec) then return 0 end
    local e = Bury.whom(rec, st, x, y)
    if e == nil then return 0 end
    return math.max(0, Bury.SCORE - HN.Weather.putOff(rec, st) / 2 - 3 * Needs.level(rec, "fatigue"))
end

local function letGo(rec) Bury.drag[rec.id] = nil end
-- Work with their hands for so many ticks beside (x, y): true when it is done.
local function work(body, rec, st, g, now, what, x, y, move, tool, sound)
    if g.till == nil then
        body:faceLocationF(x + 0.5, y + 0.5)
        g.till, g.what = now + Bury.TICKS[what] / 48 * 1000, what
        if Meal.start(body, rec, st, tool ~= nil and { move = move, tool = instanceItem(tool.t) } or { move = move, keep = true }, now) then g.mealOf = st end
        if sound ~= nil then g.soundId, g.soundBody = HN.tryOnce("bury.sound", function() return body:getEmitter():playSound(sound) end), body end
        return false
    end
    if now < g.till then return false end
    g.till = nil
    Goals.stopUse(g)
    return true
end
-- Beside a grave: a free square next to one of its halves that is not the grave.
function Bury.beside(g, fx, fy)
    local a, b = Bury.squares(g)
    if a == nil or b == nil then return nil end
    local best, bx, by = nil, nil, nil
    for _, s in ipairs({ a, b }) do
        for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
            local q = getCell():getGridSquare(s:getX() + d[1], s:getY() + d[2], 0)
            if q ~= nil and q ~= a and q ~= b and HN.Body.isStandable(q) and Bury.half(q) == nil then
                local v = HN.dist2(q:getX() + 0.5, q:getY() + 0.5, fx, fy)
                if best == nil or v < best then best, bx, by = v, q:getX(), q:getY() end
            end
        end
    end
    return bx, by
end

function Bury.own(body, rec, st, g, now)
    local x, y = body:getX(), body:getY()
    local function over(text, min)
        letGo(rec)
        if g.e ~= nil then g.e.by = nil end
        rest(rec, min or Bury.REST_MIN)
        return name(rec) .. " " .. text
    end
    if Goals.zombieNear(st, now, x, y, Goals.SAFE_R) then return over("leaves the dead for now: a zombie is about", 30) end
    if not day() then return over("leaves the grave for the morning") end
    local e = g.e
    if e == nil then
        e = Bury.whom(rec, st, x, y)
        if e == nil then return over("has nobody left to bury", 30) end
        g.e = e
    end
    e.by, e.byAt = rec.id, Places.now()
    local tool = Bury.shovel(rec)
    if tool == nil then return over("has nothing to dig with") end
    -- a grave
    if e.g ~= nil and (Bury.squares(e.g)) ~= nil then
        local h = Bury.half((Bury.squares(e.g)))
        local shut = h ~= nil and ISEmptyGraves.isGraveFilledIn(h)
        if e.inn and (h == nil or shut) then e.full = true -- (you have filled it in for them)
        elseif h == nil or shut then e.g = nil end -- (it is gone, or closed with nobody in it: another)
    end
    if e.g == nil and g.site == nil then
        local dead, loaded = Bury.corpse(e)
        if dead == nil then
            if loaded then Bury.drop(e, "the body is gone") g.e = nil return over("finds nobody lying there any more", 30) end
            return over("can't see where they lie", 30)
        end
        g.site = Bury.site(rec, e)
        if g.site == nil then return over("finds no ground for a grave", 360) end
        HN.log(name(rec) .. " will bury " .. e.name .. " at " .. g.site.x .. "," .. g.site.y)
    end
    local at = e.g or g.site
    local function toGrave()
        if g.bx == nil then g.bx, g.by = Bury.beside(at, x, y) end
        if g.bx == nil then return false end
        return Cull.to(body, rec, st, g, g.bx, g.by, 0, 1.3)
    end
    if e.g == nil then
        local there = g.till ~= nil or toGrave()
        if there == false then return over("can't get to the spot for the grave") end
        if there == nil or not work(body, rec, st, g, now, "dig", at.x, at.y, "dig", tool, "Shoveling") then return nil end
        if not Bury.dig(at, instanceItem(tool.t)) then g.site, g.bx = nil, nil return over("can't dig there") end
        e.g, g.site, g.bx = at, nil, nil
        HN.log(name(rec) .. " has dug a grave for " .. e.name)
        return nil
    end
    if not e.inn then
        local d = Bury.drag[rec.id]
        if d == nil then
            local dead, loaded = Bury.corpse(e)
            if dead == nil then
                if loaded then Bury.drop(e, "the body is gone") g.e = nil return over("finds nobody lying there any more", 30) end
                return over("can't see where they lie", 30)
            end
            local sx, sy = Places.standBeside(e.x, e.y, e.z, x, y)
            local there = false
            if sx ~= nil then there = Cull.to(body, rec, st, g, sx, sy, e.z, 1.6) end
            if there == false then return over("can't get to the body") end
            if there == nil then return nil end
            g.bx = nil
            for oid, q in pairs(HN.Zone ~= nil and HN.Zone.drag or {}) do if q.dead == dead and oid ~= rec.id then return over("finds somebody else at the body", 30) end end
            local you = getSpecificPlayer(0)
            if you ~= nil and you:isDraggingCorpse() and HN.dist2(you:getX(), you:getY(), dead:getX(), dead:getY()) <= 4 then return over("leaves it to you", 30) end
            if not g.held then g.held = true Talk.say(rec.id, body, Talk.wording("burycarry", Talk.manner(rec, st))) end
            Bury.drag[rec.id] = { body = body, dead = dead, e = e, at = now }
            HN.log(name(rec) .. " takes hold of " .. e.name)
            return nil
        end
        local there = g.till ~= nil or toGrave()
        if there == false then return over("can't get to the grave") end
        if there == nil or not work(body, rec, st, g, now, "lower", at.x, at.y, "lootlow") then return nil end
        letGo(rec)
        local dead, sq = d.dead, body:getCurrentSquare()
        if dead:getSquare() == nil then Bury.drop(e, "the body is gone") g.e = nil return over("has lost the body", 30) end
        local n = HN.tryOnce("bury.things", Bury.things, dead, sq) or 0
        GraveHelper.updateGrave(Bury.half((Bury.squares(at))))
        dead:getSquare():removeCorpse(dead, false)
        e.inn = true
        Bury.now[e.id] = { x = at.x, y = at.y, by = rec.id }
        for id in pairs(HN.RT.bodies) do local r = Store.get(id) if r ~= nil and id ~= rec.id and Bury.cares(r, e) then Goals.news(id) end end
        HN.log(name(rec) .. " lays " .. e.name .. " in the grave" .. (n > 0 and "; " .. n .. " of their things lie beside it" or ""))
        return nil
    end
    if not e.full then
        local there = g.till ~= nil or toGrave()
        if there == false then return over("can't get to the grave") end
        if there == nil or not work(body, rec, st, g, now, "fill", at.x, at.y, "dig", tool, "Shoveling") then return nil end
        Bury.fill(at)
        e.full = true
        Bury.now[e.id] = { x = at.x, y = at.y, by = rec.id, till = now + Bury.WORDS_MS }
        Bury.graves()[#Bury.graves() + 1] = { x = at.x, y = at.y, n = at.n, name = e.name, at = Places.now() }
        while #Bury.graves() > 200 do table.remove(Bury.graves(), 1) end
        Bury.count.buried = Bury.count.buried + 1
        Talk.say(rec.id, body, Talk.wording("burywords", Talk.manner(rec, st)))
        return nil
    end
    -- a moment there
    local w = Bury.now[e.id]
    if w ~= nil and w.till ~= nil and now < w.till then return nil end
    Bury.now[e.id] = nil
    Bury.drop(e)
    g.e = nil
    Bury.eased(rec)
    return name(rec) .. " has buried " .. e.name
end
-- It helps, a little, to have done it.
function Bury.eased(rec)
    if HN.Moment ~= nil then HN.Moment.note(rec, "buried") end
    if HN.Mood ~= nil then HN.tryOnce("bury.mood", HN.Mood.strain, rec, -15) end
end

Goals.add({
    name = "bury", word = "the dead", keep = 10, restMin = Bury.REST_MIN,
    score = Bury.score,
    setOut = function() return "goes to bury somebody" end,
    own = Bury.own,
    ownStop = function(g) g.till = nil if g.who ~= nil then Bury.drag[g.who] = nil end end,
})
local own = Goals.byName.bury.own
Goals.byName.bury.own = function(body, rec, st, g, now) g.who = rec.id return own(body, rec, st, g, now) end

-- Those who cared, near by: they come and stand there.
local function graveside(rec, x, y)
    for id, w in pairs(Bury.now) do
        local st = HN.RT.walk[w.by]
        if (st == nil or st.goal == nil or st.goal.name ~= "bury") and w.by ~= rec.id then w = nil Bury.now[id] = nil return nil end -- (whoever was at it is gone: somebody else goes on)
        if w.by ~= rec.id and HN.dist2(x, y, w.x, w.y) <= 1600 then
            for _, e in ipairs(Bury.dead()) do if e.id == id and Bury.cares(rec, e) then return w, e end end
        end
    end
    return nil
end
Goals.add({
    name = "mourn", word = "the grave", keep = 10,
    score = function(rec, st, nowMin, x, y)
        if not Bury.ON or st == nil or st.asleep or not day() or rec.gNo ~= nil and rec.gNo.mourn ~= nil and nowMin < rec.gNo.mourn then return 0 end
        for _ in pairs(Bury.now) do return graveside(rec, x, y) ~= nil and Bury.MOURN or 0 end
        return 0
    end,
    setOut = function() return "goes to the grave" end,
    own = function(body, rec, st, g, now)
        local w, e = graveside(rec, body:getX(), body:getY())
        if w == nil or now - (g.since or now) > 120000 then
            rec.gNo = rec.gNo or {}
            rec.gNo.mourn = Places.now() + 60
            if g.stood then Bury.eased(rec) Bury.count.mourned = Bury.count.mourned + 1 return name(rec) .. " has stood at the grave" end
            return name(rec) .. " leaves the grave"
        end
        g.since = g.since or now
        if g.stood then
            body:faceLocationF(w.x + 0.5, w.y + 0.5)
            if w.till ~= nil and not w.said and now > w.till - Bury.WORDS_MS / 2 then
                w.said = true
                Talk.say(rec.id, body, Talk.wording("burymourn", Talk.manner(rec, st)))
            end
            return nil
        end
        if g.sx == nil then
            local f = HN.Body.freeNear(w.x + ZombRand(3) + 1, w.y + ZombRand(3) - 1, 0)
            if f == nil then return name(rec) .. " leaves the grave" end
            g.sx, g.sy = f:getX(), f:getY()
        end
        local there = Cull.to(body, rec, st, g, g.sx, g.sy, 0, 1.5)
        if there == false then return name(rec) .. " can't get to the grave" end
        if there then g.stood = true end
        return nil
    end,
})

-- With you, or with another: only while the one in front stays where they are, and near.
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if (goal.name == "bury" or goal.name == "mourn") and away(rec) then
        if Party.moving(rec.party.w, HN.now()) then return false end
        local front, body = Party.front(rec.party.w), HN.RT.bodies[rec.id]
        return front ~= nil and body ~= nil and HN.dist2(front:getX(), front:getY(), body:getX(), body:getY()) <= 900
    end
    if may ~= nil then return may(rec, st, goal) end
end

---------------------------------------------------------------------------
-- Far away
---------------------------------------------------------------------------

function Bury.paper(id)
    if not Bury.ON or not Trace.ON or HN.RT.bodies[id] ~= nil or not day() then return nil end
    local rec = Store.get(id)
    if rec == nil or rec.gone == nil or rec.pp ~= nil or rec.x == nil or Needs.asleep(rec) or Health.overall(rec) < Bury.HP then return nil end
    local l, now = Trace.list(), Places.now()
    for i = 1, #l do
        local t = l[i]
        if t.k == "body" and t.rec ~= nil and now - t.at >= 240 and now - t.at <= Bury.DAYS * 1440 and HN.dist2(rec.x, rec.y, t.x, t.y) <= Bury.PAPER_R * Bury.PAPER_R
            and Bury.cares(rec, { id = t.rec.id, hh = t.rec.hh }) then
            table.remove(l, i)
            Trace.add({ k = "grave", x = t.x, y = t.y, z = 0, at = now, wn = t.wn, rec = t.rec })
            Bury.eased(rec)
            Bury.count.paper = Bury.count.paper + 1
            HN.log(name(rec) .. " (far away) buries " .. tostring(t.wn))
            return true
        end
    end
    return nil
end
local lay = Trace.MAKE.body
Trace.MAKE.body = function(e)
    local ok = lay(e)
    if ok and Bury.ON and e.rec ~= nil then local r = e.rec HN.tryOnce("bury.lies", Bury.lies, r.id, e.wn, r.skin, r.hair, r.hh, r.home, e.x, e.y, e.z) end
    return ok
end
Trace.MAKE.grave = function(e)
    local g = Bury.site({}, { x = e.x, y = e.y, z = 0 })
    if g == nil or not Bury.dig(g, instanceItem("Base.Shovel")) then -- (no ground for one here: they lie where they fell)
        e.k = "body"
        return e.rec == nil or Trace.MAKE.body(e)
    end
    local a = Bury.squares(g)
    for i, x in ipairs(e.rec ~= nil and e.rec.inv or {}) do -- (what they had on them, beside it)
        local item = Carry.make(x)
        if item ~= nil then getCell():getGridSquare(g.x + 1, g.y, 0):AddWorldInventoryItem(item, 0.2 + 0.15 * HN.mod(i, 5), 0.2 + 0.12 * HN.mod(i, 6), 0) end
    end
    GraveHelper.updateGrave(Bury.half((Bury.squares(g))))
    Bury.fill(g)
    Bury.graves()[#Bury.graves() + 1] = { x = g.x, y = g.y, n = g.n, name = e.wn, at = e.at }
    HN.log(tostring(e.wn) .. "'s grave is at " .. g.x .. "," .. g.y)
    return true
end
function Bury.reset() Bury.drag, Bury.now = {}, {} end

Sched:add({ name = "bury.pull", every = 250, clock = "game", perNpc = false, minRealMs = RT.FAST_CAP_MS, fn = function(now) Bury.pull(now) end, why = "a body dragged to its grave: one look at an empty list while none is" })
Sched:onClock("hour", "bury.hour", function(id) HN.tryOnce("bury.paper", Bury.paper, id) end, true)
Sched:onClock("day", "bury.day", function() if Store.ready() then Bury.tidy() end end, false)
Events.OnGameStart.Add(function() Bury.reset() end)

return Bury
