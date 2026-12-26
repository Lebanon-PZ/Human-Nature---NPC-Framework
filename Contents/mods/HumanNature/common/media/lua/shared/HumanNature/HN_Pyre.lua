-- HN_Pyre.lua (land-and-graves-plan.md, part 3): the dead zombies round the house are piled up and burnt.
--
-- Joe (2026-12-25): "they clear dead zombies nearby, pile them, and burn them, as long as they aren't close
-- enough to anything else to start a big fire. Someone watches the fire with water to put it out if it goes
-- bad."
--
-- How fire behaves (42.23, read from IsoFire, IsoFireManager, IsoDeadBody and the tile definitions):
--  * One burning square burns every body on it, in ten seconds. So a pile is ONE square, and wants one fire.
--    Burning a body is StartFire(square, true, 100, 700): it lasts about 25 seconds. It takes 0.1 l of
--    petrol and one use of a light (ISBurnCorpseAction).
--  * A fire has strength: 100, less what the ground asks (grass and sand 35, tarmac 80). Each square it goes
--    to costs that again. From short grass it gets to the squares right beside it and no further. But dirt,
--    clay, paving, planks and most floors ask nothing: along those it goes on and on, and in a house it feeds
--    itself. Tall grass, bushes and wild plants give it 50 more. That, and not distance alone, makes a big fire.
--    Burnt grass asks nothing either, but it does not spread to a square that is burnt out.
--  * Rain stops it spreading. Wind does nothing to it. Trees, walls, furniture and things on a burning
--    square burn. A sandbox with fire spread off keeps it where it is.
--  * A square is put out with a litre of water (ten uses of 0.1 l) or one use of an extinguisher, 50 ticks.
-- So a safe place (Pyre.safe) is short grass or sand (no other floor within three tiles, no tall grass or bush
-- within two), with no tree, crop, fence, container, generator or thing lying there within Pyre.CLEAR tiles, no
-- building or car within Pyre.WIDE, and no grave of theirs. That is further than it can get.
--
-- What they do:
--  * pile: by day, two of a household at most drag them there one by one. Not a survivor somebody means to
--    bury (HN_Bury), not one you are dragging, none that died in the last Pyre.FRESH hours (you may want to look
--    through its pockets). With a dump on your land (HN_Zone) that is the pile, and carrying is its job.
--  * burn: enough of them there, or no more to fetch; somebody with a light and petrol, a safe place, nobody
--    near, and SOMEBODY ON WATCH WITH WATER AT THEIR POST FIRST. No petrol, no water, no safe place: the
--    pile lies there.
--  * firewatch: they stand clear of it, on the side the wind comes from, with the water in their hands. What
--    catches outside the pile they put out. Too much for one: another with water is called. Out of hand
--    (Pyre.LOST squares): everybody runs. If they fall, are hurt or have to run, somebody else takes over.
--  * It never burns where nobody is: you walk so far off that the ground will be put away, or it has burnt too
--    long, or it is still there after a save: it goes out (Pyre.out). That is ours, not the game's.
--  * Far away: on paper, with the day's round (HN_Cull). No fire.
--
-- Where it lives: saved: the save root's "pyres" (home -> { x, y, n, no = no place here until this minute,
-- lit = { at = game minute, sq = { { x, y }, ... } } }). Session: Pyre.seen (home -> bodies found), Pyre.watch
-- (home -> { id, ready, help }).
--
-- Call rate: Pyre.step once a game second. Looking for bodies: Pyre.SCAN squares a second (two calls each),
-- for one household at a time, 12 seconds, every two game hours, by day, with somebody at home. While
-- one burns: 121 squares a second, by two of them (more only if it gets away). Otherwise a few compares. Scores when the picker thinks. Two bodies
-- dragged at a time for a household, Pyre.MOST in a pile, Pyre.FIRES squares lit at once.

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
local Meal = require "HumanNature/HN_Meal"
local Talk = require "HumanNature/HN_Talk"
local Fire = require "HumanNature/HN_Fire"
local Happen = require "HumanNature/HN_Happen"
local Cull = require "HumanNature/HN_Cull"
local Bury = require "HumanNature/HN_Bury"

local Pyre = {}
HN.Pyre = Pyre

Pyre.ON = true
Pyre.R = 22                -- tiles round home that are looked over
Pyre.SCAN = 170
Pyre.SCAN_MIN = 120
Pyre.CLEAR, Pyre.WIDE = 4, 6
Pyre.FROM, Pyre.TO = 9, 28 -- the pile: so far from home, the nearest that will do
Pyre.LOOK = 500            -- squares looked at in one go at most, when a place for the pile is looked for (ten times a
                           -- second, and no longer than about a millisecond; only while one is looked for)
Pyre.FRESH = 3             -- hours a body is left alone
Pyre.HANDS, Pyre.TRIPS = 2, 6
Pyre.MOST, Pyre.LEAST = 12, 3
Pyre.FIRES = 3
Pyre.BAD = 3               -- refused so often for the place: another place
-- (burn: a short job with others waiting for it, so before foraging and shopping gone on with; under Peckish, 30)
Pyre.SCORE = { pile = 15, burn = 29, ready = 28, watch = 93, away = 95 }
Pyre.DAY = { 7, 18 }
Pyre.HP = 60
Pyre.PETROL = 0.1
Pyre.LITRE = 1             -- of water a square
Pyre.WATER = 1.5           -- litres a watch wants to have
Pyre.TICKS = { pour = 110, douse = 50 }
Pyre.POST = 4.5            -- tiles from the pile
Pyre.CALL, Pyre.LOST = 3, 9
Pyre.REACH = 30            -- a fire that got away is followed so far
Pyre.LONGEST_MS = 120000   -- a pile burns 25 seconds: after so long it is put out (also after a save) ...
Pyre.LONGEST = 6           -- ... and after so many game hours whatever the clock says
Pyre.NEAR = 33             -- you within this: it may be lit
Pyre.LEAVE = 45            -- you this far off: out with it, before the ground is put away
Pyre.REST_MIN = 120
Pyre.seen, Pyre.watch, Pyre.lost, Pyre.finding = {}, {}, {}, {}
Pyre.count = { piled = 0, lit = 0, doused = 0, out = 0, lost = 0, paper = 0 }
Stock.PULL.petrol, Stock.WORDS.petrol, Stock.ENOUGH.petrol = 0.3, "petrol for the pile", 1
Stock.KINDS[#Stock.KINDS + 1] = "petrol"

local floor = math.floor
local function name(rec) return Store.fullName(rec) end
local function all() return Store.houses("pyres") end
local function day() local h = HN.hourOfDay() return h >= Pyre.DAY[1] and h < Pyre.DAY[2] end
local function rest(rec, what, min) rec.gNo = rec.gNo or {} rec.gNo[what] = Places.now() + min end
local function resting(rec, what, nowMin) return rec.gNo ~= nil and rec.gNo[what] ~= nil and nowMin < rec.gNo[what] end
local function square(x, y) return getCell():getGridSquare(x, y, 0) end
local function say(rec, body, st, key) if not Goals.urgent(st) then Talk.say(rec.id, body, Talk.wording(key, Talk.manner(rec, st))) end end
local function burning(sq) return sq ~= nil and sq:has(IsoFlagType.burning) == true end

-- Free for this work: somebody at home, well enough, with nothing on their heels.
local function fit(rec, st)
    return rec.home ~= nil and not rec.home.far and st ~= nil and not st.asleep and (rec.party == nil or rec.party.lost ~= nil) and Health.overall(rec) >= Pyre.HP and not HN.Form.bad(rec)
        and Needs.level(rec, "hunger") <= 1 and Needs.level(rec, "thirst") <= 1 and Needs.level(rec, "fatigue") <= 2 and Cull.out[rec.home.b] == nil
end

---------------------------------------------------------------------------
-- The place
---------------------------------------------------------------------------

-- Sand or grass: the only floors that take strength from a fire (35). Dirt and clay take none, it runs on over
-- them (tile definitions). Grass that has burnt takes none either, but the game lets no fire SPREAD to a square
-- marked "burnt out". A body laid down there takes that mark away (addCorpse), so by the pile it is not asked.
local function natural(sq, by)
    local f = sq:getFloor()
    local t = f ~= nil and f:getTextureName() or nil
    if t == nil then return false end
    local n = tonumber((string.match(t, "^blends_natural_01_(%d+)$")))
    if n ~= nil then return n < 64 and HN.mod(n, 16) < 8 end
    n = tonumber((string.match(t, "^fencing_burnt_01_(%d+)$")))
    return n ~= nil and n >= 24 and n <= 31 and (by or sq:has(IsoFlagType.burntOut) == true)
end
-- Nothing on it that burns or that anybody would miss. (Tall grass, bushes, wild plants: each gives a fire 50 more.)
-- nil: nothing. Else what it is.
function Pyre.why(sq, by)
    if not sq:isOutside() then return "indoors" end
    if sq:HasTree() then return "tree" end
    if not sq:isFree(false) then return "not free" end
    if sq:getSpecialObjects():size() > 0 or sq:getGenerator() ~= nil then return "something built" end
    if sq:getWorldObjects():size() > 0 then return "things lying there" end
    local l = sq:getObjects()
    for i = 0, l:size() - 1 do if (l:get(i):getContainerCount() or 0) > 0 then return "a container" end end
    if SFarmingSystem ~= nil and SFarmingSystem.instance:getLuaObjectAt(sq:getX(), sq:getY(), 0) ~= nil then return "crops" end
    if not natural(sq, by) then return "floor" end
    if sq:has(IsoFlagType.vegitation) then return "plants" end
    return nil
end
-- How near the pile may that be? The sums (IsoFire): the pile has 100 less its floor, 65, and 100 on a spot burnt
-- before. The first square beside it gets 30 of that and has nothing left; by an old spot 65, and keeps 30:
-- enough for one more square of a floor that asks nothing, and from there it runs. So such a floor must be
-- further off than two squares, plants further than one. One more each, to be safe; things worth keeping CLEAR.
local RING = { floor = 3, plants = 2 }
-- May it burn here? wide: squares round (x, y) that may burn as well (a dump). Then: why not; the square in the
-- way, and how near to it no fire may be.
Pyre.looked = 0 -- (squares looked at so far, for Pyre.place)
-- known: what is known of the squares already, kept by whoever asks for many places at once (Pyre.search).
function Pyre.safe(x, y, wide, known)
    local clear, far = Pyre.CLEAR + (wide or 0), Pyre.WIDE + (wide or 0)
    for dx = -far, far do
        for dy = -far, far do
            local sq, k = nil, (x + dx) * 100000 + y + dy
            local c = known ~= nil and known[k] or nil
            if c == nil then
                sq = square(x + dx, y + dy)
                Pyre.looked = Pyre.looked + 1
                if sq == nil then return false, "not all of it is loaded" end
                c = (sq:isInARoom() or not sq:isOutside()) and 1 or sq:isVehicleIntersecting() and 2 or 0
                if known ~= nil then known[k] = c end
            end
            if c == 1 then return false, "a building is too near", x + dx, y + dy, far end
            if c == 2 then return false, "a car is too near", x + dx, y + dy, far end
            local m = math.max(math.abs(dx), math.abs(dy))
            local what, by = nil, m <= (wide or 0)
            if m <= clear then
                if known ~= nil and not by then what = known[-k] end
                if what == nil then
                    sq = sq or square(x + dx, y + dy)
                    what = Pyre.why(sq, by) or false
                    if known ~= nil and not by then known[-k] = what end
                end
                if what == false then what = nil end
            end
            local r = what ~= nil and (RING[what] or Pyre.CLEAR) + (wide or 0) or -1
            if m <= r then
                local f = what == "floor" and (sq or square(x + dx, y + dy)):getFloor() or nil
                return false, "something near it could catch (" .. what .. (f ~= nil and " " .. tostring(f:getTextureName()) or "") .. " at " .. (x + dx) .. "," .. (y + dy) .. ")", x + dx, y + dy, r
            end
        end
    end
    for _, g in ipairs(Bury.graves()) do if math.abs(g.x - x) <= far and math.abs(g.y - y) <= far then return false, "a grave is too near" end end
    return true
end
-- Your dump, if there is one and it is theirs to use (HN_Zone, HN_Base).
function Pyre.dump(rec)
    if HN.Zone == nil or HN.Base == nil or HN.Watch == nil or HN.Watch.base == nil or HN.Base.parts == nil then return nil end
    local id, base = HN.Watch.base(rec)
    return id ~= nil and base ~= nil and base.parts ~= nil and HN.Base.parts(base, "dump")[1] or nil
end
-- Nobody's to burn: a survivor, one of the dead people the world begins with (Joe: "dead zombies"), you, or you as you walked after death, with all you had on you (HNYou, put there
-- when that one is killed; the game hands the note on to the body).
local function spared(d)
    if not d:isZombie() then return true end
    local md = d:hasModData() and d:getModData() or nil
    return md ~= nil and (md.HNDead ~= nil or md.HNYou ~= nil) or Bury.keeps(d)
end
-- One of those within three tiles? They would burn as well, and nobody carries them off.
local function sparedNear(x, y)
    for dx = -3, 3 do
        for dy = -3, 3 do
            local sq = square(x + dx, y + dy)
            local l = sq ~= nil and sq:getDeadBodys() or nil
            for i = 0, l ~= nil and l:size() - 1 or -1 do if spared(l:get(i)) then return x + dx, y + dy end end
        end
    end
    return nil
end
-- Is this by the pile of another home?
function Pyre.others(x, y, b, r)
    for k, q in pairs(all()) do if k ~= b and q.x ~= nil and math.abs(q.x - x) <= r and math.abs(q.y - y) <= r then return true end end
    return false
end
-- Does a pile of theirs burn there, whoever lit it?
function Pyre.alight(x, y)
    for _, q in pairs(all()) do if q.lit ~= nil and math.abs(q.x - x) <= 3 and math.abs(q.y - y) <= 3 then return true end end
    return false
end
-- Every square the pile may be on, as steps from home, the nearest first. Once, when the file is read.
local STEPS = {}
for dx = -Pyre.TO, Pyre.TO do
    for dy = -Pyre.TO, Pyre.TO do
        local r = dx * dx + dy * dy
        if r >= Pyre.FROM * Pyre.FROM and r <= Pyre.TO * Pyre.TO then STEPS[#STEPS + 1] = { dx, dy, r } end
    end
end
table.sort(STEPS, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
-- The pile of this home: { x, y, ... }, chosen the first time; nil: nowhere. nil, "looking": it is being
-- looked for (Pyre.search), ask again. (v0.3.44: all of it in one go held the game up for most of a second.)
function Pyre.place(rec)
    local b, t = rec.home.b, all()
    if t[b] ~= nil and t[b].lit ~= nil then return t[b] end
    local d = HN.tryOnce("pyre.dump", Pyre.dump, rec)
    if d ~= nil and d.z == 0 then
        if t[b] == nil or t[b].x ~= d.x or t[b].y ~= d.y then t[b] = { x = d.x, y = d.y, dump = true } end
        return t[b]
    end
    local p = t[b]
    if p ~= nil and p.x ~= nil and not p.dump then
        -- (an empty one is looked at again, once in two hours: there may stand something by now)
        if (p.n or 0) > 0 or p.lit ~= nil or p.seen ~= nil and Places.now() - p.seen < Pyre.SCAN_MIN or square(p.x, p.y) == nil then return p end
        p.seen = Places.now()
        if Pyre.safe(p.x, p.y) then return p end
        t[b], p = nil, nil
    end
    if p ~= nil and p.no ~= nil and Places.now() < p.no then return nil end
    if Pyre.finding[b] == nil then Pyre.finding[b] = { x = rec.home.x, y = rec.home.y, i = 0, no = {}, known = {} } end
    return nil, "looking"
end
-- Go on looking, for a millisecond or so: the nearest that will do.
function Pyre.search(b)
    local f, t = Pyre.finding[b], all()
    local upTo, asked, from = Pyre.looked + Pyre.LOOK, 0, getTimestampMs()
    while Pyre.looked < upTo and asked < Pyre.LOOK and getTimestampMs() - from < 1 do
        f.i, asked = f.i + 1, asked + 1
        local o = STEPS[f.i]
        if o == nil then
            Pyre.finding[b] = nil
            t[b] = { no = Places.now() + 1440 }
            return
        end
        local x, y = f.x + o[1], f.y + o[2]
        -- (what stood in the way of one stands in the way of all round it: those are not asked again)
        if not f.no[x * 100000 + y] and not Pyre.others(x, y, b, Pyre.WIDE) then
            local ok, _, wx, wy, r = Pyre.safe(x, y, nil, f.known)
            if ok then
                wx, wy = sparedNear(x, y)
                Pyre.looked = Pyre.looked + 49
                ok, r = wx == nil, 3
            end
            if ok then
                Pyre.finding[b] = nil
                t[b] = { x = x, y = y, n = 0 }
                return
            end
            if wx ~= nil then for ax = wx - r, wx + r do for ay = wy - r, wy + r do f.no[ax * 100000 + ay] = true end end end
        end
    end
end

---------------------------------------------------------------------------
-- The bodies
---------------------------------------------------------------------------

function Pyre.risen(z) if z:isReanimatedPlayer() then z:getModData().HNYou = true end end
Events.OnZombieDead.Add(function(z) HN.tryOnce("pyre.you", Pyre.risen, z) end)
-- One of the dead they may take away?
function Pyre.takes(d)
    if d:isAnimal() or spared(d) then return false end
    if getGameTime():getWorldAgeHours() - d:getDeathTime() < Pyre.FRESH then return false end
    for _, q in pairs(Bury.drag) do if q.dead == d then return false end end
    local you = getSpecificPlayer(0)
    return not (you ~= nil and you:isDraggingCorpse() and HN.dist2(you:getX(), you:getY(), d:getX(), d:getY()) <= 9)
end
local function bodyOn(sq, b)
    local l = sq ~= nil and sq:getDeadBodys() or nil
    if l == nil or l:size() == 0 or burning(sq) or Pyre.others(sq:getX(), sq:getY(), b, 1) then return nil end
    for i = 0, l:size() - 1 do if Pyre.takes(l:get(i)) then return l:get(i) end end
    return nil
end
-- How many lie on the pile, and may all of them be burnt?
function Pyre.pile(p)
    local n, ok, sqs = 0, true, {}
    local r = p.dump and 1 or 0
    for dx = -r, r do
        for dy = -r, r do
            local sq = square(p.x + dx, p.y + dy)
            local l = sq ~= nil and sq:getDeadBodys() or nil
            local here = l ~= nil and l:size() or 0
            for i = 0, here - 1 do
                local d = l:get(i)
                if not d:isAnimal() and spared(d) then ok = false end
            end
            if here > 0 then n = n + here sqs[#sqs + 1] = { p.x + dx, p.y + dy, here } end
        end
    end
    table.sort(sqs, function(a, b) return a[3] > b[3] end)
    while #sqs > Pyre.FIRES do table.remove(sqs) end
    return n, ok, sqs
end
-- Look round the house for them, a few squares at a time.
function Pyre.scan(rec)
    local b, h, w = rec.home.b, rec.home, Pyre.R * 2 + 1
    local s = Pyre.seen[b]
    if s == nil then s = { list = {}, i = 0 } Pyre.seen[b] = s end
    if s.i == 0 then
        if s.at ~= nil and Places.now() - s.at < Pyre.SCAN_MIN then return false end
        s.new = {}
    end
    local p = all()[b]
    for _ = 1, Pyre.SCAN do
        local x, y = h.x - Pyre.R + HN.mod(s.i, w), h.y - Pyre.R + floor(s.i / w)
        if not (p ~= nil and p.x == x and p.y == y) and bodyOn(square(x, y), b) ~= nil then s.new[#s.new + 1] = { x = x, y = y } end
        s.i = s.i + 1
        if s.i >= w * w then
            s.list, s.new, s.i, s.at = s.new, nil, 0, Places.now()
            -- (you may have cleared it yourself, or drawn your dump somewhere else)
            if p ~= nil and p.dump and p.lit == nil then
                local d = HN.tryOnce("pyre.dump", Pyre.dump, rec)
                if d == nil or d.x ~= p.x or d.y ~= p.y then all()[b], p = nil, nil end
            end
            if p ~= nil and p.x ~= nil and p.lit == nil and square(p.x, p.y) ~= nil then p.n = Pyre.pile(p) end
            if #s.list > 0 then for id in pairs(HN.RT.bodies) do local r = Store.get(id) if r ~= nil and r.home ~= nil and r.home.b == b then Goals.news(id) end end end
            return true
        end
    end
    return true
end

---------------------------------------------------------------------------
-- pile
---------------------------------------------------------------------------

local function hands(b, not_)
    local n = 0
    for id in pairs(HN.RT.bodies) do
        local r, st = Store.get(id), HN.RT.walk[id]
        if id ~= not_ and r ~= nil and r.home ~= nil and r.home.b == b and st ~= nil and st.goal ~= nil and st.goal.name == "pile" then n = n + 1 end
    end
    return n
end
Goals.add({
    name = "pile", word = "the dead", keep = 5, restMin = Pyre.REST_MIN,
    score = function(rec, st, nowMin, x, y)
        if not Pyre.ON or not fit(rec, st) or not day() or resting(rec, "pile", nowMin) then return 0 end
        local s, p = Pyre.seen[rec.home.b], all()[rec.home.b]
        -- (the one they are after, or have hold of, is on the list no more: they see that one through)
        local g = st.goal
        local busy = Bury.drag[rec.id] ~= nil or g ~= nil and g.name == "pile" and g.q ~= nil
        if s == nil or #s.list == 0 and not busy or Pyre.finding[rec.home.b] ~= nil or p ~= nil and (p.lit ~= nil or p.dump or (p.n or 0) >= Pyre.MOST or p.no ~= nil and nowMin < p.no) or HN.dist2(x, y, rec.home.x, rec.home.y) > 1600 then return 0 end
        if hands(rec.home.b, rec.id) >= Pyre.HANDS then return 0 end
        return math.max(0, Pyre.SCORE.pile + math.min(4, #s.list) - HN.Weather.putOff(rec, st) / 2)
    end,
    setOut = function() return "clears away the dead zombies" end,
    own = function(body, rec, st, g, now)
        g.who = rec.id
        local function over(text, min)
            Bury.drag[rec.id] = nil
            rest(rec, "pile", min or 60)
            for _, m in ipairs(Cull.household(rec.home.b)) do if m.rec.id ~= rec.id then Goals.news(m.rec.id) end end -- (whoever has the petrol)
            return name(rec) .. " " .. text
        end
        local b, s = rec.home.b, Pyre.seen[rec.home.b]
        local p, why = Pyre.place(rec)
        if why == "looking" then return over("thinks about where to pile the dead", 1) end
        if p == nil then return over("finds no safe place to pile the dead", 720) end
        if p.dump then return over("leaves the dead to whoever sees to the dump") end
        if p.lit ~= nil then return over("keeps clear of the fire") end
        if Goals.zombieNear(st, now, body:getX(), body:getY(), Goals.SAFE_R) then return over("leaves the dead lying: a zombie is about", 30) end
        if not day() then return over("leaves the rest for tomorrow") end
        local d = Bury.drag[rec.id]
        if d ~= nil then
            if g.sx == nil then g.sx, g.sy = Places.standBeside(p.x, p.y, 0, body:getX(), body:getY()) end
            local there = false
            if g.sx ~= nil then there = Cull.to(body, rec, st, g, g.sx, g.sy, 0, 1.7) end
            if there == false then return over("can't get to the pile", 240) end
            if there == nil then return nil end
            local sq = square(p.x, p.y)
            if d.dead:getSquare() ~= nil and sq ~= nil then Bury.move(d.dead, sq, p.x + 0.5, p.y + 0.5) end
            Bury.drag[rec.id], g.sx = nil, nil
            p.n = Pyre.pile(p)
            g.trips = (g.trips or 0) + 1
            Pyre.count.piled = Pyre.count.piled + 1
            HN.log(name(rec) .. " puts a body on the pile (" .. p.n .. " there)")
            if g.trips >= Pyre.TRIPS or p.n >= Pyre.MOST then return over("has carried enough for now") end
            return nil
        end
        if g.q == nil then
            local best = nil
            for i = 1, s ~= nil and #s.list or 0 do
                local v = HN.dist2(body:getX(), body:getY(), s.list[i].x, s.list[i].y)
                if best == nil or v < best then best, g.q, g.qi = v, s.list[i], i end
            end
            if g.q == nil then return over("has cleared away the dead", 30) end
            table.remove(s.list, g.qi)
        end
        local dead = bodyOn(square(g.q.x, g.q.y), b)
        if dead == nil then g.q = nil return nil end
        local sx, sy = Places.standBeside(g.q.x, g.q.y, 0, body:getX(), body:getY())
        local there = false
        if sx ~= nil then there = Cull.to(body, rec, st, g, sx, sy, 0, 1.7) end
        if there == nil then return nil end
        if there == false then g.q = nil return nil end
        Bury.drag[rec.id] = { body = body, dead = dead, e = { x = g.q.x, y = g.q.y, z = 0 }, at = now }
        g.q = nil
        return nil
    end,
    ownStop = function(g) if g.who ~= nil then Bury.drag[g.who] = nil end g.sx = nil end,
})

---------------------------------------------------------------------------
-- Water, petrol
---------------------------------------------------------------------------

local readHook = Carry.readHook
Carry.readHook = function(item, e)
    readHook(item, e)
    if Pyre.ON and e.t == "Base.Extinguisher" then e.ex = item:getCurrentUses() end
end
local function wet(e) return (e.ft == "Water" or e.ft == "TaintedWater") and (e.fl or 0) > 0 end
-- Litres of water they have; one use of an extinguisher counts as one (that is a square, either way).
function Pyre.water(rec)
    local l, ex = 0, 0
    Carry.best(rec, function(e) if wet(e) then l = l + e.fl elseif (e.ex or 0) > 0 then ex = ex + e.ex end return nil end)
    return l + ex + 0.0001
end
local function shows(rec) return Carry.best(rec, function(e) if (e.ex or 0) > 0 then return 100 end return wet(e) and e.fl or nil end) end
function Pyre.spend(rec)
    local x = Carry.best(rec, function(e) return (e.ex or 0) > 0 and 1 or nil end)
    if x ~= nil then x.ex = x.ex - 1 x.u = x.ex Carry.touch(rec) return true end
    if Pyre.water(rec) < 1 then return false end
    local left = Pyre.LITRE
    for _ = 1, 12 do
        local e = left > 0.001 and Carry.best(rec, function(q) return wet(q) and q.fl or nil end) or nil
        if e == nil then break end
        local n = math.min(left, e.fl)
        e.fl, left = e.fl - n, left - n
        if e.fl < 0.005 then e.fl, e.ft, e.fp = nil, nil, nil end
    end
    Carry.touch(rec)
    return true
end
function Pyre.petrol(rec) return Carry.best(rec, function(e) return e.ft == "Petrol" and (e.fl or 0) >= Pyre.PETROL and e.fl or nil end) end

-- A light: their own, or lent by somebody at home. The entry, and whose it is.
local function lightFor(rec)
    local l = Fire.means(rec).light
    if l ~= nil then return l, rec end
    for _, m in ipairs(Cull.household(rec.home.b)) do
        l = Fire.means(m.rec).light
        if l ~= nil then return l, m.rec end
    end
    return nil
end
-- You are near enough for it to burn to the end before the ground is put away.
local function inReach(p)
    local you = getSpecificPlayer(0)
    return you == nil or HN.dist2(you:getX(), you:getY(), p.x, p.y) <= Pyre.NEAR * Pyre.NEAR
end
-- Who of the house could stand watch: the one with the most water; the one who lights it only if there is
-- nobody else.
function Pyre.pick(b, lighter, no)
    local best, bestV = nil, nil
    for _, m in ipairs(Cull.household(b)) do
        local w = Pyre.water(m.rec)
        if w >= Pyre.WATER and not (no ~= nil and no[m.rec.id]) and fit(m.rec, m.st) and not Goals.urgent(m.st) and HN.dist2(m.body:getX(), m.body:getY(), m.rec.home.x, m.rec.home.y) <= 1600 then
            local v = math.min(w, 6) - (m.rec.id == lighter and 100 or 0)
            if bestV == nil or v > bestV then best, bestV = m.rec, v end
        end
    end
    return best
end

---------------------------------------------------------------------------
-- burn
---------------------------------------------------------------------------

-- Is the pile ready to be lit? The squares, or nil and why not.
function Pyre.ready(rec, p)
    local n, ok, sqs = Pyre.pile(p)
    p.n = n
    if n < Pyre.LEAST then return nil, "too few" end
    if not ok then return nil, "somebody lies there who is not to be burnt" end
    local w = p.dump and 1 or 0
    local good, why = Pyre.safe(p.x, p.y, w)
    if not good then return nil, why, true end
    for dx = -3 - w, 3 + w do -- (whoever lies beside it would burn as well)
        for dy = -3 - w, 3 + w do
            if math.max(math.abs(dx), math.abs(dy)) > w then
                local sq = square(p.x + dx, p.y + dy)
                if sq ~= nil and sq:getDeadBodys():size() > 0 then return nil, "a body lies beside it", true, true end
            end
        end
    end
    return sqs
end
-- Anybody too near the pile? but: who is lighting it.
local function near(p, but, r)
    local you = getSpecificPlayer(0)
    if you ~= nil and HN.dist2(you:getX(), you:getY(), p.x + 0.5, p.y + 0.5) <= r * r then return true end
    for id, b in pairs(HN.RT.bodies) do if id ~= but and HN.dist2(b:getX(), b:getY(), p.x + 0.5, p.y + 0.5) <= r * r then return true end end
    return false
end
function Pyre.light(p, sqs)
    local any = false
    for i = 1, #sqs do
        local sq = square(sqs[i][1], sqs[i][2])
        if sq ~= nil then
            IsoFireManager.StartFire(getCell(), sq, true, 100, 700)
            any = any or burning(sq)
        end
    end
    if not any then return false end
    p.lit = { at = Places.now(), sq = sqs }
    p.litMs = HN.now()
    Pyre.count.lit = Pyre.count.lit + 1
    return true
end

-- Why this person does not go to burn the pile now; nil: they may.
function Pyre.wait(rec, st, nowMin, x, y)
    if not Pyre.ON or not fit(rec, st) then return "not fit for it" end
    if not day() then return "it is dark" end
    if resting(rec, "burn", nowMin) then return "tried a while ago" end
    local b = rec.home.b
    local p, s, w = all()[b], Pyre.seen[b], Pyre.watch[b]
    if p == nil or p.x == nil then return "no pile" end
    if Pyre.alight(p.x, p.y) then return "it burns" end
    if HN.dist2(x, y, rec.home.x, rec.home.y) > 1600 then return "too far from home" end
    if w ~= nil and w.lighter ~= rec.id then return "somebody else is at it" end
    if not p.dump and (p.n or 0) < Pyre.LEAST then return "too few on it" end
    if not p.dump and (p.n or 0) < Pyre.MOST and s ~= nil and #s.list > 0 then return "more to fetch" end
    if hands(b) > 0 then return "somebody still carries" end
    if Pyre.petrol(rec) == nil then return "no petrol" end
    if not inReach(p) then return "you are too far off" end
    if lightFor(rec) == nil then return "no light" end
    return nil
end
Goals.add({
    name = "burn", word = "the pile", keep = 10, restMin = Pyre.REST_MIN,
    score = function(rec, st, nowMin, x, y) return Pyre.wait(rec, st, nowMin, x, y) == nil and Pyre.SCORE.burn or 0 end,
    setOut = function() return "goes to burn the pile" end,
    own = function(body, rec, st, g, now)
        local b = rec.home.b
        local p = all()[b]
        local function over(text, min)
            if Pyre.watch[b] ~= nil and (p == nil or p.lit == nil) then Goals.news(Pyre.watch[b].id) Pyre.watch[b] = nil end
            rest(rec, "burn", min or Pyre.REST_MIN)
            HN.log(name(rec) .. " " .. text)
            return name(rec) .. " " .. text
        end
        if p == nil or Pyre.alight(p.x, p.y) then return over("leaves the pile") end
        local w = Pyre.watch[b]
        if w == nil then
            local sqs, why, bad, fetch = Pyre.ready(rec, p)
            if sqs == nil then
                if fetch and Pyre.seen[b] ~= nil then Pyre.seen[b].at = nil end -- (one of the zombies: it is found and carried over)
                p.bad = bad and (p.bad or 0) + 1 or p.bad
                if (p.bad or 0) >= Pyre.BAD and not p.dump then all()[b] = nil end -- (it will not get better: another place, and they are carried there)
                return over("does not light the pile: " .. why, fetch and 45 or 360)
            end
            p.bad = nil
            local who = Pyre.pick(b, rec.id)
            if who == nil then return over("does not light the pile: nobody has water enough to stand by", 30) end
            w = { id = who.id, lighter = rec.id, since = now }
            Pyre.watch[b] = w
            Goals.news(who.id)
            HN.log(name(rec) .. " will burn the pile; " .. (who.id == rec.id and "and watches it as well" or name(who) .. " stands by with water"))
        end
        if w.id ~= rec.id and not w.ready then
            if now - w.since > 90000 then return over("does not light the pile: nobody came to stand by", 30) end
        end
        if g.till == nil then
            if g.sx == nil then g.sx, g.sy = Places.standBeside(p.x, p.y, 0, body:getX(), body:getY()) end
            local there = false
            if g.sx ~= nil then there = Cull.to(body, rec, st, g, g.sx, g.sy, 0, 1.7) end
            if there == false then return over("can't get to the pile") end
            if there == nil or w.id ~= rec.id and not w.ready then return nil end
            local sqs, why = Pyre.ready(rec, p)
            if sqs == nil then return over("does not light the pile: " .. why, 360) end
            if near(p, rec.id, 3) then
                g.nearAt = g.nearAt or now
                if now - g.nearAt > 60000 then return over("does not light the pile: somebody stands too near", 60) end
                return nil
            end
            g.nearAt = nil
            local can = Pyre.petrol(rec)
            if can == nil then return over("has no petrol left") end
            body:faceLocationF(p.x + 0.5, p.y + 0.5)
            g.till = now + Pyre.TICKS.pour / 48 * 1000
            if Meal.start(body, rec, st, { move = "water", tool = instanceItem(can.t) }, now) then g.mealOf = st end
            return nil
        end
        if now < g.till then return nil end
        g.till = nil
        Goals.stopUse(g)
        -- (asked again at the last moment: the watch at their post, nobody near, nothing in the way)
        local sqs, why = Pyre.ready(rec, p)
        local guard, gst = Store.get(w.id), HN.RT.walk[w.id]
        if sqs == nil then return over("does not light the pile: " .. why, 360) end
        if guard == nil or gst == nil or Goals.urgent(gst) or w.id ~= rec.id and (not w.ready or gst.asleep or HN.dist2(guard.x, guard.y, p.x, p.y) > 64) or Pyre.water(guard) < Pyre.WATER then return over("does not light the pile: nobody stands by any more", 60) end
        if near(p, rec.id, 3) then return nil end
        if not inReach(p) then return over("does not light the pile: you are going off", 60) end
        local can, light, whose = Pyre.petrol(rec), lightFor(rec)
        if can == nil or light == nil then return over("has nothing left to light it with") end
        can.fl = can.fl - Pyre.PETROL
        if can.fl < 0.005 then can.fl, can.ft, can.fp = nil, nil, nil end
        Fire.strike(whose, light)
        if not Pyre.light(p, sqs) then return over("can't get it to burn", 1440) end
        rest(rec, "burn", Pyre.REST_MIN)
        Goals.news(w.id)
        return name(rec) .. " sets fire to the pile (" .. (p.n or 0) .. " on it)"
    end,
    ownStop = function(g) g.till, g.sx = nil, nil end,
})

---------------------------------------------------------------------------
-- firewatch
---------------------------------------------------------------------------

-- What burns round the pile: how many squares of it, and those outside it.
function Pyre.look(p)
    local mine, inn, out = {}, 0, {}
    for _, s in ipairs(p.lit ~= nil and p.lit.sq or {}) do mine[s[1] .. "," .. s[2]] = true end
    -- five tiles round; and three further than it has ever got
    local r, last, far = p.lit ~= nil and p.lit.r or 5, -1, 0
    while last < r do
        for dx = -r, r do
            for dy = -r, r do
                local x, y, m = p.x + dx, p.y + dy, math.max(math.abs(dx), math.abs(dy))
                if m > last and burning(square(x, y)) then
                    far = math.max(far, m)
                    if mine[x .. "," .. y] then inn = inn + 1 else out[#out + 1] = { x = x, y = y } end
                end
            end
        end
        last, r = r, math.max(r, math.min(Pyre.REACH, far + 3))
    end
    if p.lit ~= nil and r > 5 then p.lit.r = r end
    return inn, out
end
-- Out with all of it (ours: a fire nobody can see to must not go on).
function Pyre.out(b, why)
    local p = all()[b]
    if p == nil or p.lit == nil then return end
    local n, out = Pyre.look(p)
    for i = 1, #out do square(out[i].x, out[i].y):stopFire() end
    for _, s in ipairs(p.lit.sq) do local sq = square(s[1], s[2]) if burning(sq) then sq:stopFire() end end
    n = n + #out
    Pyre.over(b)
    Pyre.count.out = Pyre.count.out + 1
    HN.log("the fire by the pile at " .. p.x .. "," .. p.y .. " is put out: " .. why .. " (" .. n .. " squares)")
end
function Pyre.over(b)
    local p, w = all()[b], Pyre.watch[b]
    if p ~= nil then p.lit, p.litMs, p.n = nil, nil, HN.tryOnce("pyre.pile", Pyre.pile, p) or 0 end
    Pyre.watch[b] = nil
    if w ~= nil then Goals.news(w.id) if w.help ~= nil then Goals.news(w.help) end end
end

-- Where to stand: clear of it, on the side the wind comes from (so that the smoke goes the other way).
function Pyre.post(p, body, other)
    local cm = getClimateManager()
    local a = HN.tryOnce("pyre.wind", function() return cm:getWindAngleRadians() end) or 0
    for _, turn in ipairs(other and { 0.9, -0.9, 1.8, -1.8, 3.1 } or { 0, 0.6, -0.6, 1.4, -1.4, 2.4, 3.1 }) do
        local x, y = floor(p.x + 0.5 - math.cos(a + turn) * Pyre.POST), floor(p.y + 0.5 - math.sin(a + turn) * Pyre.POST)
        local sq = square(x, y)
        if sq ~= nil and HN.Body.isStandable(sq) and not burning(sq) then return x, y end
    end
    return nil
end
local function mine(rec)
    if rec.home == nil then return nil end
    local w = Pyre.watch[rec.home.b]
    if w ~= nil and (w.id == rec.id or w.help == rec.id) then return w, all()[rec.home.b] end
    return nil
end
Goals.add({
    name = "firewatch", word = "the fire", keep = 5,
    score = function(rec, st)
        if not Pyre.ON or st == nil then return 0 end
        local w, p = mine(rec)
        if w == nil or p == nil then return 0 end
        if p.lit ~= nil then return Pyre.SCORE.watch end
        return w.id == rec.id and w.lighter ~= rec.id and Pyre.SCORE.ready or 0
    end,
    setOut = function() return "stands by the fire with water" end,
    own = function(body, rec, st, g, now)
        local w, p = mine(rec)
        if w == nil or p == nil then return name(rec) .. " leaves the pile" end
        g.wb, g.wid = rec.home.b, rec.id
        local out = {}
        if p.lit ~= nil then
            local inn
            inn, out = Pyre.look(p)
            if inn == 0 and #out == 0 and now - (p.litMs or 0) > 3000 then
                Pyre.over(rec.home.b)
                rest(rec, "pile", 30)
                return name(rec) .. " has seen the fire out"
            end
            if #out >= Pyre.LOST then
                Pyre.lost[rec.home.b] = { x = p.x, y = p.y, till = now + 60000 }
                Pyre.count.lost = Pyre.count.lost + 1
                say(rec, body, st, "firelost")
                for _, m in ipairs(Cull.household(rec.home.b)) do Goals.news(m.rec.id) end
                return name(rec) .. " gives it up: the fire is out of hand"
            end
            if #out >= Pyre.CALL and w.help == nil then
                local h = Pyre.pick(rec.home.b, nil, { [rec.id] = true })
                w.help = h ~= nil and h.id or false
                if h ~= nil then say(rec, body, st, "firehelp") Goals.news(h.id) end
            end
        end
        if g.till ~= nil then
            if now < g.till then return nil end
            g.till = nil
            Goals.stopUse(g)
            local sq = g.at ~= nil and square(g.at.x, g.at.y) or nil
            if burning(sq) and Pyre.spend(rec) then
                sq:stopFire()
                Pyre.count.doused = Pyre.count.doused + 1
                HN.log(name(rec) .. " puts out " .. g.at.x .. "," .. g.at.y)
            end
            g.at, g.sx, g.shown = nil, nil, nil
            return nil
        end
        -- something has caught that should not: the nearest first
        if #out > 0 and Pyre.water(rec) >= 1 then
            if g.at == nil or not burning(square(g.at.x, g.at.y)) then
                local best = nil
                for i = 1, #out do
                    local v = HN.dist2(body:getX(), body:getY(), out[i].x, out[i].y)
                    if best == nil or v < best then best, g.at = v, out[i] end
                end
                g.sx = nil
            end
            if g.sx == nil then -- (from the side that does not burn, away from the pile)
                local bestV = nil
                for dx = -1, 1 do
                    for dy = -1, 1 do
                        local sq = square(g.at.x + dx, g.at.y + dy)
                        if (dx ~= 0 or dy ~= 0) and sq ~= nil and HN.Body.isStandable(sq) and not burning(sq) and not (math.abs(g.at.x + dx - p.x) <= 1 and math.abs(g.at.y + dy - p.y) <= 1) then
                            local v = HN.dist2(body:getX(), body:getY(), g.at.x + dx, g.at.y + dy)
                            if bestV == nil or v < bestV then bestV, g.sx, g.sy = v, g.at.x + dx, g.at.y + dy end
                        end
                    end
                end
            end
            local there = false
            if g.sx ~= nil then there = Cull.to(body, rec, st, g, g.sx, g.sy, 0, 1.7) end
            if there == nil then return nil end
            if there == false then g.at, g.sx = nil, nil return nil end
            body:faceLocationF(g.at.x + 0.5, g.at.y + 0.5)
            local e = shows(rec)
            g.till = now + Pyre.TICKS.douse / 48 * 1000
            if Meal.start(body, rec, st, { move = "water", tool = e ~= nil and instanceItem(e.t) or nil }, now) then g.mealOf = st end
            return nil
        end
        -- at their post
        if g.px == nil then g.px, g.py = Pyre.post(p, body, w.help == rec.id) end
        if g.px == nil then
            if p.lit == nil then Pyre.watch[rec.home.b] = nil return name(rec) .. " finds nowhere to stand by" end
            return nil
        end
        local there = Cull.to(body, rec, st, g, g.px, g.py, 0, 1.7)
        if there == false then g.px = nil end
        if not there then return nil end
        body:faceLocationF(p.x + 0.5, p.y + 0.5)
        if not g.shown then
            local e = shows(rec)
            if e == nil or Pyre.water(rec) < Pyre.WATER and p.lit == nil then Pyre.watch[rec.home.b] = nil return name(rec) .. " has no water to stand by with" end
            g.shown = true
            if Meal.start(body, rec, st, { move = "watch", tool = instanceItem(e.t) }, now) then g.mealOf = st end -- (no move of its own: only the water in their hands)
            if not w.ready and w.id == rec.id then w.ready = true say(rec, body, st, "firewatch") Goals.news(w.lighter) end
        end
        return nil
    end,
    ownStop = function(g) -- (gone from the post before it was lit: nobody stands by until they are back)
        g.till, g.shown = nil, nil
        local w = g.wb ~= nil and Pyre.watch[g.wb] or nil
        if w ~= nil and w.id == g.wid and all()[g.wb] ~= nil and all()[g.wb].lit == nil then w.ready = nil end
    end,
})

-- Out of hand: away from it.
Goals.add({
    name = "fromfire", word = "the fire",
    score = function(rec, st)
        if rec.home == nil or st == nil then return 0 end
        local l, body = Pyre.lost[rec.home.b], HN.RT.bodies[rec.id]
        if l == nil or body == nil or HN.now() > l.till then return 0 end
        return HN.dist2(body:getX(), body:getY(), l.x, l.y) <= 400 and Pyre.SCORE.away or 0
    end,
    setOut = function() return "gets away from the fire" end,
    own = function(body, rec, st, g, now)
        local l = Pyre.lost[rec.home.b]
        if l == nil or now > l.till then return name(rec) .. " has got away from the fire" end
        if g.ax == nil then
            local dx, dy = body:getX() - l.x, body:getY() - l.y
            local d = math.max(0.5, math.sqrt(dx * dx + dy * dy))
            local f = HN.Body.freeNear(floor(l.x + dx / d * 24), floor(l.y + dy / d * 24), 0)
            if f == nil then return name(rec) .. " can't get further from the fire" end
            g.ax, g.ay = f:getX(), f:getY()
        end
        if Cull.to(body, rec, st, g, g.ax, g.ay, 0, 2.5) ~= nil then return name(rec) .. " has got away from the fire" end
        return nil
    end,
})
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if (goal.name == "pile" or goal.name == "burn") and rec.party ~= nil and rec.party.lost == nil then return false end
    if may ~= nil then return may(rec, st, goal) end
end

---------------------------------------------------------------------------
-- Once a game second
---------------------------------------------------------------------------

-- A fire of theirs: somebody by it, and never one on ground that is about to be put away.
function Pyre.tend(b, p, now)
    if square(p.x, p.y) == nil then return end -- (not loaded: it is looked at when it is)
    local you = getSpecificPlayer(0)
    if you ~= nil and HN.dist2(you:getX(), you:getY(), p.x, p.y) > Pyre.LEAVE * Pyre.LEAVE then return Pyre.out(b, "you have gone too far off") end
    if p.litMs == nil or p.session ~= Pyre.session or now < p.litMs then p.litMs, p.session = now, Pyre.session end -- (after a save the clock is another one)
    if Pyre.lost[b] == nil and (now - p.litMs > Pyre.LONGEST_MS or Places.now() - p.lit.at > Pyre.LONGEST * 60) then return Pyre.out(b, "it has burnt long enough") end
    local w = Pyre.watch[b]
    local r, body, st = w ~= nil and Store.get(w.id) or nil, w ~= nil and HN.RT.bodies[w.id] or nil, w ~= nil and HN.RT.walk[w.id] or nil
    local gone = r == nil or body == nil or st == nil or st.fleeing or st.asleep or st.down ~= nil or Health.overall(r) < Pyre.HP / 2 or Pyre.water(r) < 1
    if gone and Pyre.lost[b] == nil then
        if w == nil then w = { ready = true } Pyre.watch[b] = w end
        local other = Pyre.pick(b, nil, w.id ~= nil and { [w.id] = true } or nil)
        if other ~= nil then
            HN.log(name(other) .. " takes over the watch at the fire")
            w.id, w.lighter, w.help = other.id, other.id, nil
            Goals.news(other.id)
        end
    end
    -- nobody stands in it: whoever caught fire is put out, whoever is too near steps back
    local inn, out = Pyre.look(p)
    if inn == 0 and #out == 0 and now - p.litMs > 3000 then return Pyre.over(b) end
    for id, bd in pairs(HN.RT.bodies) do
        if HN.dist2(bd:getX(), bd:getY(), p.x + 0.5, p.y + 0.5) <= 36 then
            if bd:isOnFire() then bd:StopBurning() end
            local q, qst = Store.get(id), HN.RT.walk[id]
            local here = bd:getCurrentSquare()
            if q ~= nil and qst ~= nil and here ~= nil and q.goalX == nil and not Goals.urgent(qst) and (burning(here) or HN.dist2(bd:getX(), bd:getY(), p.x + 0.5, p.y + 0.5) < 4) then
                local x, y = Pyre.post(p, bd, true)
                if x ~= nil then HN.Walk.go(bd, q, qst, x, y, 0, nil, nil, "away from the fire") end
            end
        end
    end
end
function Pyre.step(now)
    if not Pyre.ON or not Store.ready() then return end
    local lit = {}
    for b, p in pairs(all()) do if p.lit ~= nil then lit[#lit + 1] = b end end
    for i = 1, #lit do HN.tryOnce("pyre.tend", Pyre.tend, lit[i], all()[lit[i]], now) end
    for b, l in pairs(Pyre.lost) do if now > l.till then Pyre.lost[b] = nil break end end
    for b, w in pairs(Pyre.watch) do -- (whoever was to light it is gone: the other need not wait)
        local p, st = all()[b], HN.RT.walk[w.lighter or ""]
        if p == nil or p.lit == nil and (st == nil or now - (w.since or now) > 150000) then Pyre.watch[b] = nil break end
    end
    if not day() then return end
    for id in pairs(HN.RT.bodies) do
        local r = Store.get(id)
        if r ~= nil and r.home ~= nil and not r.home.far and (r.party == nil or r.party.lost ~= nil) and r.x ~= nil and HN.dist2(r.x, r.y, r.home.x, r.home.y) <= 900 and Pyre.scan(r) then return end
    end
end
function Pyre.reset()
    Pyre.seen, Pyre.watch, Pyre.lost, Pyre.finding = {}, {}, {}, {}
    Pyre.session = getTimestampMs()
end

---------------------------------------------------------------------------
-- Getting petrol; far away
---------------------------------------------------------------------------

local function wantsPetrol(rec)
    if rec.home == nil then return false end
    local p, s = all()[rec.home.b], Pyre.seen[rec.home.b]
    return (p ~= nil and (p.n or 0) >= Pyre.LEAST or s ~= nil and #s.list >= Pyre.LEAST) and Pyre.petrol(rec) == nil
end
Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not Pyre.ON or instanceof(item, "Food") or instanceof(item, "Clothing") then return false end
    if item:getFullType() == "Base.Extinguisher" then return rec.home ~= nil and all()[rec.home.b] ~= nil and (all()[rec.home.b].n or 0) >= Pyre.LEAST and Pyre.water(rec) < Pyre.WATER and item:getCurrentUses() > 0 end
    local fc = item:getFluidContainer()
    if fc == nil or fc:isEmpty() or fc:getAmount() < Pyre.PETROL or tostring(fc:getPrimaryFluid():getFluidTypeString()) ~= "Petrol" or not wantsPetrol(rec) then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    return not (sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil)
end
local have = Stock.have
Stock.have = function(rec)
    local h = have(rec)
    if Pyre.ON and wantsPetrol(rec) then h.petrol = 0 end
    return h
end
-- Far away it is part of the day's round: fewer dead lie about, and the place draws fewer.
local paper = Cull.paper
Cull.paper = function(id)
    local n = paper(id)
    if n ~= nil and Pyre.ON then
        local rec = Store.get(id)
        if rec ~= nil and Fire.means(rec).light ~= nil then
            Happen.warm(rec.home.x, rec.home.y, -math.min(Happen.heat(rec.home.x, rec.home.y, Health.now()), 0.05 * n), Health.now())
            Pyre.count.paper = Pyre.count.paper + 1
            HN.log(name(rec) .. " (far away) burns the bodies")
        end
    end
    return n
end

Sched:add({ name = "pyre.step", every = 1000, clock = "game", perNpc = false, minRealMs = RT.FAST_CAP_MS, fn = function(now) Pyre.step(now) end, why = "bodies near home, a few squares at a time; a fire of theirs while one burns" })
Sched:add({ name = "pyre.find", every = 100, clock = "real", perNpc = false, fn = function() for b in pairs(Pyre.finding) do Pyre.search(b) break end end, why = "a safe place to pile the dead, looked for a little at a time; nothing while nobody looks for one" })
Events.OnGameStart.Add(function() Pyre.reset() end)

-- In a base of yours, piling and burning is the work with the dead: it goes by the number they have for it
-- (HN_Zone, "who does what"). 0: never. Nobody has numbers anywhere else.
for _, k in ipairs({ "pile", "burn" }) do
    local goal = Goals.byName[k]
    local score = goal.score
    goal.score = function(rec, st, nowMin, x, y)
        local s = score(rec, st, nowMin, x, y)
        if s <= 0 or HN.Zone == nil or rec.ranks == nil and rec.job == nil or rec.party ~= nil then return s end
        local n = HN.Zone.rank(rec, "clear")
        return n == 0 and 0 or s * HN.Zone.RANK[n]
    end
end

return Pyre
