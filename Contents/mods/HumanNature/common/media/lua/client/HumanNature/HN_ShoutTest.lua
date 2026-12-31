require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Signs = HN.RT, HN.Store, HN.Signs

local ST = {}
HN.ShoutTest = ST
ST.SPOTS = { { 7 }, { 14 }, { 12, true } }

function ST.run(player)
    player = player or getSpecificPlayer(0)
    if ST.on then return RT.say(player, "SHOUT TEST NOT RUN: one is still going") end
    local made, rags, blood = {}, 0, 0
    for i = 1, #ST.SPOTS do
        local r = ST.SPOTS[i][1]
        local sq = HN.Body.findFreeSquare(math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()), r - 2, r + 2)
        local rec = sq ~= nil and RT.newPerson(sq) or nil
        if rec ~= nil and RT.bodies[rec.id] ~= nil then
            HN.tryOnce("stance.standBy", HN.Stance.standBy, RT.bodies[rec.id], rec, RT.walkState(rec.id))
            made[#made + 1] = rec.id
            local body = RT.bodies[rec.id]
            if ST.SPOTS[i][2] then
                for _ = 1, 3 do HN.Bond.deed(rec, HN.Grudge.key(player), "saved", "you", body, RT.walkState(rec.id)) end
                ST.friend = rec.id
            end
            local iv, n = body:getItemVisuals(), 0
            for k = 0, iv:size() - 1 do
                n = n + iv:get(k):getHolesNumber()
                blood = blood + iv:get(k):getTotalBlood()
            end
            local _, own = HN.Outfit.grime(rec)
            rags = rags + math.max(0, n - own)
        end
    end
    local function clear() RT.dropPeople(made) ST.on = nil end
    if #made < 3 then clear() return RT.say(player, "SHOUT TEST NOT RUN: no room for three people") end
    ST.on = true
    local how, words, bad, came = {}, {}, nil, false
    local call, say = HN.Sound.callHook, HN.Talk.say
    HN.Sound.callHook = function(body, rec, ...)
        local r = call(body, rec, ...)
        how[rec.id] = r or how[rec.id]
        return r
    end
    HN.Talk.say = function(id, body, key, args)
        if string.find(key, "_call", 1, true) ~= nil then
            words[#words + 1] = HN.Talk.text(key)
            if words[#words] == key then bad = key end
        end
        return say(id, body, key, args)
    end
    local function finish()
        HN.Sound.callHook, HN.Talk.say = call, say
        local n, list = 0, {}
        for _, id in ipairs(made) do
            local deaf = HN.Traits.has(Store.get(id), "base:deaf")
            if deaf then how[id] = " is deaf" end
            if how[id] ~= nil and how[id] ~= "" then n = n + 1 end
            list[#list + 1] = Store.fullName(Store.get(id)) .. (how[id] or " does nothing")
        end
        for _, l in ipairs(list) do HN.log("shout test: " .. l) end
        for _, w in ipairs(words) do HN.log("shout test: said: " .. w) end
        local text = n .. " of 3 react, " .. #words .. " answer, the friend " .. (came and "comes" or "does not come") .. ", " .. rags .. " holes too many, blood " .. HN.round(blood * 100)
        clear()
        local ok = n == 3 and #words > 0 and bad == nil and came and rags == 0 and blood == 0
        RT.say(player, "SHOUT TEST " .. (ok and "PASS: " or "FAIL: ") .. text)
    end
    local function look(k)
        local f = Store.get(ST.friend)
        if f ~= nil and f.goalX ~= nil then came = true end
        if k >= 32 then return finish() end
        if k == 14 and HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_shout.png") end
        RT.after(0.25, function() look(k + 1) end)
    end
    RT.after(4, function() player:Callout(false) look(1) end)
end

return ST
