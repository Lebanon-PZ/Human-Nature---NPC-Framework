do
    open()
    local G, S, E, V, L, B, Ca, D = HN.Group, HN.Store, HN.Envoy, HN.Visit, HN.Lead, HN.Base, HN.Carry, HN.Deal
    HN.Grudge.key = function() return YOU end
    local M, gy = yourHouse(2, 100)
    for _, r in ipairs(M) do r.home = { b = "yours", x = 100, y = 100, z = 0, q = 20 } end
    B.all().b1 = { who = YOU, n = "Mill", at = 0, x = 100, y = 100, areas = { { 90, 90, 115, 115 } }, b = { yours = { 95, 95, 105, 105, k = "house" } }, parts = {} }
    B.touch("b1")
    local A, ga = folk(3, 700)
    local v = V.start(ga, "pay", YOU, { A[1] }, { kind = "food", owed = 1 }, G.now())
    for _ = 1, 3 do give(A[1], "Base.Apple", 1) end
    Ca.best(A[1], function(x) x.cg = v.id return nil end)
    local host = S.get(L.second(gy, G.now()))
    local res = L.answer(v, host, { host }, G.now())
    local bs, n = 0, 0
    Ca.best(host, function(x) if x.t == "Base.Apple" then n = n + 1 if x.bs then bs = bs + 1 end end return nil end)
    say("answered:", res, " apples in your second's own pocket:", n, " marked as the base's:", bs)
    H.expect(n > 0 and bs == n, "F6: what your second takes in at the door is the base's (as what your envoys bring)")
end
