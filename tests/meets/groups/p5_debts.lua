do
    open()
    local G, S, E, P, R, V = HN.Group, HN.Store, HN.Envoy, HN.Parley, HN.Recruit, HN.Visit
    local M, gy = yourHouse(2, 100)
    P.sideCheck(YOU)
    local A, ga = folk(2, 700)
    local C2, gc = folk(5, 1000)
    know(A, M) know(A, C2) know(C2, M)
    P.met(YOU, A[1])
    E.pact("debt", ga, gy, { kind = "food", v = 3, n = 3, due = G.now() + E.DUE }, G.now())
    E.makeTruce(gc, ga, G.now())
    E.pact("truce", ga, gy, { til = G.now() + E.TRUCE_MIN }, G.now())
    say("before: owed to you:", #E.pacts(nil, gy, "debt"), " truce:", E.truce(ga, gy) ~= nil)
    local n = R.moveAll({ A[1], A[2] }, G.get(gc).hh, C2[1].id, G.now())
    E.hour(G.now())
    say(n, "of them live with others now; group", A[1].grp == gc, "; owed to you:", #E.pacts(nil, gy, "debt"), " truce with them:", E.truce(gc, gy) ~= nil)
    H.expect(#E.pacts(gc, gy, "debt") == 1, "F5: a group that owes you moves in with another: it is still owed")
end
