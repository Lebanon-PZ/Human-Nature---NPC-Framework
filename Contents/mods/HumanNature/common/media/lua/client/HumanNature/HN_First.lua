-- HN_First.lua (v0.3.42): first steps. The first time something matters, one short line over your head.
--
-- (Joe, 2026-12-25, "All eight" to the list of what to bring over; and of the base screen: "nothing seems
-- explanatory".) Never a box, never the game stopped, never twice, and off with one switch in the options. A small
-- first version: the screens still change. The base key has its line already (HN_BaseMode: BM.hint).
--
--   talk    somebody stands near you, and you see each other     the key to talk
--   wheel   somebody goes with you                               the key for the wheel
--   radio   you carry a walkie-talkie                            the key for the radio
--
-- One line at a time, and a quiet minute between two. An add-on adds its own: First.add(key, when, words).
-- Kept for you, not for the world: a file (what was said is not said again in the next game).
--
-- Call rate: once in ten seconds, a compare or two; nothing any more once all is said, or switched off.
-- Game calls: those in use elsewhere (setHaloNote, getFileReader, getFileWriter).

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

First.add("talk", function(p)
    for id, b in pairs(RT.bodies) do
        local st = RT.walkState(id)
        if st.seesPlayer and math.floor(b:getZ()) == math.floor(p:getZ()) and HN.dist2(p:getX(), p:getY(), b:getX(), b:getY()) <= First.R * First.R and not HN.Goals.urgent(st) then return true end
    end
end, function() return getText("IGUI_HN_first_talk", Options.keyName(Options.talkKey())) end)
First.add("wheel", function(p)
    local key = HN.Grudge.key(p)
    for id in pairs(RT.bodies) do local r = Store.get(id) if r ~= nil and r.party ~= nil and r.party.w == key then return true end end
end, function() return getText("IGUI_HN_first_wheel", Options.keyName(Options.wheelKey())) end)
First.add("radio", function(p) return HN.RadioUI ~= nil and HN.RadioUI.carried(p) ~= nil end, function() return getText("IGUI_HN_first_radio", Options.keyName(HN.RadioUI.key())) end)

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
    if n < 4 then return end -- (a game minute is two and a half seconds: about every ten)
    n = 0
    HN.tryOnce("first.look", First.look, HN.now())
end)
Events.OnGameStart.Add(function() First.said, First.at, First.done = nil, nil, nil end)

return First
