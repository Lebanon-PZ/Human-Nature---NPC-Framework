-- the dump burns; who takes notice?
do
    IsoFlagType.burning, IsoFlagType.vegitation, IsoFlagType.burntOut = "burning", "vegitation", "burntOut"
    IsoFireManager = { StartFire = function(_, s) s.fire = true end }
    getClimateManager = function() return { getWindAngleRadians = function() return 0 end } end
    local bs = base(125, 125)
    local w, wb, wst = someone({ hh = "hh1" })
    local q, qb, qst = someone({ hh = "hh1", home = { b = "h2", x = 102, y = 102, z = 0, q = 30 } }) -- lives in the other house of the base
    for i = 1, 6 do corpse("z" .. i, 124 + i % 3, 125, "zed") end
    corpse("late", 108, 108, "zed")
    look(bs)
    local p1, p2 = Py.place(w), Py.place(q)
    show(p1 == p2, "one dump, two houses of one base: one pile? " .. tostring(p1 == p2))
    local sqs = Py.ready(w, p1)
    show(sqs ~= nil and Py.light(p1, sqs), "the first house lights it")
    show(goal.clear.score(w, wst, Pl.now(), w.x, w.y) == 0, "it burns. Does anybody still carry bodies there? score of 'clear': " .. goal.clear.score(w, wst, Pl.now(), w.x, w.y))
    local least, inn = 99, false
    work("clear", wb, w, wst, 60, function() local d = math.sqrt(HN.dist2(w.x + 0.5, w.y + 0.5, 125.5, 125.5)) least = math.min(least, d) if sq(w.x, w.y).fire then inn = true end end)
    show(least > 3 and not inn, "how near the burning dump they walked with a body: " .. math.floor(least * 10) / 10 .. " tiles; stood on a burning square: " .. tostring(inn))
    q.inv = { { t = "Base.PetrolCan", ft = "Petrol", fl = 5 } }
    HN.Fire.means = function() return { light = { t = "Base.Lighter" } } end
    show(Py.wait(q, qst, Pl.now(), q.x, q.y) ~= nil, "the other house: why not light it? " .. tostring(Py.wait(q, qst, Pl.now(), q.x, q.y)) .. " (nil = they go and light it)")
    errors()
end
