-- HN_Stock.lua (v0.2.97, living-plan.md L4: stocking up). What a survivor does with a
-- quiet day: they look ahead.
--
-- One more goal for the picker (HN_Goals), below every need that presses. It asks: what
-- am I short of? Food and water for the days ahead, something to bind a wound with, a
-- weapon, rounds for the gun they carry. If that is worth the trouble they go through
-- houses, cupboard by cupboard, and take what is worth its weight; when they have enough,
-- or it is no longer worth it, they stop.
--
-- How short (Stock.short): each thing has a pull (Stock.PULL) that fades with what they
-- have of it, x e^(-what they have / a day's worth). The pulls are put together so that
-- none has to be the whole reason: want = 1 - (1 - a)(1 - b)(1 - c)... from 0 to 1.
-- Never a "carry three days of food": it fades, it is never forbidden.
--
-- Is it worth it (Stock.score)? Stock.TOP x want, x less the more they carry (nothing at
-- their limit), x how careful a person they are (Pack.care: a cautious one stocks up
-- sooner and more). Against it: the dark, being tired, being hurt, a place near here where
-- they saw zombies not long ago. It never reaches the first line of hunger or thirst
-- (30), so eating, drinking and sleeping come first. The line they set out over (10,
-- Goals.CARRY_ON) is blurred (HN_Grey).
--
-- How far (Stock.reach): the shorter they are the further they look for the next house,
-- out to Places.LOOK_R; a cautious person goes less far for it, a careless one further.
--
-- What they take: every thing in a cupboard is asked the questions they ask of a thing
-- lying about (Carry.wants: a better weapon, a bandage, rounds that fit, and HN_Pack's
-- worth against weight), and must fit what they can carry. An empty bottle is filled at a
-- tap they pass. Food they leave behind is remembered, and so is a tap.
-- Never from a building a player made (Places.buildingOf leaves those out).
--
-- (v0.2.100) With a home, an empty larder is one more thing to be short of, and food for it
-- is worth carrying past what they need on them (HN_Larder).
--
-- Not yet: sharing a street with others, corpses, cars,
-- far away on paper (L8).
--
-- Session: Stock.quiet (id -> real ms): a test wants this one to stand by. Saved:
-- rec.searched (a house gone through, kind "supplies"), rec.gNo.stock (a rest).
--
-- Call rate: the score is worked out when the picker thinks (on news, and every 10 game
-- minutes): three passes over what they carry and about three game calls. Going through a
-- room: Stock.SQUARES squares a game second, only while they do it; each cupboard there
-- costs about 8 calls for each thing in it, Pack.LOOK things at most. Nothing else.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Carry = require "HumanNature/HN_Carry"
local Health = require "HumanNature/HN_Health"
local Traits = require "HumanNature/HN_Traits"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Flee = require "HumanNature/HN_Flee"
local Grey = require "HumanNature/HN_Grey"
local Goals = require "HumanNature/HN_Goals"
local Bag = require "HumanNature/HN_Bag" -- (v0.2.98)

local Stock = {}
HN.Stock = Stock

Stock.ON = true
Stock.TOP = 25          -- the score of someone with nothing at all
Stock.MOST = 26         -- never more: with Stock.KEEP on top still under Peckish (30)
Stock.PULL = { food = 0.8, water = 0.9, bandages = 0.5, weapon = 0.6, rounds = 0.5, bag = 0.25, larder = 0.5 }
Stock.ENOUGH = { food = Pack.FOOD_DAY, water = Pack.WATER_DAY, bandages = 1, rounds = 15, bag = 10, larder = 3 * Pack.FOOD_DAY } -- this much takes the pull down to about a third
Stock.WORDS = { food = "food", water = "water", bandages = "bandages", weapon = "a weapon", rounds = "rounds for their gun", bag = "a backpack", larder = "food at home" }
Stock.DARK = 16         -- against it: the night (v0.2.99: was 12; people have a home to be in)
Stock.TIRED = 5         -- ... each level of tiredness
Stock.ILL = 10          -- ... each level of being ill (v0.2.102)
Stock.HURT = 0.2        -- ... each point of health gone
Stock.DANGER = 12       -- ... zombies seen within Stock.DANGER_R tiles not long ago
Stock.DANGER_R = 25
Stock.STOP = 7          -- under this they have enough, once they are at it
Stock.KEEP = 3          -- at it already: this much more (other goals: Goals.KEEP)
Stock.GREY = 3          -- how far the line they set out over is blurred
Stock.SQUARES = 4       -- squares of a room gone through a pass (food and water: 10)
Stock.REST_MIN = 180    -- been through the houses they would go to: game minutes before the next round
Stock.QUIET_MS = 180000 -- (real time) after a test asked for them
Stock.quiet = {}

Places.ROOMS.supplies = { "kitchen", "pantry", "storage", "bathroom", "garage", "bedroom", "livingroom" }

---------------------------------------------------------------------------
-- What am I short of?
---------------------------------------------------------------------------

-- What they have: food (stomachs), water (litres, in them now), clean bandages, a weapon
-- (1 or 0), rounds (nil: no gun), what the bag on their back is worth.
function Stock.have(rec)
    local now = Needs.now()
    local food = Pack.stock(rec, now)
    local h = { food = food, water = 0, bandages = 0, weapon = 0, bag = Bag.worth(Carry.bag(rec)) } -- (v0.2.98: the better the bag, the less they look for one)
    Carry.best(rec, function(x)
        if x.fp ~= nil then h.water = h.water + (x.fl or 0) * x.fp * 2 end
        if x.bp ~= nil and x.bp > 1 then h.bandages = h.bandages + 1 end
        if x.wd ~= nil or x.g then h.weapon = 1 end
        return nil
    end)
    if rec.home ~= nil and HN.Larder ~= nil and HN.Home.ON then h.larder = (rec.home.box ~= nil and rec.home.box.food or 0) + HN.Larder.stored(rec, now) end -- (v0.2.100: by what they last saw in it)
    local gun = HN.Gun ~= nil and HN.Gun.has(rec) or nil
    if gun ~= nil then
        local ready, spare = HN.Gun.stock(rec, gun)
        h.rounds = ready + spare
    end
    return h
end

-- Returns how short they are, 0 to 1, and the word for what they miss most.
function Stock.short(rec)
    local h = Stock.have(rec)
    local left, most, word = 1, 0, nil
    for i = 1, #Stock.KINDS do
        local k = Stock.KINDS[i]
        local n = h[k]
        if n ~= nil then
            local v = Stock.PULL[k]
            if k == "weapon" then
                if n > 0 then v = 0 end
            else
                v = v * math.exp(-n / Stock.ENOUGH[k])
            end
            left = left * (1 - v)
            if v > most then most, word = v, Stock.WORDS[k] end
        end
    end
    return 1 - left, word
end
Stock.KINDS = { "water", "food", "weapon", "bandages", "rounds", "bag", "larder" }

-- Is it worth going for? The score, how short they are, and what they miss most.
function Stock.score(rec, st, nowMin, x, y, z)
    local want, word = Stock.short(rec)
    local limit = Carry.limit(rec)
    local r = limit > 0 and Carry.load(rec) / limit or 1
    if r > 1 then r = 1 end
    local s = Stock.TOP * want * (1 - r * r) * Pack.care(rec)
    if s <= 0 then return 0, want, word end
    if Goals.isNight() then s = s - Stock.DARK end
    s = s - Stock.TIRED * Needs.level(rec, "fatigue")
    if HN.Ill ~= nil then s = s - Stock.ILL * HN.Ill.level(rec) end -- (v0.2.102)
    if rec.hp ~= nil then s = s - Stock.HURT * (100 - Health.overall(rec, Needs.now())) end
    if st ~= nil and x ~= nil and Flee.dangerOn(rec, st, Flee.worldMinutes(), z or 0, x, y, x, y, Stock.DANGER_R) ~= nil then s = s - Stock.DANGER end
    if s < 0 then s = 0 end
    if s > Stock.MOST then s = Stock.MOST end
    return s, want, word
end

-- How far they look for the next house, in tiles.
Stock.reachHook = nil
function Stock.reach(rec, score)
    local far = 1.3 - 0.6 * Traits.personality(rec, "caution") / 100
    local r = Places.LOOK_R * score / (Stock.TOP / 2) * far
    if r > Places.LOOK_R then r = Places.LOOK_R end
    if Stock.reachHook ~= nil then r = Stock.reachHook(rec, r) end -- (v0.2.113: with somebody, no further than round them)
    return r
end

-- May they, now? (tests: see Stock.standBy)
function Stock.free(rec, other) -- (other: another goal asks, HN_Home)
    if not Stock.ON and not other then return false end
    local q = Stock.quiet[rec.id]
    if q ~= nil then
        if getTimestampMs() < q then return false end
        Stock.quiet[rec.id] = nil
    end
    return true
end

-- A test has picked this one: they leave off stocking up and stand by for a while.
function Stock.standBy(rec, st, body)
    Stock.quiet[rec.id] = getTimestampMs() + Stock.QUIET_MS
    local g = st.goal
    if g == nil or g.name ~= "stock" then return end
    local walking = g.walking and rec.goalX == g.tx and rec.goalY == g.ty
    Goals.drop(st, "a test")
    if walking then HN.Walk.halt(body, rec) end
    HN.log(Store.fullName(rec) .. " leaves off stocking up: a test needs them")
end

---------------------------------------------------------------------------
-- Is there anything here? (HN_Places asks, square by square)
---------------------------------------------------------------------------

-- Would they take this real thing out of a cupboard? Its entry, and how much they want it.
function Stock.would(rec, st, item)
    st.haul = HN.Larder ~= nil and HN.Larder.haul(rec, st) or nil -- (v0.2.100: there is a larder to fill)
    local e, v = Stock.weigh(rec, st, item)
    st.haul = nil
    return e, v
end
function Stock.weigh(rec, st, item)
    if Carry.wants(rec, st, item) ~= true then return nil end
    local e = Carry.read(item)
    if not Carry.fits(rec, e) then return nil end
    if e.cap ~= nil and e.wear then return e, 200 end -- (v0.2.98: a bag before all, the rest goes in it)
    if e.wd ~= nil or e.g or e.bp ~= nil or e.am ~= nil then return e, 100 end -- (what keeps them alive first)
    if HN.Treat.isTool(e) then return e, 95 end -- (v0.2.101)
    local _, v, c = Pack.wants(rec, st, e, Needs.now())
    return e, v - c
end

-- What they want of what is in there: { item, c, e, v }. first: stop at one.
function Stock.lookIn(rec, st, obj, first)
    local out = {}
    local cs = Places.containers(obj)
    for i = 1, cs ~= nil and #cs or 0 do
        local c = cs[i]
        Places.explore(c)
        local items = c:getItems()
        for j = 0, math.min(items:size(), Pack.LOOK) - 1 do
            local it = items:get(j)
            local e, v = nil, nil
            if it ~= nil then e, v = Stock.would(rec, st, it) end
            if e ~= nil then
                out[#out + 1] = { item = it, c = c, e = e, v = v }
                if first then return out end
            end
        end
    end
    return out
end

function Stock.bottleToFill(rec)
    return Carry.best(rec, function(x)
        if x.bt and (x.ft == nil or x.ft == "Water") and x.fc - (x.fl or 0) >= 0.05 then return 1 end
        return nil
    end) ~= nil
end

Places.TEST.supplies = function(obj, rec)
    if rec == nil or (rec.home ~= nil and rec.home.box ~= nil and HN.Larder.mine(rec, obj)) then return false end -- (v0.2.100: not their own larder)
    local n = obj:getContainerCount()
    if n ~= nil and n > 0 then return #Stock.lookIn(rec, HN.RT.walkState(rec.id), obj, true) > 0 end
    return Stock.bottleToFill(rec) and Pack.toFill(rec, obj) ~= nil
end

-- At the cupboard or the tap: the next thing to do there, or nil (HN_Goals, the "pack"
-- stage). Weighed afresh each time: what they just took counts.
function Stock.next(body, rec, st, g, obj)
    if Places.isWater(obj) then
        local job = Pack.afterDrink(body, rec, st, g, obj)
        if job ~= nil then return job end
    end
    if (obj:getContainerCount() or 0) <= 0 then return nil end
    local list, best = Stock.lookIn(rec, st, obj, false), nil
    for i = 1, #list do
        if best == nil or list[i].v > best.v then best = list[i] end
    end
    if best == nil then return nil end
    return Pack.takeJob(rec, st, obj, best, body)
end

-- Leaving it: food still in there, a tap: worth knowing later, if they know none near.
function Stock.leave(rec, g, obj, nowMin)
    local p = g.place
    local function keep(k)
        if Places.known(rec, k, nowMin, p.x, p.y) == nil then Places.remember(rec, k, p.x, p.y, p.z, p.sx, p.sy, p.b, nowMin) end
    end
    if Places.isWater(obj) then keep("water") end
    if Places.hasFood(obj, rec) then keep("food") end
end

---------------------------------------------------------------------------
-- The goal
---------------------------------------------------------------------------

function Stock.enough(rec, st, nowMin, body)
    if HN.Ask ~= nil and HN.Ask.seeks(st) then return false end
    local s = Stock.score(rec, st, nowMin, body:getX(), body:getY(), math.floor(body:getZ()))
    return s < Stock.STOP
end

Goals.add({
    name = "stock", kind = "supplies", word = "supplies", tookWord = "packs",
    direct = true,            -- a cupboard is gone through and the search goes on from there
    keep = Stock.KEEP, squares = Stock.SQUARES, restMin = Stock.REST_MIN,
    score = function(rec, st, nowMin, x, y)
        if not Stock.free(rec) or (st ~= nil and st.asleep) then return 0 end
        if HN.Ask ~= nil and HN.Ask.seeks(st) and (rec.gNo == nil or rec.gNo.stock == nil) then return HN.Ask.SCORE end -- (v0.3.4: you asked)
        if rec.gNo ~= nil and rec.gNo.stock ~= nil and nowMin < rec.gNo.stock then return 0 end
        local s = Stock.score(rec, st, nowMin, x, y, rec.z)
        if s <= 0 then return 0 end
        if st == nil then return s end
        return math.min(s - Grey.line(rec, st, "stock", Stock.GREY, HN.now()), Stock.MOST)
    end,
    why = function(rec)
        local _, word = Stock.short(rec)
        return "short of " .. tostring(word)
    end,
    after = Stock.next,
    leave = Stock.leave,
    enough = Stock.enough,
    reach = function(rec, st, nowMin, body)
        if HN.Ask ~= nil and HN.Ask.seeks(st) then return HN.Party.REACH end
        return Stock.reach(rec, (Stock.score(rec, st, nowMin, body:getX(), body:getY(), math.floor(body:getZ()))))
    end,
})

return Stock
