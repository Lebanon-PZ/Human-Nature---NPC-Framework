local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Carry = require "HumanNature/HN_Carry"
local Skills = require "HumanNature/HN_Skills"
local Traits = require "HumanNature/HN_Traits"
require "HumanNature/HN_Wheels"
require "HumanNature/HN_Cars"
require "HumanNature/HN_CarJobs"
require "HumanNature/HN_Work"
require "HumanNature/HN_Meal"
require "HumanNature/HN_Goals"
require "HumanNature/HN_Stock"

local CA = {}
HN.CarArmour = CA

CA.ON = true
CA.WORDS = { "armor", "armour", "bullbar", "plating" }
CA.NEAR = 40
CA.KEEP_MS = 30000
CA.THINK_MS = 10000
CA.SCORE = 14
CA.DEAD = 8
CA.HAVE = 5
CA.CAUTION = 0.08
CA.MOST = 25
CA.GET_S = 120
CA.WORTH = 60
CA.MOVE = "carmid"
CA.more, CA.changed = nil, nil
CA.last = nil
CA.count = { fitted = 0, made = 0, missed = 0 }

local lower, floor = string.lower, math.floor

local function did(rec, what, more)
    CA.last = { id = rec ~= nil and rec.id or nil, what = what, more = more }
    if CA.count[what] ~= nil then CA.count[what] = CA.count[what] + 1 end
    if CA.changed ~= nil then HN.tryOnce("cararmour.changed", CA.changed, rec, what, more) end
end
local function name(rec) return Store.fullName(rec) end

function CA.isPiece(type)
    if type == nil then return false end
    local n = lower(tostring(type))
    for i = 1, #CA.WORDS do
        if string.find(n, CA.WORDS[i], 1, true) ~= nil then return true end
    end
    return false
end

local seen = {}
function CA.places(v, now)
    local key = v:getSqlId()
    local s = seen[key]
    if s ~= nil and now - s.at < CA.KEEP_MS and now >= s.at then return s.list end
    local list = {}
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        local types = p:getItemType()
        if types ~= nil and types:size() > 0 and p:getInventoryItem() == nil then
            local t, any = {}, false
            for k = 0, types:size() - 1 do
                t[k + 1] = types:get(k)
                if CA.isPiece(t[k + 1]) then any = true end
            end
            if any then list[#list + 1] = { id = p:getId(), types = t } end
        end
    end
    seen[key] = { at = now, list = list }
    return list
end
function CA.fitted(v)
    local n = 0
    for i = 0, v:getPartCount() - 1 do
        local p = v:getPartByIndex(i)
        local types = p:getInventoryItem() ~= nil and p:getItemType() or nil
        for k = 0, types ~= nil and types:size() - 1 or -1 do if CA.isPiece(types:get(k)) then n = n + 1 break end end
    end
    return n
end
function CA.forget(v) if v ~= nil then seen[v:getSqlId()] = nil else seen = {} end end

local makers = nil

local function thingOf(r, out)
    local thing = { id = r:getName(), out = out, needs = {}, skills = {}, xp = {}, time = r:getTime(), learn = r:needToBeLearn() == true }
    for i = 0, r:getRequiredSkillCount() - 1 do
        local q = r:getRequiredSkill(i)
        thing.skills[#thing.skills + 1] = { id = tostring(q:getPerk():getId()), level = q:getLevel() }
    end
    for i = 0, r:getXPAwardCount() - 1 do
        local q = r:getXPAward(i)
        thing.xp[#thing.xp + 1] = { id = tostring(q:getPerk():getId()), n = q:getAmount() }
    end
    local ins = r:getInputs()
    for i = 0, ins:size() - 1 do
        local q = ins:get(i)
        local items, types = q:getPossibleInputItems(), {}
        for k = 0, items:size() - 1 do types[k + 1] = items:get(k):getFullName() end
        if #types == 0 then return nil end
        thing.needs[#thing.needs + 1] = { types = types, n = q:getIntAmount(), keep = q:isKeep() == true, uses = q:isItemCount() ~= true and q:isKeep() ~= true }
    end
    return thing
end

local function index()
    makers = {}
    HN.tryOnce("cararmour.index", function()
        local all = ScriptManager.instance:getAllCraftRecipes()
        for i = 0, all:size() - 1 do
            local r = all:get(i)
            local outs = r:getOutputs()
            for k = 0, outs:size() - 1 do
                local items = outs:get(k):getPossibleResultItems()
                for m = 0, items:size() - 1 do
                    local full = items:get(m):getFullName()
                    if makers[full] == nil and CA.isPiece(full) then makers[full] = thingOf(r, full) or false end
                end
            end
        end
    end)
end

function CA.maker(type)
    if makers == nil then index() end
    return makers[type] or nil
end
CA.makers = function() if makers == nil then index() end return makers end

function CA.canMake(rec, thing)
    local ok, short = HN.Work.knows(rec, thing)
    if not ok then return false, "skill", short end
    if thing.learn and not HN.CarJobs.knows(rec, thing.id) then return false, "learn" end
    local miss = HN.Work.missing(rec, thing, nil)
    if #miss > 0 then return false, "things", miss end
    return true
end

function CA.what(rec, v, now)
    local CJ = HN.CarJobs
    local list = CA.places(v, now)
    if #list == 0 then return nil, "none" end
    for i = 1, #list do
        local p = v:getPartById(list[i].id)
        local e = p ~= nil and CJ.spare(rec, p) or nil
        if e ~= nil and CJ.can(rec, v, "install", p, { e = e }) == true then return "fit", list[i], e end
    end
    for i = 1, #list do
        local p = v:getPartById(list[i].id)
        local ok, why = false, nil
        if p ~= nil then ok, why = CJ.can(rec, v, "install", p, { e = { t = list[i].types[1] } }) end
        if ok == true or why == "spare" then
            for k = 1, #list[i].types do
                local thing = CA.maker(list[i].types[k])
                if thing ~= nil and CA.canMake(rec, thing) == true then return "make", list[i], thing end
            end
        end
    end
    return nil, "nothing"
end

function CA.car(rec, x, y)
    if rec.carId == nil and (HN.Cars.holder(rec) == nil) then return nil end
    return (HN.Wheels.carFor(rec, x, y, CA.NEAR))
end

local function think(rec, st, v, now)
    local t = st.carArmour
    if t ~= nil and t.v == v and now - t.at < CA.THINK_MS and now >= t.at then return t.how, t.place, t.with end
    local how, place, with = CA.what(rec, v, now)
    st.carArmour = { at = now, v = v, how = how, place = place, with = with }
    return how, place, with
end

function CA.score(rec, st, nowMin, x, y)
    if not CA.ON or HN.CarJobs == nil or HN.Cars == nil or st == nil or st.asleep or rec.ride ~= nil or rec.tv ~= nil or rec.party ~= nil then return 0 end
    if rec.carId == nil and rec.hh == nil then return 0 end
    local v = CA.car(rec, x, y)
    if v == nil then return 0 end
    local how = think(rec, st, v, HN.now())
    if how == nil then return 0 end
    local dead = HN.Roads ~= nil and HN.tryOnce("cararmour.dead", HN.Roads.dead, x, y) or 0
    local s = CA.SCORE + dead * CA.DEAD + (how == "fit" and CA.HAVE or 0) + (Traits.personality(rec, "caution") - 50) * CA.CAUTION
    if CA.more ~= nil then s = s + (HN.tryOnce("cararmour.more", CA.more, rec, v) or 0) end
    if s > CA.MOST then s = CA.MOST end
    return s > 0 and s or 0
end

local function made(body, rec, st, g)
    local thing = g.make.thing
    g.make = nil
    HN.Meal.stop(st)
    if CA.canMake(rec, thing) ~= true then return false end
    local item = instanceItem(thing.out)
    if item == nil then return false end
    HN.Work.useUp(rec, thing, nil)
    Carry.put(rec, Carry.read(item))
    for i = 1, #thing.xp do Skills.gain(rec, thing.xp[i].id, thing.xp[i].n, "armour") end
    HN.log(name(rec) .. " has made " .. tostring(item:getDisplayName()) .. " for the car")
    if HN.proof ~= nil then HN.proof("made armour for the car", rec, tostring(item:getDisplayName())) end
    did(rec, "made", thing.out)
    return true
end

function CA.step(body, rec, st, g, now)
    local CJ = HN.CarJobs
    local v = CA.car(rec, body:getX(), body:getY())
    if v == nil then
        if g.make ~= nil then HN.Meal.stop(st) end
        return "cannot find the car"
    end
    if g.jobs then
        if CJ.on[rec.id] ~= nil then return nil end
        CA.forget(v)
        st.carArmour = nil
        local l = CJ.last[rec.id]
        if l ~= nil and l.job == "install" and l.why == "done" then
            HN.log(name(rec) .. " has fitted " .. tostring(g.fits) .. " to the car")
            if HN.proof ~= nil then HN.proof("armour fitted to their car", rec, tostring(g.fits)) end
            did(rec, "fitted", g.fits)
            return "has fitted armour to the car"
        end
        did(rec, "missed", l ~= nil and l.why or nil)
        return "could not fit the armour (" .. tostring(l ~= nil and l.why or "?") .. ")"
    end
    if g.make ~= nil then
        if now < g.make.till then return nil end
        if not made(body, rec, st, g) then return "could not make the piece after all" end
        st.carArmour = nil
        return nil
    end
    g.from = g.from or now
    local dx, dy = HN.Ride.doorSpot(v, 0)
    if dx == nil or now - g.from > CA.GET_S * 1000 then return "cannot get to the car" end
    if HN.dist2(body:getX(), body:getY(), floor(dx) + 0.5, floor(dy) + 0.5) > HN.Ride.DOOR * HN.Ride.DOOR then
        if rec.goalX == nil and (g.goAt == nil or now - g.goAt > 3000) then
            g.goAt = now
            HN.Goals.go(body, rec, st, g, floor(dx), floor(dy), floor(v:getZ()))
        end
        return nil
    end
    st.carArmour = nil
    local how, place, with = CA.what(rec, v, now)
    if how == "fit" then
        if CJ.queue(body, rec, st, v, { { "install", place.id, { e = with } } }, nil) ~= true then return "cannot get at the car" end
        g.jobs, g.fits = true, with.d or with.t
        return nil
    elseif how == "make" then
        local ticks = math.max(20, with.time - (Traits.has(rec, "base:handy") and 50 or 0))
        g.make = { thing = with, till = now + ticks * HN.Work.UNIT_MS }
        HN.tryOnce("cararmour.move", HN.Meal.start, body, rec, st, { move = CA.MOVE }, now)
        HN.log(name(rec) .. " sets about making " .. tostring(with.out) .. " for the car (" .. HN.round(ticks * HN.Work.UNIT_MS / 1000) .. " s)")
        return nil
    end
    return "has nothing to armour the car with"
end

function CA.wanted(rec, st, now)
    local w = st.carWant
    if w ~= nil and now - w.at < 60000 and now >= w.at then return w.set end
    local set = nil
    if CA.ON and HN.Cars ~= nil and HN.CarJobs ~= nil and rec.x ~= nil and (rec.carId ~= nil or rec.hh ~= nil) then
        local v = CA.car(rec, rec.x, rec.y)
        local list = v ~= nil and CA.places(v, now) or nil
        for i = 1, list ~= nil and #list or 0 do
            for k = 1, #list[i].types do
                local t = list[i].types[k]
                set = set or {}
                set[t] = true
                local thing = CA.maker(t)
                if thing ~= nil and HN.Work.knows(rec, thing) and (not thing.learn or HN.CarJobs.knows(rec, thing.id)) then
                    local miss = HN.Work.missing(rec, thing, nil)
                    for m = 1, #miss do
                        for q = 1, #miss[m].need.types do set[miss[m].need.types[q]] = true end
                    end
                end
            end
        end
    end
    st.carWant = { at = now, set = set or false }
    return set or false
end

Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if not CA.ON or st == nil or item == nil then return false end
    local set = CA.wanted(rec, st, HN.now())
    return set ~= false and set[item:getFullType()] == true
end
if HN.Stock ~= nil and HN.Stock.weigh ~= nil then
    local weigh = HN.Stock.weigh
    HN.Stock.weigh = function(rec, st, item)
        local e, v = weigh(rec, st, item)
        if e ~= nil and CA.ON and st ~= nil then
            local set = CA.wanted(rec, st, HN.now())
            if set ~= false and set[e.t] == true then return e, math.max(v or 0, CA.WORTH) end
        end
        return e, v
    end
end

if HN.Goals ~= nil then
    HN.Goals.add({ name = "cararmour", kind = "car", word = "armour for the car", keep = 4, score = CA.score, own = CA.step,
        setOut = function(rec) return "goes to see to the armour of the car" end })
end

function CA.reset() seen, makers, CA.last = {}, nil, nil end

return CA
