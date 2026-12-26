-- you bring somebody the last words of a friend
do
    local f, fb, fst = someone({ hh = "hh1" })
    f.inv = {} HN.Carry.put(f, HN.Carry.read(W.make("Base.Shovel", W.items["Base.Shovel"])))
    f.with = { tom = { n = "Tom Hale", f = "Tom", at = Pl.now() - 60, x = 110, y = 110 } }
    B.fell({ id = "tom", first = "Tom", last = "Hale", skin = "MaleBody01", hair = "Bald", home = f.home }, 110, 110, 0)
    corpse("tom", 110, 110, "MaleBody01")
    B.dead()[1].at = Pl.now() - 60
    local you = { getModData = function() return { HumanNatureWords = { [f.id] = { from = "Tom Hale", id = "tom", at = Pl.now() - 30 } } } end }
    getSpecificPlayer = function() return you end
    HN.Grudge.deed = function() end
    show(HN.LastWords.bring(f, "you") == true and f.gone ~= nil and f.gone[1].close == true, "Tom's friend knows that he is dead, and mourns him as somebody close")
    getSpecificPlayer = function() return nil end
    show(B.cares(f, B.dead()[1]), "does the friend care to bury him? " .. tostring(B.cares(f, B.dead()[1])) .. " (id on the note: " .. tostring(f.gone[1].id) .. ")")
    HN.Folk.learns(f, "tom", "Tom Hale", false, fst) -- and hears it again from others, or stands before the body
    show(B.cares(f, B.dead()[1]), "after hearing it from the others too? " .. tostring(B.cares(f, B.dead()[1])) .. "; score of 'bury' " .. B.score(f, fst, Pl.now(), f.x, f.y))
    errors()
end
do -- control: the same with the id on the note
    local f = recs[next(recs)]
    f.gone[1].id = "tom"
    show(B.score(f, HN.RT.walkState(f.id), Pl.now(), f.x, f.y) > 0, "(with the id there: score of 'bury' " .. B.score(f, HN.RT.walkState(f.id), Pl.now(), f.x, f.y) .. ")")
end
