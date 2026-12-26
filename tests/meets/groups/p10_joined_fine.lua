do
    open()
    local G, S, B, R, W, C, D = HN.Group, HN.Store, HN.Base, HN.Recruit, HN.Watch, HN.Commons, HN.Deal
    HN.Grudge.key = function() return YOU end
    B.all().b1 = { who = YOU, n = "Mill", at = 0, x = 100, y = 100, areas = { { 90, 90, 115, 115 } }, b = { yours = { 95, 95, 105, 105, k = "house" } }, parts = { { k = "post", x = 92, y = 92, z = 0 } } }
    B.touch("b1")
    local A, ga = folk(3, 700)
    for _ = 1, 4 do C.put(ga, entry("Base.Apple")) end
    HN.Envoy.pact("debt", ga, YOU, { kind = "food", v = 1, n = 1, due = 1e9 }, G.now())
    local n = R.theyJoin(ga, YOU, A, G.now())
    local gy = G.of(YOU)
    H.expect(n == 3 and W.base(A[2]) == "b1" and #W.people(B.get("b1")) == 3 and B.people(B.get("b1")) == 3, "FINE: a whole group joins: they live in your base, and stand watch")
    H.expect(#C.of(gy) == 4 and #HN.Envoy.pacts(nil, nil, "debt") == 0 and #D.goers(B.get("b1"), "grp99", "ask") == 3, "FINE: their stores come along, nobody owes themselves, they can be sent")
    HN.Zone.setJob(A[1], "watch") A[1].bunk = { b = "b1", x = 1, y = 1, z = 0 }
    HN.House.leave(A[1], "t", true) G.sync()
    H.expect(W.base(A[1]) == nil and #W.people(B.get("b1")) == 2 and not HN.Zone.others(A[2], B.get("b1"), "watch"), "FINE: somebody leaves: no watch, no claim on the work")
    say("left: job", A[1].job, "bunk", A[1].bunk ~= nil)
end
