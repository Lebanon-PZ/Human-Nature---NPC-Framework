require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Options"

local HN = HumanNature
local RT, Options, Store = HN.RT, HN.Options, HN.Store

local First = { list = {}, said = nil }
HN.First = First
First.FILE = "HumanNature_first.txt"
First.GAP_MS = 60000
First.R = 6

function First.add(key, when, words) First.list[#First.list + 1] = { k = key, when = when, words = words } end
local tick = nil
HN.tryOnce("first.option", function()
    local page = PZAPI.ModOptions:getOptions("HumanNature")
    if page ~= nil then tick = page:addTickBox("first", "IGUI_HN_opt_first", true, "IGUI_HN_opt_first_tip") end
end)
function First.on() if tick == nil then return true end local v = tick:getValue() return v == nil or v == true end

local function read()
    First.said = {}
    HN.tryOnce("first.read", function()
        local f = getFileReader(First.FILE, true)
        local l = f ~= nil and f:readLine() or nil
        while l ~= nil do First.said[l] = true l = f:readLine() end
        if f ~= nil then f:close() end
    end)
end
local function write()
    HN.tryOnce("first.write", function()
        local f = getFileWriter(First.FILE, true, false)
        for k in pairs(First.said) do f:write(k .. "\r\n") end
        f:close()
    end)
end

function First.knows(k) if First.said == nil then read() end return First.said[k] == true end
function First.learn(k) if First.said == nil then read() end First.said[k] = true write() end

First.add("talk", function(p)
    for id, b in pairs(RT.bodies) do
        local st = RT.walkState(id)
        if st.seesPlayer and math.floor(b:getZ()) == math.floor(p:getZ()) and HN.dist2(p:getX(), p:getY(), b:getX(), b:getY()) <= First.R * First.R and not HN.Goals.urgent(st)
            and HN.Talk.can(b, Store.get(id), st, p, HN.now()) == nil then return true end
    end
end, function() return getText("IGUI_HN_first_talk", Options.keyName(Options.talkKey())) end)
First.QUIET_H = 6
First.add("shout", function(p)
    if First.said.talk or p:getHoursSurvived() < First.QUIET_H then return false end
    for _ in pairs(RT.bodies) do return false end
    return true
end, function() return getText("IGUI_HN_first_shout", HN.tryOnce("first.shoutKey", function() return getKeyName(getCore():getKey(KeybindId.SHOUT)) end) or "Q") end)
First.add("wheel", function(p)
    local key = HN.Grudge.key(p)
    for id in pairs(RT.bodies) do local r = Store.get(id) if r ~= nil and r.party ~= nil and r.party.w == key then return true end end
end, function() return getText("IGUI_HN_first_wheel", Options.keyName(Options.wheelKey())) end)
First.add("driver", function(p) local v = p:getVehicle() return v ~= nil and v:getSeat(p) ~= 0 and HN.Chauffeur ~= nil and HN.Chauffeur.ON and #HN.Chauffeur.riders(p, v) > 0 end,
    function() return getText("IGUI_HN_first_driver", Options.keyName(Options.talkKey()), Options.keyName(Options.wheelKey())) end)
First.add("shapes", function(p)
    local l, n = HN.Party.of(HN.Grudge.key(p)) or {}, 0
    for i = 1, #l do local r = Store.get(l[i]) if r ~= nil and r.party ~= nil and r.party.lost == nil and r.ride == nil and RT.bodies[l[i]] ~= nil then n = n + 1 end end
    return n >= 2 and p:getVehicle() == nil
end, function() return getText("IGUI_HN_first_shapes", Options.keyName(Options.wheelKey())) end)
First.add("missions", function(p) return HN.Send ~= nil and HN.MissionUI ~= nil and (HN.Send.people(p, "scavenge")[1] or { no = "none" }).no == nil end,
    function() return getText("IGUI_HN_first_missions", Options.keyName(HN.MissionUI.key())) end)
First.add("radio", function(p) return HN.RadioUI ~= nil and HN.RadioUI.carried(p) ~= nil end, function() return getText("IGUI_HN_first_radio", Options.keyName(HN.RadioUI.key())) end)
First.add("others", function(p)
    for _ in pairs(Store.houses("grpMet")[HN.Grudge.key(p)] or {}) do return HN.Others ~= nil and #HN.Others.list(p, HN.Places.now()) > 0 end
end, function() return getText("IGUI_HN_first_others", Options.keyName(HN.Others.key())) end)

function First.look(now)
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() or p:isAsleep() or not RT.active or RT.testBusy() or not First.on() then return end
    if First.said == nil then read() end
    if First.at ~= nil and now - First.at < First.GAP_MS or HN.TalkUI ~= nil and HN.TalkUI.open ~= nil or HN.BaseMode ~= nil and HN.BaseMode.on then return end
    for i = 1, #First.list do
        local e = First.list[i]
        if not First.said[e.k] and HN.tryOnce("first.when." .. e.k, e.when, p) == true then
            First.said[e.k], First.at = true, now
            p:setHaloNote(HN.tryOnce("first.words." .. e.k, e.words) or "", 235, 229, 210, 500)
            write()
            return
        end
    end
    local left = false
    for i = 1, #First.list do if not First.said[First.list[i].k] then left = true end end
    First.done = not left
end
local n = 0
Events.EveryOneMinute.Add(function()
    if First.done then return end
    n = n + 1
    if n < 4 then return end
    n = 0
    HN.tryOnce("first.look", First.look, HN.now())
end)
Events.OnGameStart.Add(function() First.said, First.at, First.done = nil, nil, nil end)

return First
