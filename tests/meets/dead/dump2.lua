do -- a zombie two squares from the mark
    local bs = base(125, 125)
    local w, wb, wst = someone({ hh = "hh1" })
    for i = 1, 6 do corpse("z" .. i, 124 + i % 3, 124, "zed") end
    local sqs, why = Py.ready(w, { x = 125, y = 125, dump = true })
    show(sqs ~= nil, "six zombies on the dump: may be lit (" .. tostring(why) .. ")")
    corpse("z9", 127, 125, "zed")
    look(bs)
    show(goal.clear.score(w, wst, Pl.now(), w.x, w.y) > 0, "one more at 127,125: does anybody carry it on to the dump? score " .. goal.clear.score(w, wst, Pl.now(), w.x, w.y))
    if goal.clear.score(w, wst, Pl.now(), w.x, w.y) > 0 then work("clear", wb, w, wst, 60) end
    sqs, why = Py.ready(w, { x = 125, y = 125, dump = true })
    show(sqs ~= nil, "may the dump be lit now? " .. tostring(why))
    hours = hours + 24 look(bs)
    sqs, why = Py.ready(w, { x = 125, y = 125, dump = true })
    show(sqs ~= nil, "a day later? " .. tostring(why) .. "; score of 'clear' " .. goal.clear.score(w, wst, Pl.now(), w.x, w.y) .. ", of 'pile' " .. goal.pile.score(w, wst, Pl.now(), w.x, w.y))
    errors()
end
