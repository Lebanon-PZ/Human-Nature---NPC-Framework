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
    if HN.Turned ~= nil then HN.Turned.join() end
    HN.Grey.exact, HN.Mood.ON = true, true
    HN.Air.building = nil
    getWorld = function() return H.java("IsoWorld", { getMetaGrid = function() return H.java("IsoMetaGrid", { getBuildingAt = function() return nil end, getZonesIntersecting = function() return arr({}) end,
        getBuildingsIntersecting = function() end, getMinX = function() return 0 end, getMinY = function() return 0 end, getMaxX = function() return 400 end, getMaxY = function() return 400 end, getChunkDataFromTile = function() return nil end }) end,
        getWorld = function() return "P" end, isHydroPowerOn = function() return true end }) end
    HN.Mood.lone = nil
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
    corpse(1010, 1000, "SKIN9")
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
    t = play("face")
    expect(string.find(t, "FACE TEST PASS", 1, true) ~= nil and #M.fallen() == 0, "the Face test, played: " .. t)
    NOCORPSE = true
    t = play("face")
    NOCORPSE = nil
    expect(string.find(t, "FAIL", 1, true) ~= nil and string.find(t, "no corpse", 1, true) ~= nil, "no corpse: " .. t)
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

for _, k in ipairs({ "missed", "look", "asked", "you", "face", "played" }) do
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
