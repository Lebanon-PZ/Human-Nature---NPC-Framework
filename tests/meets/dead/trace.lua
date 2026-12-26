-- somebody of the house died far away; you come by and HN_Trace makes the body real
do
    Mi.join()
    local f, fb, fst = someone({ hh = "hh1" })
    f.gone = { { id = "tom", name = "Tom Hale", close = true } }
    f.inv = {} HN.Carry.put(f, HN.Carry.read(W.make("Base.Shovel", W.items["Base.Shovel"])))
    local tom = { id = "tom", first = "Tom", last = "Hale", skin = "MaleBody01", hair = "Bald", hh = "hh1", x = 112, y = 108, z = 0 }
    HN.Body.create = function(x, y) return { getX = function() return x + 0.5 end, getY = function() return y + 0.5 end, getZ = function() return 0 end, setHealth = function() end, Kill = function() end } end
    HN.Body.release, HN.Look.dress, HN.Carry.onDeath = function() end, function() return true end, function() return 0 end
    local ok = HN.Trace.MAKE.body({ k = "body", x = 112, y = 108, z = 0, at = Pl.now() - 60, wn = "Tom Hale", rec = tom })
    local d = corpse("tom", 112, 108, "MaleBody01") d.died = hours
    show(ok and #Mi.fallen() == 1, "Tom's body lies there, and HN_Missed knows of it")
    hours = hours + 4 -- (by day still)
    show(#B.dead() == 1, "does HN_Bury? on its list: " .. #B.dead())
    show(B.score(f, fst, Pl.now(), f.x, f.y) > 0, "his housemate, with a shovel, four hours later: score of 'bury' " .. B.score(f, fst, Pl.now(), f.x, f.y))
    -- people of another house near by, who never knew him
    clean()
    f, fb, fst = someone({ hh = "hh2" })
    show(not Mi.knew(f, Mi.fallen()[1]), "(a stranger of the house near by)")
    show(not Py.takes(d), "do they take him for one of the dead zombies? " .. tostring(Py.takes(d)))
    Py.seen.h = { list = { { x = 112, y = 108 } }, i = 0, at = Pl.now() }
    work("pile", fb, f, fst, 60) -- (they want a place first: it is looked for, a bit at a time)
    while next(Py.finding or {}) ~= nil do Py.search((next(Py.finding))) end
    f.gNo = nil
    local text = work("pile", fb, f, fst, 60)
    local p = roots.pyres.h
    show(HN.dist2(d.x, d.y, 112.5, 108.5) < 1, "after 'pile' (" .. tostring(text) .. ") Tom lies at " .. math.floor(d.x) .. "," .. math.floor(d.y) .. "; the pile is at " .. p.x .. "," .. p.y)
    for i = 1, 3 do corpse("z" .. i, p.x, p.y, "zed") end
    local sqs, why = Py.ready(f, p)
    show(sqs == nil or HN.dist2(d.x, d.y, p.x + 0.5, p.y + 0.5) > 1, "with three zombies on it, may it be lit? " .. tostring(sqs ~= nil) .. "; Tom on it: " .. tostring(HN.dist2(d.x, d.y, p.x + 0.5, p.y + 0.5) <= 1))
    errors()
end
