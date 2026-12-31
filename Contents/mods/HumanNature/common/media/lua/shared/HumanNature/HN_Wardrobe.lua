local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Look = require "HumanNature/HN_Look"
local Carry = require "HumanNature/HN_Carry"
local Bag = require "HumanNature/HN_Bag"
local Weather = require "HumanNature/HN_Weather"
local Dress = require "HumanNature/HN_Dress"
local Outfit = require "HumanNature/HN_Outfit"
local Traits = require "HumanNature/HN_Traits"
require "HumanNature/HN_Armor"

local W = {}
HN.Wardrobe = W

W.MOST = 24
W.SLOTS = { "head", "face", "neck", "jacket", "vest", "sweater", "shirt", "tee", "hands", "suit", "legs", "feet" }
local PLACE = {
    { "underwear" }, { "longjohn" }, { "sock" }, { "legs1" }, { "belt" }, { "bandage" }, { "wound" }, { "zed" }, { "makeup" }, { "necklace" },
    { "jacket", "jacket" }, { "sweater", "sweater" }, { "boilersuit", "suit" }, { "dress", "suit" }, { "fullsuit", "suit" }, { "bathrobe", "suit" },
    { "torsoextra", "vest" }, { "vest", "vest" }, { "shirt", "shirt" }, { "tanktop", "tee" }, { "fulltop", "shirt" },
    { "hat", "head" }, { "mask", "face" }, { "eyes", "face" }, { "scarf", "neck" }, { "neck", "neck" }, { "hands", "hands" }, { "shoes", "feet" },
    { "pants", "legs" }, { "skirt", "legs" }, { "shorts", "legs" },
}
W.PLAIN = {
    head = { "Base.Hat_Beany", "Base.Hat_HardHat" }, neck = { "Base.Scarf_White", "Base.Scarf_StripeBlackWhite" },
    jacket = { "Base.Jacket_WhiteTINT", "Base.Jacket_Black", "Base.Jacket_Varsity", "Base.Jacket_PaddedDOWN", "Base.JacketLong_Random" },
    vest = { "Base.Vest_HighViz", "Base.Apron_Leather" }, sweater = { "Base.Jumper_RoundNeck", "Base.Jumper_PoloNeck", "Base.Jumper_VNeck", "Base.HoodieDOWN_WhiteTINT" },
    tee = { "Base.Tshirt_DefaultTEXTURE_TINT" }, hands = { "Base.Gloves_LeatherGloves", "Base.Gloves_LeatherGlovesBlack" },
    legs = { "Base.Trousers_Denim", "Base.Trousers_JeanBaggy", "Base.Trousers_DefaultTEXTURE_TINT", "Base.Trousers_Black" },
    feet = { "Base.Shoes_TrainerTINT", "Base.Shoes_WorkBoots", "Base.Shoes_Black" },
}
W.BASICS = { "Base.Tshirt_DefaultTEXTURE_TINT", "Base.Trousers_Denim", "Base.Shoes_TrainerTINT" }
W.HAIR = { { 31, 25, 22 }, { 59, 41, 29 }, { 92, 62, 41 }, { 128, 84, 48 }, { 158, 74, 38 }, { 186, 142, 86 }, { 217, 186, 130 }, { 142, 138, 132 }, { 214, 210, 202 } }
W.CLOTH = { { 226, 220, 204 }, { 150, 148, 140 }, { 74, 76, 76 }, { 34, 35, 36 }, { 66, 84, 112 }, { 44, 56, 82 }, { 92, 104, 66 }, { 62, 76, 56 }, { 150, 116, 72 }, { 98, 66, 44 }, { 142, 52, 42 }, { 176, 140, 62 } }
local floor, max, min = math.floor, math.max, math.min
local function has(l, v) for i = 1, #l do if l[i] == v then return true end end return false end
local function try(fn, ...)
    local ok, a = pcall(fn, ...)
    if ok then return a end
    return nil
end
local gone = {}
local function ask(what, fn, ...)
    if gone[what] then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
    gone[what] = true
    HN.log("wardrobe: " .. what .. " can't be asked here: " .. tostring(a))
    return nil
end
W.gone = gone

local ORDER = { "x", "b", "r", "g", "l" }
function W.line(e)
    local s = e.t
    for i = 1, 5 do local v = e.vi ~= nil and e.vi[ORDER[i]] or nil s = s .. " " .. (v ~= nil and string.format("%d", v) or "-") end
    return s
end
function W.parse(v)
    local t, rest = string.match(v, "^([%w_%-%.]+)(.*)$")
    if t == nil or string.len(t) > 100 or string.find(t, ".", 1, true) == nil then return nil end
    local e, i = { t = t, vi = {} }, 0
    for n in string.gmatch(rest, "%S+") do
        i = i + 1
        local x = tonumber(n)
        if i <= 5 and x ~= nil then e.vi[ORDER[i]] = max(-1, min(i > 2 and 255 or 999, floor(x))) end
    end
    if e.vi.r == nil or e.vi.g == nil or e.vi.l == nil or e.vi.r < 0 or e.vi.g < 0 or e.vi.l < 0 then e.vi.r, e.vi.g, e.vi.l = nil, nil, nil end
    return e
end
function W.color(v)
    local r, g, b = string.match(v, "^(%d+) (%d+) (%d+)$")
    if r == nil then return nil end
    return min(255, tonumber(r)) .. " " .. min(255, tonumber(g)) .. " " .. min(255, tonumber(b))
end
function W.rgb(s)
    local r, g, b = string.match(s or "", "^(%d+) (%d+) (%d+)$")
    if r == nil then return nil end
    return tonumber(r), tonumber(g), tonumber(b)
end
function W.skin(v) return string.find(v, "^FemaleBody0[1-5]$") ~= nil or string.find(v, "^MaleBody0[1-5]a?$") ~= nil end
function W.known(p) return p.skin ~= nil end

function W.slotOf(place)
    local n = string.lower(string.gsub(tostring(place or ""), "^.*:", ""))
    if n == "" or n == "nil" then return nil end
    if n == "tshirt" then return "tee" end
    for i = 1, #PLACE do if string.find(n, PLACE[i][1], 1, true) ~= nil then return PLACE[i][2] end end
    return nil
end
function W.slot(t) local s = Dress.spot(t) return s and W.slotOf(s.loc) or nil end

local byslot = nil
function W.all()
    if byslot ~= nil then return byslot end
    byslot = {}
    for i = 1, #W.SLOTS do byslot[W.SLOTS[i]] = {} end
    local n = 0
    ask("the list of clothes", function()
        local all = getScriptManager():getAllItems()
        for i = 0, all:size() - 1 do
            local s = all:get(i)
            local place = s:getBodyLocation()
            local k = place ~= nil and W.slotOf(place) or nil
            if k ~= nil and not s:getObsolete() and not s:isHidden() then
                byslot[k][#byslot[k] + 1] = { t = s:getFullName(), name = tostring(s:getDisplayName()) }
                n = n + 1
            end
        end
    end)
    if n == 0 then
        for k, l in pairs(W.PLAIN) do
            byslot[k] = {}
            for i = 1, #l do
                local item = instanceItem(l[i])
                if item ~= nil then byslot[k][#byslot[k] + 1] = { t = l[i], name = item:getDisplayName() } end
            end
        end
    end
    for _, l in pairs(byslot) do table.sort(l, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.t < b.t end) end
    return byslot
end
local kinds = {}
function W.kind(t)
    if kinds[t] ~= nil then return kinds[t] end
    local item = instanceItem(t)
    if item == nil then kinds[t] = false return false end
    local k = { name = item:getDisplayName(), n = 0, tint = false }
    ask("what a garment can look like", function()
        local c = item:getClothingItem()
        if c == nil then return end
        k.tint = c:getAllowRandomTint() == true
        k.k = c:hasModel() and "x" or "b"
        local l = k.k == "x" and c:getTextureChoices() or c:getBaseTextures()
        k.n = l ~= nil and l:size() or 0
    end)
    kinds[t] = k
    return k
end
function W.take(t)
    local item = instanceItem(t)
    if item == nil or not Weather.garment(t) then return nil end
    return { t = t, vi = try(Bag.look, item:getVisual()) or {} }
end

local styles = {}
function W.styles(what, female)
    local key = what .. (female and "f" or "m")
    if styles[key] ~= nil then return styles[key] end
    local out = {}
    ask("the " .. what .. " styles", function()
        local l
        if what == "beard" then l = getAllBeardStyles() else l = getAllHairStyles(female == true) end
        for i = 0, l:size() - 1 do
            local id = tostring(l:get(i))
            local no = false
            if what == "hair" and id ~= "" then
                no = ask("which hair can be picked", function()
                    local all = getHairStylesInstance()
                    local s
                    if female then s = all:FindFemaleStyle(id) else s = all:FindMaleStyle(id) end
                    return s ~= nil and s:isNoChoose()
                end) == true
            end
            if not no then
                local k = (what == "beard" and "IGUI_Beard_" or "IGUI_Hair_") .. (id ~= "" and id or what == "beard" and "None" or "Bald")
                local name = getText(k)
                if name == k then name = id end
                out[#out + 1] = { id = id, name = name }
            end
        end
    end)
    if #out > 0 then styles[key] = out end
    return out
end
function W.styleName(what, female, id)
    for _, s in ipairs(W.styles(what, female)) do if s.id == id then return s.name end end
    return id ~= nil and id ~= "" and id or nil
end

function W.at(p, slot)
    for i = 1, p.wear ~= nil and #p.wear or 0 do if W.slot(p.wear[i].t) == slot then return p.wear[i], i end end
    return nil
end
function W.put(p, slot, e)
    local keep, s = {}, e ~= nil and Dress.spot(e.t) or nil
    for i = 1, #p.wear do
        local o = p.wear[i]
        if W.slot(o.t) ~= slot and not (s and Dress.clash(s, Dress.spot(o.t))) then keep[#keep + 1] = o end
    end
    if e ~= nil then keep[#keep + 1] = e end
    p.wear = keep
end
function W.missing(list)
    local legs, top, feet = false, false, false
    for i = 1, #list do
        local g = Weather.garment(list[i].t)
        local k = W.slot(list[i].t)
        if k == "feet" then feet = true end
        if k ~= nil and k ~= "vest" then
            for _, q in ipairs(g and g.on or {}) do if q == "UpperLeg_L" and k ~= "jacket" then legs = true elseif q == "Torso_Upper" then top = true end end
        end
    end
    return not legs and "legs" or not top and "top" or not feet and "feet" or nil
end

local descs = {}
function W.desc(p)
    local f = p.sex == "f"
    return ask("a figure", function()
        local d = descs[f]
        if d == nil then d = SurvivorFactory.CreateSurvivor(SurvivorType.Neutral, f) descs[f] = d end
        local hv = d:getHumanVisual()
        hv:setSkinTextureName(p.skin)
        hv:setHairModel(p.hair or "")
        hv:setBeardModel(p.beard or "")
        local r, g, b = W.rgb(p.haircolor)
        if r ~= nil then
            local c = ImmutableColor.new(max(0.004, min(0.996, r / 255)), max(0.004, min(0.996, g / 255)), max(0.004, min(0.996, b / 255)), 1)
            hv:setHairColor(c)
            hv:setBeardColor(c)
        end
        d:getWornItems():clear()
        for i = 1, #p.wear do
            local item = instanceItem(p.wear[i].t)
            if item ~= nil and Weather.garment(p.wear[i].t) then
                Bag.paint(item:getVisual(), p.wear[i].vi)
                local loc = item:getBodyLocation()
                if loc ~= nil then try(function() d:setWornItem(loc, item) end) end
            end
        end
        return d
    end)
end
local fits = {}
function W.outfit(name, female)
    local out = {}
    ask("the game's outfits", function()
        local f = female == true
        local d = fits[f]
        if d == nil then d = SurvivorFactory.CreateSurvivor(SurvivorType.Neutral, f) fits[f] = d end
        d:getWornItems():clear()
        d:dressInNamedOutfit(name)
        local l = d:getWornItems()
        for i = 0, l:size() - 1 do
            local item = l:get(i):getItem()
            local t = item ~= nil and item:getFullType() or nil
            if t ~= nil and #out < W.MOST and Weather.garment(t) then out[#out + 1] = { t = t, vi = try(Bag.look, item:getVisual()) or {} } end
        end
    end)
    return out
end
local function oneOf(l) return l[ZombRand(#l) + 1] end
function W.clothe(p, what)
    local f = p.sex == "f"
    local list = what == "job" and p.job ~= nil and Outfit.JOBS[Traits.short(p.job)] or what == "road" and Outfit.ROADS or Outfit.EVERYDAY
    local fit = {}
    for i = 1, #list do if list[i][2] == nil or list[i][2] == (f and "f" or "m") then fit[#fit + 1] = list[i] end end
    if #fit == 0 then fit = Outfit.EVERYDAY end
    local o = oneOf(fit)
    p.wear = W.outfit(o[1], f)
    for _, t in ipairs(o[3] or {}) do local e = W.take(t) if e ~= nil then W.put(p, W.slot(t), e) end end
    W.decent(p)
end
function W.decent(p)
    for _ = 1, 3 do
        local m = W.missing(p.wear)
        if m == nil then return end
        local e = W.take(W.BASICS[m == "top" and 1 or m == "legs" and 2 or 3])
        if e == nil then return end
        p.wear[#p.wear + 1] = e
    end
end
function W.roll(p, keep)
    if p.sex == nil then p.sex = ZombRand(2) == 0 and "f" or "m" end
    local f = p.sex == "f"
    if not (keep and p.skin ~= nil) then p.skin = "MaleBody01" end
    local tone = string.match(p.skin, "Body0(%d)")
    if not keep then tone = tostring(ZombRand(5) + 1) end
    p.skin = f and "FemaleBody0" .. tone or "MaleBody0" .. tone .. (ZombRand(2) == 0 and "a" or "")
    local l = W.styles("hair", f)
    p.hair = #l > 0 and oneOf(l).id or nil
    p.beard = ""
    local b = W.styles("beard", f)
    if not f and #b > 0 and ZombRand(100) < 45 then p.beard = oneOf(b).id end
    if not keep or p.haircolor == nil then local c = oneOf(W.HAIR) p.haircolor = c[1] .. " " .. c[2] .. " " .. c[3] end
    W.clothe(p, ZombRand(2) == 0 and "job" or "day")
end

local function styled(what, female, id)
    if id == nil then return false end
    local l = W.styles(what, female)
    if #l == 0 or id == "" then return true end
    for i = 1, #l do if l[i].id == id then return true end end
    return false
end
function W.apply(rec, p)
    if not W.known(p) then return end
    local f = rec.female == true
    if f ~= (string.sub(p.skin, 1, 6) == "Female") then return end
    rec.skin = p.skin
    if styled("hair", f, p.hair) then
        rec.mk.hair = true
        rec.hair, rec.beard = p.hair, styled("beard", f, p.beard) and p.beard or ""
        rec.hairR, rec.hairG, rec.hairB = W.rgb(p.haircolor)
    end
    if p.wear == nil or #p.wear == 0 then return end
    local on, lost = {}, {}
    for i = 1, #p.wear do
        if W.kind(p.wear[i].t) and Weather.garment(p.wear[i].t) then on[#on + 1] = p.wear[i] else lost[#lost + 1] = p.wear[i].t end
    end
    if #lost > 0 then
        HN.log("your people: " .. Store.fullName(rec) .. ": clothes that are not in this game, left out: " .. table.concat(lost, ", "))
        local q = { wear = on }
        W.decent(q)
        on = q.wear
    end
    rec.mk.own = true
    rec.bg = 1
    rec.wear = {}
    for i = 1, #on do
        local item = instanceItem(on[i].t)
        if item ~= nil then
            Bag.paint(item:getVisual(), on[i].vi)
            local e = Carry.read(item)
            e.old, e.mine = true, true
            rec.wear[#rec.wear + 1] = e
        end
    end
end
function W.begin(rec)
    if rec.mk == nil or not rec.mk.own then return nil end
    return "Generic0" .. string.format("%d", ZombRand(5) + 1)
end
local first = Dress.firstHook
Dress.firstHook = function(body, rec)
    if rec.mk == nil or not rec.mk.own then return first ~= nil and first(body, rec) or nil end
    local iv = body:getItemVisuals()
    rec.bare = rec.bare or {}
    for i = 0, iv:size() - 1 do
        local t = iv:get(i):getItemType()
        if t ~= nil and Weather.garment(t) then rec.bare[t] = true end
    end
    if rec.lk == 1 then rec.lk, rec.over = 2, nil end
end
local keep = Dress.keepHook
Dress.keepHook = function(rec, e)
    if e.mine then return true end
    return keep ~= nil and keep(rec, e) or false
end
function W.forget() byslot, kinds, styles, descs = nil, {}, {}, {} for k in pairs(gone) do gone[k] = nil end end

return W
