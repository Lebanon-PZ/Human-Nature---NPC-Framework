-- Human Nature: how a survivor looks.
--
-- How it works (read from the 42.23 jar):
--  * Clothes: dressInPersistentOutfit(name) picks a "persistent outfit id" that encodes
--    the outfit and one of 500 per-world random seeds (PersistentOutfits). Calling
--    dressInPersistentOutfitID(id) later rebuilds the same clothes. We store the id.
--  * Skin: HumanVisual.getSkinTexture() returns skinTextureName when it is set, before
--    the zombie rot-skin choice. Human skins are MaleBody01-05 (an "a" suffix adds body
--    hair) and FemaleBody01-05 (PopTemplateManager.init, media/textures/Body).
--  * Dressing a zombie adds blood, dirt, wounds and sometimes a stuck weapon
--    (PersistentOutfits.applyOutfit -> addRandomBloodDirtHolesEtc). We clean those off.
--  * Hair comes from the seeded outfit; we store it too and put it back, in case.
--
-- Call rate: only when a body is built (spawn, or the player comes back in range).
-- Never per tick.

local HN = require "HumanNature/HN_Core"

local Look = {}
HN.Look = Look

-- Civilian outfits from media/clothing/clothing.xml (42.23). Some exist for one sex
-- only; dress() falls back to Generic01 when an outfit has no version for this sex.
Look.OUTFITS = {
    "Generic01", "Generic02", "Generic03", "Generic04", "Generic05",
    "Backpacker", "Camper", "Classy", "Cyclist", "Farmer", "Fisherman", "Golfer",
    "Hunter", "Mechanic", "OfficeWorker", "Student", "Teacher", "Tourist", "Trucker",
    "Redneck", "Survivalist", "Retiree", "Young", "Hobbyist", "Evacuee",
    "ConstructionWorker",
}

-- A brand-new random look (record fields only; no engine calls).
function Look.newLook(rec)
    rec.female = (ZombRand(2) == 0)
    rec.outfit = Look.OUTFITS[ZombRand(#Look.OUTFITS) + 1]
    local n = ZombRand(5) + 1
    if rec.female then
        rec.skin = "FemaleBody0" .. tostring(n)
    else
        local hairy = ""
        if ZombRand(2) == 0 then hairy = "a" end
        rec.skin = "MaleBody0" .. tostring(n) .. hairy
    end
    rec.outfitId = nil -- set by the first dress()
end

-- Names from the game's own lists (SurvivorFactory, exposed to Lua).
function Look.newName(rec)
    rec.first = HN.tryOnce("name.first", function() return SurvivorFactory.getRandomForename(rec.female) end) or "Sam"
    rec.last = HN.tryOnce("name.last", function() return SurvivorFactory.getRandomSurname() end) or "Doe"
end

-- Hair color is stored as whole numbers 0-255 (no %.Nf formatting anywhere).
local function to255(f)
    return HN.round(f * 255)
end

-- Kahlua picks an overload by argument values; keeping every channel strictly between
-- 0 and 1 makes sure the float constructor is chosen, like vanilla's own calls.
local function toUnit(i)
    local f = (i or 0) / 255
    if f < 0.004 then f = 0.004 end
    if f > 0.996 then f = 0.996 end
    return f
end

local function captureHair(hv, rec)
    rec.hair = hv:getHairModel()
    rec.beard = hv:getBeardModel()
    local c = hv:getHairColor()
    if c ~= nil then
        rec.hairR = to255(c:getRedFloat())
        rec.hairG = to255(c:getGreenFloat())
        rec.hairB = to255(c:getBlueFloat())
    end
end

local function applyHair(hv, rec)
    if rec.hair ~= nil then hv:setHairModel(rec.hair) end
    if rec.beard ~= nil then hv:setBeardModel(rec.beard) end
    if rec.hairR ~= nil then
        hv:setHairColor(ImmutableColor.new(toUnit(rec.hairR), toUnit(rec.hairG), toUnit(rec.hairB), 1))
    end
end

local function clean(body, hv)
    hv:removeBlood()
    hv:removeDirt()
    local bv = hv:getBodyVisuals()
    if bv ~= nil then bv:clear() end
    local iv = body:getItemVisuals()
    if iv ~= nil then
        for i = 0, iv:size() - 1 do
            local v = iv:get(i)
            if v ~= nil then
                v:removeBlood()
                v:removeDirt()
            end
        end
    end
    body:clearAttachedItems()
end

local function dressNew(body, rec)
    body:dressInPersistentOutfit(rec.outfit)
    local id = body:getPersistentOutfitID()
    if id == 0 then
        rec.outfit = "Generic01"
        body:dressInPersistentOutfit(rec.outfit)
        id = body:getPersistentOutfitID()
    end
    rec.outfitId = id
    return id ~= 0
end

local function dressSaved(body, rec)
    body:dressInPersistentOutfitID(rec.outfitId)
    return body:getPersistentOutfitID() ~= 0
end

-- Dress a body from its record. isNew = first time: picks the outfit id and records
-- the hair. Later times rebuild the same look from the record.
-- Returns true when the clothes went on.
function Look.dress(body, rec, isNew)
    local okSex = HN.tryOnce("look.sex", function() body:setFemaleEtc(rec.female == true); return true end)
    if not okSex then return false end
    local dressed
    if isNew or rec.outfitId == nil then
        dressed = HN.tryOnce("look.dressNew", dressNew, body, rec)
    else
        dressed = HN.tryOnce("look.dressSaved", dressSaved, body, rec)
    end
    local hv = HN.tryOnce("look.visual", function() return body:getHumanVisual() end)
    if hv ~= nil then
        HN.tryOnce("look.skin", function() hv:setSkinTextureName(rec.skin) end)
        if isNew then
            HN.tryOnce("look.captureHair", captureHair, hv, rec)
        else
            HN.tryOnce("look.applyHair", applyHair, hv, rec)
        end
        HN.tryOnce("look.clean", clean, body, hv)
    end
    HN.tryOnce("look.reset", function() body:resetModelNextFrame() end)
    -- dressing calls setFemaleEtc, which sets the zombie voice again: mute it last
    HN.tryOnce("look.silence", function() HN.Body.silence(body) end)
    return dressed == true
end

-- Is this body still the one we dressed? A removed zombie object can be recycled by
-- the engine (VirtualZombieManager reusableZombies) for a plain zombie, so a stale
-- reference must never be trusted. The outfit id may differ by the "no hat" bit
-- (32768) if a hat fell off; Lua 5.1 has no bit ops, so compare the difference.
function Look.sameOutfit(a, b)
    if a == nil or b == nil then return false end
    if a == b then return true end
    return math.abs(a - b) == 32768
end

-- Identity is the outfit id only. Dropping a body that is still ours would leave it
-- in the world unmanaged, which is worse than a rare false match.
function Look.isOurs(body, rec)
    return Look.sameOutfit(body:getPersistentOutfitID(), rec.outfitId)
end

-- Put the human skin back if something reset it. Two cheap calls; runs in the
-- 1-per-second watchdog.
function Look.keepSkin(body, rec)
    local hv = body:getHumanVisual()
    if hv == nil then return end
    if hv:getSkinTexture() ~= rec.skin then
        hv:setSkinTextureName(rec.skin)
        body:resetModelNextFrame()
        HN.dlog(tostring(rec.first) .. " " .. tostring(rec.last) .. ": skin was reset by the game, put back")
    end
end

return Look
