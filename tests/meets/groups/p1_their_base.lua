do
    open()
    local G, S, B, L, R, D, Se = HN.Group, HN.Store, HN.Base, HN.Lead, HN.Recruit, HN.Deal, HN.Settle
    HN.Grudge.key = function() return YOU end
    local A, ga = folk(3, 1400, { nerve = 80 })
    local foe, gf = folk(2, 1700)
    know(A, foe)
    -- their house is a base of theirs (what HN_Settle.found makes)
    B.all().b1 = { who = A[1].hh, n = "Theirs", at = 0, x = 1400, y = 100, areas = { { 1390, 90, 1410, 110 } }, b = { [A[1].home.b] = { 1395, 95, 1405, 105, k = "house" } }, parts = {}, h = 5, did = {} }
    B.touch("b1")
    H.expect(R.youJoin(YOU, ga, G.now()) == true and L.theirs(YOU) == true and G.youLead(ga) == false, "you move in with them; somebody else leads")
    Se.hour(A[1])
    say("base owner now:", B.get("b1").who, " leader:", L.of(ga, G.now()))
    H.expect(B.get("b1").who ~= YOU, "F1a: their land stays theirs while their leader leads")
    local l = D.goers(B.get("b1"), gf, "raid")
    say("listed for a raid out of 'your' base:", #l, "of them the leader:", (function() for _, q in ipairs(l) do if q.r.id == L.of(ga, G.now()) then return "yes" end end return "no" end)())
    for _, r in ipairs(A) do HN.RT.bodies[r.id] = { getX = function() return 1400 end, getY = function() return 100 end, getZ = function() return 0 end } end
    local ok, why = D.send("b1", YOU, gf, "raid", nil, "food")
    say("Deal.send raid:", ok, why)
    H.expect(ok ~= true, "F1b: you cannot send the people of a house somebody else leads on a raid")
    for _, r in ipairs(A) do HN.RT.bodies[r.id] = nil r.trek = nil end
    -- you move out again
    H.expect(R.youLeave(YOU) == true and G.of(YOU) == nil, "you move out: they are their own people again")
    for _ = 1, 48 do hours(1) for _, r in ipairs(A) do Se.hour(r) end end
    local h = HN.Visit.yourHome(YOU)
    say("two days later: base owner", B.get("b1").who, "; where callers and raiders look for you:", h and (h.x .. "," .. h.y))
    H.expect(B.get("b1").who ~= YOU, "F1c: after you moved out their house is theirs again")
    H.expect(h == nil, "F1d: nobody looks for you at their house any more")
end
