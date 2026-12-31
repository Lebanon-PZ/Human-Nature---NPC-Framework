require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store = HN.RT, HN.Store

local WT = {}
HN.WipeTest = WT
WT.PEOPLE, WT.MOST_S = 10, 60
local busy = RT.testBusy
RT.testBusy = function() return WT.on or busy() end

function WT.run(player)
    player = player or getSpecificPlayer(0)
    if WT.on then return RT.say(player, "WIPE TEST NOT RUN: one is still going") end
    if DebugContextMenu == nil or DebugContextMenu.OnRemoveAllZombies == nil then return RT.say(player, "WIPE TEST NOT RUN: only in debug mode") end
    local ids = {}
    for _ = 1, WT.PEOPLE do
        local sq = HN.Body.findFreeSquare(math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()), 2, 9)
        local rec = sq ~= nil and RT.newPerson(sq) or nil
        if rec ~= nil then ids[#ids + 1] = rec.id end
    end
    if #ids < 5 then RT.dropPeople(ids) return RT.say(player, "WIPE TEST NOT RUN: no room") end
    WT.on = true
    local round, times = 1, {}
    local function there(id)
        local b = RT.bodies[id]
        if b == nil or not HN.Body.isAlive(b) then return false end
        return getCell():getZombieList():contains(b)
    end
    local function finish(text) WT.on = nil RT.dropPeople(ids) RT.say(player, "WIPE TEST " .. text) end
    local wipe
    local function look(at)
        local n, gone = 0, 0
        for _, id in ipairs(ids) do
            if Store.get(id) == nil then gone = gone + 1 elseif there(id) then n = n + 1 end
        end
        if n == #ids then
            times[round] = HN.round((HN.now() - at) / 1000)
            HN.log("wipe test: all back after " .. times[round] .. " s")
            if round == 2 then return finish("PASS: " .. #ids .. " people back, after " .. times[1] .. " and " .. times[2] .. " s") end
            round = 2
            return RT.after(3, wipe)
        end
        if HN.now() - at > WT.MOST_S * 1000 then
            for _, id in ipairs(ids) do
                local r, b = Store.get(id), RT.bodies[id]
                if not there(id) then
                    HN.log("wipe test: missing: " .. (r ~= nil and Store.fullName(r) .. " at " .. r.x .. "," .. r.y .. "," .. r.z or id .. " (no longer written down)") .. ", body " .. tostring(b ~= nil)
                        .. ", waits " .. tostring(RT.backoff[id]) .. ", room there " .. tostring(r ~= nil and getCell():getGridSquare(r.x, r.y, r.z) ~= nil))
                end
            end
            return finish("FAIL: round " .. round .. ": " .. n .. " of " .. #ids .. " are back after " .. WT.MOST_S .. " s, " .. gone .. " are no longer written down")
        end
        RT.after(1, function() look(at) end)
    end
    wipe = function()
        DebugContextMenu.OnRemoveAllZombies(nil)
        HN.log("wipe test: all zombies removed, round " .. round)
        local at = HN.now()
        RT.after(2, function() look(at) end)
    end
    RT.after(5, wipe)
end

return WT
