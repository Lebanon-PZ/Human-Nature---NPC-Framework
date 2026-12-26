-- HN_Ghost.lua (v0.3.10, bases-plan.md B3): plans of things to build, standing there as ghosts.
--
-- (Joe, 2026-12-25: "base building both PC base and NPC base using ghost builds for PC base".) A plan
-- is only a wish: what, which way it faces, where. It costs nothing and is in nobody's way. It is
-- gone when the thing stands there (whoever built it: a friend, or you with the game's own build
-- menu), or when you take it away.
--
-- A wall that wants a frame first: planned as both, the frame first (Ghost.plan).
--
-- Seen as the game's build cursor shows a thing: its own picture, see-through. Bone: waiting. Ember:
-- somebody is at it. Red: it can't be built like this any more.
--
-- Saved: Store.houses("plan")[id] = { e = the game's name of the thing, f = face, x, y, z, who = your
-- key or a household, at = game minute, and of a whole piece (HN_Module) g = which one, o = the how
-- manieth thing of it }. All numbers are Joe's to change.
--
-- Call rate: Ghost.look twice a second while there are plans at all: those within Ghost.SHOW_R of
-- you, on your floor or the one above, are put on a short list; each of them is looked at once in
-- eight seconds (is it there by now?). Drawing: that list, each frame, one call a tile and no tables.
-- No plans: one compare a frame.
--
-- Game calls (javap and vanilla 42.23, ISBuildIsoEntity.render): IsoSprite.new, LoadSingleTexture,
-- RenderGhostTileColor; the event RenderOpaqueObjectsInWorld (Bobber.lua draws in it).

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Body = require "HumanNature/HN_Body"
local Build = require "HumanNature/HN_Build"

local Ghost = {}
HN.Ghost = Ghost

Ghost.ON = true
Ghost.MOST = 5000            -- plans of one owner (v0.3.48: a whole house is some hundreds; no limit anybody should meet)
Ghost.SHOW_R, Ghost.SHOWN = 45, 220 -- drawn this near, and so many at most
Ghost.LOOK_MS, Ghost.CHECK_MS = 500, 8000
Ghost.ALPHA = 0.55
Ghost.TINT = { wait = { 0.95, 0.95, 0.88 }, work = { 1, 0.62, 0.30 }, bad = { 0.85, 0.25, 0.20 } }
Ghost.n = 0                  -- goes up on every change
Ghost.news = {}              -- the plans made or gone since HN_Work last looked
Ghost.work = {}              -- id -> who is at it (HN_Work)
Ghost.cursor = nil           -- what is being placed just now: a list of { thing, f, x, y, z, bad } (the tool draws it)
Ghost.built = nil            -- hook: fn(id, plan) when one is done
local near = {}              -- the short list: { id, p, thing, bad }
local sprites = {}

function Ghost.all() return Store.houses("plan") end
function Ghost.get(id) return id ~= nil and Ghost.all()[id] or nil end
local function touch() Ghost.n = Ghost.n + 1 Ghost.dirty = true end

-- The plan of this thing on this spot, or nil: id, plan.
local spots, spotsN, count = {}, nil, {} -- (count: how many of each owner) (by square, made again when a plan changes: a dragged floor asks for 150 of them)
local sets = {}              -- (and by whole piece)
local function index()
    if spotsN ~= Ghost.n then
        spots, spotsN, sets, count = {}, Ghost.n, {}, {}
        for id, p in pairs(Ghost.all()) do Ghost.file(id, p) end
    end
end
-- One more, or one less (v0.3.48: not all of it from anew for every wall of a house that is placed).
function Ghost.file(id, p)
    local k = p.x .. " " .. p.y .. " " .. p.z
    if spots[k] == nil then spots[k] = {} end
    spots[k][#spots[k] + 1] = id
    if p.g ~= nil then
        if sets[p.g] == nil then sets[p.g] = {} end
        sets[p.g][#sets[p.g] + 1] = id
    end
    count[p.who or ""] = (count[p.who or ""] or 0) + 1
end
local function unfile(id, p)
    for _, l in ipairs({ spots[p.x .. " " .. p.y .. " " .. p.z] or {}, p.g ~= nil and sets[p.g] or {} }) do
        for i = #l, 1, -1 do if l[i] == id then table.remove(l, i) end end
    end
    count[p.who or ""] = (count[p.who or ""] or 1) - 1
end
-- Is anything of this whole piece still a plan?
function Ghost.set(g)
    index()
    local l = g ~= nil and sets[g] or nil
    for i = 1, l ~= nil and #l or 0 do if Ghost.all()[l[i]] ~= nil then return true end end
    return false
end
local function same(e, f, x, y, z)
    index()
    local l = spots[x .. " " .. y .. " " .. z]
    for i = 1, l ~= nil and #l or 0 do
        local p = Ghost.all()[l[i]]
        if p ~= nil and p.e == e and p.f == f then return l[i], p end
    end
    return nil
end
-- Any plan on this square.
function Ghost.on(x, y, z)
    local out = {}
    for id, p in pairs(Ghost.all()) do if p.x == x and p.y == y and p.z == z then out[#out + 1] = id end end
    table.sort(out)
    return out
end

-- What is planned on this side of the square: ids of the things that stand on an edge. walls: only what shuts it.
local function onEdge(x, y, z, f, walls)
    index()
    local out, l = {}, spots[x .. " " .. y .. " " .. z]
    for i = 1, l ~= nil and #l or 0 do
        local p = Ghost.all()[l[i]]
        local t = p ~= nil and p.f == f and Build.get(p.e) or nil
        if t ~= nil and Build.EDGE[t.kind] and t.kind ~= "board" and not (walls and t.kind == "door") then out[#out + 1] = l[i] end
    end
    return out
end
function Ghost.walled(x, y, z, f) return #onEdge(x, y, z, f, true) > 0 end

-- On the edge (n, w) between two squares there is a wall, a fence or a door already?
local function edge(sq, f)
    local o = f == "n" and sq:getN() or f == "w" and sq:getW() or nil
    if o == nil then return false end
    return sq:isWallTo(o) or sq:getDoorTo(o) ~= nil or sq:getWindowTo(o) ~= nil or sq:isHoppableTo(o)
end
-- (v0.3.48) Upstairs: is there anything to hold it? By the game's rules a floor goes on from a floor beside it,
-- and a wall stands on a floor on either side of it, or on the wall below. Ours can also begin a floor on top
-- of a wall: that is how a roof is laid where no staircase goes up.
local function wallOn(x, y, z, f)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return false end
    local P = IsoPropertyType -- (the same four the game asks for)
    if f == "n" then return sq:has(P.WALL_N, P.WALL_NW, P.WINDOW_FRAME_N, P.DOOR_WALL_N) end
    return sq:has(P.WALL_W, P.WALL_NW, P.WINDOW_FRAME_W, P.DOOR_WALL_W)
end
local function floorOn(x, y, z) local sq = getCell():getGridSquare(x, y, z) return sq ~= nil and sq:getFloor() ~= nil end
function Ghost.held(thing, f, x, y, z)
    if z <= 0 then return true end
    if thing.kind == "floor" then
        local below = getCell():getGridSquare(x, y, z - 1)
        if below ~= nil and below:HasStairs() then return false end
        return floorOn(x - 1, y, z) or floorOn(x + 1, y, z) or floorOn(x, y - 1, z) or floorOn(x, y + 1, z)
            or wallOn(x, y, z - 1, "n") or wallOn(x, y, z - 1, "w") or wallOn(x, y + 1, z - 1, "n") or wallOn(x + 1, y, z - 1, "w")
    end
    if floorOn(x, y, z) then return true end
    if not Build.EDGE[thing.kind] then return false end
    if f == "n" or f == "s" then return floorOn(x, y - 1, z) or wallOn(x, y, z - 1, "n") end
    return floorOn(x - 1, y, z) or wallOn(x, y, z - 1, "w")
end

-- May this thing stand here? nil: yes. Else "ground" (nothing to stand on), "there" (the same, or a
-- wall in its place), "full", "frame" (it wants something first, and that is neither there nor planned).
function Ghost.no(thing, f, x, y, z)
    local face = thing.faces[f]
    if face == nil then return "face" end
    local cell = getCell()
    if same(thing.id, f, x, y, z) ~= nil then return "planned" end
    if Build.stands(thing.id, f, x, y, z) ~= nil then return "there" end
    local first = nil
    for i = 1, #thing.prev do
        if Build.stands(thing.prev[i], f, x, y, z) ~= nil then first = "there" elseif first == nil and same(thing.prev[i], f, x, y, z) ~= nil then first = "planned" end
    end
    for i = 1, #face.tiles do
        local q = face.tiles[i]
        if q.z == 0 then
            local sq = cell:getGridSquare(x + q.x, y + q.y, z)
            if sq == nil and (z <= 0 or not Ghost.held(thing, f, x + q.x, y + q.y, z)) then return "ground" end
            -- (upstairs, where nothing is yet: the open air over a wall is as good as an empty square)
            local air = sq == nil
            if air then break end
            if not Build.EDGE[thing.kind] and SFarmingSystem ~= nil and SFarmingSystem.instance ~= nil and SFarmingSystem.instance:getLuaObjectOnSquare(sq) ~= nil then return "full" end
            if thing.board ~= nil then
                if Build.opening(sq, f) == nil then return "window" end
            elseif thing.kind == "floor" then
                if z > 0 and not Ghost.held(thing, f, x + q.x, y + q.y, z) then return "ground" end
            elseif sq:getFloor() == nil and not (z > 0 and Build.EDGE[thing.kind] and Ghost.held(thing, f, x + q.x, y + q.y, z)) then return "ground"
            elseif sq:isVehicleIntersecting() then return "full"
            elseif thing.leaf then
                if not Build.doorway(sq, f) then
                    local ready = false
                    for _, id in ipairs(onEdge(x + q.x, y + q.y, z, f, false)) do if Build.get(Ghost.all()[id].e).frame then ready = true end end
                    if not ready then return "doorway" end
                end
            elseif Build.EDGE[thing.kind] then
                if first ~= "there" and edge(sq, f) then return "there" end
                if thing.kind ~= "door" then
                    for _, id in ipairs(onEdge(x + q.x, y + q.y, z, f, false)) do if Build.get(Ghost.all()[id].e).kind == "door" then return "planned" end end
                end
            elseif not sq:isFree(false) then return "full" end
            if thing.kind == "stairs" then
                local up = cell:getGridSquare(x + q.x, y + q.y, z + 1)
                if up ~= nil and up:getFloor() ~= nil then return "above" end
            end
        end
    end
    if #thing.prev > 0 and first == nil then return "frame" end
    return nil
end

local function add(who, e, f, x, y, z, g, o)
    index()
    if (count[who or ""] or 0) >= Ghost.MOST then return nil end
    local k = Ghost.next or 1
    while Ghost.all()["p" .. k] ~= nil do k = k + 1 end
    Ghost.next = k + 1
    Store.markHouse("plan", "p" .. k, { e = e, f = f, x = x, y = y, z = z, who = who, at = Places.now(), g = g, o = o })
    Ghost.news[#Ghost.news + 1] = Ghost.all()["p" .. k]
    touch()
    Ghost.file("p" .. k, Ghost.all()["p" .. k])
    spotsN = Ghost.n
    return "p" .. k
end
-- Plan it. What it wants first is planned with it. Its id; or nil and why not.
function Ghost.plan(who, e, f, x, y, z, g, o)
    local thing = Build.get(e)
    if thing == nil then return nil, "face" end
    local why = Ghost.no(thing, f, x, y, z)
    if why == "frame" then
        local first = Build.get(thing.prev[1])
        if first == nil or first.faces[f] == nil then return nil, "frame" end
        local id, no = Ghost.plan(who, first.id, f, x, y, z, g, o)
        if id == nil then return nil, no end
        why = Ghost.no(thing, f, x, y, z)
    end
    -- (v0.3.48: an upper floor of a whole piece waits for what is to hold it)
    if why == "ground" and g ~= nil and z > 0 then
        why = nil
        local first, any = thing.prev[1] ~= nil and Build.get(thing.prev[1]) or nil, false
        for i = 1, #thing.prev do if same(thing.prev[i], f, x, y, z) ~= nil then any = true end end
        if first ~= nil and not any and first.faces[f] ~= nil then Ghost.plan(who, first.id, f, x, y, z, g, o) end
    end
    if why ~= nil then return nil, why end
    -- (a door frame or a gate into a wall that is only planned: it takes the wall's place)
    if thing.kind == "door" and not thing.leaf then
        for _, q in ipairs(thing.faces[f].tiles) do for _, id in ipairs(onEdge(x + q.x, y + q.y, z, f, true)) do Ghost.drop(id) end end
    end
    local id = add(who, e, f, x, y, z, g, o)
    return id, id == nil and "many" or nil
end
function Ghost.drop(id)
    local p = Ghost.all()[id]
    if p == nil then return false end
    index()
    Ghost.news[#Ghost.news + 1] = p
    Store.markHouse("plan", id, nil)
    Ghost.work[id] = nil
    touch()
    unfile(id, p)
    spotsN = Ghost.n
    return true
end

-- Of a whole piece: is it its turn? First things first; what can't be built holds nobody up.
function Ghost.first(p)
    if p.g == nil then return true end
    index()
    local l = sets[p.g]
    for i = 1, l ~= nil and #l or 0 do
        local id = l[i]
        local q = Ghost.all()[id]
        if q ~= nil and q.o < p.o and (HN.Work == nil or HN.Work.why[id] == nil) then return false end
    end
    return true
end

-- (v0.3.48) Of a whole piece: whose turn it is: the lowest number in it that anybody can do. Nil: nobody's.
function Ghost.low(g)
    index()
    local l, low = sets[g], nil
    for i = 1, l ~= nil and #l or 0 do
        local q = Ghost.all()[l[i]]
        if q ~= nil and (low == nil or q.o < low) and (HN.Work == nil or HN.Work.why[l[i]] == nil) then low = q.o end
    end
    return low
end

-- Is what it wants there? (then it can be built now)
function Ghost.ready(p)
    local thing = Build.get(p.e)
    if thing == nil or not Ghost.held(thing, p.f, p.x, p.y, p.z) then return false end
    if thing.leaf then
        local sq = getCell():getGridSquare(p.x, p.y, p.z)
        return sq ~= nil and Build.doorway(sq, p.f)
    end
    if #thing.prev == 0 then return true end
    for i = 1, #thing.prev do if Build.stands(thing.prev[i], p.f, p.x, p.y, p.z) ~= nil then return true end end
    return false
end

-- Twice a second (HN_Runtime). (x, y, z): you.
function Ghost.look(x, y, z, now)
    if not Ghost.ON then return end
    if not Ghost.dirty and Ghost.lookAt ~= nil and now - Ghost.lookAt < 2000 and Ghost.lx ~= nil and HN.dist2(x, y, Ghost.lx, Ghost.ly) < 9 and Ghost.lz == z then
        -- (only: is one of them there by now?)
        for i = 1, #near do
            local e = near[i]
            if e.at == nil or now - e.at >= Ghost.CHECK_MS then
                e.at = now
                if Build.stands(e.p.e, e.p.f, e.p.x, e.p.y, e.p.z) ~= nil then
                    local id, p = e.id, e.p
                    Ghost.drop(id)
                    HN.log("built: " .. e.thing.label)
                    if Ghost.built ~= nil then HN.tryOnce("ghost.built", Ghost.built, id, p) end
                    return
                end
                local why = Ghost.work[e.id] == nil and Ghost.bad(e.p, e.thing) or nil
                e.bad = why ~= nil
                return -- (one a time)
            end
        end
        return
    end
    Ghost.dirty, Ghost.lookAt, Ghost.lx, Ghost.ly, Ghost.lz = nil, now, x, y, z
    local old = {}
    for i = 1, #near do old[near[i].id] = near[i] end
    local list, pl = {}, getSpecificPlayer(0)
    local me = pl ~= nil and HN.Grudge.key(pl) or nil
    for id, p in pairs(Ghost.all()) do
        if (p.z == z or p.z == z + 1) and HN.dist2(x, y, p.x, p.y) <= Ghost.SHOW_R * Ghost.SHOW_R then
            local thing = Build.get(p.e)
            if thing ~= nil and thing.faces[p.f] ~= nil then list[#list + 1] = old[id] or { id = id, p = p, thing = thing, mine = me == nil or p.who == me } end -- (v0.3.11: what others plan you do not see)
        end
    end
    if #list > Ghost.SHOWN then -- (v0.3.48: of a big one what is nearest to you, not a wall here and a floor there)
        for i = 1, #list do list[i].d = HN.dist2(x, y, list[i].p.x, list[i].p.y) end
        table.sort(list, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.id < b.id end)
        for i = #list, Ghost.SHOWN + 1, -1 do list[i] = nil end
    end
    near = list
    Ghost.near = near
end
-- May it stand there? (not counting itself: a plan of the same on the same spot is this one)
local function no(p, thing)
    index() -- (before one of them is left out for a moment, or it is missing from the index till the next change)
    local keep = Ghost.all()
    local why = nil
    local id, q = same(p.e, p.f, p.x, p.y, p.z)
    if q == p then keep[id] = nil why = Ghost.no(thing, p.f, p.x, p.y, p.z) keep[id] = q end
    return why
end
-- Something has come into its way since.
function Ghost.bad(p, thing)
    local why = no(p, thing)
    if why == "planned" or why == "there" and Build.stands(p.e, p.f, p.x, p.y, p.z) ~= nil then return nil end
    if why == "frame" or why == "doorway" then return nil end -- (it waits for something: Ghost.ready, Ghost.lost)
    if why == "ground" and p.g ~= nil and p.z > 0 and Ghost.waits(p) then return nil end
    return why
end
-- Upstairs, in a whole piece: something that could hold it is still to come (as low as itself, or lower).
function Ghost.waits(p)
    index()
    local l = sets[p.g]
    for i = 1, l ~= nil and #l or 0 do
        local q = Ghost.all()[l[i]]
        if q ~= nil and q ~= p and q.o <= p.o and (HN.Work == nil or HN.Work.why[l[i]] == nil) then return true end
    end
    return false
end
-- What it waits for is neither there nor planned any more.
function Ghost.lost(p, thing)
    local why = no(p, thing) -- (v0.3.49: itself did count, and it was never lost: what came after it waited for ever)
    return why == "frame" or why == "doorway"
end

local function sprite(name)
    local s = sprites[name]
    if s == nil then
        s = IsoSprite.new()
        s:LoadSingleTexture(name)
        sprites[name] = s
    end
    return s
end
local function one(thing, f, x, y, z, c, a)
    local t = thing.faces[f].tiles
    for i = 1, #t do sprite(t[i].s):RenderGhostTileColor(x + t[i].x, y + t[i].y, z + t[i].z, 0, 0, c[1], c[2], c[3], a) end
end
-- Each frame, while there is something to draw.
function Ghost.draw()
    if #near > 0 and Ghost.ON then
        for i = 1, #near do
            local e = near[i]
            local p = e.p
            local c = Ghost.work[e.id] ~= nil and Ghost.TINT.work or e.bad and Ghost.TINT.bad or Ghost.TINT.wait
            if e.mine then one(e.thing, p.f, p.x, p.y, p.z, c, Ghost.ALPHA) end
        end
    end
    local c = Ghost.cursor
    if c ~= nil then for i = 1, #c do one(c[i].thing, c[i].f, c[i].x, c[i].y, c[i].z, c[i].bad and Ghost.TINT.bad or Ghost.TINT.wait, 0.7) end end
end
if Events.RenderOpaqueObjectsInWorld ~= nil then
    Events.RenderOpaqueObjectsInWorld.Add(function() if #near > 0 or Ghost.cursor ~= nil then HN.tryOnce("ghost.draw", Ghost.draw) end end)
end

function Ghost.reset()
    near, Ghost.near, Ghost.work, Ghost.cursor, Ghost.lookAt, Ghost.next, Ghost.dirty = {}, {}, {}, nil, nil, nil, true
end

return Ghost
