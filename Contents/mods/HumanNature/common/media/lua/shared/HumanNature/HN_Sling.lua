local HN = require "HumanNature/HN_Core"
local Carry = require "HumanNature/HN_Carry"
local Fight = require "HumanNature/HN_Fight"
local Bag = require "HumanNature/HN_Bag"

local Sling = {}
HN.Sling = Sling

Sling.ON = true
Sling.SPOTS = { Rifle = { "Rifle On Back", "Rifle On Back with Bag" }, BigWeapon = { "Big Weapon On Back", "Big Weapon On Back with Bag" }, BigBlade = { "Blade On Back", "Big Blade On Back with Bag" },
    Sword = { "Blade On Back", "Big Blade On Back with Bag" }, Shovel = { "Shovel Back", "Shovel Back with Bag" }, Racket = { "Racket On Back", "Racket Back with Bag" } }

local kinds = {}
local function spots(t)
    local k = kinds[t]
    if k == nil then
        local item = instanceItem(t)
        k = item ~= nil and Sling.SPOTS[tostring(item:getAttachmentType())] or false
        kinds[t] = k
    end
    return k
end

function Sling.pick(rec, inHand)
    return Carry.best(rec, function(x)
        if x == inHand or not (x.g or x.wd) or not spots(x.t) then return nil end
        return (x.g and 1000 or 0) + (x.wd or 0)
    end)
end

local function off(body, st)
    if st.slingAt ~= nil and st.slingBody == body and body:getCurrentSquare() ~= nil then body:setAttachedItem(st.slingAt, nil) end
    st.slingAt, st.slingE = nil, nil
end

function Sling.sync(body, rec, st)
    if not Sling.ON then return end
    local h, ver = Fight.held[rec.id], Carry.version(rec)
    local inHand = h ~= nil and h.e or nil
    if st.slingBody == body and st.slingVer == ver and st.slingHand == inHand then return end
    if st.slingBody ~= body then st.slingAt, st.slingE = nil, nil end
    local e = Sling.pick(rec, inHand)
    local at = e ~= nil and spots(e.t)[Carry.bag(rec) ~= nil and 2 or 1] or nil
    if e ~= st.slingE or at ~= st.slingAt then
        off(body, st)
        local item = e ~= nil and Carry.make(e) or nil
        if item ~= nil then
            body:setAttachedItem(at, item)
            st.slingAt, st.slingE = at, e
        end
        body:resetModelNextFrame()
    end
    st.slingBody, st.slingVer, st.slingHand = body, ver, inHand
end

local hide = Bag.hide
Bag.hide = function(body)
    hide(body)
    HN.tryOnce("sling.hide", function() body:clearAttachedItems() end)
end

return Sling
