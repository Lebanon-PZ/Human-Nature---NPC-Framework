local HN = require "HumanNature/HN_Core"

local Look = {}
HN.Look = Look

Look.OUTFITS = {
    "Generic01", "Generic02", "Generic03", "Generic04", "Generic05",
    "Backpacker", "Camper", "Classy", "Cyclist", "Farmer", "Fisherman", "Golfer",
    "Hunter", "Mechanic", "OfficeWorker", "Student", "Teacher", "Tourist", "Trucker",
    "Redneck", "Survivalist", "Retiree", "Young", "Hobbyist", "Evacuee",
    "ConstructionWorker",
}

Look.PARTS = 18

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
    rec.outfitId = nil
end

function Look.setSex(rec, female)
    if rec.female == female then return end
    rec.female = female
    local n = ZombRand(5) + 1
    rec.skin = (female and "FemaleBody0" or "MaleBody0") .. tostring(n)
    Look.newName(rec)
end

function Look.newName(rec)
    rec.first = HN.tryOnce("name.first", function() return SurvivorFactory.getRandomForename(rec.female) end) or "Sam"
    rec.last = HN.tryOnce("name.last", function() return SurvivorFactory.getRandomSurname() end) or "Doe"
end

local function to255(f)
    return HN.round(f * 255)
end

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
                if v:getHolesNumber() > 0 then for p = 0, Look.PARTS - 1 do v:removeHole(p) end end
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
        if isNew and not (rec.mk ~= nil and rec.mk.hair) then
            HN.tryOnce("look.captureHair", captureHair, hv, rec)
        else
            HN.tryOnce("look.applyHair", applyHair, hv, rec)
        end
        HN.tryOnce("look.clean", clean, body, hv)
    end
    HN.tryOnce("look.reset", function() body:resetModelNextFrame() end)
    HN.tryOnce("look.silence", function() HN.Body.silence(body) end)
    return dressed == true
end

function Look.sameOutfit(a, b)
    if a == nil or b == nil then return false end
    if a == b then return true end
    return math.abs(a - b) == 32768
end

function Look.isOurs(body, rec)
    return Look.sameOutfit(body:getPersistentOutfitID(), rec.outfitId)
end

function Look.rot(v, rec)
    if v == nil or rec == nil or rec.skin == nil then return nil end
    local sex, n = string.match(rec.skin, "^(%a)%a*Body0(%d)")
    if sex == nil then return nil end
    local name = sex .. "_ZedBody0" .. math.min(4, tonumber(n)) .. "_level1"
    v:setSkinTextureName(name)
    HN.dlog("the skin of the dead: " .. tostring(v:getSkinTexture()))
    return name
end

function Look.asDead(z)
    local v = z:getHumanVisual()
    local skin = v ~= nil and v:getSkinTexture() or nil
    if skin == nil or string.find(skin, "^%a*aleBody0%d") == nil then return false end
    if Look.rot(v, { skin = skin }) == nil then return false end
    z:resetModelNextFrame()
    return true
end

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
