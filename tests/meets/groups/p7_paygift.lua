do
    open()
    local G, S, E, P, D, C, Ca = HN.Group, HN.Store, HN.Envoy, HN.Parley, HN.Deal, HN.Commons, HN.Carry
    local M, gy = yourHouse(2, 100)
    local A, ga = folk(3, 700)
    know(A, M)
    E.pact("debt", gy, ga, { kind = "food", v = 0.5, n = 1, due = G.now() + E.DUE }, G.now())
    say("what you can send people for:", table.concat(D.KINDS, " "))
    for _ = 1, 8 do give(M[1], "Base.Apple", 1) end
    local t = { id = "tq", k = "gift", from = gy, to = ga, who = { M[1].id }, d = { you = "b1", kind = "food" }, x = 700, y = 100 }
    Ca.best(M[1], function(x) x.cg = t.id return nil end)
    local res = E.acts.gift.arrive(t, { M[1] }, { A[1] }, G.now())
    say("apples brought to those you owe food:", res, C.count(ga, "Base.Apple"), "; still owed:", #E.pacts(gy, ga, "debt"))
    H.expect(#E.pacts(gy, ga, "debt") == 0, "F7: food your people carry to those you owe food pays it off, as it does from your own hand")
end
