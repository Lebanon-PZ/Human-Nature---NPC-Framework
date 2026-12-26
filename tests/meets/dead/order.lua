-- every file in the order of the alphabet, as the game takes them: is every wrap still in the chain, and once?
local function read(p) local f = assert(io.open(p, "rb")) local s = f:read("*a") f:close() return (string.gsub(s, "\r\n", "\n")) end
local w = read("tests/test_bootstrap1.lua")
w = string.sub(w, 1, (string.find(w, "\n%-%- 1%. Load and spawn")))
local b = read("tests/all_body.lua")
b = string.sub(b, 1, (string.find(b, "\nlocal sizes = {}", 1, true)))
ALL_DAYS = 0
local own = [[
local function show(ok, text) io.write((ok and "ok     " or "FAULT  ") .. text .. "\n") end
local G = HN.Goals
local r = person(102, 112, true)
r.party = { w = "x", at = 1, why = "love" }
local function may(n) return G.byName[n] == nil or G.mayHook(r, {}, G.byName[n]) ~= false end
for _, n in ipairs({ "gohome", "findhome", "stash", "cull", "pile", "burn", "farm" }) do show(not may(n), "with somebody: '" .. n .. "' " .. tostring(may(n))) end
r.party, r.hours = nil, string.rep("f", 24)
for _, n in ipairs({ "clear", "chop", "farm", "forage", "stock" }) do show(not may(n), "free hours: '" .. n .. "' " .. tostring(may(n))) end
r.hours, r.tv = nil, { why = "roam", st = "go", x = 1, y = 1, at = 0 }
for n in pairs(HN.Travel.NOT) do show(not may(n), "on the road: '" .. n .. "' " .. tostring(may(n))) end
r.tv = nil
-- dying: each step once
local n = { fell = 0, missed = 0, far = 0, trace = 0, folk = 0 }
local function count(m, k, c) local f = m[k] m[k] = function(...) n[c] = n[c] + 1 return f(...) end end
count(HN.Bury, "fell", "fell") count(HN.Missed, "dead", "missed") count(HN.World, "died", "far") count(HN.Trace, "died", "trace") count(HN.Air, "wonders", "folk")
local others = 0 for _ in pairs(S.records()) do others = others + 1 end
local touched = { p = 0, h = 0, g = 0 }
count(HN.World, "befell", "far")
local far = person(9500, 9500)
HN.RT.die(far, "far away")
show(n.fell == 0 and n.missed == 0 and n.far == 1 and n.trace == 1 and S.get(far.id) == nil, "dies far away: bury " .. n.fell .. ", missed " .. n.missed .. ", world " .. n.far .. ", trace " .. n.trace)
HN.Ride.on[r.id], HN.Ride.cars[r.id] = true, {}
local made = 0
HN.RT.bodies[r.id] = createZombie ~= nil and (function() local id for i, b in pairs(HN.RT.bodies) do id = b end return id end)() or nil
S.remove(r.id)
show(HN.Ride.on[r.id] == nil and HN.Ride.cars[r.id] == nil and S.get(r.id) == nil, "off every list: ride, and the record")
HN.RT.bodies[r.id] = nil
for k in pairs(HN.disabled) do io.write("  (switched off: " .. k .. ")\n") end
]]
local c, e = loadstring(w .. "\n" .. b .. "\n" .. own, "=order")
assert(c, e)
c()
