-- HN_Settle.lua (v0.3.11, bases-plan.md B5): other people make their homes better too.
--
-- Whoever has lived somewhere for a day or so has a base there, by the same rules as you: a
-- piece of land (HN_Base), plans (HN_Ghost), builders with real materials (HN_Work), a watch
-- (HN_Watch). What is different is who decides: they do, by what they lack.
--
-- What they want next (Settle.wants) is weighed, never a fixed list: boards over the windows (more
-- for the cautious; one window stays free, to get out by), a place to sleep for everybody, rain
-- water, a store, a fire to cook on, somebody on the look-out. One wish at a time, one thing after
-- the other, made of the ready pieces of the workshop (HN_Module) where it is more than one thing.
--
-- Near you they are seen at it, with what they have. Far from you nobody is anywhere: there an hour
-- of a free, healthy, awake person by day counts as an hour's work on the place (base.h, one number).
-- When you come near and the house is loaded, what is out of your sight and far enough off
-- (Settle.hidden, thing by thing) is made up for: the hours are
-- turned into what they would have done with them: what it takes to find the materials
-- (Settle.HOURS) and to put a thing up, one thing after the other in the order they would have done
-- it, until the hours are used up. So a house somebody has held for weeks looks it, one they
-- moved into yesterday does not, and one they left stays as it was. What the hours do not cover any
-- more is not there. If they have found what the next thing takes, it lies ready somewhere about.
-- Their skill counts: what nobody of them can build they do not have. Building teaches them.
--
-- Never: a base from nothing, a base for one that moves about, anything you could see come to be
-- without somebody building it, or on land of yours.
--
-- Saved, on their base (Store.houses("base")): h = hours to use, tl = { [tool] = true } what they
-- have found to work with, did = { [wish] = how often }.
--
-- All numbers are Joe's to change.
-- Call rate: "settle.hour" once a game hour per survivor (two table reads for one without a home).
-- "settle.step" once a second: nothing for bases that are not loaded; for one that is, one thing put
-- up, or forty spots looked at for the next (Settle.TURNS of those while you are on your way there),
-- until there is no more to do; then once a game hour.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Traits = require "HumanNature/HN_Traits"
local Skills = require "HumanNature/HN_Skills"
local Health = require "HumanNature/HN_Health"
local Base = require "HumanNature/HN_Base"
local Build = require "HumanNature/HN_Build"
local Ghost = require "HumanNature/HN_Ghost"
local Module = require "HumanNature/HN_Module"
local Carry = require "HumanNature/HN_Carry"
local Work = require "HumanNature/HN_Work"

local Settle = {}
HN.Settle = Settle

Settle.ON = true
Settle.AFTER = 24 * 60       -- game minutes in a home before they begin on it
Settle.DAY = { 7, 19 }
Settle.HP = 70
Settle.HOURS = { ["Base.Plank"] = 4, ["Base.Nails"] = 0.3, ["Base.Log"] = 3, ["Base.RippedSheets"] = 0.4, ["Base.Stone2"] = 0.4, ["Base.TreeBranch2"] = 0.4,
    ["Base.LongStick"] = 0.4, ["Base.Garbagebag"] = 1.5, ["Base.StoneBlock"] = 1.5, ["Base.Hinge"] = 2, ["Base.Doorknob"] = 2 } -- a person's hours to come by one
Settle.OTHER = 5             -- ... of anything else
Settle.TOOL = 14             -- a tool they have not got
Settle.PUT = 0.4             -- to put up what takes the game 200 units (a wall)
Settle.MOST = 400            -- hours kept, at most
Settle.FAR = 22              -- not nearer to you than this, and not where you see
Settle.TURNS = 4
Settle.NEAR = 110            -- further off than this nothing is loaded
Settle.SPOTS = 40            -- looked at a second, for the next thing
Settle.BOARDS = 2            -- windows at a time
Settle.LAY_R = 14            -- what they build with lies this near to where it goes
Settle.HERE_MS = 6000        -- you are by the house this long before they build by hand
Settle.LEFT = 2 * 1440       -- game minutes: laid ready and never built
Settle.STRONG = 12 * 1440    -- so long there: the boards get doubled
-- What a group has put by together (another module sets it; nil: they have only their hours).
--   { count = fn(who, types) -> how many, use = fn(who, types, n), ask = fn(who, key, types, n, why) }
-- who: the household, or the one who lives alone (base.who). What is in the stores costs no hours of
-- looking and is taken out of them; what is short is asked for.
Settle.store = nil
local S = {}                 -- the session's: base id -> { list, i, wish, idle }

local function owner(rec) return rec.hh or rec.id end
local function you(rec)
    local h = HN.House.of(rec)
    if h ~= nil and h.you ~= nil then for _ in pairs(h.you) do return true end end
    return false
end
-- Those who live there, and are not away with somebody.
function Settle.people(base)
    local out = {}
    for id, r in pairs(Store.records()) do
        if r.home ~= nil and base.b[r.home.b] ~= nil and (r.hh == base.who or id == base.who) and not r.dead and r.party == nil then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

---------------------------------------------------------------------------
-- An hour of one of them
---------------------------------------------------------------------------

-- Their place becomes a base.
function Settle.found(rec)
    local h = rec.home
    local grid = getWorld():getMetaGrid()
    local def = grid:getBuildingAt(h.x, h.y)
    if def == nil or def:getIDString() ~= h.b then return nil end
    local a = Base.round(def)
    if Base.no(a, nil) ~= nil then return nil end
    local id = Base.found(owner(rec), a, Store.fullName(rec), h.x, h.y, nil)
    if id == nil then return nil end
    local base = Base.get(id)
    if base.b[h.b] == nil then Base.giveUp(id) return nil end
    base.h, base.did = 0, {}
    return id, base
end

local noLand = {} -- building -> no land to be had there, till then (this session)
local function hand(base, to)
    for _, p in pairs(Ghost.all()) do if p.who == base.who then p.who = to end end
    base.who = to
    Base.n = Base.n + 1
end
Settle.hand = hand
function Settle.hour(rec)
    if not Settle.ON or rec == nil or rec.home == nil or rec.dead then return end
    local id, base = Base.house(rec.home.b, nil)
    if you(rec) then
        -- (you live there with them now: what they had of land and plans is yours, and what is built there is up to you)
        if id ~= nil and base.h ~= nil then
            for k in pairs(HN.House.of(rec).you) do
                if HN.Lead ~= nil and HN.Lead.theirs(k) then break end -- (somebody else leads that house: the land stays theirs)
                hand(base, k)
                base.h, base.did, base.tl, S[id] = nil, nil, nil, nil
                break
            end
        end
        return
    end
    if rec.party ~= nil then return end
    if id == nil then
        if Places.now() - (rec.home.at or 0) < Settle.AFTER then return end
        if noLand[rec.home.b] ~= nil and Places.now() < noLand[rec.home.b] then return end -- (asked today: somebody else's land is in the way, or there is no building)
        id, base = Settle.found(rec)
        if id == nil then noLand[rec.home.b] = Places.now() + 1440 return end
    end
    if base.h == nil then return end -- (yours)
    if base.who ~= owner(rec) then
        -- (somebody alone there took others in, or they came to be one household; or whoever had it is gone, and this one lives there)
        local w = Store.get(base.who)
        if w ~= nil and rec.hh ~= nil and w.hh == rec.hh or w == nil and #HN.House.members(base.who) == 0 or w ~= nil and (w.home == nil or base.b[w.home.b] == nil) then hand(base, owner(rec))
        else return end
    end
    if HN.RT.bodies[rec.id] ~= nil then return end
    local hour = HN.hourOfDay()
    if hour < Settle.DAY[1] or hour >= Settle.DAY[2] or rec.pp ~= nil or not HN.Paper.atHome(rec) or HN.Needs.asleep(rec) or Health.overall(rec) < Settle.HP then return end
    base.h = math.min(Settle.MOST, (base.h or 0) + 1)
end

---------------------------------------------------------------------------
-- What they lack
---------------------------------------------------------------------------

local function key(x, y) return x .. " " .. y end
-- What of theirs may stand there already (by the names the game gives what is built), whoever built it.
Settle.THERE = { water = { "RainCollector" }, cook = { "Cooking_Pit", "BarrelOven" }, store = { "Bookcase" } } -- (a crate stands beside every bed and barrel of theirs: that is no store)

-- How many free squares can be walked to from the middle of it all, with these taken.
function Settle.reach(o, taken)
    local first = nil
    for i = 1, #o.cells do
        local k = key(o.cells[i][1], o.cells[i][2])
        if first == nil and o.keep[k] and not taken[k] and o.grid[k] ~= nil and o.grid[k].free then first = o.grid[k] end
    end
    if first == nil then return 0 end
    local todo, seen, n = { first }, { [key(first.x, first.y)] = true }, 0
    while #todo > 0 do
        local g = table.remove(todo)
        n = n + 1
        for _, d in ipairs({ { "w", -1, 0 }, { "e", 1, 0 }, { "n", 0, -1 }, { "s", 0, 1 } }) do
            if g[d[1]] then
                local k = key(g.x + d[2], g.y + d[3])
                local p = o.grid[k]
                if p ~= nil and p.free and not taken[k] and not seen[k] then seen[k] = true todo[#todo + 1] = p end
            end
        end
    end
    return n, seen
end
-- The house as it stands: its squares, windows, doors, beds. Once for a visit, and after each wish.
function Settle.read(base, people)
    local h = people[1].home
    local cell = getCell()
    local def = Places.buildingOf(cell:getGridSquare(h.x, h.y, h.z))
    if def == nil then return nil end
    local o = { cells = {}, inside = {}, windows = {}, keep = {}, beds = 0, has = {}, grid = {} }
    for _, room in ipairs(Places.roomList(def, 0)) do
        for _, r in ipairs(room.rects) do
            for x = r[1], r[1] + r[3] - 1 do for y = r[2], r[2] + r[4] - 1 do
                if o.inside[key(x, y)] == nil then o.inside[key(x, y)] = room.id o.cells[#o.cells + 1] = { x, y } end
            end end
        end
    end
    if #o.cells == 0 then return nil end
    -- the beds, on every floor (a bed is two squares or more)
    for z = 0, 3 do
        for _, room in ipairs(Places.roomList(def, z)) do
            for _, r in ipairs(room.rects) do
                for x = r[1], r[1] + r[3] - 1 do for y = r[2], r[2] + r[4] - 1 do
                    local sq = cell:getGridSquare(x, y, z)
                    local l = sq ~= nil and sq:getObjects() or nil
                    for k = 0, l ~= nil and l:size() - 1 or -1 do if (Places.restRank(l:get(k)) or 0) >= 3 then o.beds = o.beds + 0.5 end end
                end end
            end
        end
    end
    -- the ground, and a step or two of the land round it: what can be walked from where, and what stands there already
    local x1, y1, x2, y2 = Base.bounds(base)
    for x = x1, x2 do for y = y1, y2 do
        local sq = cell:getGridSquare(x, y, 0)
        if sq ~= nil then
            local g = { x = x, y = y, free = sq:isFree(false) }
            o.grid[key(x, y)] = g
            for k = 1, 2 do
                local ox, oy = x - (k == 1 and 1 or 0), y - (k == 2 and 1 or 0)
                local p, sp = o.grid[key(ox, oy)], cell:getGridSquare(ox, oy, 0)
                if p ~= nil and sp ~= nil then
                    local door = sq:getDoorTo(sp)
                    local go = door ~= nil or not sq:isBlockedTo(sp)
                    if go then g[k == 1 and "w" or "n"], p[k == 1 and "e" or "s"] = true, true end
                    -- (a door, or an opening between one room and the next, or out: nothing in the way of it)
                    if door ~= nil or go and o.inside[key(x, y)] ~= o.inside[key(ox, oy)] then o.keep[key(x, y)], o.keep[key(ox, oy)] = true, true end
                end
            end
            local l = sq:getSpecialObjects()
            for k = 0, l:size() - 1 do
                local e = l:get(k)
                local n = instanceof(e, "IsoThumpable") and e:getName() or nil
                for w, names in pairs(n ~= nil and Settle.THERE or {}) do for _, a in ipairs(names) do if string.find(n, a, 1, true) ~= nil then o.has[w] = (o.has[w] or 0) + 1 end end end
            end
        end
    end end
    local function edgeOf(x, y, f)
        local sq = cell:getGridSquare(x, y, 0)
        if sq == nil then return end
        local e = Build.opening(sq, f)
        if e == nil then return end
        local ox, oy = x - (f == "w" and 1 or 0), y - (f == "n" and 1 or 0)
        local a, b = o.inside[key(x, y)] ~= nil, o.inside[key(ox, oy)] ~= nil
        if instanceof(e, "IsoWindow") then
            if a ~= b then o.windows[#o.windows + 1] = { x = x, y = y, f = f, n = Build.boards(e), ix = a and x or ox, iy = a and y or oy } end
        else -- (a door: nothing in the way of it, on either side)
            o.keep[key(x, y)], o.keep[key(ox, oy)] = true, true
            if a ~= b then o.door = o.door or { x, y } end
        end
    end
    for i = 1, #o.cells do
        local x, y = o.cells[i][1], o.cells[i][2]
        edgeOf(x, y, "n") edgeOf(x, y, "w")
        if o.inside[key(x, y + 1)] == nil then edgeOf(x, y + 1, "n") end
        if o.inside[key(x + 1, y)] == nil then edgeOf(x + 1, y, "w") end
        local sq = cell:getGridSquare(x, y, 0)
        if sq == nil then return nil end
        if sq:HasStairs() then for dx = -1, 1 do for dy = -1, 1 do o.keep[key(x + dx, y + dy)] = true end end end
    end
    -- the one to get out by: the furthest from the door
    local best, far = nil, -1
    for i = 1, #o.windows do
        local w = o.windows[i]
        local d = o.door ~= nil and HN.dist2(w.x, w.y, o.door[1], o.door[2]) or i
        if w.n == 0 and d > far then best, far = w, d end
    end
    if best ~= nil then best.out = true end
    o.exit = best
    o.all = Settle.reach(o, {})
    return o
end

-- Does somebody of them know how to build all of a piece?
function Settle.can(people, k)
    local m = Settle.piece(k)
    if m == nil then return false end
    for i = 1, #m.one.steps do
        local ok = false
        for j = 1, #people do if Work.knows(people[j], m.one.steps[i].thing) then ok = true end end
        if not ok then return false end
    end
    return true
end
local function count(t) local n = 0 for i = 1, #t do n = n + 1 end return n end
-- Their wishes, the strongest first: { { k, v, ... } }. (Beds and boards take turns: the more sleep on the
-- floor the sooner a bed; the more careful they are the sooner the windows.)
function Settle.wants(base, people, house)
    local out, care, n = {}, 0, #people
    for i = 1, n do care = care + Traits.personality(people[i], "caution") / n end
    local did, open = base.did or {}, 0
    local function add(k, v, e)
        local has = did[k] or 0
        if k ~= "bed" and k ~= "boards" and house.has[k] ~= nil then has = math.max(has, 1) end -- (there is one: whoever built it)
        if v > 0 and has < (e.most or 1) and (e.piece == nil or Settle.can(people, e.piece)) then e.k, e.v = k, v out[#out + 1] = e end
    end
    for i = 1, count(house.windows) do local w = house.windows[i] if not w.out and w.n < 2 then open = open + 1 end end
    if open > 0 then add("boards", 20 + care * 0.25, { most = 99, boards = 2 })
    elseif Places.now() - base.at > Settle.STRONG then
        for i = 1, #house.windows do local w = house.windows[i] if not w.out and w.n < 4 then open = open + 1 end end
        if open > 0 then add("boards", 4 + care * 0.2, { most = 99, boards = 4 }) end
    end
    add("bed", house.beds < n and 22 + (n - house.beds) * 8 or 0, { most = n, piece = "sleep_single", inside = true })
    add("water", HN.Paper.mains() and 14 or 38, { piece = "rain_water" })
    add("store", 10 + n * 4, { most = 1 + math.floor(n / 4), piece = n >= 4 and "storage_large" or "storage", inside = true })
    add("cook", 16, { piece = "cook_yard" })
    add("post", n >= 3 and (n - 2) * 8 + care * 0.1 or 0, { post = true })
    Settle.modules(out, base, people, add)
    table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.k < b.k end)
    return out
end

-- (v0.3.49) Modules that people made (HN_ModuleName), by what they are for and what somebody here can build. For
-- a wish there is already: the best of them and of the ready-made one, the next if there is no room for it. For
-- what they never thought of before: a wish of its own, a small one.
Settle.JOB = { bed = "sleep", water = "water", store = "store", cook = "cook", post = "guard" }
Settle.MORE = { farm = 12, care = 8, sit = 6, work = 6 }
function Settle.modules(out, base, people, add)
    local N = HN.ModuleName
    if N == nil then return end
    local any = false
    for _, m in ipairs(Module.all()) do if not m.mine then break end if m.job ~= nil then any = true end end -- (yours come first)
    if not any then return end
    local place = tostring(base.x) .. "," .. tostring(base.y)
    local function can(m) return Settle.can(people, m.key) end
    for i = 1, #out do
        local job = Settle.JOB[out[i].k]
        local l = job ~= nil and N.pick(job, place, #people, can, out[i].piece) or {}
        if #l > 0 and not (#l == 1 and l[1].key == out[i].piece) then out[i].list = l end
    end
    for job, v in pairs(Settle.MORE) do
        local l = N.pick(job, place, #people, can, nil)
        if #l > 0 then add(job, v, { list = l }) end
    end
end

---------------------------------------------------------------------------
-- Where it goes
---------------------------------------------------------------------------

function Settle.piece(k)
    for _, m in ipairs(Module.all()) do if m.key == k then return m end end
    return nil
end
-- Does all of a piece fit with its corner here?
function Settle.fits(id, piece, x, y, inside, house)
    local taken, room, cell = {}, nil, getCell()
    for i = 1, #piece.steps do
        local s = piece.steps[i]
        local t = s.thing.faces[s.f].tiles
        for k = 1, #t do
            if t[k].z + s.z == 0 then
                local tx, ty = x + s.x + t[k].x, y + s.y + t[k].y
                local q = key(tx, ty)
                if (house.inside[q] ~= nil) ~= inside or house.keep[q] or Base.at(tx, ty) ~= id then return false end
                if inside then room = room or house.inside[q] if house.inside[q] ~= room then return false end
                elseif cell:getGridSquare(tx, ty, 0) == nil or cell:getGridSquare(tx, ty, 0):getRoom() ~= nil then return false end
                taken[q] = true
            end
        end
        local why = Ghost.no(s.thing, s.f, x + s.x, y + s.y, s.z)
        if why ~= nil and why ~= "frame" and why ~= "doorway" then return false end
    end
    for i = 1, #piece.stand do
        local tx, ty = x + piece.stand[i][1], y + piece.stand[i][2]
        if not HN.Body.isStandable(cell:getGridSquare(tx, ty, 0)) then return false end
    end
    -- (nobody is cut off by it, not from a room and not from the way out)
    local lost, _, seen = 0, Settle.reach(house, {})
    for q in pairs(taken) do if seen ~= nil and seen[q] then lost = lost + 1 end end
    return Settle.reach(house, taken) == house.all - lost
end

-- One wish, made into plans. "made", "none" (no room for it), or nil: still looking.
function Settle.plan(id, base, s, wish)
    local house = s.house
    if wish.boards ~= nil then
        local n = 0
        for i = 1, #house.windows do
            local w = house.windows[i]
            if not w.out and w.n < wish.boards and n < Settle.BOARDS and Ghost.plan(base.who, "HN_Boards" .. wish.boards, w.f, w.x, w.y, 0) ~= nil then n = n + 1 end
        end
        return n > 0 and "made" or "none"
    end
    if wish.post and (wish.list == nil or (s.at or 1) > #wish.list) then
        s.at = nil
        local e = house.exit
        if e == nil then return "none" end
        return Base.set(id, "post", e.ix, e.iy, 0) == true and "made" or "none"
    end
    -- (v0.3.49: one after the other, until there is room for one)
    local made = wish.list ~= nil and wish.list[s.at or 1] or nil
    local m = made or Settle.piece(wish.piece)
    if m == nil then s.at = nil return "none" end
    local inside = wish.inside == true
    if m.mine then inside = not HN.ModuleName.walled(m) and (inside or m.job == "care" or m.job == "sit" or m.job == "work") end
    if s.list == nil then
        s.list, s.i = {}, 0
        if inside then for i = 1, #house.cells do s.list[i] = house.cells[i] end
        else
            for _, a in ipairs(base.areas) do for x = a[1], a[3] do for y = a[2], a[4] do if house.inside[key(x, y)] == nil then s.list[#s.list + 1] = { x, y } end end end end
        end
        table.sort(s.list, function(p, q)
            local dp, dq = HN.dist2(p[1], p[2], base.x, base.y), HN.dist2(q[1], q[2], base.x, base.y)
            if dp ~= dq then return dp < dq end
            if p[1] ~= q[1] then return p[1] < q[1] end
            return p[2] < q[2]
        end)
    end
    for _ = 1, Settle.SPOTS do
        s.i = s.i + 1
        local c = s.list[s.i]
        if c == nil then
            s.list = nil
            if wish.list ~= nil and (s.at or 1) < #wish.list + (wish.post and 1 or 0) then s.at = (s.at or 1) + 1 return nil end
            s.at = nil
            return "none"
        end
        for t = 1, #m.turns do
            local piece = m.faces[m.turns[t]]
            if Settle.fits(id, piece, c[1], c[2], inside, house) then
                s.list, s.at = nil, nil
                local n, set = Module.plan(base.who, piece, c[1], c[2], 0)
                if n > 0 and m.mine and HN.Points ~= nil then HN.Points.placed(id, m, m.turns[t], c[1], c[2], 0, set) end
                return n > 0 and "made" or "none"
            end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- The hours turned into things
---------------------------------------------------------------------------

function Settle.price(base, thing)
    local h = Settle.PUT * math.max(40, thing.time) / 200
    local tools, uses, short = nil, {}, {}
    local store = Settle.store
    for i = 1, #thing.needs do
        local q = thing.needs[i]
        if q.keep then
            if base.tl == nil or base.tl[q.types[1]] == nil then h, tools = h + Settle.TOOL, tools or {} tools[#tools + 1] = q.types[1] end
        else
            local has = store ~= nil and math.min(q.n, HN.tryOnce("settle.store.count", store.count, base.who, q.types) or 0) or 0
            if has > 0 then uses[#uses + 1] = { q.types, has } end
            if has < q.n then short[#short + 1] = { q.types, q.n } end
            h = h + (q.n - has) * (Settle.HOURS[q.types[1]] or Settle.OTHER)
        end
    end
    return h, tools, uses, short
end
local function best(people, thing)
    local who, lv = nil, -1
    for i = 1, #people do
        if Work.knows(people[i], thing) then
            local l = 0
            for k = 1, #thing.skills do l = math.max(l, Skills.level(people[i], thing.skills[k].id)) end
            if l > lv then who, lv = people[i], l end
        end
    end
    return who, lv
end
-- The next thing that can go up: id, plan, thing, who, level. Or nil and what holds the rest up.
local function next1(id, base, people)
    local l, why = Work.open(id, nil), #Work.open(id, nil) == 0 and "none" or "wait"
    table.sort(l, function(a, b) if a.p.at ~= b.p.at then return a.p.at < b.p.at end if (a.p.o or 0) ~= (b.p.o or 0) then return (a.p.o or 0) < (b.p.o or 0) end return a.id < b.id end)
    for i = 1, #l do
        local q = l[i]
        local who, lv = best(people, q.thing)
        if who == nil or Ghost.bad(q.p, q.thing) ~= nil then Work.why[q.id] = who == nil and "skill" or "full"
        elseif Ghost.ready(q.p) and Ghost.first(q.p) then return q, who, lv end
    end
    return nil, why
end
local function loaded(base)
    -- (the house, not all of the land: only so much is loaded round you)
    local x1, y1, x2, y2 = nil, nil, nil, nil
    for _, r in pairs(base.b) do x1, y1, x2, y2 = r[1], r[2], r[3], r[4] break end
    if x1 == nil then return false end
    local cell = getCell()
    return cell:getGridSquare(x1, y1, 0) ~= nil and cell:getGridSquare(x2, y2, 0) ~= nil and cell:getGridSquare(x1, y2, 0) ~= nil and cell:getGridSquare(x2, y1, 0) ~= nil
end
local function off(base, x, y)
    local x1, y1, x2, y2 = Base.bounds(base)
    return math.max(0, x1 - x, x - x2), math.max(0, y1 - y, y - y2)
end

-- Could you see it come to be?
function Settle.hidden(p, player)
    if HN.dist2(player:getX(), player:getY(), p.x, p.y) < Settle.FAR * Settle.FAR then return false end
    local sq = getCell():getGridSquare(p.x, p.y, p.z)
    return sq ~= nil and not sq:isCanSee(0)
end

-- What the next thing takes, put down where you do not see it, as near to where it goes as can be: they
-- have found it, and are about to build. False: you would see it, just now.
local function lay(id, base, q, people, player)
    local cell, best, bestD = getCell(), nil, nil
    for x = q.p.x - Settle.LAY_R, q.p.x + Settle.LAY_R do for y = q.p.y - Settle.LAY_R, q.p.y + Settle.LAY_R do
        local d = HN.dist2(x, y, q.p.x, q.p.y)
        if (bestD == nil or d < bestD) and Base.at(x, y) == id then
            local sq = cell:getGridSquare(x, y, 0)
            if sq ~= nil and HN.Body.isStandable(sq) and not sq:isCanSee(0) then best, bestD = sq, d end
        end
    end end
    if best == nil then return false end
    local s = Work.supply[id]
    for i = 1, #q.thing.needs do
        local e = q.thing.needs[i]
        local n = e.n
        if e.keep then -- (a tool: only if nobody of them has one, and there is none in the house)
            n = 1
            for k = 1, #e.types do
                for p = 1, #people do if Carry.count(people[p], e.types[k]) > 0 then n = 0 end end
                local l = s ~= nil and s.list[e.types[k]] or nil
                if l ~= nil and #l > 0 then n = 0 end
            end
        end
        for _ = 1, n do best:AddWorldInventoryItem(instanceItem(e.types[1]), ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0) end
    end
    q.p.laid, q.p.lx, q.p.ly = Places.now(), best:getX(), best:getY() -- (on the plan, and saved with it: never twice)
    return true
end
-- It was built without anybody by, after all: what still lies there of it goes.
local function takeUp(q)
    local sq = q.p.lx ~= nil and getCell():getGridSquare(q.p.lx, q.p.ly, 0) or nil
    if sq == nil then return end
    for i = 1, #q.thing.needs do
        local e, w = q.thing.needs[i], sq:getWorldObjects()
        local left = e.keep and 0 or e.n
        for k = w:size() - 1, 0, -1 do
            local o = w:get(k)
            for t = 1, left > 0 and #e.types or 0 do
                if o:getItem() ~= nil and o:getItem():getFullType() == e.types[t] then
                    sq:transmitRemoveItemFromSquare(o)
                    o:removeFromWorld()
                    o:removeFromSquare()
                    left = left - 1
                    break
                end
            end
        end
    end
end

-- One base that is loaded, once a second. True: there is more to do at once.
function Settle.look(id, base, player)
    local s = S[id]
    if s == nil then s = {} S[id] = s end
    local now = Places.now()
    if s.idle ~= nil and now < s.idle then return end
    local people = Settle.people(base)
    if #people == 0 then s.idle = now + 60 return end
    local q, who, lv = next1(id, base, people)
    if q ~= nil then
        local cost, tools, uses, short = Settle.price(base, q.thing)
        local store, hidden = Settle.store, Settle.hidden(q.p, player)
        if q.p.laid ~= nil then
            -- (paid for: it is theirs to do by hand; only what nobody has touched for days is taken as done)
            if not hidden or now - q.p.laid < Settle.LEFT then s.idle = now + 60 return end
            cost, tools, uses = 0, nil, {}
        end
        if (base.h or 0) < cost then
            for i = 1, store ~= nil and store.ask ~= nil and #short or 0 do HN.tryOnce("settle.store.ask", store.ask, base.who, "home:" .. short[i][1][1], short[i][1], short[i][2], "building") end
            s.idle = now + 60
            return
        end
        if hidden then
            s.hereAt = nil
            if q.p.laid ~= nil then HN.tryOnce("settle.takeUp", takeUp, q) end
            local made = HN.tryOnce("settle.put", Build.put, q.p.e, q.p.f, q.p.x, q.p.y, q.p.z, lv, nil)
            Ghost.drop(q.id)
            if made == nil then return end
            for i = 1, #q.thing.xp do Skills.gain(who, q.thing.xp[i].id, q.thing.xp[i].n, "building") end
        else
            -- (you are there: they do it by hand, those who are there. What you see just now is a moment old,
            -- and you may only be driving by: not before you have been there for a while)
            local t = HN.now()
            if s.hereAt == nil or t - (s.hereSeen or 0) > 5000 then s.hereAt = t end
            s.hereSeen = t
            if t - s.hereAt < Settle.HERE_MS then return end
            local by = false
            for i = 1, #people do if HN.RT.bodies[people[i].id] ~= nil and Work.knows(people[i], q.thing) then by = true end end
            if not by then s.idle = now + 30 return end
            if not Work.scan(id, base, HN.now()) then return end -- (what is in the house already: no second hammer)
            if not lay(id, base, q, people, player) then s.idle = now + 5 return end
            Work.again(id)
            Work.skip[q.id] = nil
            for i = 1, #people do if people[i].gNo ~= nil then people[i].gNo.build = nil end HN.Goals.news(people[i].id) end
        end
        base.h = base.h - cost
        for i = 1, store ~= nil and #uses or 0 do HN.tryOnce("settle.store.use", store.use, base.who, uses[i][1], uses[i][2]) end
        for i = 1, tools ~= nil and #tools or 0 do base.tl = base.tl or {} base.tl[tools[i]] = true end
        s.house = nil
        return true
    end
    if who == "wait" and s.stuck == nil then s.stuck = now end
    if who == "wait" and now - s.stuck < 7 * 1440 then
        -- (nobody of them can do what is left of it: they leave it, and think of something else)
        for _, p in ipairs(Work.open(id, nil)) do if Work.why[p.id] == nil then s.idle = now + 60 return end end
    end
    s.stuck = nil
    local can = 0
    for _, p in ipairs(Work.open(id, nil)) do if best(people, p.thing) ~= nil then can = can + 1 end end
    if can > 12 then s.idle = now + 60 return end
    if s.house == nil then
        s.house = Settle.read(base, people)
        s.list, s.at = nil, nil
        if s.house == nil then s.idle = now + 60 return end
        s.wants = Settle.wants(base, people, s.house)
    end
    local wish = s.wants[1]
    if wish == nil then s.idle, s.house = now + 6 * 60, nil return end
    local r = Settle.plan(id, base, s, wish)
    if r == nil then return true end
    base.did = base.did or {}
    if r == "made" then
        base.did[wish.k] = (base.did[wish.k] or 0) + 1
        HN.log(base.n .. "'s place wants: " .. wish.k)
        s.house = nil
    else
        base.did[wish.k] = 1000 -- (no room for it, here)
        table.remove(s.wants, 1)
    end
    return true
end

function Settle.step(player)
    if not Settle.ON or player == nil then return end
    local x, y = player:getX(), player:getY()
    for id, base in pairs(Base.all()) do
        if base.h ~= nil then -- (one of theirs)
            local dx, dy = off(base, x, y)
            local d = math.max(dx, dy)
            if d <= Settle.NEAR and loaded(base) then
                for _ = 1, d > Settle.FAR * 0.5 and Settle.TURNS or 1 do if not Settle.look(id, base, player) then break end end
            elseif S[id] ~= nil then S[id] = nil end
        end
    end
end
-- Nobody lives there any more: the land is free, what they built stays.
function Settle.tidy()
    local gone = {}
    local lived = {}
    for _, r in pairs(Store.records()) do if r.home ~= nil and not r.dead then lived[r.home.b] = true end end
    for id, base in pairs(Base.all()) do
        local any = false
        for b in pairs(base.b) do if lived[b] then any = true end end -- (whoever it is: Settle.hour sees to whose it is)
        if base.h ~= nil and not any then gone[#gone + 1] = id end
    end
    for i = 1, #gone do
        for _, q in ipairs(Work.open(gone[i], nil)) do Ghost.drop(q.id) end
        Base.giveUp(gone[i])
        S[gone[i]] = nil
    end
end
function Settle.reset() S, noLand = {}, {} end

return Settle
