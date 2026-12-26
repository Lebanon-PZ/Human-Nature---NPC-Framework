-- An hour of rain: a friend in the car, one on foot, one under a roof.
local R = dofile("tests/meets/ride/world.lua")
local W = R.W
local HN = R.fresh(1)
local c = R.car(1006.5, 1000.5, 4)
local a = W.person{ x = 1002.5, y = 1003.5, with = W.you, old = true }
W.run(2) R.sit(c) W.run(12)
local b = W.person{ x = 1012.5, y = 1010.5 }
b.rec.pe.x = 1
io.write("rides: ", tostring(R.riding(a)), "\n")
HN.Weather.ON = true
getClimateManager = function() return R.H.java("ClimateManager", { getRainIntensity = function() return 0.6 end, isRaining = function() return true end, isSnowing = function() return false end,
    getTemperature = function() return 8 end, getAirTemperatureForCharacter = function(_, body) return R.extra[body].car ~= nil and 15 or 8 end, getFogIntensity = function() return 0 end, getDayLightStrength = function() return 1 end, getCloudIntensity = function() return 1 end, getAmbient = function() return 1 end }) end
for i = 1, 60 do
    worldHours = worldHours + 1 / 60
    W.run(1.2)
end
for _, p in ipairs({ a, b }) do io.write(p == a and "in the car: " or "outside:    ", tostring(HN.Weather.describe(p.rec)), " | wet level ", HN.Weather.wetLevel(p.rec), " e.rain ", p.st.wx.rain, " roof ", tostring(p.st.wx.roof), " riding ", tostring(R.riding(p)), "\n") end
R.errors()
