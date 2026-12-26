do
    open()
    local G, S, E, V, W, D = HN.Group, HN.Store, HN.Envoy, HN.Visit, HN.War, HN.Deal
    HN.Grudge.key = function() return YOU end
    local A, ga = folk(5, 700, { nerve = 80 })
    local M, gy = yourHouse(3, 100)
    know(A, M)
    G.note(ga, gy, { k = "before", v = -40, what = "blood" }) hours(1)
    V.know(ga, YOU, V.yourHome(YOU))
    local v = V.start(ga, "raid", YOU, { A[1], A[2] }, { kind = "food", why = "grudge" }, G.now())
    H.expect(v ~= nil, "their raiders are on the road to you")
    -- your envoys at their door: they agree to peace (Envoy.acts.truce ends in this call)
    E.wantsTruce = function() return 100 end
    local t = { id = "tq", k = "truce", from = gy, to = ga, who = { M[1].id }, d = { you = "b1" }, x = 700, y = 100 }
    local res = E.acts.truce.arrive(t, { M[1] }, { A[3] }, G.now())
    say("your envoys:", res, " truce:", E.truce(gy, ga) ~= nil, " war step:", tostring(W.of(ga, gy) and W.of(ga, gy).step))
    for _ = 1, 400 do hours(1 / 30) V.step(HN.now()) if V.from(ga) == nil or v.leg ~= "in" then break end end
    say("the raid:", v.k, v.leg, tostring(v.res), " truce still standing:", E.truce(gy, ga) ~= nil)
    H.expect(v.res ~= "won" and v.res ~= "lost", "F3: a truce agreed while raiders are on the road: they do not raid you under it")
end
