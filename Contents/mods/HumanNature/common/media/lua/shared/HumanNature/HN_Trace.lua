local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Places = require "HumanNature/HN_Places"
local Body = require "HumanNature/HN_Body"
local Look = require "HumanNature/HN_Look"
local Carry = require "HumanNature/HN_Carry"
local Health = require "HumanNature/HN_Health"
local News = require "HumanNature/HN_News"

local Trace = {}
HN.Trace = Trace

Trace.ON = true
Trace.MOST = 200
Trace.BODIES = 40
Trace.FAR = 45
Trace.CLOSE = 6
Trace.REACH = 78
Trace.CAMP_APART = 30
Trace.count = { added = 0, made = 0 }

local floor = math.floor

local function all()
    local t = Store.houses("traces")
    if t.list == nil then t.list = {} end
    return t.list
end
function Trace.list() return all() end

function Trace.add(e)
    if not Trace.ON or e == nil or e.x == nil then return nil end
    local l = all()
    e.x, e.y, e.z, e.at = floor(e.x), floor(e.y), floor(e.z or 0), e.at or Places.now()
    l[#l + 1] = e
    Trace.count.added = Trace.count.added + 1
    local bodies, firstBody, firstCamp = 0, nil, nil
    for i = 1, #l do
        if l[i].rec ~= nil then
            bodies = bodies + 1
            firstBody = firstBody or i
        end
        if l[i].k == "camp" then firstCamp = firstCamp or i end
    end
    if bodies > Trace.BODIES then table.remove(l, firstBody)
    elseif #l > Trace.MOST then table.remove(l, firstCamp or 1) end
    return e
end

function Trace.died(rec, x, y, now)
    return Trace.add({ k = Health.rises(rec) and "walker" or "body", x = x, y = y, z = rec.z or 0, at = now, wn = Store.fullName(rec), rec = rec })
end

function Trace.camp(rec, now)
    local l = all()
    for i = 1, #l do
        if l[i].k == "camp" and l[i].wn == Store.fullName(rec) and HN.dist2(l[i].x, l[i].y, rec.x, rec.y) <= Trace.CAMP_APART * Trace.CAMP_APART then return nil end
    end
    local items = { "Base.TinCanEmpty" }
    if HN.Dice.next01(rec, "trace.camp") < 0.5 then items[#items + 1] = "Base.TinCanEmpty" end
    if rec.hp ~= nil then items[#items + 1] = "Base.RippedSheetsDirty" end
    return Trace.add({ k = "camp", x = rec.x, y = rec.y, z = 0, at = now, wn = Store.fullName(rec), items = items })
end

Trace.WHY = { "Too many of the dead round here now.", "It is not safe here any more.", "The dead found this place." }
Trace.MOVED = { "There is nothing left to find round here.", "I never meant to stay long.", "Time to see what is further on." }
Trace.SAID = {
    crowd = { "This house got too small for us.", "Too many of us for the beds here." },
    dry = { "The taps are dead here. We need water.", "There is no water left here." },
}
function Trace.left(rec, old, tx, ty, n, now, why)
    local words, c = Trace.WHY, "the dead"
    if why ~= nil and why ~= "danger" then words, c = Trace.SAID[why] or Trace.MOVED, "nothing left there" end
    local day = floor(now / 1440) + 1
    local line = words[1 + floor(HN.Dice.next01(rec, "trace.why") * #words)] or words[1]
    local who = Store.fullName(rec)
    local text = "Day " .. day .. ". " .. line .. " " .. ((n or 0) > 0 and "We have" or "I have") .. " gone " .. News.way(old.x, old.y, tx, ty) .. ". If you knew " .. ((n or 0) > 0 and "us" or "me") .. ", look there.\n\n" .. who
    return Trace.add({ k = "note", x = old.x, y = old.y, z = old.z or 0, at = now, wn = who, title = "Note left by " .. who, text = text,
        news = { k = "left", x = old.x, y = old.y, at = now, who = rec.id, wn = who, c = c, tx = floor(tx), ty = floor(ty), o = tostring(rec.id) .. ":left" .. day, sure = 1, hops = 0 } })
end

local function ground(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq ~= nil and Body.isStandable(sq) then return sq end
    return Body.freeNear(x, y, z) or sq
end

local function makeBody(e)
    local rec = e.rec
    local body = Body.create(e.x, e.y, e.z)
    if body == nil then return false end
    if not Look.dress(body, rec, false) then
        Body.remove(body)
        return false
    end
    Carry.onDeath(body, rec)
    if e.k == "walker" then
        Body.release(body)
        body:setVariable(Body.TAG_VAR, false)
        HN.tryOnce("look.rot", Look.rot, body:getHumanVisual(), rec)
        HN.log("what is left of " .. tostring(e.wn) .. " walks at " .. e.x .. "," .. e.y)
        return true
    end
    local RT = HN.RT
    if RT ~= nil and RT.fell ~= nil then
        RT.fell[#RT.fell + 1] = { id = rec.id, name = e.wn, x = body:getX(), y = body:getY(), z = floor(body:getZ()), skin = rec.skin, hair = rec.hair, outfitId = rec.outfitId, at = getTimestampMs() }
    end
    Body.release(body)
    HN.tryOnce("limbs.mark", HN.Limbs.mark, body)
    body:setHealth(0)
    body:Kill(nil)
    HN.log(tostring(e.wn) .. "'s body lies at " .. e.x .. "," .. e.y)
    return true
end
local function drop(sq, t, n)
    local item = instanceItem(t)
    if item == nil then return nil end
    sq:AddWorldInventoryItem(item, 0.25 + 0.2 * HN.mod(n, 3), 0.3 + 0.2 * HN.mod(n, 2), 0)
    return item
end
local function makeCamp(e)
    local sq = ground(e.x, e.y, e.z)
    if sq == nil then return false end
    for i = 1, #(e.items or {}) do drop(sq, e.items[i], i) end
    HN.dlog("what " .. tostring(e.wn) .. " left where they slept lies at " .. e.x .. "," .. e.y)
    return true
end
local function makeNote(e)
    local sq = ground(e.x, e.y, e.z)
    if sq == nil then return false end
    local item = instanceItem("Base.SheetPaper2")
    if item == nil then return true end
    item:addPage(1, e.text)
    item:setName(e.title)
    item:setCustomName(true)
    sq:AddWorldInventoryItem(item, 0.5, 0.5, 0)
    HN.log("a note by " .. tostring(e.wn) .. " lies at " .. e.x .. "," .. e.y)
    return true
end
Trace.MAKE = { body = makeBody, walker = makeBody, camp = makeCamp, note = makeNote }

function Trace.may(e, px, py, d2)
    if d2 > Trace.REACH * Trace.REACH or d2 < Trace.CLOSE * Trace.CLOSE then return false end
    local sq = getCell():getGridSquare(e.x, e.y, e.z)
    if sq == nil then return false end
    if d2 >= Trace.FAR * Trace.FAR then return true end
    return not sq:isCouldSee(0)
end

function Trace.step()
    if not Trace.ON or not Store.ready() then return end
    local l = all()
    if #l == 0 then return end
    local p = getSpecificPlayer(0)
    if p == nil then return end
    local px, py = p:getX(), p:getY()
    for i = 1, #l do
        local e = l[i]
        local d2 = HN.dist2(e.x, e.y, px, py)
        if Trace.may(e, px, py, d2) then
            local make = Trace.MAKE[e.k]
            local ok = make ~= nil and HN.tryOnce("trace." .. e.k, make, e)
            if ok or make == nil then
                table.remove(l, i)
                Trace.count.made = Trace.count.made + 1
                return
            end
        end
    end
end

function Trace.newsOf(e) return e.news end

return Trace
