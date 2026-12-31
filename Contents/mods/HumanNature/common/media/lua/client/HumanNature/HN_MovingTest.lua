require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Moving"

local HN = HumanNature
local RT, Store = HN.RT, HN.Store

local MT = {}
HN.MovingTest = MT
MT.MOST = 900

function MT.run(player)
    player = player or getSpecificPlayer(0)
    local M, now = HN.Moving, HN.Places.now()
    if MT.on then return RT.say(player, "MOVING TEST NOT RUN: one is still going") end
    local hour = HN.hourOfDay()
    if hour < M.LEAVE[1] or hour > M.LEAVE[2] then return RT.say(player, "MOVING TEST NOT RUN: they set out by day, between " .. M.LEAVE[1] .. " and " .. M.LEAVE[2]) end
    local rec, all, best = nil, nil, nil
    for _, r in pairs(Store.records()) do
        local l = r.mv == nil and r.mvGo == nil and r.tv == nil and r.pp == nil and not HN.Needs.asleep(r) and M.people(r) or nil
        if l ~= nil and #l > 0 then
            local d = HN.dist2(r.home.x, r.home.y, player:getX(), player:getY())
            if best == nil or d < best then rec, all, best = r, l, d end
        end
    end
    if rec == nil then return RT.say(player, "MOVING TEST NOT RUN: nobody about who could") end
    local f = M.pick(rec, all, "any")
    if f == nil then return RT.say(player, "MOVING TEST NOT RUN: no other house for " .. Store.fullName(rec)) end
    local def = HN.Spawn.grid():getBuildingAt(f.x, f.y)
    if def == nil then return RT.say(player, "MOVING TEST NOT RUN: the house is not on the map any more") end
    f = M.facts(def, true)
    MT.on = true
    local old, hh, notes = rec.home, rec.hh, #HN.Trace.list()
    rec.mv = { at = now, why = "crowd", to = { b = f.b, x = f.x, y = f.y, z = f.z, wet = f.wet } }
    M.go(rec, now)
    local note = #HN.Trace.list() > notes
    RT.say(player, Store.fullName(rec) .. (#all > 1 and " and " .. (#all - 1) .. " more leave " or " leaves ") .. old.x .. "," .. old.y .. " for " .. f.x .. "," .. f.y)
    local t0 = HN.now()
    local function finish(ok, text) MT.on = nil RT.say(player, "MOVING TEST " .. (ok and "PASS: " or "FAIL: ") .. text) end
    local function look()
        local there, alive, wrong = 0, 0, nil
        for i = 1, #all do
            local r = Store.get(all[i].id)
            if r ~= nil then
                alive = alive + 1
                if r.home == nil or r.home.b ~= f.b then wrong = Store.fullName(r) .. " does not live there"
                elseif r.hh ~= hh then wrong = Store.fullName(r) .. " is not of the household any more" end
                if HN.dist2(r.x, r.y, f.x, f.y) <= 40 * 40 then there = there + 1 end
                if RT.bodies[r.id] ~= nil and r.tv == nil and r.mvGo then HN.tryOnce("movingtest.walk", M.walk, r, HN.Places.now()) end
            end
        end
        local secs = HN.round((HN.now() - t0) / 1000)
        if alive == 0 then MT.on = nil return RT.say(player, "MOVING TEST NOT PROVEN: they died on the way") end
        if wrong ~= nil then return finish(false, wrong) end
        if there == alive then return finish(note, there .. " of " .. #all .. " at the new house after " .. secs .. " s" .. (note and ", a note lies in the old one" or ", but no note in the old one")) end
        if secs >= MT.MOST then return finish(false, "only " .. there .. " of " .. alive .. " there after " .. secs .. " s") end
        RT.after(3, look)
    end
    RT.after(3, look)
end

return MT
