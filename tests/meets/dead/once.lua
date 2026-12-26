-- one of ours dies with a body: every wrap once?
fresh(5)
local a, b = W.person{ x = 1005.5, y = 1000.5 }, W.person{ x = 1007.5, y = 1000.5 }
a.rec.outfitId = a.rec.outfitId or 5
require "HumanNature/HN_Bury"
RT = HN.RT
local n = {}
local function count(m, k, c) local f = m[k] m[k] = function(...) n[c] = (n[c] or 0) + 1 return f(...) end end
count(HN.Bury, "fell", "bury") count(M, "dead", "missed") count(HN.World, "died", "world") count(HN.Trace, "died", "trace") count(HN.Carry, "onDeath", "carry")
HN.Ride.on[a.id], HN.Ride.cars[a.id], HN.Ride.to[a.id] = true, {}, {}
HN.Ride.hidden[a.body] = a.id a.rec.ride = { seat = 1, car = 1 }
a.s.setDoRender = nil a.body.__methods.setDoRender = function(_, v) n.drawn = v end a.body.__methods.setVehicle = function(_, v) n.car = v == nil end
RT.die(a.rec, "of a test (in a car)")
show(n.bury == 1 and n.missed == 1 and n.world == 1 and n.trace == nil and n.carry == 1, "bury " .. tostring(n.bury) .. ", missed " .. tostring(n.missed) .. ", world " .. tostring(n.world) .. ", trace " .. tostring(n.trace) .. ", what they carried " .. tostring(n.carry))
show(n.drawn == true and n.car == true and HN.Ride.on[a.id] == nil and HN.Ride.hidden[a.body] == nil, "died in a car: the body is drawn again, belongs to no car, off every list")
show(#HN.Bury.dead() == 1 and #M.fallen() == 1, "known to lie there: bury " .. #HN.Bury.dead() .. ", missed " .. #M.fallen())
