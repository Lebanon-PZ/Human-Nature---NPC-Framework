local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Carry = require "HumanNature/HN_Carry"
local Places = require "HumanNature/HN_Places"
local Pack = require "HumanNature/HN_Pack"
local Goals = require "HumanNature/HN_Goals"
local Stock = require "HumanNature/HN_Stock"
local Paper = require "HumanNature/HN_Paper"
local Base = require "HumanNature/HN_Base"
local Fire = require "HumanNature/HN_Fire"
local Cook = require "HumanNature/HN_Cook"

local Boil = {}
HN.Boil = Boil

Boil.ON = true
Boil.SQUARES = 60
Boil.AGAIN = 180
Boil.LOW = 0.5
Boil.LEAST = 0.3
Boil.POT = 7
Boil.WOOD = 20
Boil.KEEP = 2
Stock.PULL.pot, Stock.WORDS.pot, Stock.ENOUGH.pot = 0.6, "something to boil water in", 0.3
Stock.KINDS[#Stock.KINDS + 1] = "pot"

local yards, told = {}, {}

local function name(rec) return Store.fullName(rec) end

function Boil.isPot(item)
    if instanceof(item, "Food") or not item:hasTag(ItemTag.COOKABLE) then return false end
    local fc = item:getFluidContainer()
    return fc ~= nil and fc:getCapacity() >= 0.5
end
local readHook = Carry.readHook
Carry.readHook = function(item, e)
    readHook(item, e)
    if not Boil.isPot(item) then return end
    e.bo = true
    if item:getFluidContainer():isTainted() then e.ft = "TaintedWater" end
end
function Boil.pot(rec) return (Carry.best(rec, function(e) return e.bo and (e.fl or 0) <= 0 and e.fc or nil end)) end
function Boil.hasPot(rec) return Carry.best(rec, function(e) return e.bo and 1 or nil end) ~= nil end

local drinkIt = Pack.drinkIt
Pack.drinkIt = function(rec, e)
    if not e.bo or e.bt then return drinkIt(rec, e) end
    e.bt = true
    local text = drinkIt(rec, e)
    e.bt = nil
    return text
end

function Boil.pour(rec, pot)
    local all = 0
    while (pot.fl or 0) > 0.005 do
        local b = Carry.best(rec, function(x)
            if x == pot or not x.bt or x.ft ~= nil and x.ft ~= "Water" or (x.fl or 0) > 0 and x.fp == nil then return nil end
            local room = x.fc - (x.fl or 0)
            return room >= 0.05 and room or nil
        end)
        if b == nil then break end
        local l = math.min(pot.fl, b.fc - (b.fl or 0))
        b.fl, b.ft, b.fp = (b.fl or 0) + l, "Water", pot.fp
        pot.fl, all = pot.fl - l, all + l
    end
    if (pot.fl or 0) <= 0.005 then pot.fl, pot.ft, pot.fp, pot.sl = nil, nil, nil, nil end
    Carry.touch(rec)
    return all
end
Cook.boiled = function(rec, e)
    local had = e.fl or 0
    local l = Boil.pour(rec, e)
    HN.log(name(rec) .. " has boiled " .. HN.round(had * 10) / 10 .. " litres of water" .. (l > 0 and " and pours " .. HN.round(l * 10) / 10 .. " into bottles" or ""))
    if HN.proof ~= nil then HN.proof("boiled water", rec, HN.round(had * 10) / 10 .. " litres") end
    Goals.news(rec.id)
end

function Boil.isBarrel(obj)
    return Places.isBadWater(obj) and obj:getFluidContainer() ~= nil and obj:getFluidAmount() >= Boil.LEAST
end
Places.ROOMS.rain, Places.TEST.rain = {}, function(obj) return Boil.isBarrel(obj) end

local function ground(rec)
    local _, base = Base.house(rec.home.b, nil)
    if base ~= nil then return base.areas end
    local def = Places.buildingOf(getCell():getGridSquare(rec.home.x, rec.home.y, rec.home.z or 0))
    return def ~= nil and { Base.round(def) } or nil
end
local function lookAt(y, sq, x, yy)
    local objs = sq:getObjects()
    if objs:size() < 2 then return end
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        local k = nil
        if instanceof(o, "IsoGenerator") then k = "gen"
        elseif Fire.isHearth(o) then k = o:getContainer() ~= nil and "stove" or nil
        elseif o:getFluidContainer() ~= nil then
            if Boil.isBarrel(o) then k = "rain" elseif Places.isWater(o) then k = "water" end
        end
        if k ~= nil then y.new[#y.new + 1] = { k = k, x = x, y = yy } end
    end
end
function Boil.scan(y, n)
    local cell = getCell()
    for _ = 1, n do
        local a = y.areas[y.i]
        if a == nil then
            table.sort(y.new, function(p, q) return HN.dist2(p.x, p.y, y.hx, y.hy) < HN.dist2(q.x, q.y, y.hx, y.hy) end)
            local got, kept = {}, {}
            for i = 1, #y.new do
                local s = y.new[i]
                got[s.k] = (got[s.k] or 0) + 1
                if got[s.k] <= (s.k == "rain" and Boil.KEEP or 1) then kept[#kept + 1] = s end
            end
            y.spots, y.new, y.areas, y.at = kept, nil, nil, Places.now()
            y.n = (y.n or 0) + 1
            return true
        end
        if y.x == nil then y.x, y.y = a[1], a[2] end
        local sq = cell:getGridSquare(y.x, y.y, 0)
        if sq ~= nil and sq:isOutside() then lookAt(y, sq, y.x, y.y) end
        y.y = y.y + 1
        if y.y > a[4] then y.x, y.y = y.x + 1, a[2] end
        if y.x > a[3] then y.x, y.y, y.i = nil, nil, y.i + 1 end
    end
    return false
end
function Boil.step()
    if not Boil.ON or Paper.mains() and Boil.power() then return end
    local now = Places.now()
    for id in pairs(HN.RT.bodies) do
        local rec = Store.get(id)
        if rec ~= nil and rec.home ~= nil and not rec.dead then
            local b = rec.home.b
            local y = yards[b]
            if y == nil then y = {} yards[b] = y end
            if y.areas == nil and (y.at == nil or now - y.at >= Boil.AGAIN) then
                y.areas = ground(rec)
                if y.areas ~= nil then y.i, y.x, y.new, y.hx, y.hy = 1, nil, {}, rec.home.x, rec.home.y end
            end
            if y.areas ~= nil then
                if not Boil.scan(y, Boil.SQUARES) then return end
                if Boil.scanned ~= nil then HN.tryOnce("boil.scanned", Boil.scanned, rec, y) end
                if #y.spots > 0 then
                    for o in pairs(HN.RT.bodies) do local r = Store.get(o) if r ~= nil and r.home ~= nil and r.home.b == b then Goals.news(o) end end
                end
                return
            end
        end
    end
end
Boil.scanned = nil
function Boil.add(b, k, x, y)
    local e = yards[b]
    if e == nil or e.spots == nil then return end
    e.spots[#e.spots + 1] = { k = k, x = x, y = y }
    e.n = (e.n or 0) + 1
end
function Boil.know(rec, nowMin)
    local y = rec.home ~= nil and yards[rec.home.b] or nil
    if y == nil or y.n == nil or told[rec.id] == rec.home.b .. ":" .. y.n then return end
    told[rec.id] = rec.home.b .. ":" .. y.n
    for i = 1, #y.spots do
        local s = y.spots[i]
        if not Places.leftAlone(rec, s.k, s.x, s.y, 0, nowMin) then
            local sx, sy = Places.standBeside(s.x, s.y, 0, rec.home.x, rec.home.y)
            if sx ~= nil then Places.remember(rec, s.k, s.x, s.y, 0, sx, sy, rec.home.b, nowMin) end
        end
    end
end

function Boil.need(rec, nowMin, x, y)
    if not Boil.ON or rec.home == nil or Paper.mains() then return nil end
    nowMin, x, y = nowMin or Places.now(), x or rec.x, y or rec.y
    if x == nil then return nil end
    Boil.know(rec, nowMin)
    local p = Places.known(rec, "rain", nowMin, x, y)
    if p == nil then return nil end
    local tap = Places.known(rec, "water", nowMin, x, y)
    if tap ~= nil and tap.q == nil then return nil end
    return p
end
function Boil.power() return getWorld():isHydroPowerOn() == true end
function Boil.heat(rec)
    if Boil.power() or Fire.can(Fire.means(rec)) then return true end
    local sq = rec.home ~= nil and getCell():getGridSquare(rec.home.x, rec.home.y, rec.home.z or 0) or nil
    return sq ~= nil and sq:haveElectricity() == true
end
function Boil.clean(rec)
    local l = 0
    Carry.best(rec, function(e) if e.fp ~= nil then l = l + (e.fl or 0) * e.fp * 2 end return nil end)
    return l
end
function Boil.want(rec, st)
    local lv = Needs.level(rec, "thirst")
    if lv >= 4 then return 0 end
    if lv > 0 then
        if Pack.drink(rec, st, Places.now()) ~= nil then return 0 end
        return Goals.SCORES.drink[lv] + Goals.KNOWN + Cook.OVER
    end
    if Goals.isNight() or Boil.clean(rec) >= Pack.WATER_DAY * Boil.LOW then return 0 end
    return Cook.IDLE + 1
end
Cook.waterScore = function(rec, st) return Boil.heat(rec) and Boil.want(rec, st) or 0 end

Fire.needHook = function(rec) return Boil.need(rec) ~= nil and not Boil.power() end

function Boil.score(rec, st, nowMin, x, y)
    if not Boil.ON or st == nil or st.asleep or rec.pot ~= nil then return 0 end
    if rec.gNo ~= nil and rec.gNo.draw ~= nil and nowMin < rec.gNo.draw then return 0 end
    if Boil.need(rec, nowMin, x, y) == nil or #Cook.pots2boil(rec) > 0 or Boil.pot(rec) == nil then return 0 end
    if not Boil.heat(rec) then return 0 end
    return Boil.want(rec, st)
end

function Boil.fits(rec, e, obj) return math.min(e.fc, obj:getFluidAmount(), Carry.limit(rec) - Carry.load(rec)) end
Goals.add({
    name = "draw", close = true, knownOnly = true, kind = "rain", word = "rain water", restMin = 60,
    why = function() return "the taps are dry" end,
    score = Boil.score,
    prepare = function(body, rec, st, g, obj)
        local e = Boil.pot(rec)
        if e == nil then return nil end
        local l = Boil.fits(rec, e, obj)
        if l < Boil.LEAST then return nil end
        g.useFor = (l * 100 + 30) / Pack.TICKS_S * 1000
        return "GetWaterFromTap"
    end,
    show = function(rec) local e = Boil.pot(rec) return e ~= nil and { move = "fill", item = Carry.make(e) } or nil end,
    use = function(body, rec, st, g, obj, nowMin)
        local e = Boil.pot(rec)
        local l = e ~= nil and Boil.fits(rec, e, obj) or 0
        if l < Boil.LEAST then return nil end
        local used = obj:useFluid(l)
        if type(used) ~= "number" then used = l end
        if used <= 0 then return nil end
        e.fl, e.ft, e.fp, e.sl = used, "TaintedWater", nil, true
        Carry.touch(rec)
        Carry.mood(rec, st)
        if rec.gNo ~= nil then rec.gNo.cook, rec.gNo.boilfire = nil, nil end
        Goals.news(rec.id)
        return name(rec) .. " fills the " .. tostring(e.d) .. " with " .. HN.round(used * 10) / 10 .. " litres of rain water to boil"
    end,
})

Goals.add({
    name = "boilfire", kind = "hearth", word = "campfire", restMin = 60, keep = 0,
    why = function() return "water to boil" end,
    score = function(rec, st, nowMin, x, y)
        if not Boil.ON or SCampfireSystem == nil or st == nil or st.asleep or st.wx == nil or st.wx.roof or (st.wx.rain or 0) > 0 or rec.pot ~= nil then return 0 end
        if rec.gNo ~= nil and rec.gNo.boilfire ~= nil and nowMin < rec.gNo.boilfire then return 0 end
        if rec.home == nil or #Cook.pots2boil(rec) == 0 or Boil.power() or Places.known(rec, "stove", nowMin, x, y) ~= nil then return 0 end
        local m = Fire.means(rec)
        if not Fire.can(m) or m.min < Boil.WOOD then return 0 end
        local s = Boil.want(rec, st)
        return s > 0 and s + 1 or 0
    end,
    setOut = function() return "looks for a spot for a fire" end,
    own = function(body, rec, st, g, now)
        local nowMin = Places.now()
        rec.gNo = rec.gNo or {}
        rec.gNo.boilfire = nowMin + 60
        local text = Goals.byName.camp.own(body, rec, st, g, now)
        local p = Places.known(rec, "hearth", nowMin, body:getX(), body:getY())
        if p ~= nil then
            Places.remember(rec, "stove", p.x, p.y, p.z, p.sx, p.sy, p.b, nowMin)
            rec.gNo.cook = nil
            Goals.news(rec.id)
        end
        return text
    end,
})

Carry.wantHooks[#Carry.wantHooks + 1] = function(rec, st, item)
    if Boil.need(rec) == nil or not Boil.isPot(item) or Boil.hasPot(rec) then return false end
    if Cook.whose(item) ~= nil then return false end
    local wio = item:getWorldItem()
    local sq = wio ~= nil and wio:getSquare() or nil
    if sq ~= nil and sq:getBuilding() ~= nil and Places.buildingOf(sq) == nil then return false end
    return Boil.POT > Pack.cost(rec, item:getActualWeight())
end
local weigh = Stock.weigh
Stock.weigh = function(rec, st, item)
    local e, v = weigh(rec, st, item)
    if e ~= nil and e.bo and not Boil.hasPot(rec) then return e, 70 end
    return e, v
end
local have = Stock.have
Stock.have = function(rec)
    local h = have(rec)
    if Boil.need(rec) ~= nil then h.pot = Boil.hasPot(rec) and 1 or 0 end
    return h
end

function Boil.reset() yards, told = {}, {} end
function Boil.yard(b) return yards[b] end

return Boil
