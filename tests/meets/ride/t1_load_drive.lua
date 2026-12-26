-- Saved with friends in the car; loaded; you drive off at once.
local R = dofile("tests/meets/ride/world.lua")
local W, G = R.W, R.G
local function go(n, wait, speed)
    local HN = R.fresh(1)
    local c = R.car(1006.5, 1000.5, 6)
    local l = {}
    for i = 1, n do l[i] = W.person{ x = 1001.5 + i, y = 1003.5, with = W.you, old = true } end
    W.run(2) R.sit(c) W.run(25)
    local inn = 0
    for i = 1, n do if l[i].rec.ride then inn = inn + 1 end end
    G.fire("OnSave")
    local ids = {}
    for i = 1, n do ids[i] = l[i].id end
    -- load
    for i = #G.zombieList, 1, -1 do G.zombieList[i] = nil end
    W.folk = {}
    HN = G.startSession() W.HN, R.HN = HN, HN
    HN.Fight.judge = R.H.judge
    W.run(wait)
    R.drive(c, speed, 12)
    W.run(3)
    local out, far = 0, 0
    for i = 1, n do local r = HN.Store.get(ids[i])
        if r.ride == nil then out = out + 1 far = math.max(far, math.abs(r.x - c.x)) end
    end
    io.write(n, " friends in the car (", inn, " riding at the save), you wait ", wait, " s after the load and drive at ", math.floor(speed * 3.6), " km/h: left behind ", out, ", up to ", math.floor(far), " tiles back; seats empty in a car that has room\n")
end
go(1, 0, 8) go(3, 0, 8) go(3, 1, 8) go(5, 1, 8) go(5, 2, 12) go(5, 6, 8)
