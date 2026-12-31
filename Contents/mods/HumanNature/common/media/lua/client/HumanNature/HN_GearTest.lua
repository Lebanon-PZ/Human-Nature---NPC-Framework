require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Carry, Gun = HN.RT, HN.Store, HN.Carry, HN.Gun

local GT = {}
HN.GearTest = GT
GT.MOST_S = 170
local busy = RT.testBusy
RT.testBusy = function() return GT.on or busy() end
GT.LAY = { { "Base.AssaultRifle", 5 }, { "Base.Bag_ALICEpack", 5 }, { "Base.556Clip", 9 }, { "Base.556Box", 9 }, { "Base.556Bullets", 20 } }

function GT.run(player)
    player = player or getSpecificPlayer(0)
    if GT.on then return RT.say(player, "GEAR TEST NOT RUN: one is still going") end
    for _, l in ipairs(GT.LAY) do if instanceItem(l[1]) == nil then return RT.say(player, "GEAR TEST NOT RUN: the game has no " .. l[1]) end end
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local ids, laid = {}, {}
    for _ = 1, 3 do
        local sq = nil
        for _ = 1, 40 do
            local s = HN.Body.findFreeSquare(px, py, pz, 2, 3)
            if s ~= nil and tostring(LosUtil.lineClear(getCell(), px, py, pz, s:getX(), s:getY(), pz, false)) == "Clear" then sq = s break end
        end
        local rec = sq ~= nil and RT.newPerson(sq) or nil
        if rec ~= nil then ids[#ids + 1] = rec.id end
    end
    if #ids < 3 then RT.dropPeople(ids) return RT.say(player, "GEAR TEST NOT RUN: no room") end
    for _, l in ipairs(GT.LAY) do
        local sq = nil
        for _ = 1, 40 do
            local s = HN.Body.findFreeSquare(px, py, pz, 1, 2)
            if s ~= nil and tostring(LosUtil.lineClear(getCell(), px, py, pz, s:getX(), s:getY(), pz, false)) == "Clear" then sq = s break end
        end
        for i = 1, l[2] do if sq ~= nil then laid[#laid + 1] = sq:AddWorldInventoryItem(instanceItem(l[1]), 0.2 + 0.1 * HN.mod(i, 6), 0.2 + 0.1 * HN.mod(i, 5), 0) end end
    end
    GT.on = true
    local began, first = HN.now(), {}
    local slung = {}
    local function state(id)
        local rec, body, st = Store.get(id), RT.bodies[id], RT.walk[id]
        if rec == nil or body == nil then return { "gone" } end
        if Carry.limit(rec) < 8 then slung[id] = "too weak to carry a rifle" return {} end
        local miss = {}
        local e = Gun.carried(rec)
        if e == nil then miss[#miss + 1] = "a rifle" end
        if Carry.bag(rec) == nil then miss[#miss + 1] = "a pack" end
        if Carry.count(rec, "Base.556Bullets") == 0 then miss[#miss + 1] = "rounds" end
        if e ~= nil and (e.am or 0) == 0 and not e.ch then miss[#miss + 1] = "a loaded gun" end
        if Carry.best(rec, function(x) if x.t == "Base.556Clip" and (x.am or 0) > 0 then return 1 end return nil end) == nil and not (e ~= nil and (e.am or 0) > 20) then miss[#miss + 1] = "a filled magazine" end
        if st ~= nil and st.slingAt ~= nil and body:getAttachedItem(st.slingAt) ~= nil then slung[id] = st.slingAt end
        if slung[id] == nil then miss[#miss + 1] = "a rifle seen on their back" end
        return miss
    end
    local function look()
        local bad = {}
        for _, id in ipairs(ids) do
            local m = first[id] == nil and state(id) or {}
            if #m > 0 then bad[#bad + 1] = Store.fullName(Store.get(id) or {}) .. ": " .. table.concat(m, ", ") elseif first[id] == nil then
                first[id] = HN.round((HN.now() - began) / 1000)
                HN.log("gear test: " .. Store.fullName(Store.get(id)) .. " has it all after " .. first[id] .. " s, " .. slung[id])
            end
        end
        if #bad > 0 and HN.now() - began < GT.MOST_S * 1000 then return RT.after(1, look) end
        for _, id in ipairs(ids) do local r = Store.get(id) if r ~= nil then for _, l in ipairs(Carry.list(r)) do if string.find(l, "5.56", 1, true) == nil then HN.dlog("gear test: " .. l) end end end end
        if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_gear.png") end
        RT.after(2, function()
            RT.dropPeople(ids)
            for i = 1, #laid do
                local w = laid[i] ~= nil and laid[i]:getWorldItem() or nil
                local sq = w ~= nil and w:getSquare() or nil
                if sq ~= nil then sq:transmitRemoveItemFromSquare(w) w:removeFromWorld() w:removeFromSquare() end
            end
            GT.on = nil
            RT.say(player, "GEAR TEST " .. (#bad == 0 and "PASS: all three, after " .. HN.round((HN.now() - began) / 1000) .. " s" or "FAIL: " .. table.concat(bad, "; ")))
        end)
    end
    RT.after(1, look)
end

return GT
