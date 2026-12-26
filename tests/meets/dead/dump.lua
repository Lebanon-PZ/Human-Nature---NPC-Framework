-- 1. The dump takes a friend whom somebody means to bury.
do
    local bs = base(125, 125)
    local f, fb, fst = someone({ hh = "hh1" })            -- his friend, with a shovel
    local w, wb, wst = someone({ hh = "hh1", x = 100, y = 106 })   -- another of the base
    f.gone = { { id = "tom", name = "Tom Hale", close = true } }
    f.inv = {} HN.Carry.put(f, HN.Carry.read(W.make("Base.Shovel", W.items["Base.Shovel"])))
    B.fell({ id = "tom", first = "Tom", last = "Hale", skin = "MaleBody01", hair = "Bald", hh = "hh1", home = f.home }, 110, 110, 0)
    local tom = corpse("tom", 110, 110, "MaleBody01")
    B.dead()[1].at = Pl.now() - 5
    look(bs)
    show(B.keeps(tom), "HN_Bury says: this one is to be buried, leave him")
    local s = goal.clear.score(w, wst, Pl.now(), w.x, w.y)
    show(s == 0, "score of 'clear' for the other one, " .. 5 .. " minutes after the death: " .. s .. " (burying may only start after " .. B.CALM .. ")")
    local text = work("clear", wb, w, wst, 60)
    show(HN.dist2(tom.x, tom.y, 125, 125) > 9, "after 'clear' (" .. tostring(text) .. ") Tom lies at " .. math.floor(tom.x) .. "," .. math.floor(tom.y) .. "; the dump is at 125,125")
    B.dead()[1].at = Pl.now() - 60
    show(B.score(f, fst, Pl.now(), f.x, f.y) > 0, "his friend still sets out to bury him")
    text = work("bury", fb, f, fst, 200)
    show(#B.graves() == 1, "his friend: " .. tostring(text) .. "; graves: " .. #B.graves() .. ", still to be buried: " .. #B.dead())
    -- 2. and from then on the dump is never burnt
    for i = 1, 6 do corpse("z" .. i, 124 + i % 3, 124, "zed") end
    local sqs, why = Py.ready(f, { x = 125, y = 125, dump = true })
    show(sqs ~= nil, "the dump with six zombies and Tom on it, may it be lit? " .. tostring(why))
    errors()
end
