do
    open()
    local G, S, B, L, Se = HN.Group, HN.Store, HN.Base, HN.Lead, HN.Settle
    HN.Grudge.key = function() return YOU end
    local M, gy = yourHouse(2, 100)
    for _, r in ipairs(M) do r.home = { b = "yours", x = 100, y = 100, z = 0, q = 20 } end
    B.all().b1 = { who = YOU, n = "Mill", at = 0, x = 100, y = 100, areas = { { 90, 90, 115, 115 } }, b = { yours = { 95, 95, 105, 105, k = "house" } }, parts = {}, wish = true }
    B.touch("b1")
    local heir = L.youDied(YOU)
    say("heir", heir, "base owner", B.get("b1").who, "work saved (base.h)", B.get("b1").h)
    timeOfDay = 12
    Se.hour(M[1])
    H.expect(B.get("b1").h ~= nil, "F2a: after your death the base is one your people keep up, as any household's")
    for _, r in ipairs(M) do S.remove(r.id) end
    G.sync() Se.tidy()
    say("everybody dead, tidied; base:", B.get("b1") ~= nil and "still there, owner " .. tostring(B.get("b1").who) or "gone")
    H.expect(B.get("b1") == nil, "F2b: with nobody left the land is free for your next character")
    say("Base.no on that house for the next character:", B.no({ 92, 92, 108, 108 }, nil))
end
