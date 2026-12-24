-- HN_FarFolkTest.lua (v0.2.122): the one-press test of life far away with others (test window,
-- Company page). Debug tool: a player never runs this.
--
-- Neighbors test. Eight people are put on a street far off, half of them with a home, and live a
-- game month there in one go, by dice, as people far away do (HN_FarFolk; their food and water are
-- another test's: the Far test).
--  * PASS: they have met, and hold something for or against each other; some of it good and some
--    bad. What became of them is said. FAIL: nobody met, or nobody thinks anything of anybody.
-- They are taken away again at the end.
--
-- Call rate: on command only; a second or so.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"

local HN = HumanNature
local RT, Store, Far, Grudge, Meet, Places = HN.RT, HN.Store, HN.FarFolk, HN.Grudge, HN.Meet, HN.Places

local FT = {}
HN.FarFolkTest = FT
FT.PEOPLE, FT.DAYS = 8, 30

function FT.run(x, y)
    local made, c = {}, Far.count
    for k in pairs(c) do c[k] = 0 end
    for i = 1, FT.PEOPLE do
        local rec = { id = Store.newId() }
        HN.Look.newLook(rec)
        HN.Look.newName(rec)
        rec.x, rec.y, rec.z, rec.born = x + (i - 1) * 9, y + (i % 2) * 12, 0, Places.now()
        Store.add(rec)
        HN.Traits.makePerson(rec)
        if i % 2 == 0 then rec.home = { b = "far" .. i, x = rec.x, y = rec.y, z = 0, q = 30, at = Places.now() } end
        made[i] = rec
    end
    local shift = HN.shift
    HN.tryOnce("farfolktest.live", function()
        for _ = 1, FT.DAYS * 24 do
            HN.shift = HN.shift + 60
            for i = 1, #made do
                local r = made[i]
                if Store.get(r.id) ~= nil then
                    r.hp = nil -- (wounds are seen to by the hour far away, HN_Paper, which is another test's)
                    Far.hour(r)
                    HN.Chat.paper(r)
                    HN.Mood.paper(r)
                end
            end
        end
    end)
    local r = { met = 0, good = 0, bad = 0, tales = 0 }
    for i = 1, #made do
        for k = 1, #made do
            if i ~= k then
                local a, b = made[i], made[k].id
                if Meet.met(a, b) ~= nil then r.met = r.met + 1 end
                if Grudge.goodLevel(a, b) >= 2 then r.good = r.good + 1 end
                if Grudge.level(a, b) >= 2 then r.bad = r.bad + 1 end
            end
        end
        for _ in pairs(made[i].tales or {}) do r.tales = r.tales + 1 end
    end
    for k, v in pairs(c) do r[k .. "N"] = v end
    HN.shift = shift
    for i = 1, #made do if Store.get(made[i].id) ~= nil then Store.remove(made[i].id) end end
    HN.House.touch()
    HN.Party.touch()
    for id in pairs(Store.houses("hh")) do if #HN.House.members(id) == 0 and Store.houses("hh")[id].you == nil then Store.houses("hh")[id] = nil break end end
    return r
end

function FT.far(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Neighbors test: a test is already running") end
    local r = FT.run(math.floor(player:getX()) + 900, math.floor(player:getY()))
    local text = r.metN .. " meetings in " .. FT.DAYS .. " days: " .. r.wellN .. " good, " .. r.badlyN .. " bad; " .. r.movedN .. " moved in with somebody, " .. r.joinedN .. " went along with somebody, " .. r.leftN .. " moved out again; "
        .. r.good .. " think well of somebody, " .. r.bad .. " hold something against somebody; " .. r.tales .. " tales told"
    if HN.disabled["farfolktest.live"] then return RT.say(player, "NEIGHBORS TEST FAIL: an error, see console.txt") end
    if r.metN == 0 or r.good + r.bad == 0 then return RT.say(player, "NEIGHBORS TEST FAIL: " .. text) end
    RT.say(player, "NEIGHBORS TEST PASS: " .. text)
end

return FT
