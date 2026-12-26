-- a friend got up again and is put down: who buries him?
do
    local f, fb, fst = someone({ hh = "hh1" })
    f.gone = { { id = "tom", name = "Tom Hale", close = true } }
    f.inv = {} HN.Carry.put(f, HN.Carry.read(W.make("Base.Shovel", W.items["Base.Shovel"])))
    local tom = { id = "tom", first = "Tom", last = "Hale", skin = "MaleBody01", hair = "Bald", hh = "hh1", outfitId = 77 }
    B.fell(tom, 110, 110, 0)
    local e = Mi.fell(tom, 110, 110, 0)
    local c = corpse("tom", 110, 110, "MaleBody01")
    show(Tu.rises(c, { id = "tom", x = 110, y = 110, z = 0 }) ~= nil, "his corpse is set to rise, and noted")
    c.square:removeCorpse(c) -- he gets up, and walks eight tiles
    local z = H.java("IsoZombie", { hasModData = function() return true end, getModData = function() return c.md end, getAttackedBy = function() return nil end, getX = function() return 118.5 end, getY = function() return 110.5 end, getZ = function() return 0 end })
    fb.CanSee = function() return false end
    Tu.down(z)
    local d = corpse("tom", 118, 110, "MaleBody01") d.md = c.md
    show(#Tu.list() == 0 and Mi.fallen()[1].x == 118, "put down at 118,110: HN_Missed has him lying there")
    hours = hours + 2
    B.dead()[1].at = Pl.now() - 120
    local text = work("bury", fb, f, fst, 200)
    show(#B.graves() == 1, "his friend, with a shovel, two hours later: " .. tostring(text) .. "; graves " .. #B.graves() .. ", on the list " .. #B.dead())
    f.gNo = nil
    show(#B.graves() == 1 or B.score(f, fst, Pl.now(), f.x, f.y) > 0, "will anybody ever? score of 'bury' " .. B.score(f, fst, Pl.now(), f.x, f.y))
    errors()
end
