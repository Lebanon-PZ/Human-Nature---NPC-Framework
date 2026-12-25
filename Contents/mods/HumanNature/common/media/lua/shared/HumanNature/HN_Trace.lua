-- HN_Trace.lua (living-world-plan.md W4): what happened far away leaves something where it
-- happened, for whoever gets there.
--
-- The game keeps nothing where nothing is loaded, so until now somebody who died far away left
-- nothing (HN_Paper). Now each such thing is one line in the save (a trace), and it is made real
-- the first time the ground under it is loaded and you are not looking at it:
--   body     somebody died there: their corpse, in their clothes, with what they carried
--   walker   they died bitten: they are still there, on their feet, in their clothes (the game's
--            own rule for who gets up again: HN_Health.rises)
--   camp     somebody slept in the open there: a few things on the ground
--   note     a household left its home: a sheet of paper, written on: who, when, why, which way
-- (Looted shelves are HN_Paper's: a house somebody went through has four things in five gone.)
--
-- A trace: { k, x, y, z, at = when (game minutes), wn = whose (a name), rec = the dead one's whole
-- record (body, walker: their look and what they carried), items = { item types } (camp),
-- text, title (note) }. Kept in the save root's "traces" (HN_Store), Trace.MOST at most: the
-- oldest camp goes first, then the oldest of anything.
--
-- Made real (Trace.step): on loaded ground, and either Trace.FAR tiles or more from you, or on a
-- square you have no line of sight to. So nothing appears in front of you; a corpse in the next
-- street is simply there when you turn the corner. One trace a pass.
--
-- Game calls (javap, 42.23): IsoGridSquare.isCouldSee(int), AddWorldInventoryItem(item, x, y, z);
-- Literature.addPage(Integer, String); InventoryItem.setName, setCustomName; instanceItem; and for
-- a body exactly those HN_Runtime uses when somebody dies in front of you (createZombie, the
-- dressing, addItemToSpawnAtDeath, setHealth, Kill). Items: Base.SheetPaper2, Base.TinCanEmpty,
-- Base.RippedSheetsDirty (the game's own; a type a mod has taken away is left out).
--
-- Call rate: the "trace.step" job, every 5 game seconds: one compare while there are no traces;
-- else one distance sum for each (at most Trace.MOST), and at most one made real.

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
Trace.BODIES = 40        -- bodies and walkers kept (each holds a whole record)
Trace.FAR = 45           -- tiles from you: this far, or out of your sight, and it is made real
Trace.CLOSE = 6          -- never this near you, seen or not
Trace.REACH = 78         -- tiles: further than this the ground is not loaded anyway
Trace.CAMP_APART = 30    -- tiles: one camp, not two, for the same person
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

-- Somebody died far away, at (x, y).
function Trace.died(rec, x, y, now)
    return Trace.add({ k = Health.rises(rec) and "walker" or "body", x = x, y = y, z = rec.z or 0, at = now, wn = Store.fullName(rec), rec = rec })
end

-- Somebody slept in the open.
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

-- A household left its home (old): a note for whoever comes by. tx, ty: where they went; n: how
-- many went with the one who writes.
Trace.WHY = { "Too many of the dead round here now.", "It is not safe here any more.", "The dead found this place." }
function Trace.left(rec, old, tx, ty, n, now)
    local day = floor(now / 1440) + 1
    local why = Trace.WHY[1 + floor(HN.Dice.next01(rec, "trace.why") * #Trace.WHY)] or Trace.WHY[1]
    local who = Store.fullName(rec)
    local text = "Day " .. day .. ". " .. why .. " " .. ((n or 0) > 0 and "We have" or "I have") .. " gone " .. News.way(old.x, old.y, tx, ty) .. ". If you knew " .. ((n or 0) > 0 and "us" or "me") .. ", look there.\n\n" .. who
    return Trace.add({ k = "note", x = old.x, y = old.y, z = old.z or 0, at = now, wn = who, title = "Note left by " .. who, text = text,
        news = { k = "left", x = old.x, y = old.y, at = now, who = rec.id, wn = who, c = "the dead", tx = floor(tx), ty = floor(ty), o = tostring(rec.id) .. ":left" .. day, sure = 1, hops = 0 } })
end

---------------------------------------------------------------------------
-- Made real
---------------------------------------------------------------------------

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
        -- theirs no longer: a zombie in their clothes, with what they had on them
        Body.release(body)
        body:setVariable(Body.TAG_VAR, false)
        HN.log("what is left of " .. tostring(e.wn) .. " walks at " .. e.x .. "," .. e.y)
        return true
    end
    local RT = HN.RT
    if RT ~= nil and RT.fell ~= nil then -- (so that their corpse is not taken for somebody else's: HN_Runtime, RT.onCorpse)
        RT.fell[#RT.fell + 1] = { id = rec.id, name = e.wn, x = body:getX(), y = body:getY(), z = floor(body:getZ()), skin = rec.skin, hair = rec.hair, outfitId = rec.outfitId, at = getTimestampMs() }
    end
    Body.release(body)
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
    if item == nil then return true end -- (no such thing in this game: nothing to leave)
    item:addPage(1, e.text)
    item:setName(e.title)
    item:setCustomName(true)
    sq:AddWorldInventoryItem(item, 0.5, 0.5, 0)
    HN.log("a note by " .. tostring(e.wn) .. " lies at " .. e.x .. "," .. e.y)
    return true
end
Trace.MAKE = { body = makeBody, walker = makeBody, camp = makeCamp, note = makeNote }

-- May this one be made real now? Loaded ground, and not where you would see it appear.
function Trace.may(e, px, py, d2)
    if d2 > Trace.REACH * Trace.REACH or d2 < Trace.CLOSE * Trace.CLOSE then return false end
    local sq = getCell():getGridSquare(e.x, e.y, e.z)
    if sq == nil then return false end
    if d2 >= Trace.FAR * Trace.FAR then return true end
    return not sq:isCouldSee(0)
end

-- The "trace.step" job.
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
            -- (a kind whose making fails once is not tried again this session; its traces wait in the save)
            local ok = make ~= nil and HN.tryOnce("trace." .. e.k, make, e)
            if ok or make == nil then
                table.remove(l, i)
                Trace.count.made = Trace.count.made + 1
                return
            end
        end
    end
end

-- You read a note: what it says is news to whoever reads it (HN_News.hear with "note"). For a
-- survivor who finds one; a player reads the page itself.
function Trace.newsOf(e) return e.news end

return Trace
