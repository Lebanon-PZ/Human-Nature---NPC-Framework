-- tests/test_people.lua: people who matter to each other (people-plan.md): HN_Missed, HN_Bitten,
-- HN_Turned, HN_Heard. In the small world of tests/squad_world.lua, where people really walk; those far
-- away are records only, as in the game. NOT the game. Run from the HumanNature folder:
--   lua5.1 tests/test_people.lua              all of it
--   lua5.1 tests/test_people.lua missed face  only these
local W = dofile("tests/squad_world.lua")
REAL_TALK = true
local H, G = W.H, W.G
local expect = H.expect
local only = {}
for i = 1, #arg do only[arg[i]] = true end
local EN = dofile("tools/talk.lua").load("writing").text
getText = function(k, ...)
    local t = EN[k]
    if t == nil then return k end
    local a = { ... }
    return (string.gsub(t, "%%(%d)", function(n) return tostring(a[n + 0]) end))
end

-- corpses: on the fake squares, as the game has them
local function serialize(v, at) -- plain values and tables only, as a save takes them
    local t = type(v)
    if t == "table" then
        assert(getmetatable(v) == nil and rawget(v, "__class") == nil, "a game thing at " .. at)
        for k, x in pairs(v) do assert(type(k) == "string" or type(k) == "number", "key at " .. at) serialize(x, at .. "." .. tostring(k)) end
    else assert(t == "string" or t == "number" or t == "boolean", t .. " at " .. at) end
end
local corpses = {}
local function arr(t) return H.java("ArrayList", { size = function() return #t end, get = function(_, i) return t[i + 1] end }) end
do
    local cell = getCell
    getCell = function()
        local c = cell()
        return setmetatable({}, { __index = function(_, k)
            if k == "getGridSquare" then
                return function(_, x, y, z)
                    local q = c:getGridSquare(x, y, z)
                    if q ~= nil then
                        q.__methods.getDeadBodys = function() local l = {} for i = 1, #corpses do local b = corpses[i] if b.x == x and b.y == y and b.z == z then l[#l + 1] = b.o end end return arr(l) end
                        q.__methods.isCanSee = function() return UNSEEN ~= true end
                        q.__methods.isCouldSee = function() return UNSEEN ~= true end
                    end
                    return q
                end
            end
            return function(_, ...) return c[k](c, ...) end
        end })
    end
end
local function corpse(x, y, skin, outfit)
    local md = {}
    local b = { x = x, y = y, z = 0, md = md }
    b.o = H.java("IsoDeadBody", { getX = function() return b.x + 0.5 end, getY = function() return b.y + 0.5 end, getZ = function() return 0 end, getModData = function() return md end,
        getHumanVisual = function() return H.java("HumanVisual", { getSkinTexture = function() return skin end, getHairModel = function() return "" end }) end,
        reanimateLater = function() b.later = true end, reanimateNow = function() b.later = true end, getReanimateTime = function() return worldHours + 1 end })
    corpses[#corpses + 1] = b
    return b
end

local HN, S, M, N, P, B, Gr, T, RT
local MID = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 50, temper = 50, pride = 50, loyalty = 50, ambition = 50, honesty = 50 }
local function fresh(seed)
    for i = #corpses, 1, -1 do corpses[i] = nil end
    UNSEEN = nil
    HN = W.fresh(seed)
    for _, m in ipairs({ "Roads", "News", "Trace", "Happen", "Travel", "World" }) do package.loaded["HumanNature/HN_" .. m] = nil end
    for _, m in ipairs({ "Roads", "News", "Trace", "Happen", "Travel", "World" }) do require("HumanNature/HN_" .. m) end
    S, M, N, P, B, Gr, T, RT = HN.Store, HN.Missed, HN.Needs, HN.Party, HN.Bond, HN.Grudge, HN.Travel, HN.RT
    M.join()
    HN.Turned.join() HN.Bitten.join()
    HN.Grey.exact, HN.Mood.ON = true, true
    HN.Air.building = nil
    getWorld = function() return H.java("IsoWorld", { getMetaGrid = function() return H.java("IsoMetaGrid", { getBuildingAt = function() return nil end, getBuildings = function() return arr({}) end, getZonesIntersecting = function() return arr({}) end, getZonesAt = function() return arr({}) end,
        getBuildingsIntersecting = function() end, getMinX = function() return 0 end, getMinY = function() return 0 end, getMaxX = function() return 400 end, getMaxY = function() return 400 end, getChunkDataFromTile = function() return nil end }) end,
        getWorld = function() return "P" end, isHydroPowerOn = function() return true end }) end
    local weather = getClimateManager()
    for k, v in pairs({ isRaining = false, isSnowing = false, getFogIntensity = 0, getAirTemperatureForCharacter = 18, getTemperature = 18 }) do weather.__methods[k] = function() return v end end
    getClimateManager = function() return weather end
    return HN
end
-- somebody far away, where nothing is loaded
local FX, FY = 8000, 11600
local function far(x, y, pe, hh)
    local rec = { id = S.newId() }
    HN.Look.newLook(rec) HN.Look.newName(rec)
    rec.first, rec.last, rec.x, rec.y, rec.z, rec.born, rec.prof, rec.tr, rec.inv, rec.pe, rec.radioWork = "P" .. rec.id, "X", x, y, 0, 7, "none", {}, {}, {}, true
    for k, v in pairs(MID) do rec.pe[k] = pe ~= nil and pe[k] or v end
    N.ensure(rec, N.now())
    N.set(rec, "hunger", 0) N.set(rec, "thirst", 0) N.set(rec, "fatigue", 0)
    if hh ~= nil then
        S.houses("hh")[hh] = S.houses("hh")[hh] or { b = "A" .. hh, x = FX, y = FY, z = 0, at = 0 }
        rec.hh, rec.hhAt, rec.home = hh, 0, { b = "A" .. hh, x = FX, y = FY, z = 0, q = 20, at = 0 }
    end
    S.add(rec)
    HN.House.touch() P.touch()
    return rec
end
local function clock(h) worldHours = worldHours + h timeOfDay = HN.mod(worldHours, 24) end
local function rest() for _, r in pairs(S.records()) do N.set(r, "hunger", 0) N.set(r, "thirst", 0) N.set(r, "fatigue", 0) if N.asleep(r) then N.wake(r, N.now()) end end end
local function gone(rec, id) for _, g in ipairs(rec.gone or {}) do if g.id == id then return g end end return nil end
-- so many hours, one at a time; stops when fn says so. Returns the hours.
local function hours(rec, n, fn)
    for h = 1, n do
        clock(1) rest()
        M.hour(rec.id)
        if fn ~= nil and fn() then return h end
    end
    return n
end
local function dies(rec) RT.die(rec, "of a test") HN.House.touch() P.touch() end
local function sound(but)
    local wrong = nil
    -- (what the fake player has no answer for is not ours: their moodles, their wounds, the weather)
    for k in pairs(HN.disabled) do if k ~= but and (string.find(k, "^talk%.fact%.") == nil or string.find(k, "miss") ~= nil or string.find(k, "bit") ~= nil or string.find(k, "turned") ~= nil or string.find(k, "news") ~= nil) then wrong = (wrong and wrong .. ", " or "") .. k end end
    expect(wrong == nil, "nothing failed along the way (" .. tostring(wrong) .. ")")
end

local TESTS = {}

---------------------------------------------------------------------------
-- somebody does not come home
---------------------------------------------------------------------------
TESTS.missed = function()
    fresh(1)
    T.ON = false
    local ann, ben = far(FX, FY, nil, "h1"), far(FX + 3, FY, nil, "h1")
    M.hour(ann.id) M.hour(ben.id)
    expect(ann.with ~= nil and ann.with[ben.id] ~= nil and ben.with[ann.id] ~= nil, "two who live together keep in mind that they had each other")
    expect(ann.with[ben.id].f == ben.first and ann.with[ben.id].x == FX, "the name with it: the dead are on no list")
    -- a trip like any other
    ben.pp = { k = "hunger", b = 1, x = FX + 200, y = FY, til = HN.Places.now() + 18 * 60 }
    ben.x = FX + 200
    hours(ann, 1)
    local w = ann.with[ben.id]
    expect(w.tx == FX + 200 and w.why == "food" and w.back == ben.pp.til, "he said where he was off to, and what for")
    hours(ann, 17)
    expect((w.lv or 0) == 0 and (w.v or 0) == 0, "out for eighteen hours, as he said: nobody worries")
    ben.pp.til = 0
    hours(ann, 2)
    expect((w.v or 0) == 0, "two hours late is nothing")
    ben.pp, ben.x = nil, FX
    hours(ann, 1)
    expect(w.nb == 1 and w.away == nil and ann.gone == nil, "he comes home, and it is remembered that he does")
    -- he does not come back; and she can't know why
    local cat, dan = far(FX, FY + 900, nil, "h2"), far(FX, FY + 900, nil, "h2")
    M.hour(cat.id) M.hour(ann.id)
    ben.x, dan.x = FX + 300, FX + 300
    dies(ben)
    expect(gone(ann, ben.id) == nil and ann.with[ben.id] ~= nil, "he dies out there, and nobody at home knows")
    cat.with[dan.id].nb = 1
    local at = nil
    for h = 1, 40 do
        clock(1) rest()
        M.hour(ann.id) M.hour(cat.id)
        if at == nil and (ann.with[ben.id].lv or 0) >= 1 then at = h end
        if h == 20 then expect(math.abs(ann.with[ben.id].v - cat.with[dan.id].v) < 0.001, "the same worry about one who is dead and one who is only away: it is not read from the truth") end
    end
    expect(at ~= nil and at >= 5 and at <= 14, "a few hours late is nothing; after " .. tostring(at) .. " she worries")
    expect(ann.with[ben.id].lv == 2, "a day and a half later she would go and look")
    expect(M.whom(ann) == ben.id, "it is him she asks about")
    expect(ann.mood ~= nil and ann.mood.st > 5, "it weighs on her")
    ann.missing = { id = ben.id, name = "x" }
    expect(M.whom(ann) == nil, "calling him on the radio already: she does not ask as well")
    ann.missing = nil
    -- who worries sooner
    local when = {}
    local was = worldHours
    for i, pe in ipairs({ { caution = 90, loyalty = 90 }, { caution = 10, loyalty = 10 } }) do
        local a, b = far(FX, FY + 2000 * i, pe, "k" .. i), far(FX, FY + 2000 * i, nil, "k" .. i)
        timeOfDay = 12
        worldHours = 24 * (20 + 5 * i) + 12
        M.hour(a.id)
        b.x = FX + 400
        when[i] = hours(a, 60, function() return (a.with[b.id].lv or 0) >= 1 end)
    end
    worldHours = was timeOfDay = HN.mod(was, 24)
    expect(when[1] < when[2], "careful and loyal: after " .. when[1] .. " hours; neither: after " .. when[2])
    -- somebody who moved out is not late
    local eve, fay = far(FX, FY - 900, nil, "h4"), far(FX, FY - 900, nil, "h4")
    M.hour(eve.id)
    fay.hh, fay.x = nil, FX + 500
    HN.House.touch()
    hours(eve, 1)
    expect(eve.with[fay.id] == nil, "somebody who has moved out is not waited for")
    -- a night gone by weighs more than the same hours of a day
    local wn = { at = 0, x = FX, y = FY, nb = 0 }
    local day0 = 100 * 1440
    wn.at = day0 + 8 * 60
    local byDay = M.worry(ann, ben.id, wn, day0 + 18 * 60)
    wn.at = day0 + 20 * 60
    local byNight = M.worry(ann, ben.id, wn, day0 + 30 * 60)
    expect(byNight > byDay + 4, "ten hours over a night worry her more than ten hours of a day")
    -- they stop waiting
    local n = hours(ann, 24 * 20, function() return gone(ann, ben.id) ~= nil end)
    local g = gone(ann, ben.id)
    expect(g ~= nil and g.lost and g.close and n > 24 * 2 and n < 24 * 12, "she stops waiting after " .. math.floor((n + 40) / 24) .. " days")
    expect(ann.grief ~= nil and ann.grief.who == "P" .. ben.id .. " X" and ann.with[ben.id] == nil, "and mourns him")
    local ok, why = pcall(serialize, ann, "")
    expect(ok, "it can be saved (" .. tostring(why) .. ")")
    -- and the other one walks in after all
    hours(cat, 24 * 20, function() return gone(cat, dan.id) ~= nil end)
    expect(gone(cat, dan.id) ~= nil, "(the other one gave up as well)")
    dan.x = FX
    hours(cat, 1)
    expect(gone(cat, dan.id) == nil and cat.grief == nil and M.last.what == "alive" and cat.with[dan.id].at == HN.Places.now(), "and there he stands: not dead, not mourned any more")
    sound()
end

---------------------------------------------------------------------------
-- they go and look
---------------------------------------------------------------------------
TESTS.look = function()
    fresh(2)
    HN.Happen.ON = false
    local function pair(y, d)
        local a, b = far(FX, y, nil, "h" .. y), far(FX, y, nil, "h" .. y)
        a.home.y, b.home.y = y, y
        for _ = 1, 5 do Gr.deed(a, b.id, "saved") end
        M.hour(a.id)
        b.pp = { k = "supplies", b = 1, x = FX + d, y = y, til = HN.Places.now() + 200 }
        b.x = FX + d
        M.hour(a.id) clock(1) M.hour(a.id)
        return a, b
    end
    local ann, ben = pair(FY, 300)
    dies(ben)
    local l = HN.Trace.list()
    expect(#l == 1 and l[1].rec.id == ben.id and M.lies(ben.id) ~= nil, "(he lies where he died)")
    local n = hours(ann, 96, function() return ann.tv ~= nil end)
    expect(ann.tv ~= nil and ann.tv.why == "look" and ann.tv.x == FX + 300 and ann.tv.who == ben.id, "after " .. n .. " hours she goes to look for him, where he said he would be")
    expect(timeOfDay >= 6 and timeOfDay < 16, "by day")
    -- the way there, by the hour, as anybody travels
    HN.Dice.next01 = function() return 0.5 end
    local tv = ann.tv
    for _ = 1, 60 do
        clock(1) rest()
        T.work() T.work() T.work()
        for _ = 1, 200 do T.work() end
        T.hour(ann, HN.Places.now(), 12)
        if ann.tv ~= tv then break end
    end
    expect(gone(ann, ben.id) ~= nil and gone(ann, ben.id).close and ann.with[ben.id] == nil and M.last.what == "body", "she finds him, and knows")
    local note = nil
    for _, p in ipairs(ann.news or {}) do if p.k == "dead" and p.who == ben.id then note = p end end
    expect(note ~= nil and note.by == nil, "and can tell the others: she saw it")
    expect(ann.tv ~= nil and ann.tv.why == "home", "then home")
    -- nothing there
    local cat, dan = pair(FY + 3000, 300)
    S.remove(dan.id) HN.House.touch()
    hours(cat, 96, function() return cat.tv ~= nil end)
    expect(cat.tv ~= nil and cat.tv.why == "look", "(another goes)")
    cat.x = FX + 300
    T.there(cat, cat.tv, HN.Places.now())
    expect(M.last.what == "nothing" and cat.with[dan.id] ~= nil and cat.with[dan.id].tries == 1 and gone(cat, dan.id) == nil, "no sign of him: she knows no more than before")
    -- alive, and held up
    local eve, fay = pair(FY + 6000, 300)
    hours(eve, 96, function() return eve.tv ~= nil end)
    HN.FarFolk.ON = true
    fay.pp = nil
    eve.x = FX + 300
    T.there(eve, eve.tv, HN.Places.now())
    expect(M.last.what == "home" and eve.with[fay.id].lv == nil or M.last.what == "found", "alive: they are glad")
    expect(fay.tv ~= nil and fay.tv.why == "home", "and he comes home with her")
    -- one of the house is out looking: the other stays
    local a, b = pair(FY + 9000, 300)
    local c = far(FX, FY + 9000, nil, "h" .. (FY + 9000))
    c.home.y = FY + 9000
    for _ = 1, 5 do Gr.deed(c, b.id, "saved") end
    c.with = { [b.id] = { n = "x", f = "x", at = a.with[b.id].at, x = FX, y = c.y, tx = FX + 300, ty = c.y, nb = 0, away = true } }
    dies(b)
    hours(a, 96, function() M.hour(c.id) return a.tv ~= nil or c.tv ~= nil end)
    expect((a.tv ~= nil) ~= (c.tv ~= nil), "one of them goes, not the whole house")
    -- not at any price: a careful one with a good home, and no great friend
    local s1, s2 = far(FX, FY + 15000, { caution = 90, loyalty = 20 }, "h15"), far(FX, FY + 15000, nil, "h15")
    s1.home.y = FY + 15000
    M.hour(s1.id)
    s2.x = FX + 300
    hours(s1, 26)
    expect(s1.tv == nil and (s1.with[s2.id].v or 0) > M.LOOK, "a careful one who was never close to him stays in, worried or not")
    -- with you, they don't walk off by themselves
    local d, e = pair(FY + 12000, 300)
    P.join(d, W.key, "love")
    hours(d, 60)
    expect(d.tv == nil and d.with[e.id].lv == 2, "somebody who travels with you worries, and stays")
    sound()
end

---------------------------------------------------------------------------
-- asked, at home
---------------------------------------------------------------------------
local function topic() for _, t in ipairs(HN.Chat.topics) do if t.name == "missing" then return t end end end
TESTS.asked = function()
    fresh(3)
    local ann, cat, dan = far(FX, FY, nil, "h1"), far(FX, FY, nil, "h1"), far(FX, FY, nil, "h1")
    local ben = far(FX, FY, nil, "h1")
    for _, r in ipairs({ ann, cat, dan, ben }) do M.hour(r.id) end
    ben.x = FX + 300
    dies(ben)
    hours(ann, 30)
    local t = topic()
    local function ask(b)
        local p = { a = ann.id, b = b.id, ra = ann, rb = b, sa = RT.walkState(ann.id), sb = RT.walkState(b.id) }
        local v, it = t.find(p)
        if v == nil then return nil end
        local l = HN.Chat.compose(p, t, it)
        local function text(x) return x.l ~= nil and HN.Talk.text(x.l.key, x.l.args) or "?" end
        return it.how, text(l[#l - 1]), text(l[#l])
    end
    cat.with[ben.id].lv = 0
    local how, q, r = ask(cat)
    expect(how == "no" and string.find(q, ben.first, 1, true) ~= nil and not string.find(q .. r, "{", 1, true) and not string.find(r, "IGUI", 1, true), "\"" .. tostring(q) .. "\" - \"" .. tostring(r) .. "\"")
    expect(ask(cat) == nil, "the same one is asked once a day")
    dan.with[ben.id].lv = 1
    how = ask(dan)
    expect(how == "too", "one who worries as well says so (" .. tostring(how) .. ")")
    clock(24)
    HN.News.note(cat, "seen", FX, FY + 500, { who = ben.id, wn = ben.first })
    how, q, r = ask(cat)
    expect(how == "saw" and string.find(r, "south", 1, true) ~= nil and ann.with[ben.id].y == FY + 500 and (ann.with[ben.id].lv or 0) == 0, "one who saw him: \"" .. tostring(r) .. "\", and she worries less")
    hours(ann, 30)
    HN.News.note(dan, "dead", FX + 300, FY, { who = ben.id, wn = "P" .. ben.id .. " X" })
    clock(24)
    how, q, r = ask(dan)
    expect(how == "dead" and gone(ann, ben.id) ~= nil and gone(ann, ben.id).close, "one who knows: \"" .. tostring(r) .. "\"")
    expect(ann.grief ~= nil and ann.with[ben.id] == nil, "and she waits no longer")
    local heard = nil
    for _, p in ipairs(ann.news or {}) do if p.k == "dead" and p.who == ben.id then heard = p end end
    expect(heard ~= nil and heard.by == dan.id, "she knows who told her")
    sound()
end

---------------------------------------------------------------------------
-- you
---------------------------------------------------------------------------
local function talk(p) -- a talk with this one; choose(text): you say what has this in it
    local t = {}
    p.s.x, p.s.y = W.you.x + 1, W.you.y
    HN.Flow.glad[p.id] = true
    t.why = HN.Talk.begin(p.id, W.player)
    function t.view() return HN.Talk.view(p.id) end
    function t.line() local v = t.view() return v ~= nil and HN.Talk.text(v.line, v.args) or nil end
    function t.has(text) for i, k in ipairs((t.view() or {}).picks or {}) do if string.find(HN.Talk.text(k.key, k.args), text, 1, true) then return i, k end end return nil end
    function t.say(text) local i = t.has(text) if i == nil then return nil end HN.Talk.choose(p.id, i) return t.line() end
    function t.bye() HN.Talk.finish(p.id, "bye") end
    return t
end
TESTS.you = function()
    fresh(4)
    local p = W.person{ x = 1001.5, y = 1000.5, with = W.you, old = true }
    local ann = p.rec
    local ben = far(FX, FY)
    ben.first = "Ben"
    local function wait(id, lv, why)
        ann.with, ann.gone, ann.tk, ann.wrong = { [id] = { n = "Ben X", f = "Ben", at = HN.Places.now() - 1500, x = 1000, y = 1000, tx = 1000, ty = 900, why = why, nb = 0, lv = lv, v = 20, away = true } }, nil, nil, nil
    end
    wait(ben.id, 1, "food")
    local id = HN.Thread.raise(HN.Thread.context(p.id, ann, p.st, p.body, W.player))
    expect(id == "missed.ask", "somebody with you brings it up by themselves (" .. tostring(id) .. ")")
    local t = talk(p)
    expect(t.why == nil and string.find(t.line(), "Ben", 1, true) ~= nil and string.find(t.line(), "{", 1, true) == nil, "\"" .. tostring(t.line()) .. "\"")
    expect(t.has("keep my eyes open") ~= nil and t.has("I saw Ben") == nil and t.has("I haven't seen them") ~= nil, "you can say you will look out, or that you haven't seen them; not that you saw him: you did not")
    local _, lie = t.has("Ben is dead")
    expect(lie ~= nil and lie.lie == true, "or that he is dead, which you don't know: a lie")
    local trust = B.trust(ann, W.key)
    local a = t.say("keep my eyes open")
    expect(a ~= nil and not string.find(a, "IGUI", 1, true) and HN.Word.of(ann, W.key, true).p == nil, "\"" .. tostring(a) .. "\", and nothing is held to you")
    t.bye()
    -- you have seen him since
    ben.told = { [W.key] = true }
    M.book(W.key).saw[ben.id] = { x = 1100, y = 1000, at = HN.Places.now() - 60 }
    wait(ben.id, 2)
    t = talk(p)
    a = t.say("I saw Ben, over to the east")
    expect(a ~= nil and ann.with[ben.id].x == 1100 and (ann.with[ben.id].lv or 0) == 0, "you saw him: \"" .. tostring(a) .. "\"")
    t.bye()
    -- seen before he was missed: that is no news
    wait(ben.id, 1)
    M.book(W.key).saw[ben.id].at = HN.Places.now() - 3000
    t = talk(p)
    expect(t.has("I saw Ben") == nil, "to have seen him before that is no news")
    -- the lie, and him walking in
    a = t.say("Ben is dead")
    expect(gone(ann, ben.id) ~= nil and ann.wrong[ben.id] == W.key and ann.grief ~= nil, "she believes you: \"" .. tostring(a) .. "\"")
    t.bye()
    local before = Gr.level(ann, W.key)
    M.alive(ann, ben.id)
    expect(gone(ann, ben.id) == nil and HN.Word.of(ann, W.key).caught ~= nil and Gr.level(ann, W.key) > before, "he walks in: she knows who lied to her")
    -- somebody who does not trust you
    wait(ben.id, 1)
    ann.party, ann.gr = nil, nil
    P.touch()
    ann.pe.trust = 5
    Gr.add(ann, W.key, 9, nil, { k = "struck", what = "x" })
    expect(M.tellDead(ann, W.key, ben.id, ann.with[ben.id], true) == "doubt" and gone(ann, ben.id) == nil and ann.with[ben.id] ~= nil, "one who does not believe you goes on waiting")
    -- go and look: one of your own house
    fresh(5)
    worldHours = 20 * 24 + 12
    p = W.person{ x = 1001.5, y = 1000.5 }
    ann = p.rec
    S.houses("hh").h1 = { b = "A", x = 1000, y = 1000, z = 0, at = 0, you = { [W.key] = true } }
    ann.hh, ann.home = "h1", { b = "A", x = 1000, y = 1000, z = 0, q = 20, at = 0 }
    HN.House.touch()
    ben = far(FX, FY)
    ann.with = { [ben.id] = { n = "Ben X", f = "Ben", at = HN.Places.now() - 6000, x = 1000, y = 1000, tx = 1300, ty = 1000, why = "water", nb = 0, lv = 2, v = 60, away = true } }
    M.hour(ann.id)
    expect(ann.tv == nil, "living with you, she does not go off by herself")
    t = talk(p)
    expect(t.has("Go and look") ~= nil, "you can send her")
    a = t.say("Go and look")
    expect(ann.tv == nil, "(not while she still talks to you)")
    t.bye()
    expect(ann.tv ~= nil and ann.tv.why == "look" and ann.tv.x == 1300, "\"" .. tostring(a) .. "\", and off she goes")
    T.over(ann)
    expect(ann.tv ~= nil, "and is not called back by living with you")
    -- with you: the two of you, by the map
    fresh(6)
    p = W.person{ x = 1001.5, y = 1000.5, with = W.you, old = true }
    ann, ben = p.rec, far(FX, FY)
    ann.with = { [ben.id] = { n = "Ben X", f = "Ben", at = HN.Places.now() - 1500, x = 1000, y = 1000, tx = 8159, ty = 11661, why = "water", nb = 0, lv = 1, v = 20, away = true } }
    local marked = nil
    HN.Word.markHook = function(k, x, y) marked = { k, x, y } end
    t = talk(p)
    a = t.say("Show me on the map")
    expect(marked ~= nil and marked[2] == 8159 and string.find(a, "Rosewood", 1, true) ~= nil, "together: \"" .. tostring(a) .. "\", and it is on your map")
    t.bye()
    sound()
end

---------------------------------------------------------------------------
-- a face
---------------------------------------------------------------------------
TESTS.face = function()
    fresh(7)
    HN.Mood.testing = false
    local ben = far(FX, FY)
    ben.first, ben.skin = "Ben", "SKIN9"
    ben.told = { [W.key] = true }
    S.remove(ben.id)
    local e = M.fell(ben, 1010, 1000, 0)
    e.at = e.at - 100
    corpse(1010, 1000, "SKIN9").md.HNDead = "n999" -- (an old mark of somebody long gone: the game uses its bodies again)
    W.you.x = 990.5
    local close, met, none = W.person{ x = 1005.5, y = 1003.5 }, W.person{ x = 1006.5, y = 996.5 }, W.person{ x = 1007.5, y = 1001.5 }
    close.rec.with = { [ben.id] = { n = "Ben X", f = "Ben", at = 0, x = 1000, y = 1000, nb = 0, lv = 1, v = 9, away = true } }
    for _ = 1, 6 do Gr.deed(close.rec, ben.id, "saved") end
    met.rec.met = { [ben.id] = { f = 0, l = 0, n = 2 } }
    local near, there = 99, nil
    W.run(14, function()
        local d = math.sqrt(HN.dist2(close.s.x, close.s.y, 1010.5, 1000.5))
        if close.st.goal ~= nil and close.st.goal.name == "farewell" then near = math.min(near, d) end
        if close.st.goal ~= nil and close.st.goal.there ~= nil then there = true end
    end)
    expect(gone(close.rec, ben.id) ~= nil and close.rec.with[ben.id] == nil and close.rec.grief ~= nil, "she comes by, and knows him")
    expect(near < 2.6 and there, "goes over, and stands there (" .. near .. ")")
    expect(W.heard("missed_body", close.id) ~= nil, "and says something")
    W.run(14)
    expect(close.st.goal == nil or close.st.goal.name ~= "farewell", "then goes on with her life")
    expect(W.heard("missed_knew", met.id) ~= nil and met.st.goal == nil and met.rec.grief == nil, "one who only met him says who that was")
    expect(gone(none.rec, ben.id) == nil and W.heard("missed_knew", none.id) == nil and W.heard("missed_body", none.id) == nil, "a stranger sees a dead man")
    local n = 0
    for _, s in ipairs(W.said) do if string.find(s.key, "missed_", 1, true) then n = n + 1 end end
    expect(n == 2, "each of them once (" .. n .. ")")
    expect(M.book(W.key).dead[ben.id] == nil, "you were not near enough to know")
    W.you.x = 1006.5
    W.run(4)
    expect(M.book(W.key).dead[ben.id] ~= nil, "now you have seen him, and can tell whoever waits")
    -- the body is gone: buried, or carried off
    corpses[1] = nil
    W.person{ x = 1009.5, y = 1002.5 }.rec.met = { [ben.id] = { f = 0, l = 0, n = 2 } }
    W.run(14)
    expect(#M.fallen() == 0, "a body that is gone is off the list")
    sound()
    -- behind a wall
    fresh(8)
    ben = far(FX, FY)
    ben.skin = "SKIN9"
    S.remove(ben.id)
    M.fell(ben, 1010, 1000, 0)
    corpse(1010, 1000, "SKIN9")
    for y = 980, 1020 do G.wall(1008, y, 1009, y) end
    local p = W.person{ x = 1006.5, y = 1000.5 }
    p.rec.met = { [ben.id] = { f = 0, l = 0, n = 2 } }
    W.run(8)
    expect(W.heard("missed_knew", p.id) == nil, "nobody knows a face through a wall")
    -- somebody dies in front of you: it lies there for others
    fresh(9)
    local q = W.person{ x = 1004.5, y = 1000.5 }
    HN.Talk.knowName(q.rec, W.player)
    dies(q.rec)
    expect(#M.fallen() == 1 and M.fallen()[1].id == q.id and M.fallen()[1].x == 1004, "whoever dies here lies here")
    expect(M.book(W.key).dead[q.id] ~= nil, "and you saw it")
    clock(24 * 21)
    M.tidy()
    expect(#M.fallen() == 0, "three weeks later nobody would know them")
    sound()
end

---------------------------------------------------------------------------
-- somebody is bitten
---------------------------------------------------------------------------
local function bite(rec, kind)
    HN.Health.wound(rec, 3, kind or "bi", HN.Health.now(), nil, "a zombie")
    HN.Health.zombieWound(rec, kind or "bi", HN.Health.now(), function() return 0 end)
    if rec.inf ~= nil then rec.inf.d = 60 end -- (sixty hours, whatever the dice say)
    HN.Health.overall = function(x) return x.hp9 or 100 end -- (the wound itself is not what this is about)
end
local function bhours(rec, n, fn)
    for h = 1, n do
        clock(1) rest()
        HN.Bitten.hour(rec.id)
        if fn ~= nil and fn() then return h end
    end
    return n
end
local WARM = { trust = 80, kindness = 80, honesty = 90, caution = 30, loyalty = 80 }
TESTS.bitten = function()
    fresh(20)
    local Bi = HN.Bitten
    local ben, ann = far(FX, FY, WARM, "h1"), far(FX, FY, WARM, "h1")
    for _ = 1, 3 do Gr.deed(ben, ann.id, "saved") Gr.deed(ann, ben.id, "saved") end
    bite(ben)
    expect(ben.inf ~= nil and ben.bite ~= nil and ben.bite.sure and Bi.of(ben) ~= nil, "a bite, and he knows what it is")
    local n = bhours(ben, 30, function() return Bi.knows(ann, ben) end)
    expect(n <= 3 and ben.bite.told[ann.id].how == "told", "honest, and fond of her: he tells her (after " .. n .. " hours)")
    expect(ben.bite.told[ann.id].v == "stay", "and she stands by him")
    local ok, why = pcall(serialize, ben, "")
    expect(ok, "it can be saved (" .. tostring(why) .. ")")
    local m1, m2, m3 = far(FX, FY + 300, WARM, "h9"), far(FX, FY + 300, WARM, "h9"), far(FX, FY + 300, WARM, "h9")
    for _ = 1, 3 do Gr.deed(m1, m2.id, "saved") end
    Gr.deed(m1, m3.id, "saved")
    bite(m1)
    bhours(m1, 1)
    expect(Bi.knows(m2, m1) and not Bi.knows(m3, m1), "one at a time, and the closest first")
    -- one who hides it
    local sly, cat = far(FX, FY + 500, { honesty = 10, trust = 20, caution = 90, pride = 80 }, "h2"), far(FX, FY + 500, nil, "h2")
    bite(sly)
    bhours(sly, 20)
    expect(not Bi.knows(cat, sly) and sly.bite.hid[cat.id], "one who is neither honest nor trusting says nothing")
    local held = Gr.level(cat, sly.id)
    n = bhours(sly, 60, function() return Bi.knows(cat, sly) end)
    expect(Bi.knows(cat, sly) and sly.bite.told[cat.id].how ~= "saw" and HN.Health.sick(sly) <= 0.8, "in the end it shows (" .. sly.bite.told[cat.id].how .. ")")
    expect(sly.bite.told[cat.id].how == "told" or Gr.level(cat, sly.id) > held, "and to have been kept in the dark is held against them")
    -- a scratch
    local dan = far(FX, FY + 1000, WARM, "h3")
    local eve = far(FX, FY + 1000, WARM, "h3")
    bite(dan, "sc")
    expect(dan.bite ~= nil and not dan.bite.sure and Bi.of(dan) == nil, "a scratch: nobody can know")
    bhours(dan, 10)
    expect(not Bi.knows(eve, dan) and next(dan.bite.hid) == nil, "so there is nothing to tell, and nothing kept back")
    bhours(dan, 10)
    expect(dan.bite.sure == true, "until the fever")
    -- a world without the infection
    local was = SandboxVars
    SandboxVars = { ZombieLore = { Transmission = 4, Mortality = 5 } }
    local fay = far(FX, FY + 1500, nil, "h4")
    HN.Health.wound(fay, 3, "bi", HN.Health.now(), nil, "a zombie")
    HN.Health.zombieWound(fay, "bi", HN.Health.now(), function() return 0 end)
    SandboxVars = was
    expect(fay.bite == nil, "a world where bites don't kill: a wound like any other")
    -- not of one mind
    local x = far(FX, FY + 2000, nil, "h5")
    local four = {
        stay = far(FX, FY + 2000, { kindness = 90, loyalty = 90 }, "h5"),
        apart = far(FX, FY + 2000, { caution = 95, nerve = 25, loyalty = 30 }, "h5"),
        gone = far(FX, FY + 2000, { kindness = 10, caution = 70, loyalty = 20, trust = 10 }, "h5"),
        over = far(FX, FY + 2000, { nerve = 98, kindness = 45, loyalty = 25 }, "h5"),
    }
    bite(x)
    for _, k in ipairs({ "stay", "apart", "gone", "over" }) do
        Bi.learn(four[k], x, "told")
        expect(x.bite.told[four[k].id].v == k, "one " .. k .. " (" .. x.bite.told[four[k].id].v .. ")")
    end
    -- what comes of it
    bhours(x, 2)
    expect(x.bite.want[four.gone.id] == true and not x.bite.want[four.stay.id] and Gr.level(x, four.gone.id) > 0, "the one tells them to go, and is not loved for it")
    expect(Gr.goodLevel(x, four.stay.id) > 0, "the other sits with them")
    HN.Bitten.OFF = 999
    n = bhours(x, 40, function() return four.gone.hh ~= "h5" end)
    expect(four.gone.hh == nil and n >= 7, "nothing comes of it, and after " .. (n + 2) .. " hours that one moves out")
    expect(four.stay.hh == "h5", "the one who stands by them does not")
    HN.Bitten.OFF = 30
    -- word goes round; and one who is asked to keep it does
    fresh(21)
    Bi = HN.Bitten
    local a, b, c = far(FX, FY, { honesty = 20 }, "h1"), far(FX, FY, { kindness = 40 }, "h1"), far(FX, FY, nil, "h1")
    bite(a)
    a.pe.honesty = 0 a.pe.caution = 100 a.pe.pride = 100
    Bi.learn(b, a, "tended")
    expect(not Bi.keeps(b, a) or a.bite.told[b.id].v == "stay", "(one knows)")
    bhours(a, 3)
    expect(a.bite.told[c.id] ~= nil and a.bite.told[c.id].how == "heard", "the other hears it from the one who knows")
    -- goodbye, and what they can use
    fresh(22)
    Bi = HN.Bitten
    a, b = far(FX, FY, WARM, "h1"), far(FX, FY, WARM, "h1")
    for _ = 1, 3 do Gr.deed(a, b.id, "saved") Gr.deed(b, a.id, "saved") end
    for _ = 1, 2 do HN.Carry.put(a, HN.Carry.read(instanceItem("Base.Bandage"))) end
    bite(a)
    HN.Bitten.OFF = 999
    local had = #b.inv
    n = bhours(a, 50, function() return a.bite.bye ~= nil end)
    expect(a.bite.bye == b.id and #b.inv > had and HN.Health.sick(a) >= 0.55, "past the half of it he says goodbye to her, and gives her what he has")
    -- off, by themselves
    HN.Bitten.OFF = 30
    a.pe.nerve, a.pe.kindness, a.pe.loner = 90, 95, 80
    b.gr = nil
    a.gr = nil
    a.bite.told[b.id].v = "over"
    a.bite.told[b.id].again = true
    M.hour(b.id)
    while timeOfDay < 8 or timeOfDay >= 10 do clock(1) end
    for _ = 1, 10 do rest() HN.Bitten.hour(a.id) clock(1) end
    expect(not a.bite.off, "not by day, with everybody looking on")
    n = bhours(a, 24, function() return a.bite.off end)
    expect(a.bite.off and (timeOfDay >= 21 or timeOfDay < 5), "sick, and one of them ready to do it: in the night he goes, so that nobody has to")
    expect(a.tv ~= nil and a.tv.off and a.hh == nil and HN.dist2(a.tv.x, a.tv.y, FX, FY) > 100 * 100, "a long way off")
    local note = nil
    for _, t in ipairs(HN.Trace.list()) do if t.k == "note" then note = t end end
    expect(note ~= nil and string.find(note.text, a.first, 1, true) ~= nil and note.x == FX, "a note is left at home: \"" .. tostring(note and string.gsub(note.text, "\n", " ")) .. "\"")
    T.over(a)
    expect(a.tv ~= nil, "nothing calls him back")
    a.x = a.tv.x
    hours(b, 48, function() return b.with ~= nil and b.with[a.id] ~= nil and (b.with[a.id].lv or 0) >= 1 end)
    expect(b.with[a.id] ~= nil and b.with[a.id].lv >= 1, "and she worries about him all the same")
    sound()
end

TESTS.beside = function() -- in person
    fresh(23)
    local Bi = HN.Bitten
    HN.Chat.ON = false
    local x = W.person{ x = 1004.5, y = 1000.5, with = W.you, old = true }
    local kind = W.person{ x = 1003.5, y = 1005.5, with = W.you, old = true, pe = { kindness = 90, loyalty = 90 } }
    local shy = W.person{ x = 1005.5, y = 1001.5, with = W.you, old = true, pe = { caution = 95, nerve = 25, loyalty = 20 } }
    HN.Order.busy = function() return false end
    W.run(16) -- (you stand about, and so do they)
    bite(x.rec)
    expect(Bi.knows(shy.rec, x.rec) and x.rec.bite.told[shy.id].how == "saw", "one beside him saw it happen")
    if not Bi.knows(kind.rec, x.rec) then Bi.learn(kind.rec, x.rec, "told") end
    expect(x.rec.bite.told[kind.id].v == "stay" and x.rec.bite.told[shy.id].v == "apart", "(" .. x.rec.bite.told[kind.id].v .. ", " .. x.rec.bite.told[shy.id].v .. ")")
    shy.s.x, shy.s.y = x.s.x + 1.5, x.s.y
    local d0, sat, clear = W.away(shy, x), false, 0
    W.run(30, function() if kind.st.goal ~= nil and kind.st.goal.name == "sitwith" and kind.st.goal.there ~= nil then sat = true end clear = math.max(clear, W.away(shy, x)) end)
    expect(sat and W.heard("bitten_sit", kind.id) ~= nil, "the one who stands by him goes over and sits with him")
    expect(clear > d0 + 1.5, "the careful one moves off (" .. d0 .. " to " .. clear .. " tiles)")
    -- the wound seen to
    local d = far(FX, FY)
    HN.Treat.apply = function() return "bandaged" end
    HN.Tend.done(x.id, { i = 3, kind = "bandage" }, {}, W.key, "you", "you")
    expect(x.rec.bite.told[W.key] ~= nil and x.rec.bite.told[W.key].how == "seen", "who sees to the wound sees what it is")
    -- aloud
    local function aloud(name, p, q)
        for _, t in ipairs(HN.Chat.topics) do
            if t.name == name then
                local pr = { a = p.id, b = q.id, ra = p.rec, rb = q.rec, sa = p.st, sb = q.st }
                local v, it = t.find(pr)
                if v == nil then return nil end
                local l = HN.Chat.compose(pr, t, it)
                return HN.Talk.text(l[#l - 1].l.key, l[#l - 1].l.args), HN.Talk.text(l[#l].l.key, l[#l].l.args)
            end
        end
    end
    local new = W.person{ x = 1003.5, y = 1003.5, with = W.you, old = true }
    expect(aloud("bitten", x, new) == nil, "(he has not made up his mind to tell the new one)")
    x.rec.bite.say = new.id
    local q, a = aloud("bitten", x, new)
    expect(q ~= nil and x.rec.bite.told[new.id].how == "told" and not string.find(q .. a, "IGUI", 1, true), "\"" .. tostring(q) .. "\" - \"" .. tostring(a) .. "\"")
    local last = W.person{ x = 1003.5, y = 1004.5, with = W.you, old = true }
    q, a = aloud("bitetale", shy, last)
    expect(q ~= nil and x.rec.bite.told[last.id].how == "heard" and string.find(q, x.rec.first, 1, true) ~= nil, "\"" .. tostring(q) .. "\" - \"" .. tostring(a) .. "\"")
    expect(aloud("bitetale", shy, last) == nil, "told once")
    x.rec.bite.told[last.id].v, x.rec.bite.told[last.id].at = "gone", HN.Places.now() - 100
    q, a = aloud("biteout", last, x)
    expect(q ~= nil and x.rec.bite.want[last.id], "\"" .. tostring(q) .. "\" - \"" .. tostring(a) .. "\"")
    sound()
end

TESTS.biteyou = function()
    fresh(24)
    local Bi = HN.Bitten
    local x = W.person{ x = 1001.5, y = 1000.5, with = W.you, old = true, pe = WARM }
    bite(x.rec)
    worldHours = worldHours + 4 timeOfDay = HN.mod(worldHours, 24)
    local id = HN.Thread.raise(HN.Thread.context(x.id, x.rec, x.st, x.body, W.player))
    expect(id == "bitten.tell", "somebody of yours comes to tell you (" .. tostring(id) .. ")")
    local t = talk(x)
    expect(t.why == nil and x.rec.bite.told[W.key] ~= nil and t.has("anybody else know") ~= nil, "\"" .. tostring(t.line()) .. "\"")
    local a = t.say("anybody else know")
    expect(a ~= nil, "\"" .. tostring(a) .. "\" (nobody does)")
    t.bye()
    id = HN.Thread.raise(HN.Thread.context(x.id, x.rec, x.st, x.body, W.player))
    expect(id ~= "bitten.tell", "once is enough")
    -- what was written before knows it, too
    x.rec.pe.trust, x.rec.gr = 0, nil
    local c = HN.Thread.context(x.id, x.rec, x.st, x.body, W.player)
    expect(HN.Thread.fact(c, "bitten.open") == true, "having told you, they do not deny it when you ask")
    x.rec.pe.trust = 80
    for _ = 1, 5 do Gr.deed(x.rec, W.key, "saved") end
    -- they ask you
    x.rec.inf.at = HN.Health.now() - 32 * 60
    id = HN.Thread.raise(HN.Thread.context(x.id, x.rec, x.st, x.body, W.player))
    expect(id == "bitten.asks", "later they ask something of you (" .. tostring(id) .. ")")
    t = talk(x)
    a = t.say("I promise you")
    expect(x.rec.bite.yes == W.key, "\"" .. tostring(a) .. "\": you have said yes")
    t.bye()
    x.rec.tk = nil
    expect(HN.Thread.fact(HN.Thread.context(x.id, x.rec, x.st, x.body, W.player), "bitten.asks") == false, "and are not asked again")
    -- another of yours tells you of him
    local y = W.person{ x = 1002.5, y = 1002.5, with = W.you, old = true, pe = { kindness = 5, caution = 80, loyalty = 10, trust = 60 } }
    x.rec.bite.told[W.key] = nil
    Bi.learn(y.rec, x.rec, "saw")
    x.rec.bite.told[y.id].v = "gone"
    x.s.x = 1010
    id = HN.Thread.raise(HN.Thread.context(y.id, y.rec, y.st, y.body, W.player))
    expect(id == "bitten.other", "somebody else comes to you about it (" .. tostring(id) .. ")")
    t = talk(y)
    expect(string.find(t.line(), x.rec.first, 1, true) ~= nil and x.rec.bite.told[W.key].how == "heard", "\"" .. tostring(t.line()) .. "\"")
    local g0 = Gr.level(y.rec, W.key)
    a = t.say("To the end")
    expect(a ~= nil and Gr.level(y.rec, W.key) > g0, "you say he stays: \"" .. tostring(a) .. "\"")
    t.bye()
    -- you send him away; one who loves him goes too
    local z = W.person{ x = 1003.5, y = 1003.5, with = W.you, old = false, pe = { kindness = 90, loyalty = 95 } }
    for _ = 1, 6 do Gr.deed(z.rec, x.id, "saved") end
    Bi.learn(z.rec, x.rec, "told")
    x.rec.bite.told[W.key] = { at = HN.Places.now(), how = "told" }
    y.s.x = 1012
    t = talk(x)
    HN.Talk.bring(x.id, "bitten.go")
    a = t.say("You have to go now")
    expect(x.rec.party ~= nil, "(not before the talk is over)")
    t.bye()
    expect(x.rec.party == nil and x.rec.tv ~= nil and x.rec.tv.off and x.rec.bite.off, "\"" .. tostring(a) .. "\", and he goes")
    expect(z.rec.party ~= nil and z.rec.party.w == x.id and Gr.level(z.rec, W.key) > 0, "one who loves him goes along, and has not forgotten who said it")
    expect(y.rec.party ~= nil and y.rec.party.w == W.key, "one who wanted him gone stays")
    sound()
end

---------------------------------------------------------------------------
-- you are bitten
---------------------------------------------------------------------------
local you9 = nil
local function yourBody() -- the player's wounds, as far as a bite goes; and what is kept with the character
    you9 = { n = 0, inf = false, ill = 0, md = {} }
    local own = W.player.__methods.getBodyDamage
    W.player.__methods.getBodyDamage = function(...)
        local bd = own(...)
        bd.__methods.getNumPartsBitten = function() return you9.n end
        bd.__methods.isInfected = function() return you9.inf end
        bd.__methods.getApparentInfectionLevel = function() return you9.ill * 100 end
        return bd
    end
    W.player.__methods.getModData = function() return you9.md end
    W.player.__methods.getDescriptor = function() return H.java("SurvivorDesc", { getForename = function() return "Rita" end }) end
    W.player.__methods.getVehicle = function() return nil end
end
TESTS.youbit = function()
    fresh(40)
    yourBody()
    local Y = HN.YouBit
    HN.Chat.ON = false
    local kind = W.person{ x = 1003.5, y = 1000.5, with = W.you, old = true, pe = { kindness = 95, loyalty = 95, nerve = 70 } }
    local shy = W.person{ x = 1001.8, y = 1000.5, with = W.you, old = true, pe = { caution = 95, nerve = 25, loyalty = 20 } }
    local off = W.person{ x = 1000.5, y = 1012.5, with = W.you, old = true, pe = { kindness = 5, caution = 80, loyalty = 10, trust = 60 } }
    HN.Order.busy = function() return false end
    W.run(4)
    expect(Y.of() == nil and you9.md.HumanNatureBit == nil, "not bitten: nothing is kept")
    shy.rec.gr, off.rec.gr = nil, nil -- (no great friends of yours)
    off.s.x, off.s.y = 1000.5, 1012.5
    -- a world without the infection
    SandboxVars = SandboxVars or {}
    local lore = SandboxVars.ZombieLore
    SandboxVars.ZombieLore = { Transmission = 4 }
    you9.n = 1
    Y.look(HN.now())
    expect(Y.of() == nil, "where nobody dies of a bite, nobody makes anything of it")
    SandboxVars.ZombieLore = lore
    -- it happens
    Y.look(HN.now())
    local D = Y.of()
    expect(D ~= nil and D.told[kind.id] ~= nil and D.told[kind.id].how == "saw" and D.told[shy.id] ~= nil and D.told[off.id] == nil, "those beside you saw it; the one a dozen steps off did not")
    expect(W.heard("youbit_saw") ~= nil, "and it is said there and then")
    expect(D.told[kind.id].v == "stay" and D.told[shy.id].v == "apart", "(" .. D.told[kind.id].v .. ", " .. D.told[shy.id].v .. ")")
    serialize(you9.md, "ModData")
    local n0 = Y.count.told
    Y.look(HN.now()) Y.look(HN.now())
    expect(Y.count.told == n0 and Y.count.bites == 1, "one bite is one bite")
    -- what you can watch
    HN.WalkUp.ON = false
    local d0, sat, clear = W.away(shy, W.you), false, 0
    W.run(40, function() if kind.st.goal ~= nil and kind.st.goal.name == "sitwith" and kind.st.goal.there ~= nil then sat = true end clear = math.max(clear, W.away(shy, W.you)) end)
    expect(sat and W.heard("bitten_sit", kind.id) ~= nil, "you stand still, and the one who stands by you comes and sits with you")
    expect(clear > d0 + 1.5, "the careful one steps back (" .. d0 .. " to " .. clear .. " tiles)")
    local k0, k1 = HN.Bitten.beside(kind.rec, kind.st)
    expect(k0 == W.player and k1.you == true, "(it is you they are with)")
    local px = W.you.x
    W.you.x = px + 3
    Y.look(HN.now())
    expect(HN.Bitten.beside(kind.rec, kind.st) == nil, "on the move, nobody comes to sit with you")
    W.you.x = px
    -- they come to you with it
    worldHours = worldHours + 0.2
    local function ctx(p) return HN.Thread.context(p.id, p.rec, p.st, p.body, W.player) end
    local function raised(p) return (HN.Thread.raise(ctx(p))) end
    expect(raised(kind) == "youbit.brings", "somebody who saw it comes to you with it (" .. tostring(raised(kind)) .. ")")
    local t = talk(kind)
    expect(t.why == nil and D.told[kind.id].said ~= nil, "\"" .. tostring(t.line()) .. "\"")
    local a = t.say("get up again")
    expect(a ~= nil and D.told[kind.id].yes == true, "you ask for a promise: \"" .. tostring(a) .. "\"")
    t.bye()
    expect(raised(kind) ~= "youbit.brings", "once is enough")
    -- told
    expect(HN.Thread.fact(ctx(off), "you.bitten") and not HN.Thread.fact(ctx(off), "youbit.knows"), "one does not know")
    D.lied[off.id] = nil
    t = talk(off)
    HN.Talk.bring(off.id, "youbit.tell")
    a = t.line()
    expect(D.told[off.id] ~= nil and D.told[off.id].how == "told" and D.told[off.id].v == "gone" and D.told[off.id].said ~= nil, "you tell the third: \"" .. tostring(a) .. "\"")
    a = t.say("Keep it to yourself")
    expect(a ~= nil and D.told[off.id].keep == nil, "asked to keep quiet, one like that won't: \"" .. tostring(a) .. "\"")
    t.bye()
    -- and goes, when it is time: not at once, and not where you can't see it
    off.s.x, off.s.y = 1004.5, 1000.5
    Y.hour(off.id)
    expect(off.rec.party ~= nil, "not at once")
    D.told[off.id].til = HN.Places.now() + 1440
    worldHours = worldHours + 8
    Y.hour(off.id)
    expect(off.rec.party ~= nil, "a day you asked for is a day")
    D.told[off.id].til = nil
    off.s.x = 1040
    Y.hour(off.id)
    expect(off.rec.party ~= nil, "nobody slips off where you do not see it")
    off.s.x = 1004.5
    Y.hour(off.id)
    expect(off.rec.party == nil and D.told[off.id].left and W.heard("youbit_igo", off.id) ~= nil, "then they go, and say so")
    expect(kind.rec.party ~= nil and shy.rec.party ~= nil, "the others stay")
    Y.hour(kind.id) Y.hour(shy.id)
    expect(kind.rec.party ~= nil and shy.rec.party ~= nil, "whatever the hour")
    sound()
    -- a lie, and what comes of it
    fresh(41)
    yourBody()
    Y = HN.YouBit
    HN.Chat.ON = false
    local x = W.person{ x = 1010.5, y = 1000.5, with = W.you, old = true, pe = { honesty = 80 } }
    local y = W.person{ x = 1010.5, y = 1003.5, with = W.you, old = true }
    you9.n, you9.inf = 1, true
    UNSEEN9 = true
    Y.look(HN.now())
    D = Y.of()
    expect(D.told[x.id] == nil, "nobody was near")
    HN.Thread.effects["youbit"](ctx(x), "lie")
    local row = { does = { { "youbit", "lie" } } }
    expect(D.lied[x.id] ~= nil and HN.Thread.lieHook(ctx(x), row) == true, "\"only a scratch\" is a lie, and marked as one")
    you9.ill = 0.3
    x.s.x, x.s.y = 1002.5, 1000.5
    Y.hour(x.id)
    expect(D.told[x.id] == nil, "a little pale: nothing to see")
    you9.ill = 0.65
    x.s.x = 1030
    Y.hour(x.id)
    expect(D.told[x.id] == nil, "far off, they can't see how you look")
    x.s.x = 1002.5
    local g0 = Gr.level(x.rec, W.key)
    Y.hour(x.id)
    expect(D.told[x.id] ~= nil and D.told[x.id].how == "ill" and D.told[x.id].lied and Gr.level(x.rec, W.key) > g0 and W.heard("youbit_ill", x.id) ~= nil, "beside you they see it, and that you lied")
    worldHours = worldHours + 0.2
    t = talk(x)
    expect(string.find(string.lower(tostring(t.line())), "scratch", 1, true) ~= nil or string.find(tostring(t.line()), "lied", 1, true) ~= nil or string.find(tostring(t.line()), "truth", 1, true) ~= nil, "\"" .. tostring(t.line()) .. "\"")
    a = t.say("I should have told you")
    expect(a ~= nil, "\"" .. tostring(a) .. "\"")
    t.bye()
    -- from one to the other: your name, not "you"
    for _, tp in ipairs(HN.Chat.topics) do
        if tp.name == "youbitten" then
            local pr = { a = x.id, b = y.id, ra = x.rec, rb = y.rec, sa = x.st, sb = y.st }
            D.told[x.id].keep = true
            expect(tp.find(pr) == nil, "asked to keep it to themselves, they do")
            D.told[x.id].keep, x.rec.pe.loyalty = nil, 30
            local v, it = tp.find(pr)
            local l = HN.Chat.compose(pr, tp, it)
            local q = HN.Talk.text(l[#l - 1].l.key, l[#l - 1].l.args)
            expect(v ~= nil and string.find(q, "Rita", 1, true) ~= nil and D.told[y.id] ~= nil and D.told[y.id].how == "heard", "\"" .. q .. "\"")
            expect(tp.find(pr) == nil, "told once")
        end
    end
    -- far from you, at home, it goes round by itself
    local far1, far2 = far(FX, FY, nil, "h9"), far(FX + 2, FY, nil, "h9")
    S.houses("hh").h9.you = { [W.key] = true }
    HN.House.touch()
    Y.learn(far1, "told")
    far1.pe.loyalty, far1.pe.honesty = 40, 60
    Y.hour(far1.id)
    expect(D.told[far2.id] == nil, "not in the same breath")
    clock(2)
    Y.hour(far1.id)
    expect(D.told[far2.id] ~= nil and D.told[far2.id].how == "heard", "within the hour the house knows")
    -- the one who dresses it
    local z = W.person{ x = 1009.5, y = 1009.5 }
    HN.Tend.doneHook(z.id, 1)
    expect(D.told[z.id] == nil, "a bandage on another wound tells them nothing")
    local part = H.java("BodyPart", { bitten = function() return true end, getBandageType = function() return nil end, getBandageLife = function() return 0 end, getIndex = function() return 2 end })
    local own = W.player.__methods.getBodyDamage
    W.player.__methods.getBodyDamage = function() local bd = own() bd.__methods.SetBandaged = function() end return bd end
    HN.Tend.ON_YOU.unbandage(W.player, part, {}, {})
    HN.Tend.doneHook(z.id, 1)
    expect(D.told[z.id] ~= nil and D.told[z.id].how == "tended", "whoever sees to the bite sees what it is")
    -- well again
    x.s.x, x.s.y = 1002.5, 1000.5
    you9.n = 0
    Y.look(HN.now())
    expect(Y.of() ~= nil, "the bite heals over, and it is still in you")
    you9.inf, you9.ill = false, 0
    x.st.talk = nil
    Y.look(HN.now())
    expect(Y.of() == nil and W.heard("youbit_well", x.id) ~= nil, "cured: forgotten, and somebody is glad of it")
    expect(HN.Thread.fact(ctx(x), "you.bitten") == false and HN.Thread.fact(ctx(x), "youbit.stay") == false and Y.hour(x.id) == nil, "and nothing is left to talk about")
    -- another character
    you9.n = 1
    Y.look(HN.now())
    you9.md = {}
    you9.n = 0
    Y.look(HN.now())
    expect(Y.of() == nil, "a new character is not the bitten one")
    -- what a second pair of eyes found
    fresh(43)
    yourBody()
    Y = HN.YouBit
    HN.Chat.ON = false
    local function lines(p) return (string.gsub(tostring(p.line()), "[\r\n]", " ")) end
    local s1 = W.person{ x = 1030.5, y = 1000.5, pe = { kindness = 95, loyalty = 95 } }
    local m1 = W.person{ x = 1030.5, y = 1010.5, with = W.you, old = true, pe = { kindness = 5, caution = 80, loyalty = 10, trust = 60 } }
    local m2 = W.person{ x = 1030.5, y = 1014.5, with = W.you, old = true, pe = { kindness = 5, caution = 80, loyalty = 10, trust = 60 } }
    m1.rec.gr, m2.rec.gr = nil, nil
    you9.n, you9.inf = 1, true
    Y.look(HN.now())
    D = Y.of()
    -- somebody you don't know
    t = talk(s1)
    HN.Talk.bring(s1.id, "youbit.tell")
    expect(D.told[s1.id] ~= nil and t.has("get up again") == nil and t.has("Look after") == nil and not HN.Thread.fact(ctx(s1), "youbit.ours"), "a stranger swears nothing: \"" .. lines(t) .. "\"")
    local said9 = HN.Talk.view(s1.id) ~= nil and HN.Talk.view(s1.id).line or ""
    expect(string.find(tostring(said9), "strangekind", 1, true) ~= nil, "(" .. tostring(said9) .. ")")
    t.bye()
    -- one who wants to go, told by you: the same choices as if they had found out
    t = talk(m1)
    HN.Talk.bring(m1.id, "youbit.tell")
    expect(D.told[m1.id].v == "gone" and t.has("one more day") ~= nil and t.has("Then go") ~= nil and t.has("Look after") == nil and t.has("get up again") == nil, "one who can't stay: you can let them go or ask for a day, and nothing that makes no sense")
    a = t.say("one more day")
    expect(a ~= nil and D.told[m1.id].til ~= nil and HN.Thread.fact(ctx(m1), "youbit.day"), "\"" .. tostring(a) .. "\", once")
    t.bye()
    -- one you lied to: that first, then what they mean to do
    HN.Thread.effects["youbit"](ctx(m2), "lie")
    Y.learn(m2.rec, "saw")
    worldHours = worldHours + 0.2
    t = talk(m2)
    expect(string.find(tostring((HN.Talk.view(m2.id) or {}).line), "caught", 1, true) ~= nil and t.has("Then go") == nil, "\"" .. lines(t) .. "\"")
    a = t.say("what happens now")
    expect(a ~= nil and string.find(tostring(HN.Talk.view(m2.id).line), "knowgone", 1, true) ~= nil and t.has("Then go") ~= nil, "then: \"" .. tostring(a) .. "\"")
    t.bye()
    expect(raised(m1) ~= "youbit.brings", "(told by you: they do not come to you with it)")
    D.told[m1.id].said = nil
    expect(raised(m1) ~= "youbit.brings", "(whatever became of that talk)")
    D.told[m1.id].said = HN.Places.now()
    -- it looks different later: only somebody who changed their mind comes again
    D.told[m1.id].v, D.told[m1.id].til = "apart", nil
    you9.ill = 0.75
    local w0 = HN.Bitten.weigh
    HN.Bitten.weigh = function() return "apart", 5 end
    Y.hour(m1.id)
    expect(D.told[m1.id].again and D.told[m1.id].said ~= nil and raised(m1) ~= "youbit.brings", "you told them, and they think as they did: nothing more to say about it")
    D.told[m1.id].again = nil
    HN.Bitten.weigh = function() return "stay", 5 end
    Y.hour(m1.id)
    HN.Bitten.weigh = w0
    expect(raised(m1) == "youbit.brings", "another mind: they come to you")
    t = talk(m1)
    expect(string.find(tostring((HN.Talk.view(m1.id) or {}).line), "turnstay", 1, true) ~= nil, "\"" .. lines(t) .. "\"")
    t.bye()
    -- nobody says that they are going who can't
    you9.ill = 0
    local m3 = W.person{ x = 1030.5, y = 1016.5, with = W.you, old = true, pe = { kindness = 5, caution = 80, loyalty = 10, trust = 60 } }
    m3.rec.gr = nil
    expect(Y.leaves(m3.rec, 2) == true, "with nobody to stay for, they would")
    for _ = 1, 8 do Gr.deed(m3.rec, m2.id, "saved") end
    expect(Y.leaves(m3.rec, 2) == false and Y.view(m3.rec) ~= "gone", "with somebody dear here they won't, and don't say so (" .. tostring(Y.view(m3.rec)) .. ")")
    -- asked to your face, the wound bound or not
    local lie9, seen9 = 0, 0
    local hurt9 = HN.Tend.youHurt
    for _, bound in ipairs({ true, false }) do
        for _, step in ipairs({ { "meeting.bitten", "you" }, { "telling.bite", "start" }, { "telling.bite", "nothing" } }) do
            HN.Tend.youHurt = function() if bound then return nil, 0 end return "hurt", 10 end
            local s9 = W.person{ x = 1030.5, y = 1020.5 + #W.folk, pe = { trust = 50 } }
            local _, _, picks = HN.Thread.enter(ctx(s9), step[1], step[2], "terse")
            for _, k in ipairs(picks or {}) do
                local q = HN.Talk.text(k.key, k.args)
                if string.find(q, "Not a mark", 1, true) or string.find(q, "scratch", 1, true) or string.find(q, "nothing", 1, true) or string.find(q, "glass", 1, true) or string.find(q, "Glass", 1, true) or string.find(q, "if it was a bite", 1, true) then
                    seen9 = seen9 + 1
                    if k.lie then lie9 = lie9 + 1 end
                end
            end
        end
    end
    HN.Tend.youHurt = hurt9
    expect(seen9 >= 8 and lie9 == seen9, "every way to deny it is marked as a lie (" .. lie9 .. " of " .. seen9 .. ")")
    for _, v in ipairs({ "stay", "apart", "gone", "over" }) do if HN.Thread.data.count["bitten.re" .. v] == nil or HN.Thread.data.count["bitten.tale" .. v] == nil then expect(false, "no words for " .. v) end end
    sound()
end

---------------------------------------------------------------------------
-- a friend gets up again
---------------------------------------------------------------------------
TESTS.turned = function()
    fresh(25)
    local Tu, F = HN.Turned, HN.Fight
    local x = W.person{ x = 1010.5, y = 1000.5 }
    HN.Talk.knowName(x.rec, W.player)
    x.rec.first, x.rec.last = "Ben", "X"
    bite(x.rec)
    x.rec.bite.yes = W.key
    local skin, outfit = x.rec.skin, x.rec.outfitId
    dies(x.rec)
    local c = corpse(1010, 1000, skin, outfit)
    RT.onCorpse(c.o)
    expect(#Tu.list() == 1 and Tu.list()[1].id == x.id and c.md.HNTurned == x.id and c.later, "bitten, dead, and set to rise: it is known who that will be")
    -- the body gets up: the game makes a zombie in his clothes, with the note
    local function rises(px, py, md, out, target)
        local z = W.zombie(px, py, target)
        z.md = md
        z.o.__methods.getPersistentOutfitID = function() return out end
        z.o.__methods.hasModData = function() return z.md ~= nil end
        z.o.__methods.getModData = function() z.md = z.md or {} return z.md end
        z.o.__methods.getAttackedBy = function() return z.by end
        return z
    end
    expect(Tu.who(rises(1030, 1000, nil, outfit).o) == nil, "another in the same clothes, while he still lies there, is not him")
    corpses[1] = nil
    local fond = W.person{ x = 1004.5, y = 1000.5, pe = { nerve = 50, kindness = 60, temper = 80 } }
    local hard = W.person{ x = 1004.5, y = 1002.5, pe = { nerve = 95, kindness = 30 } }
    local met = W.person{ x = 1004.5, y = 998.5 }
    local none = W.person{ x = 1003.5, y = 997.5 }
    for _, p in ipairs({ fond, hard }) do for _ = 1, 5 do Gr.deed(p.rec, x.id, "saved") end p.rec.with = { [x.id] = { n = "Ben X", f = "Ben", at = 0, x = 1000, y = 1000, nb = 0, away = true } } end
    met.rec.met = { [x.id] = { f = 0, l = 0, n = 2 } }
    local z = rises(1010.5, 1000.5, { HNTurned = x.id, HNDead = x.id }, outfit)
    expect(Tu.who(z.o) ~= nil and Tu.who(z.o).id == x.id, "he gets up, and it is him")
    expect(Tu.who(rises(1011, 1003, nil, outfit).o) == nil, "another in the same clothes beside him is not")
    expect(Tu.who(rises(1400, 1003, { HNTurned = x.id }, 0).o) ~= nil, "saved and loaded, the game has forgotten the clothes: the note is enough")
    HN.Stance.ON = false
    Tu.look(HN.now())
    expect(W.heard("turned_face", fond.id) ~= nil and gone(fond.rec, x.id) ~= nil and fond.rec.with[x.id] == nil, "a friend sees who that is, and knows now")
    expect(W.heard("turned_knew", met.id) ~= nil and met.rec.grief == nil, "one who only met him says his name")
    expect(none.rec.sawTurn == nil and W.heard("turned", none.id) == nil, "to a stranger it is one of the dead")
    local n = #W.said
    Tu.look(HN.now())
    expect(#W.said == n, "nobody says it twice")
    HN.Chase.chasing = function(o) return o == z.o and WHO or nil end
    WHO = fond.id
    local swung, shoved = nil, nil
    F.shove = function(_, rec) shoved = rec.id return true end
    fond.s.x = 1009.6
    expect(F.after(z.o, fond.body, fond.id) == true and F.swing(fond.body, fond.rec, fond.st, z.o) == true and shoved == fond.id, "he comes at her, and all she can do is push him off")
    fond.s.x = 1006.5
    expect(F.swing(fond.body, fond.rec, fond.st, z.o) == false and F.finishOff(fond.body, fond.rec, fond.st, z.o, 1, HN.now()) == false, "no blow, and no stamping on him")
    fond.s.x = 1004.5
    local ms = fond.st.cant.till - HN.now()
    expect(ms > 1500 and ms <= 12000, "for a moment (" .. math.floor(ms) .. " ms)")
    WHO = hard.id
    expect(hard.st.cant == nil and Tu.cant(hard.st, z.o) == false, "the hard one can")
    WHO = fond.id
    fond.st.cant.till = HN.now() - 1
    expect(Tu.cant(fond.st, z.o) == false and fond.st.cant == nil, "then she can, too")
    expect(M.book(W.key).dead[x.id] ~= nil, "you know it as well")
    Tu.look(HN.now())
    local tz, tn = Tu.near(1000, 1000, 0, W.key, 12, function() return true end)
    expect(tz ~= nil and tn == "Ben X", "and see the name when you point at him")
    -- you put him down, as you had promised
    z.by = W.player
    z.s.dead = true
    local good, bad = Gr.goodLevel(hard.rec, W.key), Gr.level(fond.rec, W.key)
    Tu.down(z.o)
    expect(Tu.last ~= nil and #Tu.list() == 0 and #M.fallen() == 1 and M.fallen()[1].x == 1010, "you put him down: he lies there, and is on his feet no more")
    expect(Gr.goodLevel(hard.rec, W.key) > good, "whoever loved him thanks you: he had asked you for it")
    -- without having been asked
    local e = M.fallen()[1]
    table.remove(M.fallen(), 1)
    e.o, e.out, e.yes, e.walk = RT.outfitKey(outfit), nil, nil, true
    Tu.add(e)
    local z2 = rises(1010.5, 1000.5, nil, outfit)
    e.x = 1200
    expect(Tu.who(z2.o) == nil, "one who got up far away is not looked for all over the county")
    e.x = 1010
    expect(Tu.who(z2.o) ~= nil and z2.md ~= nil and z2.md.HNTurned == x.id, "near where they were put, the clothes will do; and from then on it is the note")
    z2.by = W.player
    fond.rec.gr[W.key] = nil
    fond.rec.pe.temper, fond.rec.pe.nerve, fond.rec.pe.kindness = 95, 15, 30
    Tu.down(z2.o)
    expect(Gr.level(fond.rec, W.key) > bad and Gr.level(met.rec, W.key) == 0, "one of a hot temper cannot look at you, and nobody asks the others")
    for _, d in ipairs(W.dead) do d.s.dead, d.s.inWorld = true, false end
    for i = #G.zombieList, 1, -1 do G.zombieList[i] = nil end
    HN.Chase.chasing = function() return nil end
    W.run(30)
    expect(W.heard("turned_cant", fond.id) ~= nil or W.heard("turned_rest", hard.id) ~= nil, "they go over, and say something")
    sound()
end

---------------------------------------------------------------------------
-- "heard any news?"
---------------------------------------------------------------------------
TESTS.news = function()
    fresh(30)
    local He, Ne = HN.Heard, HN.News
    Ne.rollHook = function() return 0.99 end -- (no bending, for now)
    local p = W.person{ x = 1001.5, y = 1000.5, with = W.you, old = true }
    local ann = p.rec
    worldHours = 24 * 30 + 12
    local marks = {}
    HN.Word.markHook = function(k, x, y) marks[#marks + 1] = { k, x, y } end
    local function ask()
        ann.tk = nil
        local t = talk(p)
        HN.Talk.bring(p.id, "asking.news")
        return t
    end
    local t = ask()
    expect(t.has("How do you know") == nil and t.has("No news is good news") ~= nil, "with nothing to tell: \"" .. tostring(t.line()) .. "\"")
    t.bye()
    -- three things: one seen, one told, one off the radio
    Ne.note(ann, "thick", 8159, 11661, { n = 3 })
    local bob = far(FX, FY)
    bob.first = "Bob"
    Ne.hear(ann, { o = "z:1", k = "seen", x = 10754, y = 9926, at = HN.Places.now() - 30 * 60, who = "n77", wn = "Marlene Hart", sure = 1 }, bob.id)
    Ne.hear(ann, { o = "z:2", k = "hurt", x = 11654, y = 6864, at = HN.Places.now() - 100, who = "n78", wn = "Otis Bell", sure = 1, hops = 3 }, "radio")
    t = ask()
    local all, where = "", {}
    for i = 1, 3 do
        local l = t.line()
        all = all .. " | " .. tostring(l)
        local how = t.say("How do you know")
        where[i] = how
        if i < 3 then t.say("Anything else") end
    end
    expect(string.find(all, "Rosewood", 1, true) ~= nil and string.find(all, "Marlene Hart", 1, true) ~= nil and string.find(all, "Muldraugh", 1, true) ~= nil and string.find(all, "Otis Bell", 1, true) ~= nil, "asked on: " .. all)
    expect(not string.find(all .. table.concat(where), "IGUI", 1, true) and not string.find(all .. table.concat(where), "{", 1, true), "in words")
    local h = table.concat(where, " / ")
    expect(string.find(h, "Bob", 1, true) ~= nil, "and how they know it: " .. h)
    expect(#marks == 3 and marks[1][2] ~= nil, "each on your map (" .. #marks .. ")")
    t.say("I'll keep it in mind")
    t.bye()
    t = ask()
    local v = t.view()
    expect(string.find(v.line, "heard_all", 1, true) ~= nil and t.has("How do you know") == nil, "asked again: \"" .. tostring(t.line()) .. "\"")
    t.bye()
    expect(HN.Air.topic(ann, W.key) == nil or HN.Air.topic(ann, W.key).name ~= "news", "nor over the radio: it is told once")
    -- what is private
    local q = W.person{ x = 1002.5, y = 1002.5, pe = { trust = 50 } }
    q.rec.gr, q.rec.met = nil, nil
    Ne.note(q.rec, "lives", 8159, 11661, { who = "n80", wn = "Ed" })
    Ne.note(q.rec, "food", 8159, 11661)
    Ne.note(q.rec, "bare", 9000, 11661)
    local l = He.pieces(q.rec, W.key)
    expect(#l == 1 and l[1].k == "bare", "to somebody they don't know, not where people live or where there is food")
    for _ = 1, 6 do Gr.deed(q.rec, W.key, "saved") end
    expect(#He.pieces(q.rec, W.key) == 3, "to a friend, all of it")
    q.rec.gr = nil
    Gr.add(q.rec, W.key, 40, nil, { k = "struck", what = "x" })
    expect(#He.pieces(q.rec, W.key) == 0, "to somebody they can't stand, nothing")
    -- bent as they tell it; and what they know stays as it was
    Ne.rollHook = function() return 0 end
    local own = nil
    ann.airTold = nil
    for _, x in ipairs(ann.news) do if x.k == "thick" then own = x end end
    own.n = 1
    local told = nil
    for _, x in ipairs(He.pieces(ann, W.key)) do if x.k == "thick" then told = x end end
    expect(told.n == 2 and own.n == 1, "it grows in the telling; what they know does not")
    Ne.rollHook = function() return 0.99 end
    -- was it so?
    fresh(31)
    He, Ne = HN.Heard, HN.News
    Ne.rollHook = function() return 0.99 end
    p = W.person{ x = 1001.5, y = 1000.5, with = W.you, old = true }
    ann = p.rec
    bob = far(FX, FY)
    Ne.hear(ann, { o = "z:3", k = "food", x = 1200, y = 1000, at = HN.Places.now(), sure = 1 }, bob.id)
    HN.Word.markHook = nil
    t = ask()
    t.bye()
    local e = S.houses("youheard")[W.key][1]
    expect(e ~= nil and e.x == 1200 and not e.been, "where they sent you is kept")
    He.been()
    expect(He.which(ann, W.key) == nil, "you have not been there")
    W.you.x = 1190
    He.been()
    W.you.x = 1000.5
    expect(He.which(ann, W.key) == e, "now you have")
    local held = Gr.level(ann, bob.id)
    t = talk(p)
    HN.Talk.bring(p.id, "heard.been")
    local a = t.say("wasn't like you said")
    expect(ann.news[1].f == true and Gr.level(ann, bob.id) > held and He.which(ann, W.key) == nil, "it was not so: \"" .. tostring(a) .. "\", and Bob will hear about it")
    t.bye()
    expect(#He.pieces(ann, W.key) == 0, "nobody is sent there again")
    -- you tell them
    local id = "n55"
    ann.met = { [id] = { f = 0, l = 0, n = 2 } }
    M.book(W.key).dead[id] = { n = "Cora Dean", x = 1100, y = 1000, at = HN.Places.now() }
    t = talk(p)
    HN.Talk.bring(p.id, "heard.dead")
    expect(string.find(t.view().line, "heard_deadknew", 1, true) ~= nil and M.knows(ann, id, nil), "you tell them of somebody they had met: \"" .. tostring(t.line()) .. "\"")
    t.bye()
    expect(He.yours(ann, W.key, false) == nil, "once")
    M.book(W.key).dead["n56"] = { n = "Nobody Known", x = 1100, y = 1000, at = HN.Places.now() }
    expect(He.yours(ann, W.key, false) == nil, "not of somebody they never knew")
    -- alive after all
    local dan = far(FX, FY)
    dan.first, dan.last = "Dan", "Y"
    ann.gone = { { id = dan.id, name = "Dan Y", at = HN.Places.now() - 500, close = true, lost = true } }
    ann.grief = { v = 60, at = HN.Places.now(), stay = 5, who = "Dan Y" }
    expect(He.yours(ann, W.key, true) == nil, "(you have not seen him)")
    M.book(W.key).saw[dan.id] = { x = 1300, y = 1000, at = HN.Places.now() }
    t = talk(p)
    HN.Talk.bring(p.id, "heard.alive")
    a = t.say("On their feet, and breathing")
    expect(gone(ann, dan.id) == nil and ann.grief == nil and ann.with[dan.id] ~= nil and ann.with[dan.id].x == 1300, "you have seen him: \"" .. tostring(a) .. "\", and she waits for him again")
    t.bye()
    sound()
end

---------------------------------------------------------------------------
-- what two readers found (2026-12-25): one check each
---------------------------------------------------------------------------
TESTS.readers = function()
    fresh(40)
    T.ON = false
    local function lv(a, b) return a.with ~= nil and a.with[b.id] ~= nil and (a.with[b.id].lv or 0) or -1 end
    -- you take one of the house along
    local ann, beth = far(FX, FY, nil, "h1"), far(FX, FY, nil, "h1")
    M.hour(ann.id) M.hour(beth.id)
    P.join(beth, W.key, "love")
    beth.x, beth.y = 1001, 1001
    local worst, other = 0, 0
    for _ = 1, 24 * 9 do clock(1) rest() M.hour(ann.id) M.hour(beth.id) worst, other = math.max(worst, lv(ann, beth)), math.max(other, lv(beth, ann)) end
    expect(worst == 0 and gone(ann, beth.id) == nil, "somebody you took along is not missed at home: she knows whom they went with")
    expect(other == 0 and gone(beth, ann.id) == nil, "nor does the one who went worry about the one who stayed")
    W.you.x, W.you.y = FX + 2, FY
    local n = hours(ann, 30, function() return lv(ann, beth) >= 1 end)
    expect(lv(ann, beth) >= 1 and n > 2 and n < 16, "you come home without them: after " .. n .. " hours she wants to know")
    W.you.x, W.you.y = 1000.5, 1000.5
    -- lost on the road with you: moving on does not mean forgetting
    local c, d = far(FX, FY + 900), far(FX, FY + 900)
    P.join(c, W.key, "love") P.join(d, W.key, "love")
    M.hour(c.id)
    d.x = FX + 400
    P.leave(d, "a test", true)
    dies(d)
    c.y = FY + 1300
    n = hours(c, 30, function() return lv(c, d) >= 1 end)
    expect(lv(c, d) >= 1, "somebody lost on the road is missed, though everybody has moved on")
    -- a trip for food, with a stay
    T.ON = true
    local e = far(FX, FY + 2000, nil, "h3")
    e.tv = { why = "food", x = FX + 500, y = FY + 2000, back = true, st = "go" }
    local _, _, why, back = M.off(e, 0)
    expect(why == "food" and back > 30 * 60 + 500, "they name a day that leaves room for the stay and the night (" .. math.floor(back / 60) .. " hours)")
    e.tv = nil
    -- word that they are alive does not make them later
    local w = { n = "x", f = "x", at = 0, x = 0, y = 0, nb = 0, back = HN.Places.now() + 3000, tx = 5, ty = 5, why = "food", lv = 0 }
    M.word(e, w, 100, 100, HN.Places.now())
    expect(w.back ~= nil and w.tx == 5 and M.worry(e, "x", w, HN.Places.now() + 2000) == 0, "word that somebody is alive does not bring forward the day they are due")
    -- where they stand is no place to look
    expect(M.where(e, { x = e.x + 3, y = e.y }) == nil and M.where(e, { x = e.x + 300, y = e.y }) == e.x + 300, "nobody goes to look where they are standing")
    e.x = FX + 300
    expect(M.where(e, { x = e.home.x, y = e.home.y }) == nil, "nor at home")
    e.x = FX
    expect(M.where(e, { x = e.x + 300, y = e.y, lx = e.x + 300, ly = e.y, tries = 1 }) == nil, "nor twice in one place")
    -- in sight is together
    local g, h = far(FX, FY + 4000, nil, "h5"), far(FX + 25, FY + 4000, nil, "h5")
    RT.walkState(g.id).ppl = { [h.id] = { at = HN.now(), x = 1, y = 1, z = 0 } }
    M.hour(g.id)
    expect(g.with ~= nil and g.with[h.id] ~= nil, "in plain sight they have each other, 25 tiles or not")
    -- a sentence for goods only
    local ctx = { rec = g, st = { talk = { miss = { id = "x", w = { why = "somebody", f = "x" } } } }, who = W.key }
    expect(HN.Thread.slots["misswhy"](ctx) == nil, "nobody goes \"for somebody\"")
    -- saved while the way was worked out
    fresh(41)
    local p = W.person{ x = 1001.5, y = 1000.5 }
    p.rec.tv = { why = "look", x = 1300, y = 1000, at = HN.Places.now() - 60, st = "plan", who = "n9", back = true }
    M.hour(p.id)
    W.run(8)
    expect(p.rec.tv ~= nil and p.rec.tv.st == "go", "a journey saved before the way was known goes on after loading")
    -- the news: nobody beside you is news
    local He, Ne = HN.Heard, HN.News
    Ne.rollHook = function() return 0.99 end
    local q = W.person{ x = 1003.5, y = 1000.5 }
    for _ = 1, 5 do Gr.deed(p.rec, W.key, "saved") end
    local away = far(FX, FY)
    p.rec.news = nil
    Ne.note(p.rec, "seen", 1003, 1000, { who = q.id, wn = "Q" })
    Ne.note(p.rec, "seen", FX, FY, { who = away.id, wn = "Away" })
    expect(#He.pieces(p.rec, W.key) == 1 and He.pieces(p.rec, W.key)[1].wn == "Away", "somebody standing beside you is no news")
    M.book(W.key).saw[away.id] = { x = 1, y = 1, at = HN.Places.now() + 5 }
    expect(#He.pieces(p.rec, W.key) == 0, "nor somebody you have seen since")
    He.told(p.rec, W.key, { o = "a:1", k = "thick", x = 1010, y = 1000, n = 3 })
    expect(#(S.houses("youheard")[W.key] or {}) == 0, "about the place you stand in there is nothing to come back and tell")
    sound()

    fresh(42)
    local Bi, Tu = HN.Bitten, HN.Turned
    -- off in the night, and really off
    local a, b2 = far(FX, FY, nil, "h1"), far(FX, FY, nil, "h1")
    bite(a)
    timeOfDay = 23 worldHours = 24 * 30 + 23
    N.sleep(a, 1, N.now())
    Bi.off(a, "a test")
    expect(a.tv ~= nil and not N.asleep(a), "(up, and out of the house)")
    for _ = 1, 400 do T.work() end
    N.set(a, "fatigue", 0)
    T.hour(a, HN.Places.now(), 23)
    expect(math.sqrt(HN.dist2(a.x, a.y, FX, FY)) > 50, "who goes in the night is gone in the night (" .. math.floor(math.sqrt(HN.dist2(a.x, a.y, FX, FY))) .. " tiles in the first hour)")
    -- in person: before bed, and before supper
    local x = W.person{ x = 1003.5, y = 1000.5 }
    x.rec.tv = { why = "danger", off = true, x = 1300, y = 1000, at = HN.Places.now(), st = "go", path = { 1003, 1000, 1300, 1000 }, i = 2 }
    local sc = HN.Goals.byName.travel.score(x.rec, x.st, HN.Places.now(), 1003, 1000)
    x.rec.tv.off = nil
    expect(sc > 90 and HN.Goals.byName.travel.score(x.rec, x.st, HN.Places.now(), 1003, 1000) == T.SCORE, "it comes before a bed; another journey does not")
    x.rec.tv = nil
    -- a leader goes alone
    local lead, f1, f2 = far(FX, FY + 500), far(FX, FY + 500), far(FX, FY + 500)
    P.join(f1, lead.id, "love") P.join(f2, lead.id, "love")
    bite(lead)
    Bi.off(lead, "a test")
    expect((f1.party == nil or f1.party.w ~= lead.id) and (f2.party == nil or f2.party.w ~= lead.id), "those who followed them do not trail along")
    local lead2, f3 = far(FX, FY + 600), far(FX, FY + 600)
    P.join(f3, lead2.id, "love")
    bite(lead2)
    Bi.off(lead2, "a test")
    expect(f3.party == nil, "nor does the only one")
    -- two who will not let them go alone
    local y, z1, z2 = far(1000, 1000), far(1000, 1000), far(1000, 1000)
    for _, o in ipairs({ y, z1, z2 }) do P.join(o, W.key, "love") end
    bite(y)
    for _, o in ipairs({ z1, z2 }) do o.pe.loyalty = 95 for _ = 1, 6 do Gr.deed(o, y.id, "saved") end Bi.learn(o, y, "told") end
    Bi.sendOff(y, W.key)
    expect(z1.party ~= nil and z1.party.w == y.id and z2.party ~= nil and z2.party.w == y.id, "both who would go with them, go with them")
    -- a scratch, and what is said of it
    local s1 = W.person{ x = 1001.5, y = 1001.5, with = W.you, old = true, pe = { honesty = 30 } }
    bite(s1.rec, "sc")
    s1.rec.bite.sure = true
    Bi.toldYou(s1.rec, W.key, "told")
    local function say(thread, step)
        local c = HN.Thread.context(s1.id, s1.rec, s1.st, s1.body, W.player)
        local k = HN.Thread.enter(c, thread, step, "terse")
        return tostring(k)
    end
    expect(string.find(say("feelings.bite"), "bitten_scratch", 1, true) ~= nil and string.find(say("meeting.bitten"), "bitten_scratch", 1, true) ~= nil, "having told you of the scratch, they do not deny it")
    expect(string.find(say("help.fever", "bite"), "bitten_scratch", 1, true) ~= nil and string.find(say("together.fight", "bit"), "bitten_scratch", 1, true) ~= nil and string.find(say("together.bitten"), "bittenhide", 1, true) == nil, "nor in any of the older conversations, honest or not (" .. say("help.fever", "bite") .. ", " .. say("together.fight", "bit") .. ", " .. say("together.bitten") .. ")")
    s1.rec.hp[4] = { bi = { at = 0 } }
    expect(string.find(say("help.fever", "bite"), "itsabite", 1, true) ~= nil and string.find(say("together.fight", "bit"), "fightbitten", 1, true) ~= nil, "nor a bite")
    -- a real bite on top of a scratch
    local t1 = far(FX, FY + 700)
    bite(t1, "sc")
    expect(t1.bite.sure == nil, "(only a scratch)")
    HN.Health.zombieWound(t1, "bi", HN.Health.now(), function() return 0 end)
    expect(t1.bite.sure == true, "a bite after it is plain to see")
    -- told to wait: they may still sit with somebody
    local wait, sick = W.person{ x = 1005.5, y = 1005.5, with = W.you, old = true }, W.person{ x = 1008.5, y = 1005.5, with = W.you, old = true }
    bite(sick.rec)
    sick.rec.bite.told[wait.id] = { at = 0, how = "told", v = "stay", s = 5 }
    wait.rec.party.stay = { x = 1005, y = 1005, z = 0 }
    wait.st.ppl = { [sick.id] = { at = HN.now(), x = 1008, y = 1005, z = 0 } }
    local co, sit = HN.Goals.byName.company.score(wait.rec, wait.st, HN.Places.now(), 1005, 1005), HN.Goals.byName.sitwith.score(wait.rec, wait.st, HN.Places.now(), 1005, 1005)
    expect(sit > co, "told to wait here, they still go and sit with somebody three steps off")
    wait.rec.party.stay.x = 1100
    expect(HN.Goals.byName.company.score(wait.rec, wait.st, HN.Places.now(), 1005, 1005) == P.SCORE, "but do not walk off for it")
    -- a gun: the next one, not nobody
    local G1, friend, foe = HN.Gun, W.zombie(1010, 1010), W.zombie(1012, 1010)
    HN.Fight.onto = nil
    local st = { cant = { z = friend.o, till = HN.now() + 5000 } }
    HN.Chase.chasing = function() return wait.id end
    HN.Flee.knows = function() return true end
    HN.Flee.zombies = function() return 2, { 1010, 1012 }, { 1010, 1010 }, { 0, 0 }, { friend.o, foe.o } end
    G1.range = function() return 40 end
    wait.s.x, wait.s.y = 1006.5, 1010
    expect(G1.target(wait.body, wait.rec, st, HN.now(), {}) == foe.o, "a shooter who cannot shoot a friend shoots the next one")
    expect(G1.target(wait.body, wait.rec, {}, HN.now(), {}) == friend.o, "(anybody else takes the nearest)")
    -- a promise kept before they got up
    fresh(43)
    Bi, Tu = HN.Bitten, HN.Turned
    local ben, close = W.person{ x = 1005.5, y = 1000.5 }, W.person{ x = 1003.5, y = 1000.5 }
    for _ = 1, 5 do Gr.deed(close.rec, ben.id, "saved") end
    bite(ben.rec)
    ben.rec.bite.yes = W.key
    local skin = ben.rec.skin
    dies(ben.rec)
    RT.onCorpse(corpse(1005, 1000, skin, ben.rec.outfitId).o)
    expect(#Tu.list() == 1 and (M.lies(ben.id) or {}).up == nil, "(he lies there, and has not got up)")
    corpses[1] = nil
    local good = Gr.goodLevel(close.rec, W.key)
    clock(0.2)
    for _ = 1, 5 do M.faces(HN.now()) end
    expect(Gr.goodLevel(close.rec, W.key) > good, "you saw to it before he could get up: you kept your word, and it is known")
    good = Gr.goodLevel(close.rec, W.key)
    Tu.quiet(ben.id)
    expect(Gr.goodLevel(close.rec, W.key) == good, "once")
    sound()
end

---------------------------------------------------------------------------
-- the tests in the game, played here; and the names
---------------------------------------------------------------------------
local answers, MT = {}, nil
local function client()
    HN.PeopleTest = { finish = function(c, t) answers[#answers + 1] = t RT.talkTesting = nil for _, id in ipairs(c.made) do if S.get(id) ~= nil then S.remove(id) end end P.touch() end }
    HN.TestWindow = { ROWS = {}, ACTIONS = {} }
    for _, m in ipairs({ "PeopleTest", "TestWindow", "NameTag" }) do package.loaded["HumanNature/HN_" .. m] = true end
    package.loaded["HumanNature/HN_MatterTest"] = nil
    MT = require "HumanNature/HN_MatterTest"
    RT.say = function(_, t) answers[#answers + 1] = t end
    -- (a body that falls is a corpse a moment later, and the game says so)
    local kill = RT.die
    RT.die = function(rec, why)
        local b = RT.bodies[rec.id]
        local x, y = b ~= nil and b:getX() or 0, b ~= nil and b:getY() or 0
        kill(rec, why)
        if b ~= nil and NOCORPSE ~= true then
            local c = corpse(math.floor(x), math.floor(y), rec.skin, rec.outfitId)
            RT.onCorpse(c.o)
        end
    end
    -- (whoever a test makes walks in this small world, too)
    local new = RT.newPerson
    RT.newPerson = function(...)
        local rec, body = new(...)
        if rec ~= nil then W.folk[#W.folk + 1] = { id = rec.id, rec = rec, body = body, st = RT.walkState(rec.id), s = G.st(body) } end
        return rec, body
    end
end
local function play(what, sec)
    answers = {}
    HN.TestWindow.ACTIONS[what](nil, W.player)
    W.run(sec or 60, function() return #answers > 0 and string.find(answers[#answers], "TEST", 1, true) ~= nil end)
    return tostring(answers[#answers])
end
TESTS.played = function()
    fresh(11)
    client()
    HN.WalkUp.ON, HN.Flow.ON = true, true
    local t = play("missed")
    expect(string.find(t, "MISSED TEST PASS", 1, true) ~= nil, "the Missed test, played: " .. t)
    M.whom = function() return nil end
    t = play("missed")
    expect(string.find(t, "FAIL", 1, true) ~= nil, "nobody asks: " .. t)
    fresh(12)
    client()
    local by = W.person{ x = 1000.5, y = 1004.5 }
    t = play("faceBody")
    expect(by.rec.sawDeath == nil and by.rec.gone == nil and (by.rec.mood == nil or by.rec.mood.st < 5) and HN.World.WITNESS == 40, "whoever stood by has forgotten the test")
    expect(string.find(t, "FACE TEST PASS", 1, true) ~= nil and #M.fallen() == 0, "the Face test, played: " .. t)
    NOCORPSE = true
    t = play("faceBody")
    NOCORPSE = nil
    expect(string.find(t, "FAIL", 1, true) ~= nil and string.find(t, "no corpse", 1, true) ~= nil, "no corpse: " .. t)
    -- a bite
    fresh(14)
    client()
    HN.WalkUp.ON, HN.Flow.ON = true, true
    t = play("bitten", 90)
    expect(string.find(t, "BITTEN TEST PASS", 1, true) ~= nil and S.houses("hh").matterTest == nil, "the Bitten test, played: " .. t)
    HN.Bitten.beside = function() return nil end
    t = play("bitten", 90)
    expect(string.find(t, "FAIL", 1, true) ~= nil and string.find(t, "did not go to them", 1, true) ~= nil, "nobody sits with them: " .. t)
    -- your own bite
    fresh(42)
    client()
    yourBody()
    HN.WalkUp.ON = true
    local own = W.player.__methods.getBodyDamage
    W.player.__methods.getBodyDamage = function(...)
        local bd = own(...)
        bd.__methods.getBodyParts = function() return H.java("ArrayList", { get = function() return H.java("BodyPart", { SetBitten = function(_, v) if STUCK ~= true then you9.n = v and 1 or 0 end if v then you9.n = 1 end end, setBiteTime = function() end, setBleeding = function() end, setBleedingTime = function() end }) end }) end
        return bd
    end
    W.player.__methods.isGodMod = function() return you9.god ~= false end
    W.player.__methods.setGodMod = function(_, v) you9.god = v end
    t = play("youbit", 100)
    expect(string.find(t, "YOU-BITTEN TEST PASS", 1, true) ~= nil and you9.n == 0 and you9.god == true and you9.md.HumanNatureBit == nil and S.houses("hh").matterTest == nil, "the You-bitten test, played: " .. t)
    STUCK = true
    t = play("youbit", 120)
    STUCK = nil
    you9.n = 0
    expect(string.find(t, "FAIL", 1, true) ~= nil and string.find(t, "still count you", 1, true) ~= nil, "the bite does not go away: " .. t)
    HN.YouBit.witnesses = function() end
    t = play("youbit", 100)
    expect(string.find(t, "FAIL", 1, true) ~= nil and string.find(t, "did not both see it", 1, true) ~= nil, "nobody saw it: " .. t)
    -- somebody gets up again
    fresh(15)
    client()
    playerInvisible = false
    HN.TestWindow.ACTIONS.turned(nil, W.player)
    expect(string.find(answers[#answers], "NOT RUN", 1, true) ~= nil, "seen by the dead: " .. answers[#answers])
    playerInvisible = true
    local on, NOTE = RT.onCorpse, true
    RT.onCorpse = function(o)
        on(o)
        if RT.risen ~= nil and RT.risen.corpse == o then
            local b = corpses[#corpses]
            local z = W.zombie(b.x + 0.5, b.y + 0.5)
            local id = RT.risen.outfitId
            z.o.__methods.getPersistentOutfitID = function() return id end
            z.o.__methods.hasModData = function() return NOTE end
            z.o.__methods.getModData = function() return b.md end
            corpses[#corpses] = nil
        end
    end
    t = play("turned")
    expect(string.find(t, "TURNED TEST PASS", 1, true) ~= nil and #HN.Turned.list() == 0 and W.left() == 0, "the Turned test, played: " .. t)
    HN.Turned.face = function() end
    t = play("turned")
    expect(string.find(t, "FAIL", 1, true) ~= nil and string.find(t, "did not know them", 1, true) ~= nil, "nobody knows a face: " .. t)
    playerInvisible = false
    -- the news
    fresh(16)
    client()
    HN.WalkUp.ON, HN.Flow.ON = true, true
    HN.Word.markHook = function() end
    t = play("news")
    expect(string.find(t, "NEWS TEST PASS", 1, true) ~= nil, "the News test, played: " .. t)
    HN.Heard.pieces = function() return {} end
    t = play("news")
    expect(string.find(t, "FAIL", 1, true) ~= nil, "they keep it to themselves: " .. t)
    -- the names of the dead
    fresh(13)
    HN.NameTag = { HALF = 26, HIGH = 120, onScreen = function(b) return b:getX() * 64, b:getY() * 32, 1 end }
    package.loaded["HumanNature/HN_FaceTag"], package.loaded["HumanNature/HN_NameTag"] = nil, true
    local F = require "HumanNature/HN_FaceTag"
    local ben, zoe = far(FX, FY), far(FX, FY)
    ben.first, ben.skin, ben.told, zoe.skin = "Ben", "S1", { [W.key] = true }, "S2"
    M.fell(ben, 1003, 1000, 0) M.fell(zoe, 1003, 1004, 0)
    corpse(1003, 1000, "S1") corpse(1003, 1004, "S2")
    local k, n, o = F.under(1003.5 * 64, 1000.5 * 32 - 10, W.player)
    expect(k == "dead" .. ben.id and n == "Ben X" and o == corpses[1].o, "pointing at somebody dead whose name you knew: " .. tostring(n))
    expect(F.under(1003.5 * 64, 1000.5 * 32 - 90, W.player) == nil, "a hand's breadth over him: nothing")
    expect(F.under(1003.5 * 64, 1004.5 * 32 - 10, W.player) == nil, "somebody dead you never knew: no name")
    sound()
end

for _, k in ipairs({ "missed", "look", "asked", "you", "face", "bitten", "beside", "biteyou", "youbit", "turned", "news", "readers", "played" }) do
    if #arg == 0 or only[k] then
        io.write("---- " .. k .. "\n")
        TESTS[k]()
    end
end
do
    local first = nil
    for i = 1, #H.log do if first == nil and string.find(tostring(H.log[i]), "tried to call nil", 1, true) and not string.find(tostring(H.log[i]), "BodyPart", 1, true) and not string.find(tostring(H.log[i]), "on IsoPlayer", 1, true) and not string.find(tostring(H.log[i]), "ClimateManager", 1, true) then first = H.log[i] end end
    expect(first == nil, "no call the game does not have (" .. tostring(first) .. ")")
end
H.done()
