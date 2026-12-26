-- "A base set up in one press" chooses the place of the dump. Can HN_Pyre ever burn it?
do
    ArrayList = { new = function() return list({}) end }
    getWorld = function() return { getCell = function() return {} end, isHydroPowerOn = function() return true end, getMetaGrid = function() return { getBuildingsIntersecting = function() end } end } end
    roots.base = { b1 = { who = "you", at = 1, x = 102, y = 102, z = 0, b = { h = true }, areas = { { 97, 97, 107, 107 } }, parts = {} } } -- (the house, 100..104, and Base.ROUND tiles)
    sq(89, 89).tree = true -- one tree, by one of the four corners
    HN.Base.theirs, HN.Base.tell = function() return true end, function() end
    HN.Watch.posts = function() return {} end
    local p = HN.Setup.look("b1", 1)
    local d = nil
    for _, m in ipairs(p.marks) do if m.k == "dump" then d = m end end
    io.write("  the yard: " .. table.concat(p.land or { "none" }, ",") .. "\n")
    show(d ~= nil, "the dump is put at " .. tostring(d and d.x) .. "," .. tostring(d and d.y) .. "; the house is 100..104, short grass everywhere else, one tree at 89,89")
    roots.base.b1.areas[2] = { p.land[1], p.land[2], p.land[3], p.land[4], k = "yard" }
    roots.base.b1.parts = { { k = "dump", x = d.x, y = d.y, z = 0 } }
    local w, wb, wst = someone({ hh = "hh1" })
    local pl = Py.place(w)
    for i = 1, 6 do corpse("z" .. i, d.x, d.y, "zed") end
    local sqs, why = Py.ready(w, pl)
    show(pl.dump and sqs ~= nil, "six zombies lie on it. May it be lit? " .. tostring(why))
    for _ = 1, 5 do hours = hours + 24 Py.place(w) sqs, why = Py.ready(w, Py.place(w)) end
    show(sqs ~= nil, "five days later? " .. tostring(why) .. "; another place looked for? " .. tostring(Py.place(w).x ~= d.x))
    local good = {}
    for _, c in ipairs({ { 91, 91 }, { 113, 91 }, { 91, 113 }, { 113, 113 } }) do if Py.safe(c[1], c[2], 1) then good[#good + 1] = c[1] .. "," .. c[2] end end
    io.write("  corners of the same yard that would do: " .. table.concat(good, " ") .. "\n")
    errors()
end
