-- HN_Module.lua (v0.3.10, bases-plan.md B4): whole pieces, placed as plans in one go.
--
-- (Joe, 2026-12-25: "ghost builds for PC base and modules for PC base and NPC bases"; and "When I do
-- incorporate prefabs, it's built realistically".) A piece is a list of single things in the order a
-- builder puts them up: a bunk room, a gate, a stretch of log wall, a kitchen yard. Placed, it is as
-- many ghosts, and those are built one by one like any other, from real materials, first things first
-- (Ghost.first). Nothing appears by itself, and it may stay half done for ever.
--
-- The pieces are HN_Pieces.lua (tools/make_pieces.lua): made by Joe's prefab workshop, checked there against the game's
-- recipes. This file reads them, finds for each step the thing in the game's own list (HN_Build) and
-- the way it faces, and leaves out what can't be built:
--   carry    furniture somebody has to find and bring: named on the card (Module.bring)
--   house, dig, wear, clear    no recipe of the game's: left out, and the card says how many
--
-- The data (84 KB) is loaded when somebody first looks at the pieces, not before.
--
-- Call rate: on the first look (a fraction of a second, once), and on placing one.

local HN = require "HumanNature/HN_Core"
local Build = require "HumanNature/HN_Build"
local Ghost = require "HumanNature/HN_Ghost"

local Module = {}
HN.Module = Module

Module.FACES = { "n", "e", "s", "w" }
Module.CAT = "player"        -- the workshop's category of pieces for your own base
Module.SORT = { { "wall", "wall" }, { "corner", "wall" }, { "window", "wall" }, { "door", "door" }, { "gate", "door" }, { "fence", "fence" } }

-- (v0.3.43) What a piece is for, by its key: the longest beginning that fits. An add-on puts its own in, or
-- gives a piece a type of its own (type = ...). Anything else goes with "work".
Module.TYPES = { wall = "wall", corner = "wall", wall_door = "open", wall_window = "open", fence = "fence", gate = "fence", sleep = "sleep", medical = "sleep",
    kitchen = "food", cook = "food", rain = "food", storage = "store", workshop = "work", watch = "work" }
function Module.typeOf(key)
    local best, n = "work", 0
    for k, t in pairs(Module.TYPES) do if string.len(k) > n and string.sub(key, 1, string.len(k)) == k then best, n = t, string.len(k) end end
    return best
end

function Module.data()
    if Module.d == nil then
        Module.d = HN.tryOnce("module.data", require, "HumanNature/HN_Pieces") or { pieces = {} }
        local joins = HN.tryOnce("module.joins", require, "HumanNature/HN_PieceJoins") or {}
        for i = 1, #Module.d.pieces do local p = Module.d.pieces[i] p.sockets = p.sockets or joins[p.id] end
    end
    return Module.d
end

-- The thing of the game's list a step is, and the way it faces: by its first picture.
local function faceOf(entity, tiles)
    local thing = Build.get(entity)
    if thing == nil then return nil end
    for _, f in ipairs(Build.FACES) do
        local face = thing.faces[f]
        if face ~= nil then
            for i = 1, #face.tiles do
                for k = 1, #tiles do
                    if face.tiles[i].s == tiles[k][1] then return thing, f, tiles[k][2] - face.tiles[i].x, tiles[k][3] - face.tiles[i].y, tiles[k][4] - face.tiles[i].z end
                end
            end
        end
    end
    return nil
end

-- What a thing takes, added to what the piece takes. (HN_Copy too)
function Module.tally(out, thing)
    for k = 1, #thing.needs do
        local q = thing.needs[k]
        local t = q.types[1]
        if out.need[t] == nil then out.need[t] = { types = q.types, n = 0, keep = q.keep, uses = q.uses } out.order[#out.order + 1] = t end
        out.need[t].n = q.keep and 1 or out.need[t].n + q.n
    end
end
-- One piece, ready to place: { id, name, w, h, steps = { { thing, f, x, y, z } }, bring = { names }, left = n,
-- skill, cost }.
local function read(p)
    local out = { id = p.id, name = p.name, w = p.w, h = p.h, steps = {}, bring = {}, left = 0, skill = p.skill or {}, need = {}, order = {}, stand = p.stand or {}, sockets = p.sockets }
    for i = 1, #p.steps do
        local s = p.steps[i]
        if s.what == "build" then
            local thing, f, x, y, z = faceOf(s.entity, s.tiles)
            if thing ~= nil then
                out.steps[#out.steps + 1] = { thing = thing, f = f, x = x, y = y, z = z }
                Module.tally(out, thing)
            else out.left = out.left + 1 end
        elseif s.what == "carry" then out.bring[#out.bring + 1] = s.name
        elseif s.what ~= "wear" then out.left = out.left + 1 end
    end
    return out
end

-- The hardest thing in it, and the piece to show.
function Module.done(m)
    m.one = m.faces[m.turns[1]]
    m.lv = 0
    for i = 1, #m.one.steps do local s = m.one.steps[i].thing.skills[1] if s ~= nil and s.level > m.lv then m.lv, m.skill = s.level, s end end
    return m
end
Module.own = nil             -- hook (HN_Copy): fn() -> list, number: yours, and a number that changes with them
-- All of them, yours first.
local both, bothN, bothOf = nil, nil, nil
function Module.all()
    local list = Module.ready()
    if Module.own == nil then return list end
    local mine, n = Module.own()
    if #mine == 0 then return list end
    if both == nil or bothN ~= n or bothOf ~= list then
        both, bothN, bothOf = {}, n, list
        for i = 1, #mine do both[i] = mine[i] end
        for i = 1, #list do both[#both + 1] = list[i] end
    end
    return both
end
function Module.find(k) for _, m in ipairs(Module.all()) do if m.key == k then return m end end return nil end
-- The ready-made: { key, name, faces = { n = piece, ... } }, in the order of their names. Pieces nothing of
-- which can be built are left out.
function Module.ready()
    if Module.list ~= nil then return Module.list end
    local by, list = {}, {}
    local d = Module.data()
    for i = 1, #d.pieces do
        local p = d.pieces[i]
        if p.cat == Module.CAT then
            local key, f = string.match(p.id, "^hn_%a+_(.+)_%d+x%d+_([nesw])$")
            if key ~= nil then
                if by[key] == nil then by[key] = { key = key, name = p.name, type = p.type or Module.typeOf(key), faces = {}, raw = {} } list[#list + 1] = by[key] end
                by[key].raw[f] = p
            end
        end
    end
    local out = {}
    for i = 1, #list do
        local m = list[i]
        for _, f in ipairs(Module.FACES) do
            local ok, r = pcall(read, m.raw[f] or { steps = {} })
            if ok and #r.steps > 0 then m.faces[f] = r end
        end
        m.turns = {}
        for _, f in ipairs(Module.FACES) do if m.faces[f] ~= nil then m.turns[#m.turns + 1] = f end end
        m.raw = nil
        if #m.turns > 0 then
            out[#out + 1] = Module.done(m)
        end
    end
    table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.key < b.key end)
    Module.list = out
    HN.log("whole pieces: " .. #out)
    return out
end

-- Where the things of a piece go when its corner is at (x, y, z): for the ghost under the pointer.
function Module.spread(piece, x, y, z)
    local out = {}
    for i = 1, #piece.steps do
        local s = piece.steps[i]
        out[i] = { thing = s.thing, f = s.f, x = x + s.x, y = y + s.y, z = z + s.z }
    end
    return out
end
-- Plan it: all of it that can stand. How many were planned, and the name of the set.
-- (v0.3.48: s.o, its stage: things of one stage go up side by side; without it one after the other)
function Module.plan(who, piece, x, y, z)
    local n = 0
    Module.n = (Module.n or 0) + 1
    local set = "m" .. HN.Places.now() .. "_" .. Module.n
    -- (v0.3.49: the count begins again with every session: a set of an earlier one may have this name still, and each would wait for the other)
    while Ghost.set(set) do Module.n = Module.n + 1 set = "m" .. HN.Places.now() .. "_" .. Module.n end
    for i = 1, #piece.steps do
        local s = piece.steps[i]
        if Ghost.plan(who, s.thing.id, s.f, x + s.x, y + s.y, z + s.z, set, s.o or i) ~= nil then n = n + 1 end
    end
    return n, set
end

return Module
