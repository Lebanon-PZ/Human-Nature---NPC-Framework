-- You bring somebody the last words of the one they are waiting for. Do they know then?
local R = dofile("tests/meets/ride/world.lua")
local W = R.W
local HN = R.fresh(1)
local S, M, L = HN.Store, HN.Missed, HN.LastWords
local a, b = W.person{ x = 1004.5, y = 1000.5 }, W.person{ x = 1006.5, y = 1000.5 }
local h = { b = "h1", x = 1004, y = 1000, z = 0, q = 30, at = 1 }
a.rec.home = h
local hid = HN.House.found(h, a.rec)
HN.House.moveIn(b.rec, hid, "love", a.id)
for _ = 1, 4 do HN.Grudge.deed(a.rec, b.id, "saved") HN.Grudge.deed(b.rec, a.id, "saved") HN.Grudge.deed(a.rec, W.key, "saved") end
W.run(2)
M.hour(a.id)
-- b goes off, and is a day late
b.s.x, b.s.y = 1300.5, 1000.5
HN.RT.parkBody(b.id, b.rec) b.rec.x = 1500 b.rec.party = nil W.run(40)
for i = 1, 30 do worldHours = worldHours + 1 W.run(0.1) M.hour(a.id) if arg[1] then local w = (a.rec.with or {})[b.id] io.write(i, " ", tostring(w), " v ", tostring(w and w.v), " lv ", tostring(w and w.lv), " mine ", tostring(w and w.mine), " a.x ", a.rec.x, " b.x ", b.rec.x, " kin ", tostring(M.kin(a.rec)[b.id]), "\n") end end
local id, w = M.whom(a.rec)
io.write("a is worried about: ", tostring(id and w.n), "\n")
W.run(2)
-- b, dying, tells you; then dies far from home
W.player.__methods.getModData = function() W.md = W.md or {} return W.md end
W.md = { HumanNatureWords = { [a.id] = { from = S.fullName(b.rec), id = b.id, at = HN.Places.now() } } }
S.remove(b.id)
io.write("you bring the word: ", tostring(L.bring(a.rec, W.key)), "\n")
local g = a.rec.gone and a.rec.gone[#a.rec.gone]
io.write("a mourns: ", tostring(g and g.name), " (id kept: ", tostring(g and g.id), "); Bury.cares for the body: ", tostring(HN.Bury.cares(a.rec, { id = b.id, hh = "other" })), "\n")
local c = HN.Thread.context(a.id, a.rec, a.st, a.body, W.player)
local id2 = M.whom(a.rec)
io.write("and in the same breath is still waiting for them: ", tostring(id2 ~= nil), "; the question comes up (misses.one): ", tostring(HN.Thread.facts["misses.one"](c)), "\n")
io.write("what they come over to you for next: ", tostring(HN.Thread.raise(HN.Thread.context(a.id, a.rec, a.st, a.body, W.player))), "\n")
local n = 0
for k in pairs(HN.TalkData ~= nil and HN.TalkData.text or {}) do n = n + 1 end
for _, m in ipairs({ "plain", "sweet", "rough" }) do
    local c2 = HN.Thread.context(a.id, a.rec, a.st, a.body, W.player)
    local key, args = HN.Thread.wording(c2, "missed.ask", m)
    if key ~= nil then io.write("  they say: ", getText(key, unpack(args or {})), "\n") break end
end
worldHours = worldHours + 1 M.hour(a.id)
io.write("an hour on, still waiting: ", tostring(M.whom(a.rec) ~= nil), "\n")
R.errors()
