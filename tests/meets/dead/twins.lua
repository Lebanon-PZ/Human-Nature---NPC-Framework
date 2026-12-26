-- two of ours with the same skin and other hair die side by side
do
    local f, fb, fst = someone({ hh = "hh1" })
    local tom = { id = "tom", first = "Tom", last = "Hale", skin = "MaleBody01", hair = "Bald", hh = "hh1" }
    local bo = { id = "bo", first = "Bo", last = "Raider", skin = "MaleBody01", hair = "Mohawk" }
    B.fell(tom, 111, 110, 0) B.fell(bo, 110, 110, 0)
    Mi.fell(tom, 111, 110, 0) Mi.fell(bo, 110, 110, 0)
    local cb, ct = corpse("bo", 110, 110, "MaleBody01"), corpse("tom", 111, 110, "MaleBody01")
    cb.getHumanVisual = function() return { getSkinTexture = function() return "MaleBody01" end, getHairModel = function() return "Mohawk" end } end
    if arg[2] == "bury" then B.corpse(B.dead()[1]) end -- (HN_Bury asks first: right)
    Mi.corpse(Mi.fallen()[1]) -- somebody who knew Tom comes near
    show(ct.md.HNDead == "tom" and cb.md.HNDead ~= "tom", "whose body is marked as Tom's? " .. (cb.md.HNDead == "tom" and "Bo's" or "Tom's"))
    show(B.corpse(B.dead()[1]) == ct, "whom will they bury as Tom? " .. (B.corpse(B.dead()[1]) == ct and "Tom" or "Bo, the raider"))
    show(B.corpse(B.dead()[2]) == cb, "and Bo's own friends? " .. tostring(B.corpse(B.dead()[2]) == cb and "Bo" or B.corpse(B.dead()[2]) == ct and "Tom" or "nobody is found"))
    errors()
end
