-- Saved in the car with a friend beside you (as every save made in a car is). The world is loaded with you
-- somewhere else (a new character after a death; a teleport). What becomes of the friend?
local R = dofile("tests/meets/ride/world.lua")
local W, G = R.W, R.G
local HN = R.fresh(1)
local c = R.car(1006.5, 1000.5, 4)
local a = W.person{ x = 1002.5, y = 1003.5, with = W.you, old = true }
local b = W.person{ x = 1003.5, y = 1005.5, with = W.you, old = true }
HN.Party.stay(b.rec, 1003, 1005, 0) -- (the same, but told to wait outside)
W.run(2) R.sit(c) W.run(12)
io.write("a rides: ", tostring(R.riding(a)), ", b rides: ", tostring(R.riding(b)), "\n")
G.fire("OnSave")
for i = #G.zombieList, 1, -1 do G.zombieList[i] = nil end
W.folk = {} R.yourCar = nil c.chars[0] = nil c.gone = true R.cars = {}
W.you.x, W.you.y = 6000.5, 6000.5
HN = G.startSession() W.HN, R.HN = HN, HN
local S = HN.Store
W.run(5)
for hr = 1, 24 * 5 do
    worldHours = worldHours + 1 G.fire("EveryHours") W.run(1.5)
    if hr == 24 or hr == 48 or hr == 72 or hr == 96 or hr == 120 then
        for _, p in ipairs({ a, b }) do
            local r = S.get(p.id)
            io.write("  day ", hr / 24, " ", p == a and "in the car " or "told to wait ", ": ", r == nil and "DEAD" or HN.Needs.describe(r) .. "; health " .. math.floor(HN.Health.overall(r)) .. "; party " .. tostring(r.party ~= nil) .. "; at " .. r.x .. "," .. r.y .. "; ride " .. tostring(r.ride ~= nil), "\n")
        end
    end
end
for i = 1, #R.H.log do if string.find(R.H.log[i], " dies ", 1, true) then io.write(R.H.log[i], "\n") end end
