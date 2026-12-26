-- You sleep eight hours in the car. Your friend sits beside you.
local R = dofile("tests/meets/ride/world.lua")
local W, G = R.W, R.G
local HN = R.fresh(1)
local c = R.car(1006.5, 1000.5, 4)
local a = W.person{ x = 1002.5, y = 1003.5, with = W.you, old = true }
W.run(2) R.sit(c) W.run(12)
worldHours = math.floor(worldHours / 24) * 24 + 22 timeOfDay = nil
HN.Needs.set(a.rec, "fatigue", 0.5)
io.write("22:00 riding ", tostring(R.riding(a)), " ", HN.Needs.describe(a.rec), "\n")
rawget(W.player, "__methods").isAsleep = function() return true end
for i = 1, 32 do worldHours = worldHours + 0.25 W.run(1) if HN.mod(i, 4) == 0 then G.fire("EveryHours") end end
rawget(W.player, "__methods").isAsleep = function() return false end
io.write("06:00 ", HN.Needs.describe(a.rec), " asleep ", tostring(HN.Needs.asleep(a.rec)), "\n")
R.out(c) W.run(3) local n0 = #R.H.log W.run(20)
worldHours = worldHours + 0.2 W.run(30)
io.write("you get out: goal ", tostring(a.st.goal and a.st.goal.name), ", asleep ", tostring(a.st.asleep), "\n")
for i = n0 + 1, #R.H.log do if string.find(R.H.log[i], "Ann T", 1, true) then io.write("  ", R.H.log[i], "\n") end end
