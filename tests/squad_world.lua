-- tests/squad_world.lua: a small world in which people and the dead really walk, for the tests of
-- squads (tests/test_squads.lua). NOT the game: it borrows the fake game of test_bootstrap1.lua (all
-- of it up to its first check), runs the whole mod on its own clock, and moves every body a little
-- each frame, at the speeds seen in the game.
--   local W = dofile("tests/squad_world.lua")
--   W.fresh()                     a new session: no walls, noon, you at 1000, 1000
--   W.person{ x, y, ... }         -> p = { id, rec, body, st, s } (s: the fake body: s.x, s.y ...)
--   W.zombie(x, y, target)        -> z = { o, s }; target: a person, W.you or nil
--   W.run(seconds, each)          each(second share) once a quarter second; true stops it

local f = assert(io.open("tests/test_bootstrap1.lua", "rb"))
local text = string.gsub(f:read("*a"), "\r\n", "\n")
f:close()
local back = [[

return { H = H, fire = fire, squares = squares, doors = doors, zombieList = zombieList, rooms = rooms, walls = walls, solids = solids,
    buildings = buildings, key = key, wall = wall, opening = opening, square = square, makeDoor = makeDoor, makeZombie = makeZombie,
    placePlayer = placePlayer, startSession = startSession, LUA = LUA, tick = function(ms) nowMs = nowMs + ms fire("OnTick") end,
    clearSave = function() for k in pairs(live) do live[k] = nil end end, st = st }
]]
-- (what the shapes ask of a square, and the fake of test_bootstrap1.lua has not)
trees = {}
local n
text, n = string.gsub(text, "canStand = function%(%) return true end,", "canStand = function() return true end, HasTree = function() return trees[k] == true end, isVehicleIntersecting = function() return cars ~= nil and cars[k] == true end, getSpriteName = function() return nil end, isCanSee = function() return true end, getDeadBodys = function() return H.java(\"ArrayList\", { size = function() return 0 end }) end,", 1)
text = string.gsub(text, "\n    zb = H.java%(\"IsoZombie\", {\n", "\n    zb = H.java(\"IsoZombie\", { addLineChatElement = function() end, setHitFromBehind = function() end, getPerkLevel = function() return 5 end, spotted = function(_, t) s.target = t end,\n", 1)
assert(n == 1, "the fake square")
text, n = string.gsub(text, "CanSee = function%(%) bump%(\"CanSee\"%); return not sightBlocked end,", "CanSee = function(_, o) if o ~= nil and losRule ~= nil and losRule(s.x, s.y, o:getX(), o:getY()) then return false end return not sightBlocked end,", 1)
assert(n == 1, "the fake eyes")
local cut = assert(string.find(text, "\n%-%-+\n%-%- 1%. Load and spawn"), "the first check of test_bootstrap1.lua")
local G = assert(loadstring(string.sub(text, 1, cut) .. back, "=prelude"))()
local W = { G = G, H = G.H, folk = {}, dead = {}, said = {}, time = 0 }
local H, HN = G.H, nil

W.SPEED = { walk = 2.24, back = 1.1, run = 3.6, sprint = 5, sneak = 1.1, zombie = 1 } -- tiles a second
W.FRAME = 50 -- ms: small enough that nobody jumps over a square

local fakes = {} -- body -> its state
local real = createZombie
local function stateOf(b) return G.st(b) end

getText = function(k) return k end
getZomboidRadio = function() return H.java("ZomboidRadio", { getDevices = function() return H.java("ArrayList", { size = function() return 0 end }) end }) end -- (no sets about: HN_Air asks)
-- A wall in the way? (as the game's own line test: square by square)
function W.blocked(x0, y0, x1, y1)
    local n = math.max(1, math.ceil(math.max(math.abs(x1 - x0), math.abs(y1 - y0)) * 3))
    local a = nil
    for i = 0, n do
        local x, y = math.floor(x0 + (x1 - x0) * i / n), math.floor(y0 + (y1 - y0) * i / n)
        local b = G.square(x, y, 0)
        if a ~= nil and a ~= b then
            if a:getX() ~= x and a:getY() ~= y then -- (from corner to corner: shut when both ways round it are)
                local p, q = G.square(x, a:getY(), 0), G.square(a:getX(), y, 0)
                if (a:isBlockedTo(p) or p:isBlockedTo(b)) and (a:isBlockedTo(q) or q:isBlockedTo(b)) then return true end
            elseif a:isBlockedTo(b) then return true end
        end
        a = b
    end
    return false
end
-- LosUtil is asked with squares, eyes with places
losRule = function(x0, y0, x1, y1)
    if x0 == math.floor(x0) and y0 == math.floor(y0) then x0, y0 = x0 + 0.5, y0 + 0.5 end
    if x1 == math.floor(x1) and y1 == math.floor(y1) then x1, y1 = x1 + 0.5, y1 + 0.5 end
    return W.blocked(x0, y0, x1, y1)
end
cars = {}
W.you = { you = true, x = 1000.5, y = 1000.5 }
local function player()
    local y = W.you
    G.placePlayer(0, 0)
    local p = getSpecificPlayer(0)
    local over = { getX = function() return y.x end, getY = function() return y.y end, getZ = function() return 0 end,
        isPlayerMoving = function() return y.vx ~= nil end, isRunning = function() return y.runs == true end, isSprinting = function() return false end,
        isSneaking = function() return y.creeps == true end, getForwardDirectionX = function() return y.fx or 1 end, getForwardDirectionY = function() return y.fy or 0 end,
        getDotWithForwardDirection = function(_, tx, ty) local dx, dy = tx - y.x, ty - y.y local l = math.sqrt(dx * dx + dy * dy) return l < 0.01 and 1 or (dx * (y.fx or 1) + dy * (y.fy or 0)) / l end,
        getCurrentSquare = function() return G.square(math.floor(y.x), math.floor(y.y), 0) end, isOnFloor = function() return y.down == true end, isKnockedDown = function() return y.down == true end,
        getUsername = function() return "" end, isAsleep = function() return false end, getVehicle = function() return nil end, addLineChatElement = function() end, teleportTo = function(_, a, b) y.x, y.y = a, b end,
        isDead = function() return y.dead == true end, setGodMod = function(_, v) playerGod = v end, faceLocationF = function() end }
    getSpecificPlayer = function()
        return W.player
    end
    local m = {}
    W.player = H.java("IsoPlayer", setmetatable(over, { __index = function(_, k) return function(_, ...) return p[k](p, ...) end end }))
    return W.player, m
end

-- dice of our own, so that a fight can be fought again with one thing changed (W.fresh(number))
local dice = 1
function ZombRand(a, b)
    dice = (dice * 16807) % 2147483647
    if b ~= nil then return a + dice % math.max(1, b - a) end
    return dice % math.max(1, a)
end

function W.fresh(seed)
    dice = 1234 + (seed or 1) * 7919
    for _, t in ipairs({ G.squares, G.doors, G.rooms, G.walls, G.solids, G.buildings, trees, cars or {} }) do for k in pairs(t) do t[k] = nil end end
    for i = #G.zombieList, 1, -1 do G.zombieList[i] = nil end
    G.clearSave()
    playerInvisible, playerGod, playerDown, worldHours, timeOfDay, sightBlocked = false, false, false, 12, 12, false
    W.folk, W.dead, W.said, W.time = {}, {}, {}, 0
    W.you.x, W.you.y, W.you.vx, W.you.vy, W.you.runs, W.you.down, W.you.fx, W.you.fy = 1000.5, 1000.5, nil, nil, nil, nil, 1, 0
    if W.playerWas ~= nil then getSpecificPlayer = W.playerWas end
    W.playerWas = getSpecificPlayer
    player()
    HN = G.startSession()
    W.HN = HN
    HN.debug, hitEvents = true, true
    HN.Feud.testing = {}
    -- (the older sections switch these off for themselves)
    HN.Fight.judge = H.judge
    HN.Form.ON, HN.Chat.ON, HN.Stance.ON = true, false, false
    for _, m in ipairs({ "Back", "Rally", "Lure", "Cover", "Skirmish", "Read", "Band" }) do if HN[m] ~= nil then HN[m].ON = true end end
    HN.Defend.testHostile = false
    HN.Sense.TURN_R, HN.Sound.TURN_R = H.turns[1], H.turns[2]
    HN.Stance.testYou = { hp = 100, weapon = "bat" }
    local say = HN.Talk.say
    HN.Talk.say = function(id, b, key, args) W.said[#W.said + 1] = { id = id, key = key, at = HN.now() } return say(id, b, key, args) end
    W.key = HN.Grudge.key(W.player)
    return HN
end

local LIKE = { trust = 60, kindness = 60, caution = 45, loner = 45, nerve = 60, temper = 50, pride = 40, honesty = 50, loyalty = 60, ambition = 50 }
-- o: x, y, pe = { nerve = ... }, item = "Base.BaseballBat" (default) or false, with = whom (W.you, or a person), old = true (old friends)
function W.person(o)
    local rec, body = HN.RT.newPerson(G.square(math.floor(o.x), math.floor(o.y), 0))
    assert(body ~= nil, "no body")
    local s = stateOf(body)
    s.x, s.y = o.x, o.y
    rec.first, rec.last = ({ "Ann", "Ben", "Cat", "Dan", "Eve", "Fay", "Gus", "Hal", "Ida", "Jon", "Kit", "Lea" })[#W.folk + 1] or "Zed", "T"
    rec.pe = {}
    for k, v in pairs(LIKE) do rec.pe[k] = v end
    for k, v in pairs(o.pe or {}) do rec.pe[k] = v end
    rec.tr, rec.inv, rec.gr, rec.met, rec.hp, rec.home, rec.goalX = {}, nil, nil, nil, nil, nil, nil
    rec.mk = nil
    HN.Pressure.make(rec, function() return 0.5 end)
    HN.Carry.touch(rec)
    if o.item ~= false then HN.Carry.put(rec, HN.Carry.read(instanceItem(o.item or "Base.BaseballBat"))) end
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    local p = { id = rec.id, rec = rec, body = body, st = HN.RT.walkState(rec.id), s = s }
    W.folk[#W.folk + 1] = p
    if o.gun then -- (loaded, and two magazines in the pocket)
        local g = instanceItem(o.gun)
        g:setCurrentAmmoCount(o.rounds or 15) g:setContainsClip(true) g:setRoundChambered((o.rounds or 15) > 0)
        HN.Carry.put(rec, HN.Carry.read(g))
        for _ = 1, o.mags or 2 do local m = instanceItem("Base.9mmClip") m:setCurrentAmmoCount(15) HN.Carry.put(rec, HN.Carry.read(m)) end
    end
    for _, k in ipairs(o.more or {}) do HN.Carry.put(rec, HN.Carry.read(instanceItem(k))) end
    if o.with ~= nil then
        local w = o.with.you and W.key or o.with.id
        HN.Party.join(rec, w, "love")
        if o.old then rec.party.at = HN.Places.now() - 10 * 24 * 60 end
        for _ = 1, o.old and 5 or 1 do HN.Grudge.deed(rec, w, "saved") end
    end
    return p
end
function W.befriend()
    for _, a in ipairs(W.folk) do for _, b in ipairs(W.folk) do if a ~= b then for _ = 1, 3 do HN.Grudge.deed(a.rec, b.id, "saved") end end end end
end
function W.zombie(x, y, target)
    local o = createZombie(x, y, 0)
    local s = stateOf(o)
    s.x, s.y, s.health = x, y, s.health or 1.5
    local z = { o = o, s = s, target = target }
    W.dead[#W.dead + 1] = z
    return z
end
function W.alive(z) return not z.s.dead and z.s.inWorld end
function W.left() local n = 0 for _, z in ipairs(W.dead) do if W.alive(z) then n = n + 1 end end return n end
function W.living() local n = 0 for _, p in ipairs(W.folk) do if HN.Store.get(p.id) ~= nil then n = n + 1 end end return n end

local function open(x0, y0, x1, y1)
    local a, b = G.square(math.floor(x0), math.floor(y0), 0), G.square(math.floor(x1), math.floor(y1), 0)
    if a == b then return true end
    if G.solids[G.key(math.floor(x1), math.floor(y1), 0)] then return false end
    return not a:isBlockedTo(b)
end
-- a step toward (tx, ty), sliding along what is in the way; true: there
local function step(s, tx, ty, d)
    local dx, dy = tx - s.x, ty - s.y
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 0.05 then return true end
    local k = math.min(1, d / l)
    local nx, ny = s.x + dx * k, s.y + dy * k
    if open(s.x, s.y, nx, ny) then s.x, s.y = nx, ny
    elseif open(s.x, s.y, nx, s.y) and math.abs(dx) > 0.05 then s.x = nx
    elseif open(s.x, s.y, s.x, ny) and math.abs(dy) > 0.05 then s.y = ny end
    return false, dx / l, dy / l
end
W.step = step

local function move(dt)
    local y = W.you
    if y.vx ~= nil then
        y.x, y.y = y.x + y.vx * dt, y.y + y.vy * dt
        local l = math.sqrt(y.vx * y.vx + y.vy * y.vy)
        if not y.backs then y.fx, y.fy = y.vx / l, y.vy / l end
    end
    for _, p in ipairs(W.folk) do
        local s = p.s
        if s.inWorld and s.tgt ~= nil and s.vars.bPathfind == true and p.st.down == nil and not p.st.swinging then
            local back = s.vars.HNBack ~= nil and s.vars.HNBack ~= ""
            local v = back and W.SPEED.back or s.vars.HNSprint and W.SPEED.sprint or s.vars.HNRun and W.SPEED.run or s.vars.HNSneak and W.SPEED.sneak or W.SPEED.walk * (tonumber(s.vars.HNStride) or 1)
            local there, fx, fy = step(s, s.tgt[1], s.tgt[2], v * dt)
            if fx ~= nil and not back then s.fwd = { fx, fy } end
            if there then s.vars.bPathfind = false s.path = nil end
        end
    end
    for _, p in ipairs(W.folk) do -- (a fall: the game's own three states, about three seconds)
        local s = p.s
        if s.knocked and p.fall == nil then p.fall = 0 end
        if p.fall ~= nil then
            p.fall = p.fall + dt
            if p.fall < 0.6 then H.gameDown(s, "fall") elseif s.state == "ZombieFallDownState" then H.gameDown(s, "down") p.lie = nil
            elseif s.state == "ZombieOnGroundState" then p.lie = (p.lie or 0) + dt if p.lie * 30 >= (s.reanimate or 45) then H.gameDown(s, "up") p.lie = 0 end
            elseif s.state == "ZombieGetUpState" then p.lie = p.lie + dt if p.lie > 0.8 then H.gameDown(s, nil) p.fall = nil end end
        end
        if s.stagger then p.reel = (p.reel or 0) + dt if p.reel > 0.7 then s.stagger, s.hitReaction, p.reel = false, "", nil if s.state == "StaggerBackState" then s.state = nil end end end
    end
    for _, z in ipairs(W.dead) do
        local s, t = z.s, z.target
        if W.alive(z) and t ~= nil and not s.knocked and not s.stagger then
            local tx, ty = t.you and t.x or t.s.x, t.you and t.y or t.s.y
            if not t.you and HN.Store.get(t.id) == nil then z.target, s.target = nil, nil
            elseif HN.dist2(s.x, s.y, tx, ty) > 0.7 * 0.7 then
                local _, fx, fy = step(s, tx, ty, (z.v or W.SPEED.zombie) * dt)
                if fx ~= nil then s.fwd = { fx, fy } end
            end
        end
        if s.stagger then z.up = (z.up or 0) + dt if z.up > 0.8 then s.stagger, s.state, z.up = false, nil, nil end end
        if s.knocked then z.up = (z.up or 0) + dt if z.up > 0.4 then s.onFloor = true end if z.up > 3 then s.knocked, s.onFloor, s.state, z.up = false, false, nil, nil end end
    end
end

function W.run(sec, each)
    local n = math.floor(sec * 1000 / W.FRAME)
    for i = 1, n do
        for _, z in ipairs(W.dead) do
            if W.alive(z) and z.target ~= nil then
                local after = HN.Chase.chasing(z.o)
                if after ~= nil and z.s.target == nil and (z.target.you or z.target.id ~= after) then for _, p in ipairs(W.folk) do if p.id == after then z.target = p end end end
                if z.target.you then z.s.target = W.player
                elseif HN.Store.get(z.target.id) ~= nil and after ~= z.target.id then z.s.target = z.target.body end
            end
        end
        move(W.FRAME / 1000)
        G.tick(W.FRAME)
        W.time = W.time + W.FRAME / 1000
        if each ~= nil and HN.mod(i, 5) == 0 and each(W.time) == true then return true end
    end
    return false
end
-- how it went: { living, left (of the dead), spread (mean distance from the middle of them) }
function W.tally(l)
    local n, x, y = 0, 0, 0
    for _, p in ipairs(l) do if HN.Store.get(p.id) ~= nil then n, x, y = n + 1, x + p.s.x, y + p.s.y end end
    local d = 0
    for _, p in ipairs(l) do if HN.Store.get(p.id) ~= nil then d = d + math.sqrt(HN.dist2(p.s.x, p.s.y, x / n, y / n)) end end
    return { living = n, left = W.left(), spread = n > 0 and d / n or 0 }
end
function W.wounds(l) local n = 0 for _, p in ipairs(l) do for _, q in pairs(p.rec.hp or {}) do if type(q) == "table" and (q.bi or q.sc or q.cu or q.dw) then n = n + 1 end end end return n end
function W.heard(thought, id)
    for _, e in ipairs(W.said) do if string.find(e.key, "_" .. thought .. "_", 1, true) and (id == nil or e.id == id) then return e end end
    return nil
end
function W.away(p, q) return math.sqrt(HN.dist2(p.s.x, p.s.y, q.you and q.x or q.s.x, q.you and q.y or q.s.y)) end

return W
