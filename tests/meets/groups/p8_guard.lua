do
    open()
    local G, S, B, W, V = HN.Group, HN.Store, HN.Base, HN.Watch, HN.Visit
    HN.Grudge.key = function() return YOU end
    local M, gy = yourHouse(4, 100)
    for _, r in ipairs(M) do r.home = { b = "yours", x = 100, y = 100, z = 0, q = 20 } end
    B.all().b1 = { who = YOU, n = "Mill", at = 0, x = 100, y = 100, areas = { { 90, 90, 115, 115 } }, b = { yours = { 95, 95, 105, 105, k = "house" } }, parts = { { k = "post", x = 92, y = 92, z = 0 } } }
    B.touch("b1")
    local base = B.get("b1")
    local n0 = #W.people(base)
    -- three of the four are out for you, on the road (as HN_Deal leaves them)
    for i = 1, 3 do M[i].pp = { til = 1e9, trip = "t1" } M[i].x = 600 end
    local alone = 0
    for h = 0, 23, 4 do for id in pairs(W.turn(W.posts(base), W.people(base), h, 0)) do if S.get(id).pp ~= nil then alone = alone + 1 end end end
    say("on the watch list:", n0, "before;", #W.people(base), "with three of them away; turns of six given to somebody who is not there:", alone)
    H.expect(alone == 0, "F8: nobody who is out on an errand is given a turn on watch")
    -- callers on your land
    local A, ga = folk(3, 700)
    A[1].x, A[1].y = 100, 100
    A[1].vis = { id = "v9" }
    H.expect(W.base(A[1]) == nil and B.people(base) == 4, "FINE: a caller on your land is not of your base")
    local got = false for _, id in ipairs(W.people(base)) do if id == A[1].id then got = true end end
    for _, q in ipairs(HN.Deal.goers(base, "grp99", "ask")) do if q.r == A[1] then got = true end end
    HN.Zone.giveBeds("b1", base, {}) H.expect(not got and A[1].bunk == nil, "FINE: gets no watch, no errand, no bed")
end
