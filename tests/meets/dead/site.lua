local function whynot() local ok, why = Py.safe(113, 102, 1) return ok and 'yes' or tostring(why) end
-- where is the grave dug, when there is a dump (and a garden) marked near the house?
do
    local bs = base(113, 102)
    bs.parts[2] = { k = "garden", x = 94, y = 98, x2 = 97, y2 = 106, z = 0 }
    local f, fb, fst = someone({ hh = "hh1" })
    f.gone = { { id = "tom", name = "Tom Hale", close = true } }
    f.inv = {} HN.Carry.put(f, HN.Carry.read(W.make("Base.Shovel", W.items["Base.Shovel"])))
    for i = 1, 6 do corpse("z" .. i, 112 + i % 3, 102, "zed") end
    show(Py.safe(113, 102, 1), "the dump at 113,102 (eleven tiles from the middle of the house) is a safe place: " .. whynot())
    B.fell({ id = "tom", first = "Tom", last = "Hale", skin = "MaleBody01", hair = "Bald", hh = "hh1", home = f.home }, 112, 118, 0)
    corpse("tom", 112, 118, "MaleBody01")
    B.dead()[1].at = Pl.now() - 60
    local text = work("bury", fb, f, fst, 200)
    local g = B.graves()[1]
    local garden = g.x >= 93 and g.x <= 98 and g.y >= 97 and g.y <= 107
    show(not garden, tostring(text) .. ": the grave is at " .. g.x .. "," .. g.y .. "; on the garden you marked (94..97, 98..106)? " .. tostring(garden))
    -- the next one, who fell on the other side, and so on: beside the first. And with no garden side free:
    show(Py.safe(113, 102, 1), "may the dump still be lit? " .. whynot())
    clean() for i = #B.graves(), 1, -1 do table.remove(B.graves(), i) end
    for x = 80, 104 do for y = 80, 125 do sq(x, y).car = true end end -- (the lawn is on the east side only)
    local s = B.site({ home = { x = 102, y = 102 } }, { x = 112, y = 118 })
    B.graves()[1] = { x = s.x, y = s.y, n = s.n }
    for x = 80, 104 do for y = 80, 125 do sq(x, y).car = nil end end
    show(Py.safe(113, 102, 1), "with the lawn on the dump's side: grave at " .. s.x .. "," .. s.y .. "; may the dump be lit? " .. whynot())
    errors()
end
