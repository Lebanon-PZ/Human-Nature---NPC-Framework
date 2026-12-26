-- HN_Zone.lua (v0.3.32, bases-plan.md B8): what the people of a base do with what is marked in it.
--
-- (Joe, 2026-12-25: "I want it more like jeems, but don't remove features".) Nothing here is a label
-- only. Each mark changes what somebody does:
--
--   stores        a cupboard for one kind of thing (HN_Base parts, k = "store", s = the kind; food has none
--                 and is HN_Watch's). Short of a weapon, rounds or bandages they go and get them there (gear)
--   trade         the trade stall: what you would swap (HN_Deal)
--   drop          the drop box: whatever lies in it is sorted into the stores there are (sort)
--   beds          the crew's beds: those who live there sleep in these, everyone in their own; whoever got none
--                 takes another one that is free
--   sick          the sick bay: whoever is ill or badly hurt goes to bed there. Nobody else does
--   mineonly      yours: they sleep in no bed there and take nothing out of its cupboards
--   dump          the dead that lie on your land are dragged there (clear)
--   garden        beds are dug there and nowhere else (HN_Farm)
--   wood          trees are felled there, the logs carried to the store for materials (chop)
--   patrol        a guard post that walks from spot to spot (HN_Watch)
--
-- The alarm (Zone.alarm): the dead on your land, seen by somebody who lives there. In the main area it is
-- cried out: who sleeps wakes, and all know where. In the yard those awake near by are told. Nobody knows
-- of what nobody saw.
--
-- Work somebody was given (rec.job, the People tab): they do that before other work, and others leave it
-- to them. Needs, fear and orders come first as always.
--
-- What they carry for the base is not theirs: rec.haul = { { e = entry, s = kind }, ... }. It weighs on
-- them, is no weapon in their hand, and is put down if they leave off for good, or lies with them when
-- they die. All numbers are Joe's to change.
--
-- Call rate: Zone.step once a second: over the people of your bases (a few compares each); the look through
-- a base (HN_Work.scan, 250 squares a second until done) every two minutes, only while a base has marks that
-- need it. A score when the picker thinks (on news, every 10 game minutes): the drop box's list, or a
-- count. At work once a second. A corpse being dragged: four times a second, while it lasts.
--
-- Game calls (javap, 42.23): IsoGridSquare.getDeadBodys, removeCorpse, addCorpse, getTree; IsoDeadBody.setX,
-- setY, isAnimal, invalidateRenderChunkLevel; IsoTree.getHealth, setHealth, toppleTree; HandWeapon
-- .getTreeDamage; ItemContainer.DoRemoveItem, AddItem, isItemAllowed; Item.getDisplayCategory.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Goals = require "HumanNature/HN_Goals"
local Health = require "HumanNature/HN_Health"
local Skills = require "HumanNature/HN_Skills"
local Carry = require "HumanNature/HN_Carry"
local Flee = require "HumanNature/HN_Flee"
local Meal = require "HumanNature/HN_Meal"
local Talk = require "HumanNature/HN_Talk"
local Ill = require "HumanNature/HN_Ill"
local Stock = require "HumanNature/HN_Stock"
local Larder = require "HumanNature/HN_Larder"
local Body = require "HumanNature/HN_Body"
local Base = require "HumanNature/HN_Base"
local Watch = require "HumanNature/HN_Watch"
local Work = require "HumanNature/HN_Work"

local Zone = {}
HN.Zone = Zone

Zone.ON = true
Zone.SCORE = { gear = 28, sort = 21, clear = 20, chop = 19 } -- gear: over stocking up; the rest under building (24)
Zone.JOB = 5                 -- the work they were given: this much more; other work: this much less
Zone.DAY = { 6, 21 }         -- work out of doors by daylight
Zone.HP = 60
Zone.REST_MIN = 30           -- nothing to do, or no way to it: game minutes
Zone.EMPTY_MIN = 360         -- the store had none of it: left alone for so long
Zone.ARM = 15                -- kilos in one go, at most
Zone.LOGS = 24               -- so many logs lying about take the wish for more down to a third
Zone.SWING = 0.5             -- of the axe's worth against trees, a second
Zone.HEAR = 20               -- an axe is heard so far
Zone.NEAR_DUMP = 1
Zone.DIRTY = 2               -- (the game's FBORenderChunk.DIRTY_CORPSE: draw the bodies here anew)
Zone.ALARM_MS = 90000
Zone.SHOW_MS = 30000
Zone.TELL_R = 22
Zone.ROUNDS, Zone.BANDAGES = 15, 2
Zone.alarms = {}             -- base id -> { k = "main" or "yard", x, y, z, at }
Zone.JOBS = { "watch", "build", "sort", "clear", "chop", "farm", "out" } -- out: for supplies, away from home (HN_Stock, HN_Forage)
-- (v0.3.43) What each work is worth by its place in their list, times its score: 1 first of all, 2 often, 3 when
-- there is time (what everybody begins with), 4 last. A step is a little more than between the best and the
-- least of those scores (24 and 19), so a work with a better place comes first; what presses still comes before all.
Zone.RANK = { 1.6, 1.265, 1, 0.79 }
Zone.GOES = { stock = "out", forage = "out" } -- which work a goal is, when it has another name
Zone.OWN = { farm = true, out = true }   -- everybody has their own of it: nobody leaves it to somebody else

local function name(rec) return Store.fullName(rec) end
local function rest(rec, what, min) rec.gNo = rec.gNo or {} rec.gNo[what] = Places.now() + min end
local function resting(rec, what, nowMin) return rec.gNo ~= nil and rec.gNo[what] ~= nil and nowMin < rec.gNo[what] end

---------------------------------------------------------------------------
-- Which store a thing belongs in
---------------------------------------------------------------------------

Zone.KIND = {
    food = { "Food" },
    arms = { "Weapon", "WeaponCrafted", "WeaponPart", "SportsWeapon", "HouseholdWeapon", "CookingWeapon", "JunkWeapon", "InstrumentWeapon", "AnimalPartWeapon", "FishingWeapon", "Explosives" },
    ammo = { "Ammo" },
    meds = { "FirstAid", "Bandage", "FirstAidWeapon" },
    tools = { "Tool", "ToolWeapon", "GardeningWeapon", "Gardening", "LightSource", "FireSource", "Fishing", "Trapping", "Camping" },
    mats = { "Material", "MaterialWeapon", "RecipeResource", "Electronics", "VehicleMaintenance", "Paint", "Household" },
    clothes = { "Clothing", "Accessory", "ProtectiveGear", "Bag" },
}
local kinds, sorts = {}, {}
for k, l in pairs(Zone.KIND) do for i = 1, #l do kinds[l[i]] = k end end
-- "food", "arms", "ammo", "meds", "tools", "mats", "clothes", or "rest". t: a full type.
function Zone.sortOf(t)
    if sorts[t] == nil then
        local s = ScriptManager.instance:getItem(t)
        sorts[t] = s ~= nil and kinds[tostring(s:getDisplayCategory() or "")] or "rest"
    end
    return sorts[t]
end

---------------------------------------------------------------------------
-- The marks
---------------------------------------------------------------------------

-- The rooms of a base (beds, sick, mineonly) that hold this square: is one of kind k among them?
function Zone.inRoom(base, k, x, y, z)
    for i = 1, base.parts ~= nil and #base.parts or 0 do
        local p = base.parts[i]
        if p.k == k and p.x2 ~= nil and p.z == z and x >= p.x and x <= p.x2 and y >= p.y and y <= p.y2 then return p end
    end
    return nil
end
function Zone.has(base, k)
    for i = 1, base.parts ~= nil and #base.parts or 0 do if base.parts[i].k == k then return true end end
    return false
end
-- Ill, or hurt enough to be put to bed?
function Zone.poorly(rec) return Ill.level(rec) >= 2 or Health.overall(rec) < 55 end
-- May this one use the bed (k = "bed") or the cupboard at this square? No marks, not their base: yes.
function Zone.may(rec, k, x, y, z)
    local id = Base.at(x, y)
    local base = Base.get(id)
    if base == nil or base.parts == nil or #base.parts == 0 or not Base.theirs(rec, base) then return true end
    if Zone.inRoom(base, "mineonly", x, y, z) ~= nil then return false end
    if k ~= "bed" then -- (what is in the trade stall is to be traded)
        for _, p in ipairs(Base.parts(base, "store", "trade")) do if p.x == x and p.y == y and p.z == z then return false end end
        return true
    end
    local sick = Zone.inRoom(base, "sick", x, y, z) ~= nil
    if sick then return Zone.poorly(rec) end
    if rec.home == nil or base.b[rec.home.b] == nil or not Zone.has(base, "beds") then return true end
    -- (a bed that was given to somebody is theirs, both halves of it)
    local function on(u) return u ~= nil and u.b == id and u.z == z and (u.x == x and u.y == y or u.hx == x and u.hy == y) end
    if on(rec.bunk) then return true end
    for oid, r in pairs(Store.records()) do
        if oid ~= rec.id and on(r.bunk) and r.home ~= nil and base.b[r.home.b] ~= nil then return false end
    end
    -- (who has one goes to it; whoever got none takes any other bed of the base)
    return rec.bunk == nil or rec.bunk.b ~= id
end
for _, k in ipairs({ "bed", "food", "supplies", "larder" }) do
    local test = Places.TEST[k]
    Places.TEST[k] = function(obj, rec)
        if rec ~= nil and Zone.ON and Store.houseCount("base") > 0 and not Zone.may(rec, k, math.floor(obj:getX()), math.floor(obj:getY()), math.floor(obj:getZ())) then return false end
        return test(obj, rec)
    end
end
Places.knownHook = function(rec, p)
    if not Zone.ON or p.k ~= "bed" and p.k ~= "food" or Store.houseCount("base") == 0 then return true end
    return Zone.may(rec, p.k, p.x, p.y, p.z)
end

-- Everybody who lives there gets a bed of the crew's, or of the sick bay, and knows it. l: the beds there
-- are, { x, y, z, hx, hy (its other half) } (HN_Work.scan). How many are short.
function Zone.giveBeds(id, base, l)
    local crew, sick, short = {}, {}, 0
    for i = 1, #l do
        local q = l[i]
        if Zone.inRoom(base, "mineonly", q.x, q.y, q.z) == nil then
            if Zone.inRoom(base, "sick", q.x, q.y, q.z) ~= nil then sick[#sick + 1] = q elseif Zone.inRoom(base, "beds", q.x, q.y, q.z) ~= nil then crew[#crew + 1] = q end
        end
    end
    local folk = {}
    for rid, r in pairs(Store.records()) do if r.home ~= nil and base.b[r.home.b] ~= nil and Base.theirs(r, base) then folk[#folk + 1] = rid end end
    table.sort(folk)
    local taken = {}
    local function find(list, u) for i = 1, #list do if not taken[list[i]] and (u == nil or u.x == list[i].x and u.y == list[i].y and u.z == list[i].z) then return list[i] end end return nil end
    -- (whoever has one keeps it)
    for pass = 1, 2 do
        for i = 1, #folk do
            local r = Store.get(folk[i])
            local u = r.bunk
            if pass == 1 then
                local q = u ~= nil and u.b == id and find(crew, u) or nil
                if q ~= nil then taken[q] = true elseif u ~= nil and (u.b ~= id or getCell():getGridSquare(u.x, u.y, u.z) ~= nil) then r.bunk = nil end -- (not loaded: it is still theirs)
            elseif r.bunk == nil and #crew > 0 then
                local q = find(crew, nil)
                if q ~= nil then taken[q] = true r.bunk = { b = id, x = q.x, y = q.y, z = q.z, hx = q.hx, hy = q.hy } else short = short + 1 end
            end
        end
    end
    if #crew == 0 and Zone.has(base, "beds") then short = #folk end
    for i = 1, #folk do
        local r = Store.get(folk[i])
        local q = Zone.poorly(r) and sick[1] or r.bunk
        if q ~= nil and not Places.leftAlone(r, "bed", q.x, q.y, q.z, Places.now()) then
            local sx, sy = Places.standBeside(q.x, q.y, q.z, r.home.x + 0.5, r.home.y + 0.5)
            if sx ~= nil then Places.remember(r, "bed", q.x, q.y, q.z, sx, sy, r.home.b, Places.now()) end
        end
    end
    return short
end

---------------------------------------------------------------------------
-- What they carry for the base
---------------------------------------------------------------------------

local function hauled(rec)
    local w = 0
    for i = 1, rec.haul ~= nil and #rec.haul or 0 do w = w + (rec.haul[i].e.w or 0) + Carry.inside(rec.haul[i].e) end
    return w
end
Zone.hauled = hauled
local load = Carry.load
function Carry.load(rec) if rec.haul == nil then return load(rec) end return load(rec) + hauled(rec) end
-- item: the thing itself. It goes back into the world as it was: its scope, its edge, its name, its colour.
-- (An entry can't hold all of that. It is what is saved: only when the game was loaded in between.)
Zone.real = {}
local function pick(rec, e, s, item)
    rec.haul = rec.haul or {}
    rec.haul[#rec.haul + 1] = { e = e, s = s }
    if item ~= nil then Zone.real[e] = item end
end
local function made(e)
    local item = Zone.real[e]
    Zone.real[e] = nil
    return item or Carry.make(e)
end
local function room(rec, e)
    local w = (e.w or 0) + Carry.inside(e)
    return rec.haul == nil or hauled(rec) + w <= math.max(4, math.min(Zone.ARM, Carry.limit(rec) - load(rec)))
end
-- Put down where they stand.
function Zone.layDown(body, rec, st)
    local l, sq = rec.haul, body:getCurrentSquare()
    if l == nil or sq == nil then return end
    rec.haul = nil
    for i = 1, #l do
        local item = made(l[i].e)
        if item ~= nil then sq:AddWorldInventoryItem(item, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0) end
    end
    Carry.mood(rec, st)
end
local died = Carry.onDeath
function Carry.onDeath(body, rec)
    local n, l = died(body, rec), rec.haul
    rec.haul = nil
    for i = 1, l ~= nil and #l or 0 do
        local item = made(l[i].e)
        if item ~= nil then body:addItemToSpawnAtDeath(item) n = n + 1 end
    end
    return n
end

-- A marked store's cupboard: the object and its container, or nil (not loaded, gone).
local function open(p)
    local obj = Places.onSquare(getCell():getGridSquare(p.x, p.y, p.z), "larder", nil)
    if obj == nil then return nil end
    local c, left = Larder.container(obj)
    return c, left, obj
end
Zone.open = open
-- The nearest store for this kind. no: { [part] = true }, those that are full or can't be reached.
-- item, w: and it has to be there, take this thing, and have room for it. put: { [part] = kilos }, on their
-- way there already.
local function storeFor(base, s, x, y, no, item, w, put)
    local l, best, bestD = Base.parts(base, "store", s ~= "food" and s or nil), nil, nil
    for i = 1, #l do
        local d = HN.dist2(x, y, l[i].x, l[i].y) + l[i].z * 100
        if not (no ~= nil and no[l[i]]) and (bestD == nil or d < bestD) then
            local ok = item == nil
            if not ok then
                local c, left = open(l[i])
                ok = c ~= nil and (w or 0) + (put ~= nil and put[l[i]] or 0) <= left and c:isItemAllowed(item)
            end
            if ok then best, bestD = l[i], d end
        end
    end
    return best
end
Zone.storeFor = storeFor

-- Beside a cupboard with their hands in it for a moment: true when it is time to do it, false when it
-- can't be reached, nil: not yet. low: something on the ground.
local function at(body, rec, st, g, p, now, low)
    if g.atOf == nil or g.atOf.x ~= p.x or g.atOf.y ~= p.y or g.atOf.z ~= p.z then
        g.atOf, g.handAt = p, nil
        g.sx, g.sy = Places.standBeside(p.x, p.y, p.z, body:getX(), body:getY())
        if g.sx == nil then return false end
    end
    -- (near enough, but with a wall between: round to it)
    local here, there = body:getCurrentSquare(), getCell():getGridSquare(p.x, p.y, p.z)
    local wall = here ~= nil and there ~= nil and here ~= there and here:isBlockedTo(there) and (here:getX() ~= g.sx or here:getY() ~= g.sy)
    local how = Work.to(body, rec, st, g, g.sx, g.sy, p.z, wall and 0.4 or 1.3, now)
    if how == "no" then g.atOf = nil return false end
    if how == "way" then return nil end
    if g.handAt == nil then
        g.handAt = now
        body:faceLocationF(p.x + 0.5, p.y + 0.5)
        Meal.start(body, rec, st, { move = low and "lootlow" or "loot", keep = true }, now)
        return nil
    end
    if now - g.handAt < 1200 then return nil end
    g.handAt, g.atOf = nil, nil
    Meal.stop(st)
    return true
end
Zone.at = at
local function put(c, obj, item)
    c:AddItem(item)
    c:setDrawDirty(true)
    HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
end
-- Bring what they carry to where it belongs. True: nothing left to bring; nil: at it.
local function deliver(body, rec, st, g, base, now)
    local h = rec.haul
    if h == nil then return true end
    g.full = g.full or {}
    local s = h[1].s
    local p = storeFor(base, s, body:getX(), body:getY(), g.full)
    if p == nil and s ~= "drop" then -- (no store for it: the drop box, if there is one)
        p = storeFor(base, "drop", body:getX(), body:getY(), g.full)
    end
    if p == nil then -- (no store for it, or no room in any: it is laid down at home)
        if Base.theirs(rec, base) and Base.kindAt(Watch.base(rec), body:getX(), body:getY()) ~= "main" and Work.to(body, rec, st, g, rec.home.x, rec.home.y, rec.home.z, 2, now) == "way" then return nil end
        Zone.layDown(body, rec, st)
        return true
    end
    local how = at(body, rec, st, g, p, now)
    if how == nil then return nil end
    local c, left, obj = nil, nil, nil
    if how then c, left, obj = open(p) end
    if c == nil then g.full[p] = true return nil end
    local n = 0
    for i = #h, 1, -1 do
        if h[i].s == s then
            local item = (h[i].e.w or 0) + Carry.inside(h[i].e) <= left and (Zone.real[h[i].e] or Carry.make(h[i].e)) or nil
            if item ~= nil and c:isItemAllowed(item) then
                left = left - (h[i].e.w or 0)
                Zone.real[h[i].e] = nil
                put(c, obj, item)
                table.remove(h, i)
                n = n + 1
            end
        end
    end
    if n == 0 then g.full[p] = true else
        HN.log(name(rec) .. " puts away " .. n .. " thing(s) (" .. s .. ")")
        Base.tell(Watch.base(rec), "sorted", rec)
        for id, r in pairs(Store.records()) do -- (who found none there before looks again)
            if r.gNo ~= nil and r.gNo["gear_" .. s] ~= nil and r.home ~= nil and base.b[r.home.b] ~= nil then r.gNo["gear_" .. s] = nil Goals.news(id) end
        end
    end
    if #h == 0 then rec.haul = nil end
    Carry.touch(rec)
    Carry.mood(rec, st)
    return rec.haul == nil and true or nil
end

---------------------------------------------------------------------------
-- Whose work it is
---------------------------------------------------------------------------

-- Could they do it at all? (Else they would keep it from those who can.)
Zone.can = { build = function(r) local id = Watch.base(r) return id ~= nil and Work.choose(r, id, r.x, r.y, false) ~= nil end }
function Zone.able(r, what) return Zone.can[what] == nil or HN.tryOnce("zone.can." .. what, Zone.can[what], r) == true end
-- Is somebody else there whose work this is, and who could do it now?
function Zone.others(rec, base, what)
    for id, r in pairs(Store.records()) do
        if id ~= rec.id and (r.job == what or r.ranks ~= nil and r.ranks[what] == 1) and r.home ~= nil and base.b[r.home.b] ~= nil and r.party == nil and HN.RT.bodies[id] ~= nil and Base.theirs(r, base) and Health.overall(r) >= Zone.HP and not resting(r, what, Places.now()) and Zone.able(r, what) then return true end
    end
    return false
end
function Zone.weigh(rec, what, s)
    if s <= 0 then return 0 end
    local n = Zone.rank(rec, what)
    if n == 0 then return 0 end
    s = s * Zone.RANK[n]
    if Zone.hourOf(rec) == "w" then s = s + Zone.JOB end
    if n <= 2 then return s end -- (who does it often lends a hand)
    local _, base = Watch.base(rec)
    if base ~= nil and not Zone.OWN[what] and Zone.others(rec, base, what) then return 0 end
    return s
end
HN.tryOnce("zone.farm", require, "HumanNature/HN_Farm") -- (their goals have to be there to be weighed)
for _, k in ipairs({ "build", "farm" }) do
    local goal = Goals.byName[k]
    local score = goal ~= nil and goal.score or nil
    if score ~= nil then
    goal.score = function(rec, st, nowMin, x, y) return Zone.weigh(rec, k, score(rec, st, nowMin, x, y)) end
    end
end
-- (v0.3.43) Going out for supplies: by the same list. Not when you asked for it yourself; and who is hungry
-- looks for something to eat outdoors as ever (that is a need, no work).
function Zone.lead(k)
    local goal, what = Goals.byName[k], Zone.GOES[k]
    local score = goal ~= nil and goal.score or nil
    if score ~= nil then
        goal.score = function(rec, st, nowMin, x, y)
            local s = score(rec, st, nowMin, x, y)
            if s <= 0 or rec.ranks == nil and rec.job == nil or rec.party ~= nil or k == "forage" and HN.Needs.level(rec, "hunger") > 0 or HN.Ask ~= nil and HN.Ask.seeks(st) then return s end
            local n = Zone.rank(rec, what)
            return n == 0 and 0 or s * Zone.RANK[n]
        end
    end
end
Zone.lead("stock") -- (looking for food outdoors comes in later: HN_Runtime)

-- Their list: rec.ranks = { [work] = 0 never, 1, 2 or 4 }; what is not in it is 3. It counts while they live in a
-- base of yours. rec.job is the first work of theirs that stands at 1, or nil.
function Zone.rank(rec, what)
    if rec.ranks == nil and rec.job == nil then return 3 end
    if Watch.base(rec) == nil then return 3 end
    local n = rec.ranks ~= nil and rec.ranks[what] or nil
    return n or rec.job == what and 1 or 3
end
-- Everybody of that house thinks again.
local function again(rec)
    if rec.gNo ~= nil then for _, k in ipairs(Zone.JOBS) do rec.gNo[k] = nil end end
    for id, r in pairs(Store.records()) do if r.home ~= nil and rec.home ~= nil and HN.RT.bodies[id] ~= nil and Base.house(r.home.b, nil) == Base.house(rec.home.b, nil) then Goals.news(id) end end
end
-- n: 0 to 4. False when it stood there already.
function Zone.setRank(rec, what, n)
    local l, any = rec.ranks or {}, false
    if (l[what] or rec.job == what and 1 or 3) == n then return false end
    if rec.job ~= nil and l[rec.job] == nil then l[rec.job] = 1 end
    l[what] = n ~= 3 and n or nil
    rec.job = nil
    for _, k in ipairs(Zone.JOBS) do
        if l[k] ~= nil then any = true end
        if l[k] == 1 and rec.job == nil then rec.job = k end
    end
    rec.ranks = any and l or nil
    again(rec)
    return true
end
-- One work of theirs before all (the People tab): what stood there before goes back to where everything
-- begins. The same again: no longer.
function Zone.setJob(rec, what)
    local off = rec.job == what
    for _, k in ipairs(Zone.JOBS) do if rec.job == k or rec.ranks ~= nil and rec.ranks[k] == 1 then Zone.setRank(rec, k, 3) end end
    rec.job = nil
    if not off then Zone.setRank(rec, what, 1) end
    HN.log(name(rec) .. "'s work: " .. tostring(rec.job or "whatever there is"))
end

---------------------------------------------------------------------------
-- Their hours (v0.3.33)
---------------------------------------------------------------------------

-- rec.hours: 24 letters, one an hour from midnight: "a" whatever they like, "w" work, "f" free, "s" sleep.
-- None: "a" all day. Work: nobody lies down who is not dead tired, and work comes before other things.
-- Free: no work and no watch. Sleep: no work either, and to bed when they are the least bit tired. What
-- presses (hunger, thirst, fear, wounds) comes first at every hour.
Zone.WORK = { cull = true, pile = true, burn = true, watch = true, build = true, sort = true, clear = true, chop = true, stock = true, farm = true, forage = true }
Zone.NAP = { 0.15, 45 }      -- this tired in their hours of sleep: bed is worth this much
function Zone.hourOf(rec)
    if rec.hours == nil then return "a" end
    local h = math.floor(HN.hourOfDay())
    return string.sub(rec.hours, h + 1, h + 1)
end
-- Hours h1 to h2 (0 to 23) are now for k.
function Zone.setHours(rec, h1, h2, k)
    local s, out = rec.hours or string.rep("a", 24), {}
    for h = 0, 23 do out[h + 1] = h >= math.min(h1, h2) and h <= math.max(h1, h2) and k or string.sub(s, h + 1, h + 1) end
    s = table.concat(out)
    if s == (rec.hours or string.rep("a", 24)) then return false end
    rec.hours = s ~= string.rep("a", 24) and s or nil
    Goals.news(rec.id)
    return true
end
local may = Goals.mayHook
Goals.mayHook = function(rec, st, goal)
    if may ~= nil and may(rec, st, goal) == false then return false end
    if rec.hours == nil or rec.party ~= nil or rec.home == nil then return true end
    local k = Zone.hourOf(rec)
    if Zone.WORK[goal.name] then return k ~= "f" and k ~= "s" end
    if goal.name == "sleep" and k == "w" then return HN.Needs.level(rec, "fatigue") >= 2 end
    return true
end
local bed = Goals.byName.sleep.score
Goals.byName.sleep.score = function(rec, st, nowMin, x, y)
    local s = bed(rec, st, nowMin, x, y)
    if rec.hours == nil or rec.party ~= nil or rec.home == nil or s >= Zone.NAP[2] or Zone.hourOf(rec) ~= "s" then return s end
    if HN.Needs.value(rec, "fatigue", HN.Needs.now()) < Zone.NAP[1] or resting(rec, "sleep", nowMin) or Goals.pressing(rec, st, nowMin, x, y) then return s end
    return Zone.NAP[2]
end
Watch.free = function(rec) local k = Zone.hourOf(rec) return k ~= "f" and k ~= "s" end

-- Free to work for the base? The base, or nil.
local function free(rec, st, what, nowMin, day)
    if not Zone.ON or rec.home == nil or rec.party ~= nil or st == nil or st.asleep or Store.houseCount("base") == 0 or resting(rec, what, nowMin) then return nil end
    local id, base = Watch.base(rec)
    if id == nil then return nil end
    if what == "sort" and rec.haul ~= nil then return id, base end -- (what is in their arms has to go somewhere, hurt or not)
    if base.parts == nil or Health.overall(rec) < Zone.HP then return nil end
    if day then local h = HN.hourOfDay() if h < Zone.DAY[1] or h >= Zone.DAY[2] then return nil end end
    return id, base
end
local function stop(g)
    if g.st ~= nil then Meal.stop(g.st) end
    Zone.drag[g.who or ""] = nil
end

---------------------------------------------------------------------------
-- gear: a weapon, rounds, bandages out of the stores
---------------------------------------------------------------------------

-- What they are short of that has a store, the most pressing first: "arms", "ammo", "meds"; or nil.
function Zone.short(rec, base, nowMin)
    local h = Stock.have(rec)
    local function look(s) return #Base.parts(base, "store", s) > 0 and not resting(rec, "gear_" .. s, nowMin) end
    if h.weapon == 0 and look("arms") then return "arms" end
    if h.rounds ~= nil and h.rounds < Zone.ROUNDS and look("ammo") then return "ammo" end
    if h.bandages < 1 and look("meds") then return "meds" end
    return nil
end
Goals.add({
    name = "gear", kind = "gear", word = "what they need", keep = 4,
    score = function(rec, st, nowMin)
        local id, base = free(rec, st, "gear", nowMin, false)
        if id == nil or Zone.short(rec, base, nowMin) == nil then return 0 end
        return Zone.SCORE.gear
    end,
    own = function(body, rec, st, g, now)
        local id, base = Watch.base(rec)
        g.st, g.who = st, rec.id
        if id == nil then return "has no store to go to" end
        if g.s == nil then g.s = Zone.short(rec, base, Places.now()) end
        if g.s == nil then return "has what they need" end
        g.full = g.full or {}
        local p = storeFor(base, g.s, body:getX(), body:getY(), g.full)
        if p == nil then
            rest(rec, "gear_" .. g.s, Zone.EMPTY_MIN)
            g.s, g.full = nil, nil
            return "finds nothing for them in the stores"
        end
        local how = at(body, rec, st, g, p, now)
        if how == nil then return nil end
        local c, _, obj = nil, nil, nil
        if how then c, _, obj = open(p) end
        local best = nil
        for _, x in ipairs(c ~= nil and Stock.lookIn(rec, st, obj, false) or {}) do
            local e = x.e
            if (g.s == "arms" and (e.wd ~= nil or e.g) or g.s == "ammo" and Zone.sortOf(e.t) == "ammo" or g.s == "meds" and Zone.sortOf(e.t) == "meds") and (best == nil or x.v > best.v or x.v == best.v and (e.wd or 0) > (best.e.wd or 0)) then best = x end
        end
        if best == nil then g.full[p] = true return nil end
        best.c:DoRemoveItem(best.item)
        best.c:setDrawDirty(true)
        HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
        Carry.put(rec, best.e)
        Carry.mood(rec, st)
        HN.log(name(rec) .. " takes " .. tostring(best.e.d) .. " out of the store")
        Base.tell(id, "took", rec, tostring(best.e.d))
        local h = Stock.have(rec)
        if g.s == "ammo" and (h.rounds or 99) < Zone.ROUNDS or g.s == "meds" and h.bandages < Zone.BANDAGES then return nil end
        g.s = nil
        return nil
    end,
    ownStop = stop, setOut = function() return "goes to the stores" end,
})

---------------------------------------------------------------------------
-- sort: the drop box into the stores
---------------------------------------------------------------------------

-- What lies in a drop box and has a store with room: { item, c, s, obj, p }, or nil. all: how many.
function Zone.toSort(base, no)
    for _, p in ipairs(Base.parts(base, "store", "drop")) do
        local c, _, obj = nil, nil, nil
        if not (no ~= nil and no[p]) then c, _, obj = open(p) end
        local items = c ~= nil and c:getItems() or nil
        for i = 0, items ~= nil and math.min(items:size(), 60) - 1 or -1 do
            local s = Zone.sortOf(items:get(i):getFullType())
            local it = items:get(i)
            if s ~= "rest" and storeFor(base, s, p.x, p.y, no, it, it:getActualWeight()) ~= nil then return p, items, c, obj end
        end
    end
    return nil
end
Goals.add({
    name = "sort", kind = "sort", word = "what is to be put away", keep = 4,
    score = function(rec, st, nowMin)
        local id, base = free(rec, st, "sort", nowMin, false)
        if id == nil then return 0 end
        if rec.haul ~= nil then -- (what is in their arms goes where it belongs; a woodcutter brings it home without being told)
            return st.goal ~= nil and st.goal.name == "chop" and 0 or Zone.SCORE.sort + Zone.JOB
        end
        if #Base.parts(base, "store", "drop") == 0 or Zone.toSort(base) == nil then return 0 end
        return Zone.weigh(rec, "sort", Zone.SCORE.sort)
    end,
    own = function(body, rec, st, g, now)
        local id, base = Watch.base(rec)
        g.st, g.who, g.no, g.full = st, rec.id, g.no or {}, g.full or {}
        if id == nil then return "has nothing to put away here" end
        if rec.haul ~= nil and g.taking == nil then deliver(body, rec, st, g, base, now) return nil end
        for k in pairs(g.full) do g.no[k] = true end
        local p, items, c, obj = Zone.toSort(base, g.no)
        if p == nil then rest(rec, "sort", Zone.REST_MIN) return "has put away what there was" end
        g.taking = true
        local how = at(body, rec, st, g, p, now)
        if how == nil then return nil end
        g.taking = nil
        if how == false then g.no[p] = true return nil end
        local n, going = 0, {}
        for i = items:size() - 1, 0, -1 do
            local it = items:get(i)
            local s = Zone.sortOf(it:getFullType())
            local e = s ~= "rest" and Carry.read(it) or nil
            local w = e ~= nil and (e.w or 0) + Carry.inside(e) or 0
            local to = e ~= nil and storeFor(base, s, p.x, p.y, g.no, it, w, going) or nil
            if to ~= nil and room(rec, e) then
                c:DoRemoveItem(it)
                pick(rec, e, s, it)
                going[to] = (going[to] or 0) + w
                n = n + 1
            end
        end
        c:setDrawDirty(true)
        HN.tryOnce("goals.overlay", function() ItemPicker.updateOverlaySprite(obj) end)
        Carry.mood(rec, st)
        if n == 0 then g.no[p] = true else HN.log(name(rec) .. " takes " .. n .. " thing(s) out of the drop box") end
        return nil
    end,
    ownStop = stop, setOut = function() return "sees to the drop box" end,
})

---------------------------------------------------------------------------
-- clear: the dead off your land
---------------------------------------------------------------------------

Zone.drag = {} -- id -> { body = who drags, dead = the corpse, at }
-- The corpse nearest to them on the land and not at the dump: { x, y, z }, or nil.
local function corpseAt(q)
    local sq = getCell():getGridSquare(q.x, q.y, q.z)
    local l = sq ~= nil and sq:getDeadBodys() or nil
    for i = l ~= nil and l:size() - 1 or -1, 0, -1 do
        local d = l:get(i)
        -- (listed here, but it lies somewhere else: left over from v0.3.32 to v0.3.41; off the list with it)
        if HN.dist2(d:getX(), d:getY(), q.x + 0.5, q.y + 0.5) > 4 then sq:getStaticMovingObjects():remove(d)
        elseif not d:isAnimal() and (HN.Pyre == nil or HN.Pyre.takes(d)) then return d, sq end
    end
    return nil
end
-- (somebody's fire burns there, whichever house lit it)
local function alight(base)
    local d = Base.parts(base, "dump")[1]
    return d ~= nil and HN.Pyre ~= nil and HN.Pyre.alight(d.x, d.y)
end
function Zone.dumpNear(base, x, y, z)
    for _, d in ipairs(Base.parts(base, "dump")) do if d.z == z and math.abs(d.x - x) <= Zone.NEAR_DUMP and math.abs(d.y - y) <= Zone.NEAR_DUMP then return true end end
    return false
end
local function nextDead(id, base, x, y, no)
    local s, best, bestD = Work.supply[id], nil, nil
    for i = 1, s ~= nil and s.dead ~= nil and #s.dead or 0 do
        local q = s.dead[i]
        local d = HN.dist2(x, y, q.x, q.y) + q.z * 200
        if not q.gone and not (no ~= nil and no[q]) and not Zone.dumpNear(base, q.x, q.y, q.z) and (bestD == nil or d < bestD) then best, bestD = q, d end
    end
    return best
end
-- The spot of the dump with the fewest on it.
local function spot(d)
    local best, bestN = nil, nil
    for x = d.x - 1, d.x + 1 do
        for y = d.y - 1, d.y + 1 do
            local sq = getCell():getGridSquare(x, y, d.z)
            if sq ~= nil and Body.isStandable(sq) then
                local n = sq:getDeadBodys():size() * 10 + math.abs(x - d.x) + math.abs(y - d.y)
                if bestN == nil or n < bestN then best, bestN = sq, n end
            end
        end
    end
    return best
end
local function move(dead, sq, x, y)
    if dead:getSquare() ~= sq then
        dead:getSquare():removeCorpse(dead, true)
        dead:setX(x) dead:setY(y) dead:setZ(sq:getZ())
        sq:addCorpse(dead, true)
        if HN.Missed ~= nil then HN.Missed.moved(dead, x, y, sq:getZ()) end
        dead:setSquare(sq) -- (v0.3.42: the game takes it off this one at the next step; without it the body stayed listed on every square it came over)
        dead:setCurrent(sq)
    else
        dead:setX(x) dead:setY(y)
        dead:invalidateRenderChunkLevel(Zone.DIRTY)
    end
end
-- Four times a second while somebody drags one: it comes after them.
function Zone.pull(now)
    for id, q in pairs(Zone.drag) do
        local b, dead = q.body, q.dead
        if HN.RT.bodies[id] ~= b or dead:getSquare() == nil then Zone.drag[id] = nil
        elseif now - q.at >= 250 then
            q.late = math.max(q.late or 0, now - q.at) -- (for the Zones test: how long nobody pulled)
            q.at = now
            local dx, dy = dead:getX() - b:getX(), dead:getY() - b:getY()
            local d = math.sqrt(dx * dx + dy * dy)
            if d > 0.95 then
                local x, y = b:getX() + dx / d * 0.9, b:getY() + dy / d * 0.9
                local sq = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(b:getZ()))
                if sq ~= nil then move(dead, sq, x, y) end
            end
        end
    end
end
Goals.add({
    name = "clear", kind = "clear", word = "the dead", keep = 5,
    score = function(rec, st, nowMin, x, y)
        local id, base = free(rec, st, "clear", nowMin, true)
        if id == nil or not Zone.has(base, "dump") or alight(base) or nextDead(id, base, x, y) == nil then return 0 end
        return Zone.weigh(rec, "clear", Zone.SCORE.clear)
    end,
    own = function(body, rec, st, g, now)
        local id, base = Watch.base(rec)
        g.st, g.who, g.no = st, rec.id, g.no or {}
        local dump = id ~= nil and Base.parts(base, "dump")[1] or nil
        if dump == nil then return "has nowhere to bring the dead" end
        if alight(base) then rest(rec, "clear", Zone.REST_MIN) return "keeps clear of the fire" end
        local d = Zone.drag[rec.id]
        if d ~= nil then
            if g.to == nil then g.to = spot(dump) end
            if g.to == nil then Zone.drag[rec.id] = nil rest(rec, "clear", 120) return "finds no room at the dump" end
            local how = Work.to(body, rec, st, g, g.to:getX(), g.to:getY(), g.to:getZ(), 0.9, now)
            if how == "way" then return nil end
            if how == "there" and d.dead:getSquare() ~= nil then move(d.dead, g.to, g.to:getX() + 0.5, g.to:getY() + 0.5) end
            Zone.drag[rec.id], g.to = nil, nil
            if how == "no" then rest(rec, "clear", 60) return "can't get to the dump" end
            HN.log(name(rec) .. " leaves a body at the dump")
            Base.tell(id, "cleared", rec)
            Zone.cleared = (Zone.cleared or 0) + 1
            Zone.look(id)
            return nil
        end
        local q = g.q
        if q == nil then
            q = nextDead(id, base, body:getX(), body:getY(), g.no)
            if q == nil then rest(rec, "clear", Zone.REST_MIN) return "has cleared away the dead" end
            g.q = q
        end
        local dead = corpseAt(q)
        if dead == nil then q.gone, g.q = true, nil return nil end
        for oid, o in pairs(Zone.drag) do if o.dead == dead and oid ~= rec.id then g.no[q], g.q = true, nil return nil end end
        local how = at(body, rec, st, g, q, now, true)
        if how == nil then return nil end
        g.q = nil
        if how == false then g.no[q] = true return nil end
        q.gone = true
        Zone.drag[rec.id] = { body = body, dead = dead, at = now }
        HN.log(name(rec) .. " takes hold of a body")
        return nil
    end,
    ownStop = stop, setOut = function() return "clears away the dead" end,
})

---------------------------------------------------------------------------
-- chop: wood
---------------------------------------------------------------------------

local axes = {}
-- What this is worth against a tree; 0: nothing.
function Zone.axe(t)
    if axes[t] == nil then
        local s = ScriptManager.instance:getItem(t)
        local v = 0
        if s ~= nil and string.find(tostring(s:getDisplayCategory() or ""), "Weapon", 1, true) ~= nil then
            local item = instanceItem(t)
            if item ~= nil and instanceof(item, "HandWeapon") then v = item:getTreeDamage() or 0 end
        end
        axes[t] = v >= 10 and v or 0
    end
    return axes[t]
end
Zone.can.chop = function(r) local id = Watch.base(r) return id ~= nil and (Zone.axeOn(r) ~= nil or Zone.axeIn(id, r.x, r.y) ~= nil) end
local function axeOn(rec) return Carry.best(rec, function(e) if e.wd == nil then return nil end local v = Zone.axe(e.t) return v > 0 and v or nil end) end
local function axeIn(id, x, y)
    local s, best = Work.supply[id], nil
    for t in pairs(s ~= nil and s.list or {}) do
        if Zone.axe(t) > 0 and (best == nil or Zone.axe(t) > Zone.axe(best)) then
            for i = 1, #s.list[t] do if s.list[t][i].n > 0 and not s.list[t][i].own then best = t end end
        end
    end
    return best ~= nil and Work.find(id, { types = { best }, keep = true }, x, y) or nil
end
Zone.axeOn, Zone.axeIn = axeOn, axeIn
-- The axe out of the cupboard or off the ground: theirs for the work, the thing itself kept for later.
local function takeAxe(rec, st, src)
    local sq = getCell():getGridSquare(src.x, src.y, src.z)
    local found, from = nil, nil
    if sq ~= nil and not src.box then
        local w = sq:getWorldObjects()
        for i = 0, w:size() - 1 do if found == nil and w:get(i):getItem() ~= nil and w:get(i):getItem():getFullType() == src.t then found, from = w:get(i):getItem(), w:get(i) end end
    elseif sq ~= nil then
        local o = sq:getObjects()
        for i = 0, o:size() - 1 do
            local cs = Places.containers(o:get(i))
            for k = 1, cs ~= nil and #cs or 0 do
                local items = cs[k]:getItems()
                for j = 0, items:size() - 1 do if found == nil and items:get(j):getFullType() == src.t then found, from = items:get(j), cs[k] end end
            end
        end
    end
    if found == nil then return false end
    local e = Carry.read(found)
    if not Carry.fits(rec, e) then return false end
    if src.box then
        from:DoRemoveItem(found)
        from:setDrawDirty(true)
    else
        sq:transmitRemoveItemFromSquare(from)
        from:removeFromWorld()
        from:removeFromSquare()
        found:setWorldItem(nil)
    end
    Carry.put(rec, e)
    Carry.mood(rec, st)
    e.lent = true
    Zone.real[e] = found
    return true
end
-- And back into their arms, for where tools are kept.
function Zone.unlend(rec)
    local n = 0
    while true do
        local e = Carry.best(rec, function(x) return x.lent and 1 or nil end)
        if e == nil or not Carry.drop(rec, e) then return n end
        e.lent = nil
        rec.haul = rec.haul or {}
        rec.haul[#rec.haul + 1] = { e = e, s = "tools" }
        n = n + 1
    end
end
-- How many logs lie about in the base.
function Zone.logs(id)
    local l, n = Work.supply[id] ~= nil and Work.supply[id].list["Base.Log"] or nil, 0
    for i = 1, l ~= nil and #l or 0 do n = n + l[i].n end
    return n
end
-- A store for materials with room for one more log.
function Zone.logStore(base, x, y, no)
    local log = instanceItem("Base.Log")
    return log ~= nil and storeFor(base, "mats", x, y, no, log, log:getActualWeight()) or nil
end
-- Logs on the ground round a spot: the world item, or nil.
local function logNear(q)
    for x = q.x - 2, q.x + 2 do
        for y = q.y - 2, q.y + 2 do
            local sq = getCell():getGridSquare(x, y, q.z)
            local w = sq ~= nil and sq:getWorldObjects() or nil
            for i = 0, w ~= nil and w:size() - 1 or -1 do
                local it = w:get(i):getItem()
                if it ~= nil and it:getFullType() == "Base.Log" then return w:get(i), { x = x, y = y, z = q.z } end
            end
        end
    end
    return nil
end
Goals.add({
    name = "chop", kind = "chop", word = "wood", keep = 5,
    score = function(rec, st, nowMin, x, y)
        local id, base = free(rec, st, "chop", nowMin, true)
        if id == nil or not Zone.has(base, "wood") then return 0 end
        if axeOn(rec) == nil and axeIn(id, x, y) == nil or Zone.logStore(base, x, y) == nil then return 0 end
        return Zone.weigh(rec, "chop", Zone.SCORE.chop * math.exp(-Zone.logs(id) / Zone.LOGS))
    end,
    own = function(body, rec, st, g, now)
        local id, base = Watch.base(rec)
        local lot = id ~= nil and Base.parts(base, "wood")[1] or nil
        g.st, g.who = st, rec.id
        local function done(text)
            rest(rec, "chop", 60)
            Zone.unlend(rec) -- (the axe goes back where axes are kept: sort sees to it)
            return text
        end
        if lot == nil then return done("has no wood to cut") end
        if rec.haul ~= nil and g.loading ~= true then deliver(body, rec, st, g, base, now) return nil end
        -- the axe
        local axe = axeOn(rec)
        if axe == nil then
            if g.src == nil then
                g.src = axeIn(id, body:getX(), body:getY())
                if g.src == nil then return done("finds no axe") end
            end
            local how = at(body, rec, st, g, g.src, now, not g.src.box)
            if how == nil then return nil end
            local src = g.src
            g.src = nil
            if not how or not takeAxe(rec, st, src) then src.at.n = 0 end
            return nil
        end
        -- the logs of the last tree
        if g.felled ~= nil then
            local w, q = logNear(g.felled)
            if w == nil then g.felled, g.loading = nil, nil return nil end
            if Zone.logStore(base, g.felled.x, g.felled.y, g.full) == nil then g.felled, g.loading = nil, nil return done("has nowhere to put wood") end
            local e = Carry.read(w:getItem())
            if not room(rec, e) then g.loading = nil return nil end -- (their arms are full: off with it, and back again)
            g.loading = true
            local how = at(body, rec, st, g, q, now, true)
            if how == nil then return nil end
            if how == false then g.felled, g.loading = nil, nil return nil end
            local sq = w:getSquare()
            if sq ~= nil and Carry.onFloor(w) then
                sq:transmitRemoveItemFromSquare(w)
                w:removeFromWorld()
                w:removeFromSquare()
                pick(rec, e, "mats", w:getItem())
                w:getItem():setWorldItem(nil)
                Carry.mood(rec, st)
            end
            return nil
        end
        -- which tree
        if g.tree == nil then
            g.look = g.look or { i = 0 }
            local w, h, cell = lot.x2 - lot.x + 1, lot.y2 - lot.y + 1, getCell()
            for _ = 1, Work.SQUARES do
                if g.look.i >= w * h then
                    g.tree, g.look = g.look.best, nil
                    if g.tree == nil then return done("has felled every tree there is") end
                    break
                end
                local x, y = lot.x + HN.mod(g.look.i, w), lot.y + math.floor(g.look.i / w)
                g.look.i = g.look.i + 1
                local sq = cell:getGridSquare(x, y, lot.z)
                local d = sq ~= nil and sq:getTree() ~= nil and HN.dist2(body:getX(), body:getY(), x, y) or nil
                if d ~= nil and not (g.no ~= nil and g.no[x .. "," .. y]) and (g.look.d == nil or d < g.look.d) then g.look.best, g.look.d = { x = x, y = y, z = lot.z }, d end
            end
            return nil
        end
        local q = g.tree
        local sq = getCell():getGridSquare(q.x, q.y, q.z)
        local tree = sq ~= nil and sq:getTree() or nil
        if tree == nil then g.tree = nil return nil end
        if g.sx9 == nil then
            g.sx9, g.sy9 = Places.standBeside(q.x, q.y, q.z, body:getX(), body:getY())
            if g.sx9 == nil then g.no = g.no or {} g.no[q.x .. "," .. q.y] = true g.tree = nil return nil end
        end
        local how = Work.to(body, rec, st, g, g.sx9, g.sy9, q.z, 0.8, now)
        if how == "way" then return nil end
        if how == "no" then g.no = g.no or {} g.no[q.x .. "," .. q.y] = true g.tree, g.sx9 = nil, nil return nil end
        if not g.chopping then
            g.chopping = true
            body:faceLocationF(q.x + 0.5, q.y + 0.5)
            Meal.start(body, rec, st, { move = "chop", item = Carry.make(axe), right = true }, now)
            return nil
        end
        tree:setHealth(math.floor(tree:getHealth() - Zone.axe(axe.t) * Zone.SWING * (1 + 0.1 * (Skills.level(rec, "Axe") or 0))))
        HN.tryOnce("zone.chop", function()
            body:getEmitter():playSound("ChopTree")
            addSound(body, math.floor(body:getX()), math.floor(body:getY()), q.z, Zone.HEAR, Zone.HEAR)
        end)
        if tree:getHealth() > 0 then return nil end
        Meal.stop(st)
        HN.tryOnce("zone.topple", function() tree:toppleTree() end)
        Skills.gain(rec, "Axe", 4, "felling")
        HN.log(name(rec) .. " has felled a tree")
        Base.tell(id, "felled", rec)
        g.chopping, g.tree, g.sx9, g.felled = nil, nil, nil, q
        Zone.felled = (Zone.felled or 0) + 1
        if Zone.logs(id) >= Zone.LOGS * 2 then return done("has cut wood enough") end
        return nil
    end,
    ownStop = function(g) stop(g) g.chopping = nil end,
    setOut = function() return "goes to cut wood" end,
})

---------------------------------------------------------------------------
-- The alarm
---------------------------------------------------------------------------

function Zone.alarm(body, rec, st, id, base, now)
    local k = st.zk
    if k == nil or Zone.crying(id, now) == "main" then return end
    local kind, zx, zy = nil, nil, nil
    for s = 1, Flee.SPOTS do
        if k.t[s] ~= nil and now - k.t[s] <= 2500 then
            local w = Base.kindAt(id, k.x[s], k.y[s])
            if w == "main" or w == "yard" and kind == nil then kind, zx, zy = w, k.x[s], k.y[s] end
        end
    end
    if kind == nil or kind == "yard" and Zone.crying(id, now) ~= nil then return end
    Base.tell(id, "alarm_" .. kind, rec)
    Zone.alarms[id] = { k = kind, x = math.floor(zx), y = math.floor(zy), z = math.floor(body:getZ()), at = now, by = rec.id }
    local x, y = body:getX(), body:getY()
    Talk.say(rec.id, body, Talk.wording(kind == "main" and "alarmmain" or "alarmyard", Talk.manner(rec, st)))
    HN.tryOnce("zone.noise", HN.Sound.make, body, rec, st, kind == "main" and "shout" or "whisper", now, x, y, math.floor(body:getZ()), false)
    HN.log(name(rec) .. ": the dead are in the " .. (kind == "main" and "base" or "yard"))
    for oid, r in pairs(Store.records()) do
        local b = oid ~= rec.id and HN.RT.bodies[oid] or nil
        if b ~= nil and r.home ~= nil and base.b[r.home.b] ~= nil then
            local ost = HN.RT.walkState(oid)
            if kind == "main" then
                if HN.Needs.asleep(r) then HN.Needs.wake(r, HN.Needs.now()) end
                Flee.remember(ost, now, zx, zy)
                Goals.news(oid)
            elseif not ost.asleep and HN.dist2(x, y, b:getX(), b:getY()) <= Zone.TELL_R * Zone.TELL_R then Flee.remember(ost, now, zx, zy) end
        end
    end
end
-- The alarm that was raised there a short while ago: "main", "yard", or nil.
function Zone.crying(id, now)
    local a = Zone.alarms[id]
    return a ~= nil and now - a.at < Zone.ALARM_MS and a.k or nil
end

---------------------------------------------------------------------------
-- Once a second
---------------------------------------------------------------------------

function Zone.look(id) if Work.supply[id] ~= nil then Work.supply[id].stale = true end end -- (something was moved: look again when there is time)
function Zone.needs(base) return Zone.has(base, "dump") or Zone.has(base, "wood") or Zone.has(base, "beds") or Zone.has(base, "sick") end
-- Who lives there: somebody new, somebody gone, somebody dead. Once in ten seconds, for your bases.
function Zone.folk(now)
    if Zone.folkAt ~= nil and now - Zone.folkAt < 10000 then return end
    Zone.folkAt = now
    for id, base in pairs(Base.all()) do
        if base.b ~= nil and not string.find(tostring(base.who), "^hh") then
            local now_, was = {}, base.folk
            for rid, r in pairs(Store.records()) do if r.home ~= nil and not r.dead and base.b[r.home.b] ~= nil and Base.theirs(r, base) then now_[rid] = Store.fullName(r) end end
            if was ~= nil then
                for rid in pairs(now_) do if was[rid] == nil then Base.tell(id, "in", Store.get(rid)) end end
                for rid, n in pairs(was) do
                    local r = Store.get(rid)
                    if now_[rid] == nil then Base.tell(id, (r == nil or r.dead) and "died" or "out", r or nil, r == nil and n or nil) end
                end
            end
            base.folk = now_
            base.poor = base.poor or {}
            for rid in pairs(now_) do
                local r = Store.get(rid)
                local bad = Zone.poorly(r)
                if bad and not base.poor[rid] then base.poor[rid] = true Base.tell(id, "ill", r) elseif not bad then base.poor[rid] = nil end
            end
            for rid in pairs(base.poor) do if now_[rid] == nil then base.poor[rid] = nil break end end
        end
    end
end
function Zone.step(now)
    if not Zone.ON or Store.houseCount("base") == 0 then return end
    HN.tryOnce("zone.folk", Zone.folk, now)
    local seen = {}
    for rid, body in pairs(HN.RT.bodies) do
        local rec = Store.get(rid)
        if rec ~= nil then
            local id, base = Watch.base(rec)
            local st = HN.RT.walkState(rid)
            if id ~= nil and base.parts ~= nil then
                seen[id] = base
                if not st.asleep then HN.tryOnce("zone.alarm", Zone.alarm, body, rec, st, id, base, now) end
            elseif id ~= nil and not st.asleep then HN.tryOnce("zone.alarm", Zone.alarm, body, rec, st, id, base, now) end
            if id == nil or rec.party ~= nil then -- (they live here no more, or go with you: what is the base's stays)
                if rec.inv ~= nil and Zone.unlend(rec) > 0 or rec.haul ~= nil then Zone.layDown(body, rec, st) end
            end
        end
    end
    for id, base in pairs(seen) do
        if Zone.needs(base) then
            local s = Work.supply[id]
            if Work.scan(id, base, now, s ~= nil and s.stale and 20000 or nil) and s ~= nil and Zone.seenAt[id] ~= s.at .. " " .. Base.n then
                Zone.seenAt[id], s.stale = s.at .. " " .. Base.n, nil
                if Zone.has(base, "beds") or Zone.has(base, "sick") then s.short = HN.tryOnce("zone.beds", Zone.giveBeds, id, base, s.bedList or {}) or 0 end
                for rid in pairs(HN.RT.bodies) do
                    local r = Store.get(rid)
                    if r ~= nil and r.party == nil and r.home ~= nil and base.b[r.home.b] ~= nil then Goals.news(rid) end
                end
            end
        end
    end
end
Zone.seenAt = {}
function Zone.reset() Zone.alarms, Zone.drag, Zone.seenAt, Zone.real, Zone.folkAt = {}, {}, {}, {}, nil end

return Zone
