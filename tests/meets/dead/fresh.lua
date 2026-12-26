-- "Only zombies three hours dead or more (time for you to look through them)": with a dump on the land?
do
    local bs = base(125, 125)
    local w, wb, wst = someone({ hh = "hh1" })
    for i = 1, 4 do corpse("z" .. i, 108 + 2 * i, 108, "zed").died = hours end
    show(Py.takes(sq(110, 108).dead[1]) == false, "HN_Pyre leaves a zombie that fell this minute alone")
    look(bs)
    show(goal.clear.score(w, wst, Pl.now(), w.x, w.y) == 0, "the base's own people as well? score of 'clear': " .. goal.clear.score(w, wst, Pl.now(), w.x, w.y))
    local text = work("clear", wb, w, wst, 200)
    local sqs, why = Py.ready(w, { x = 125, y = 125, dump = true })
    show(sqs == nil, "all four on the dump " .. text .. ", 0 hours dead: may they be burnt with all they have on them? " .. tostring(sqs ~= nil))
    errors()
end
