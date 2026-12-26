do
    open()
    local G, S, E, P, D = HN.Group, HN.Store, HN.Envoy, HN.Parley, HN.Deal
    local M, gy = yourHouse(2, 100)
    local A, ga = folk(3, 700)
    know(A, M) fond(A, M, 6) hours(1)
    P.met(YOU, A[1]) P.look(YOU, ga, G.now(), A[1])
    local w0 = P.known(YOU)[1].w
    G.note(ga, gy, { k = "before", v = -200, what = "something nobody told you of" }) hours(1)
    local w1, w2 = P.known(YOU)[1].w, D.word(YOU, ga)
    say("last time you spoke:", w0, "| People you know:", w1, "| base, Trade tab:", w2)
    H.expect(w1 == w2, "F4a: both windows say the same of one group at one moment")
    -- your envoys have been there: what the two windows know of it
    G.slot(gy, ga)
    HN.Base.all().b1 = { who = YOU, n = "Mill", at = 0, x = 100, y = 100, areas = { { 90, 90, 115, 115 } }, b = {}, parts = {} }
    D.done({ id = "tx", k = "raid", from = gy, to = ga, who = { M[1].id }, d = { you = "b1" }, x = 700, y = 100 }, "won")
    M[1].trek = nil
    say("Trade tab's log:", #D.wares(YOU, ga).log, "(" .. D.wares(YOU, ga).log[1].k .. ")", "| People you know, log:", #P.known(YOU)[1].log)
    H.expect(#P.known(YOU)[1].log > 0, "F4b: what your people did there is among what passed between you")
    -- groups only your people have met
    local C2, gc = folk(2, 900) for _, r in ipairs(C2) do r.met = nil end know(C2, M)
    local inD, inP = false, false
    for _, q in ipairs(D.known(YOU, 100, 100)) do if q.id == gc then inD = true end end
    for _, q in ipairs(P.known(YOU)) do if q.gid == gc then inP = true end end
    say("a group only your people know: Trade tab", inD, "| People you know", inP, "| name in the Trade tab:", G.name(gc), "| do you know that name:", HN.Talk.knowsName(C2[1], player))
end
