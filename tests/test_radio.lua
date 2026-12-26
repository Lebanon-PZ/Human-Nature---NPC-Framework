-- Harness test for the radio (HN_Radio, HN_Come, HN_Air). Run from the HumanNature folder:
--   lua5.1 tests/test_radio.lua
-- It uses the fake game of tests/test_bootstrap1.lua: everything in that file above its first
-- section is loaded, then what stands below the line here. A few seconds, not half a minute.
local function read(p) local h = assert(io.open(p, "rb")) local s = h:read("*a") h:close() return (string.gsub(s, "\r\n", "\n")) end
local rig = read("tests/test_bootstrap1.lua")
local cut = assert(string.find(rig, "\n%-%-%-+\n%-%- 1%. Load and spawn\n"), "the rig's first section is not where it was")
local me = read("tests/test_radio.lua")
local _, from = string.find(me, "\n-- ==== THE " .. "TESTS ====\n", 1, true)
assert(loadstring(string.sub(rig, 1, cut) .. string.sub(me, from + 1), "=radio tests"))()
do return end
-- ==== THE TESTS ====
-- the radio things of the game, as the jar has them
RADIOS = { WalkieTalkie1 = { 750, 75000, 150000, 0.007, 1 }, WalkieTalkie2 = { 2000, 50000, 200000, 0.008, 1 }, WalkieTalkie3 = { 4000, 25000, 300000, 0.009, 1 }, WalkieTalkie5 = { 16000, 200, 1000000, 0.014, 1.5 }, WalkieTalkieMakeShift = { 1000, 75000, 150000, 0.007, 5 }, WalkieTalkie4 = { 8000, 10000, 500000, 0.01, 1.25 }, HamRadio1 = { 7500, 10000, 500000, 0.01, 15, false }, RadioBlack = { 0, 88000, 108000, 0.007, 1.5, true, false } }
function device(t, on)
    local s = { p = 1, hb = true, ch = 88000, on = on == true, mute = false, vol = 1 }
    return H.java("DeviceData", { getIsTwoWay = function() return t[7] ~= false end, getIsPortable = function() return t[6] ~= false end, getIsTelevision = function() return false end,
        getTransmitRange = function() return t[1] end, getMinChannelRange = function() return t[2] end, getMaxChannelRange = function() return t[3] end, getUseDelta = function() return t[4] end,
        getPower = function() return s.p end, setPower = function(_, v) s.p = v end, getHasBattery = function() return s.hb end, setHasBattery = function(_, v) s.hb = v end,
        getChannel = function() return s.ch end, setChannelRaw = function(_, v) s.ch = v end, setChannel = function(_, v) s.ch = v end,
        getIsTurnedOn = function() return s.on end, canBePoweredHere = function() return s.nopower ~= true end, setTurnedOnRaw = function(_, v) s.on = v end, setIsTurnedOn = function(_, v) s.on = v end, getMicIsMuted = function() return s.mute end, setMicIsMuted = function(_, v) s.mute = v end,
        isReceivingSignal = function() return s.sig == true end }), s
end
do
    local own = instanceItem
    instanceItem = function(name)
        local short = string.gsub(name, "^Base%.", "")
        local t = RADIOS[short]
        if t == nil and short ~= "Battery" then return own(name) end
        itemDefs[name] = itemDefs[name] or { class = "InventoryItem", name = short, w = t ~= nil and t[5] or 0.1, cmax = 0 }
        local it = own(name)
        it.__class = t ~= nil and "Radio" or "DrainableComboItem"
        it.__methods.getAttachedSlot = function() return -1 end
        if t ~= nil then local d = device(t) it.__methods.getDeviceData = function() return d end
        else it.uses9 = 1 it.__methods.getCurrentUsesFloat = function() return rawget(it, "uses9") end end
        return it
    end
end
HouseDef = nil
ArrayList = { new = function() local t = {} local l = jlist(t) rawset(l, "add", function(_, v) t[#t + 1] = v end) return l end }
-- (the map window's street editor: a few streets as they lie at West Point, and one through the fields)
STREETS = { { "Oak St", 10977, 6751, 11609, 6751 }, { "10th St", 11262, 6717, 11262, 6896 }, { "Goggins St (Old Rd)", 11238, 6848, 11396, 6848 }, { "Southern Railroad (Muldraugh - Fort Knox)", 11300, 6000, 11300, 7000 }, { "KY-79", 11600, 3500, 11600, 6300 }, { "Park Ave", 13000, 2000, 13400, 2000 }, { "River Front Park", 13000, 2100, 13400, 2100 } }
fileExists = function(f) return f == "media/maps/Muldraugh, KY/streets.xml" end
getLotDirectories = function() return jlist({ "Somewhere, KY", "Muldraugh, KY" }) end
UIWorldMap = { new = function()
    local file, added = nil, {}
    local ed = H.java("EditStreetsV1", { setStreetData = function(_, f) file = added[f] and f or nil OPENED = file end, getStreetCount = function() return file ~= nil and #STREETS or 0 end,
        getStreetByIndex = function(_, i) local s = assert(STREETS[i + 1]) return H.java("EditStreetV1", { getTranslatedText = function() return s[1] end, getNumPoints = function() return 2 end, getPointX = function(_, p) return s[2 + p * 2] end, getPointY = function(_, p) return s[3 + p * 2] end }) end })
    local api = H.java("WorldMapStreetsV1", { getEditorAPI = function() return ed end, addStreetData = function(_, f) added[f] = true end, clearStreetData = function() added = {} end })
    return H.java("UIWorldMap", { getAPIv3 = function() return H.java("UIWorldMapV3", { getStreetsAPI = function() return api end }) end })
end }
getWorld = function() return H.java("IsoWorld", { getMetaGrid = function() return H.java("IsoMetaGrid", { getBuildingAt = function(_, x, y) return AT ~= nil and AT(x, y) or HouseDef end, getZonesAt = function() return jlist(ZONES or {}) end, getBuildingsIntersecting = function(_, x, y, w, h, out) for _, b in ipairs(ABOUT or {}) do if b:getX() < x + w and b:getX2() > x and b:getY() < y + h and b:getY2() > y then out:add(b) end end end }) end }) end

REAL_TALK = true
placePlayer(8159, 11661)
playerInvisible = true
player.__methods.Say = function() end
player.__methods.getUsername = function() return "" end
worldHours, timeOfDay = 36, 12
local HN = startSession()
local R, A, C, S, G, B, N, P, RT, Ca, W = HN.Radio, HN.Air, HN.Come, HN.Store, HN.Grudge, HN.Bond, HN.Needs, HN.Party, HN.RT, HN.Carry, HN.Word
HN.Grey.exact = true
HN.Mood.ON = false
local realText = getText
local EN = dofile("tools/talk.lua").load("writing").text
getText = function(k, ...)
    local t = EN[k]
    if t == nil then return k end
    local a = { ... }
    return (string.gsub(t, "%%(%d)", function(n) return tostring(a[n + 0]) end))
end
local MID = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 50, temper = 50, pride = 50, loyalty = 50, ambition = 50, honesty = 50 }
local cold = {}
HN.Defend.hostile = function(r) return cold[r.id] == true end
local function person(x, y, pe, set)
    local rec = { id = S.newId() }
    HN.Look.newLook(rec); HN.Look.newName(rec)
    rec.first, rec.x, rec.y, rec.z, rec.born, rec.prof, rec.tr, rec.inv, rec.pe, rec.radioWork = "P" .. rec.id, x, y, 0, 7, "none", {}, {}, {}, true
    for k, v in pairs(MID) do rec.pe[k] = pe ~= nil and pe[k] or v end
    N.ensure(rec, N.now())
    N.set(rec, "hunger", 0) N.set(rec, "thirst", 0) N.set(rec, "fatigue", 0)
    S.add(rec)
    if set ~= false then local e = Ca.read(instanceItem("Base." .. (set or "WalkieTalkie4"))) e.rd.on = true Ca.put(rec, e) end
    return rec
end
local function clear() for id in pairs(S.records()) do S.remove(id) end P.touch() HN.House.touch() A.reset() C.reset() cold = {} end
local dice = 0 -- the luck: 0 = none
A.GREY = 0
local function hours(h) worldHours = worldHours + h timeOfDay = HN.mod(worldHours, 24) end
local function minutes(m) hours(m / 60) end
local function pass(s) for _ = 1, s do nowMs = nowMs + 1000 HN.tick(getTimestampMs(), 1, false) A.step(HN.now()) end end

---------------------------------------------------------------------------
-- 0. Where, in words (HN_Where)
---------------------------------------------------------------------------
do
    local Where = HN.Where
    H.expect(Where.streets == 5 and OPENED == nil, "the streets are read as the game starts, the railroad is none, and the map is let go (" .. Where.streets .. ")")
    local function house(x, y, ...)
        local rooms = {}
        for i, n in ipairs({ ... }) do rooms[i] = H.java("RoomDef", { getName = function() return n end }) end
        return H.java("BuildingDef", { getX = function() return x end, getY = function() return y end, getX2 = function() return x + 12 end, getY2 = function() return y + 10 end, getRooms = function() return jlist(rooms) end })
    end
    ABOUT = {}
    AT = function(x, y) for _, d in ipairs(ABOUT) do if x >= d:getX() and x < d:getX2() and y >= d:getY() and y < d:getY2() then return d end end return nil end
    local function is(x, y, want, what)
        Where.forget()
        local t = A.spot(x, y)
        H.expect(t == want, what .. ": " .. t)
    end
    is(11400, 6755, "a spot on Oak St, northwest side of West Point", "on the road")
    is(11264, 6752, "the corner of Oak St and 10th St, west side of West Point", "where two meet")
    is(11400, 6830, "a spot on Goggins St, west side of West Point", "the name people use")
    is(11640, 6860, "a spot off Oak St in West Point", "in the middle of town, a way from the road")
    is(11602, 6200, "a spot on KY-79, just north of West Point", "a road out of town")
    is(11602, 5000, "a spot on KY-79, north of West Point", "further out")
    is(11602, 4000, "a spot on KY-79, a long way northwest of Valley Station", "far out")
    ZONES = { H.java("Zone", { getType = function() return "Vegitation" end }), H.java("Zone", { getType = function() return "DeepForest" end }) }
    is(11700, 5000, "a spot in the woods off KY-79, west of Valley Station", "in the woods")
    ZONES = { H.java("Zone", { getType = function() return "TownZone" end }) }
    is(11602, 6200, "a spot on KY-79, north side of West Point", "the map says it is town still")
    ZONES = nil
    ABOUT = { house(11400, 6760, "kitchen", "bedroom", "bathroom") }
    is(11405, 6765, "a house on Oak St, west side of West Point", "a house")
    ABOUT[2] = house(11430, 6762, "church", "office")
    ABOUT[3] = house(11380, 6700, "gasstore")
    ABOUT[4] = house(11414, 6762, "bedroom")
    is(11405, 6765, "a house by the church on Oak St in West Point", "a house beside a place everybody knows, the nearest one")
    is(11435, 6765, "a church on Oak St, northwest side of West Point", "that place itself")
    ABOUT = { house(11400, 6760, "pharmacy", "storage") }
    is(11405, 6765, "a pharmacy on Oak St, west side of West Point", "a pharmacy is a pharmacy, no longer a clinic or a place")
    ABOUT = { house(8100, 11600, "bedroom") }
    is(8105, 11605, "a house in Rosewood", "a map without street names there: as good as before")
    is(13200, 2010, "a spot on Park Ave in Louisville", "Park Ave is a street; the park by the river is none")
    -- kept: the second time nothing is asked of the map
    local asked, own = 0, Where.kind
    Where.kind = function(d) asked = asked + 1 return own(d) end
    A.spot(8106, 11606) local one = asked A.spot(8106, 11606)
    H.expect(one > 0 and asked == one, "named once, it is known")
    for i = 1, Where.KEEP + 20 do A.spot(8000 + i, 11000) end
    A.spot(8106, 11606)
    H.expect(asked == one * 2, "and not kept for ever")
    Where.kind = own
    -- every kind has its words
    local none = {}
    for _, k in ipairs(HN.Scout.KINDS) do
        if EN["IGUI_HNT_found_" .. k[1]] == nil then none[#none + 1] = k[1] end
        if not Where.DULL[k[1]] and EN["IGUI_HNT_where_the_" .. k[1]] == nil then none[#none + 1] = "the " .. k[1] end
    end
    H.expect(#none == 0 and EN.IGUI_HNT_found_building ~= nil, "words for every kind of place (" .. table.concat(none, ", ") .. ")")
    -- a game without the street editor
    local ui = UIWorldMap
    UIWorldMap = nil
    Where.start()
    ABOUT = { house(11400, 6760, "bedroom") }
    is(11405, 6765, "a house on the west side of West Point", "no street names to be had")
    UIWorldMap = ui
    Where.start()
    ABOUT, AT = nil, nil
end

---------------------------------------------------------------------------
-- 1. The sets
---------------------------------------------------------------------------
do
    local a = person(8000, 11600, nil, false)
    H.expect(R.set(a) == nil and A.speak(a, "air.call") == nil, "no set, no voice")
    H.expect(Ca.wants(a, RT.walkState(a.id), instanceItem("Base.WalkieTalkie1")) == true, "somebody without one picks up a walkie")
    H.expect(Ca.wants(a, RT.walkState(a.id), instanceItem("Base.Battery")) == false, "a battery is no use to somebody with no set")
    H.expect(Ca.wants(a, RT.walkState(a.id), instanceItem("Base.HamRadio1")) == false, "nobody carries a ham radio about")
    H.expect(Ca.wants(a, RT.walkState(a.id), instanceItem("Base.RadioBlack")) == false, "a set that only listens is no walkie")
    local it = instanceItem("Base.WalkieTalkie1")
    it:getDeviceData():setPower(0.5) it:getDeviceData():setChannelRaw(94200)
    Ca.put(a, Ca.read(it))
    local rd = R.set(a)
    H.expect(rd ~= nil and rd.r == 750 and rd.on, "they switch it on")
    H.expect(Ca.wants(a, RT.walkState(a.id), instanceItem("Base.WalkieTalkie4")) == true and Ca.wants(a, RT.walkState(a.id), instanceItem("Base.WalkieTalkie1")) == false, "one that reaches a good deal further, yes; the same again, no")
    H.expect(Ca.wants(a, RT.walkState(a.id), instanceItem("Base.Battery")) == true, "with a set, a battery is worth taking")
    local p0 = R.power(rd)
    hours(24)
    local left = R.power(rd)
    H.expect(math.abs((p0 - left) - 1440 * 0.01 * 0.007) < 0.001, "a day costs what it costs a player's set (" .. p0 .. " to " .. left .. ")")
    local back = Ca.make(R.mine(a))
    H.expect(math.abs(back:getDeviceData():getPower() - left) < 0.001 and back:getDeviceData():getIsTurnedOn(), "made into an item again: the battery that is left")
    hours(24 * 6)
    H.expect(R.set(a) == nil and R.describe(a) == "Has a walkie with a dead battery", "a week later it is dead")
    Ca.put(a, Ca.read(instanceItem("Base.Battery")))
    H.expect(R.set(a) ~= nil and R.power((R.set(a))) == 1 and Ca.count(a, "Base.Battery") == 0, "a new battery goes in, and is used up")
    N.set(a, "hunger", 0) N.set(a, "thirst", 0) N.set(a, "fatigue", 0)
    local cop, had = 0, 0
    for i = 1, 200 do
        local c = { id = "cop" .. i, prof = "base:policeofficer", first = "C", last = "O", tr = {}, inv = {}, pe = {}, x = 1, y = 1, z = 0, born = i }
        N.ensure(c, N.now())
        if R.set(c) ~= nil then had = had + 1 end
        cop = cop + 1
    end
    H.expect(had > 35 and had < 90, "about 3 in 10 police still have theirs (" .. had .. " of " .. cop .. ")")
    -- what is said of a save: plain values only
    H.expect(pcall(serialize, a), "a set can be saved")
    -- channels
    local b = person(8010, 11600)
    H.expect(R.channelOf(a) == 88000 and R.channelOf(b) == 88000, "strangers are on 88.0")
    P.join(b, a.id, "love")
    local ch = R.channelOf(a)
    H.expect(ch ~= 88000 and ch == R.channelOf(b) and ch >= 75000 and ch <= 150000, "two who travel together use one of their own (" .. R.mhz(ch) .. ")")
    H.expect(R.mhz(88000) == "88.0" and R.mhz(101400) == "101.4", "a channel is written as on the dial")
    clear()
end

---------------------------------------------------------------------------
-- 2. Said and heard
---------------------------------------------------------------------------
local set = { ch = 88000, r = 8000, x = 8159, y = 11661, z = 0 }
local got = {} -- what your set gave out
do
    A.yourSet = function() if set == nil then return nil, "none" end return set end
    A.toYou = function(m)
        if set == nil or m.ch ~= set.ch or HN.dist2(m.x, m.y, set.x, set.y) > m.r * m.r then return end
        got[#got + 1] = m
        A.heard(m.id, m.text)
    end
    local near, far = person(8500, 11661), person(8159 + 8500, 11661)
    local other = person(8600, 11661)
    R.mine(other).rd.ch = 88000
    N.sleep(other, 1, N.now())
    local m = A.speak(near, "air.call")
    local h = A.hearers(m)
    H.expect(#h == 0 and #got == 1, "one hears it who is in reach and awake: you; not the one asleep, not the one 8000 tiles off")
    H.expect(#A.log == 1 and A.log[1].text == m.text and A.with.id == near.id, "it is in what you have heard, and that is who you are talking to")
    H.expect(A.label(near) == (near.female and "A woman's voice" or "A man's voice"), "a stranger is a voice (" .. A.label(near) .. ")")
    H.expect(#A.known() == 1 and A.known()[1].ch == 88000 and #A.known()[1].names == 1, "the channel is in your book")
    set.ch = 90000
    A.speak(near, "air.call")
    H.expect(#got == 1, "on another channel you hear nothing")
    set.ch = 88000
    H.expect(A.spot(8159, 11661) == "a spot in Rosewood" and A.spot(8159, 10900) == "a spot north of Rosewood", "where, in words: " .. A.spot(8159, 10900))
    clear()
end

---------------------------------------------------------------------------
-- 3. You call, and who answers
---------------------------------------------------------------------------
local function offer(kind, lie) for _, o in ipairs(A.offers()) do if o.kind == kind and (o.lie == true) == (lie == true) then return o end end return nil end
local food = 0
A.yourFood = function() return food end
do
    H.expect(offer("anyone") ~= nil and offer("who") == nil and offer("mine") ~= nil and offer("mine", true) ~= nil, "with nobody on: you can call, not ask a name")
    local _, n = A.say(offer("anyone"))
    pass(20)
    H.expect(n == 0 and #got == 1, "nobody there: silence")
    got = {}
    local open, shut = person(8300, 11661, { trust = 80, loner = 20 }), person(8400, 11661, { trust = 10, loner = 95, caution = 90 })
    _, n = A.say(offer("anyone"))
    pass(1)
    H.expect(#got == 0, "an answer takes a moment")
    pass(12)
    H.expect(n == 1 and #got == 1 and got[1].by == open.id, "the open one answers, the loner keeps quiet and heard it all the same")
    H.expect(shut.voices[G.key(player)] ~= nil and HN.Meet.met(shut, G.key(player)) == nil, "(they have heard your voice; that is not having met you)")
    for _ = 1, 40 do minutes(20) A.say(offer("anyone")) end
    H.expect(B.trust(shut, G.key(player)) < 0, "and calling into the dark all day makes nobody fond of you")
    pass(30)
    -- a weak set: they hear you, you don't hear them
    got = {}
    clear()
    local weak = person(8159 + 1500, 11661, { trust = 90, loner = 10 }, "WalkieTalkie1")
    local all = select(2, A.say(offer("anyone")))
    pass(12)
    H.expect(all == 0 and #got == 0 and A.count.silent == 1, "their set is too weak to reach back: they hear you, you never know")
    clear()
    -- six friendly people: not six answers
    for i = 1, 6 do person(8200 + i * 40, 11661, { trust = 85, loner = 15 }) end
    _, n = A.say(offer("anyone"))
    H.expect(n >= 1 and n <= 3, "a call to anybody: a few answer, not a choir (" .. n .. " of 6)")
    clear()
end

---------------------------------------------------------------------------
-- 4. One of them: name, how, where, news
---------------------------------------------------------------------------
do
    got = {}
    local a = person(8300, 11661, { trust = 85, loner = 20, caution = 30 })
    A.say(offer("anyone")) pass(12)
    H.expect(offer("who") ~= nil and offer("where") ~= nil and offer("come") ~= nil, "somebody has answered: more to say")
    A.say(offer("who")) pass(12)
    H.expect(HN.Talk.knowsName(a, player) and A.label(a) == S.fullName(a), "asked who they are, they say, and you know the name")
    H.expect(offer("who") == nil, "asked and answered")
    local marks = {}
    W.markHook = function(k, x, y) marks[#marks + 1] = { k, x, y } end
    A.say(offer("where")) pass(12)
    H.expect(marks[1] ~= nil and marks[1][2] == 8300 and got[#got].thought == "air.where", "where are you: said, and marked on your map (" .. got[#got].text .. ")")
    H.expect(a.places == nil and offer("news") ~= nil, "nothing known yet")
    A.say(offer("news")) pass(12)
    H.expect(got[#got].thought == "air.nothing", "nothing to tell: they say so")
    HN.Flee.danger(a, RT.walkState(a.id), HN.Flee.worldMinutes(), 8350, 11700, 0, 6)
    A.say(offer("news")) pass(12)
    H.expect(got[#got].thought == "air.dead" and marks[#marks][1] == "dead", "they ran into the dead: they tell you where (" .. got[#got].text .. ")")
    local c = #got
    A.say(offer("news")) pass(12)
    H.expect(got[#got].thought == "air.nothing", "the same news is not told twice")
    -- somebody wary
    clear() got = {} marks = {}
    local w = person(8300, 11661, { trust = 45, caution = 95, honesty = 80, loner = 20 })
    A.with = { id = w.id, at = HN.now() }
    N.set(w, "hunger", 0.3)
    A.BASE = 30
    A.say(offer("where")) pass(12)
    H.expect(got[1] ~= nil and got[1].thought == "air.notsaying" and #marks == 0, "a wary one will not say")
    w.pe.honesty = 10
    A.say(offer("where")) pass(12)
    H.expect(got[2].thought == "air.where" and w.airSaid.so == false and math.abs(marks[1][2] - 8300) > 500, "wary and not honest: they name another place, and your map believes it")
    cold[w.id] = true
    A.say(offer("where")) pass(12)
    H.expect(got[3].thought == "air.lure" and marks[2][2] == 8300, "one who means harm says it gladly: food, and come by")
    A.BASE = 3
    clear()
end

---------------------------------------------------------------------------
-- 5. They come: on foot, by the clock
---------------------------------------------------------------------------
do
    got = {}
    local kind = person(8159 + 400, 11661, { kindness = 90, trust = 80, nerve = 70, loner = 20 })
    local cowed = person(8159 + 420, 11661, { kindness = 40, trust = 60, nerve = 5, loner = 20 })
    RT.edgeDist = function(x, y) return 60 - math.max(math.abs(x - 8159), math.abs(y - 11661)) end
    local realCell = getCell
    HN.Body.findFreeSquare = function(x, y, z) return H.java("IsoGridSquare", { getX = function() return x end, getY = function() return y end, getZ = function() return z end }) end
    getCell = function() return H.java("IsoCell", { getGridSquare = function(_, x, y) return {} end }) end
    A.say(offer("help")) pass(14)
    H.expect(kind.come ~= nil and kind.come.why == "help" and cowed.come == nil, "you call for help: the kind one sets out, the frightened one does not")
    local said = {}
    for i = 1, #got do said[got[i].thought] = true end
    H.expect(said["air.coming"] and (said["air.cantscared"] or #got == 1), "and they say so")
    H.expect(HN.Paper.hour(kind, N.now(), 12) == nil and kind.come ~= nil, "far away their other hours wait")
    local x0 = kind.x
    C.step(HN.now()) minutes(30) C.step(HN.now())
    local mid = kind.x
    H.expect(mid < x0 and mid > 8159, "half an hour on, they are on the way (" .. x0 .. " to " .. mid .. ")")
    H.expect(math.abs((x0 - mid) - 30 / HN.Paper.walkMinutes(1)) < 3, "at a walk")
    for _ = 1, 40 do minutes(10) C.step(HN.now()) if kind.come == nil then break end end
    H.expect(kind.come == nil and C.last.what == "has come" and math.abs(kind.x - 8159) < 20, "and then they are there")
    H.expect(kind.pp == nil, "their own life goes on")
    -- lost companions find you again
    local mate = person(8159 + 300, 11661)
    P.join(mate, G.key(player), "love") mate.party.lost = HN.Places.now()
    C.start(mate, 8159, 11661, 0, G.key(player), "call")
    for _ = 1, 40 do C.step(HN.now()) minutes(10) if mate.come == nil then break end end
    H.expect(mate.party ~= nil and mate.party.lost == nil, "somebody who had lost you is with you again")
    -- nobody there
    local sent = person(9000, 11661)
    C.start(sent, 9200, 11661, 0, G.key(player), "call")
    for _ = 1, 60 do C.step(HN.now()) minutes(10) if sent.come == nil then break end end
    H.expect(sent.come == nil and G.level(sent, G.key(player)) > 0, "called out for nothing: they go home, and remember it")
    -- parched on the way
    local dry = person(12000, 11661)
    C.start(dry, 8159, 11661, 0, G.key(player), "call")
    N.set(dry, "thirst", 0.95) C.step(HN.now())
    H.expect(dry.come == nil and dry.pp == nil, "too thirsty: they give it up")
    H.expect(HN.disabled["come.paper"] == nil and HN.disabled["air.say"] == nil, "nothing failed along the way")
    -- a save in the middle
    C.start(sent, 8159, 11661, 0, G.key(player), "call")
    H.expect(pcall(serialize, sent), "somebody on their way can be saved")
    C.reset()
    H.expect(C.on[sent.id] == true, "and is on their way still after a load")
    getCell = realCell
    clear()
end

---------------------------------------------------------------------------
-- 6. Food, lies, and those who only listen
---------------------------------------------------------------------------
do
    got, food = {}, 0
    H.expect(offer("food", true) ~= nil and offer("food") == nil, "no food on you: the offer is marked as a lie")
    food = 5
    H.expect(offer("food") ~= nil, "with food it is true")
    local hungry = person(8400, 11661, { trust = 70, caution = 30 })
    N.set(hungry, "hunger", 0.6)
    local fed = person(8410, 11661, { trust = 50, caution = 60 })
    food = 0
    A.say(offer("food", true)) pass(12)
    H.expect(hungry.come ~= nil and hungry.come.why == "food" and fed.come == nil, "somebody hungry sets out for it, somebody who has eaten does not")
    local w = W.of(hungry, G.key(player))
    H.expect(w ~= nil and w.p ~= nil and w.p.k == "food", "it is a promise")
    hours(40) W.look(hungry)
    H.expect(w.how == "broken" and G.level(hungry, G.key(player)) > 0, "not kept: held against you")
    clear()
    -- the quiet ones
    local wolf = person(8700, 11661, { nerve = 85, ambition = 80, trust = 40, loner = 60 })
    cold[wolf.id] = true
    A.willHook = function() return -200 end
    got = {}
    local _, n = A.say(offer("mine")) pass(12)
    H.expect(n == 0 and #got == 0 and wolf.come ~= nil and wolf.come.why == "rob", "you say where you are, nobody answers, and somebody sets out")
    C.stop(wolf)
    A.say(offer("mine", true))
    H.expect(wolf.come ~= nil and HN.dist2(wolf.come.x, wolf.come.y, 8159, 11661) > 500 * 500 or wolf.come == nil, "told another place, it is not to you they go")
    C.stop(wolf)
    wolf.pe.nerve = 5 wolf.pe.ambition = 10
    A.say(offer("mine"))
    H.expect(wolf.come == nil, "one without the nerve stays where they are")
    A.willHook = nil
    -- a warning of yours
    clear()
    local a = person(8300, 11661, { trust = 80, loner = 10 })
    W.yours = function(k) return k == "dead" and { x = 8000, y = 11500, z = 0, n = 5 } or nil end
    got = {}
    A.say(offer("dead")) pass(12)
    H.expect(HN.Flee.dangerOn(a, RT.walkState(a.id), HN.Flee.worldMinutes(), 0, 8000, 11500, 8000, 11500, 5) ~= nil and got[1].thought == "air.thanks", "you warn them of the dead: they know from then on")
    A.say(offer("dead")) pass(12)
    H.expect(got[2].thought == "air.knew", "told again: they knew")
    W.yours = nil
    clear()
end

---------------------------------------------------------------------------
-- 7. They talk by themselves
---------------------------------------------------------------------------
do
    got = {}
    local a = person(8300, 11661, { loner = 50 })
    N.set(a, "thirst", 0.95)
    H.expect(A.need(a) == "water" and A.reason(a, 12) == "trouble", "parched with nothing to drink: they call for help")
    local b = person(8350, 11661, { kindness = 90, trust = 80, nerve = 70 })
    local e = Ca.read(instanceItem("Base.WaterBottle")) e.fl, e.ft, e.fp = 1, "Water", 0.5
    Ca.put(b, e)
    local marks = {}
    W.markHook = function(k, x, y) marks[#marks + 1] = { k, x, y } end
    local m = A.do_(a, "trouble")
    H.expect(m ~= nil and got[1].kind == "trouble" and marks[1] ~= nil and marks[1][2] == 8300, "you hear it, and where (" .. m.text .. ")")
    H.expect(b.come ~= nil and b.come.who == a.id and b.come.why == "aid", "another survivor with water to spare goes there")
    pass(12)
    H.expect(got[#got].by == b.id and got[#got].thought == "air.coming", "and says so")
    for _ = 1, 20 do C.step(HN.now()) minutes(5) if b.come == nil then break end end
    H.expect(b.come == nil and N.level(a, "thirst") >= 3 and a.inv[2] ~= nil, "they meet, and the water changes hands")
    A.with = { id = a.id, at = HN.now(), kind = "trouble" } a.air.need = "food"
    A.say(offer("coming")) pass(12)
    H.expect(W.of(a, G.key(player)).p ~= nil and got[#got].thought == "air.hurry", "you say you are coming: they count on it")
    for i = 1, 5 do a.air.calls = i end
    a.air.next = {} N.set(a, "thirst", 0.95) a.inv = { a.inv[1] } Ca.touch(a)
    H.expect(A.reason(a, 12) ~= "trouble", "after so many calls they give up calling")
    clear() got = {}
    -- strangers at night
    local c, d = person(8300, 11661, { loner = 10, trust = 80 }), person(8900, 11661, { loner = 10, trust = 80 })
    A.do_(c, "open") pass(20)
    H.expect(#got >= 3 and got[1].by == c.id and got[2].by == d.id and got[3].by == c.id, "one asks who is there, the other answers, and you overhear them")
    H.expect(c.voices[d.id] ~= nil and G.goodLevel(c, d.id) > 0, "they know each other a little from then on")
    H.expect(A.do_(d, "open") == nil, "a channel is not talked to pieces")
    -- an offer, and one who means harm
    clear() got = {}
    local wolf, lamb = person(8300, 11661, { honesty = 5 }), person(8500, 11661, { trust = 80, caution = 20 })
    cold[wolf.id] = true
    N.set(lamb, "hunger", 0.6)
    minutes(30)
    A.do_(wolf, "offer") pass(12)
    H.expect(got[1].thought == "air.offer" and lamb.come ~= nil and lamb.come.who == wolf.id, "food, says one who means harm; and somebody hungry goes there")
    clear() got = {}
    -- yours, far from you
    local mate = person(8600, 11661)
    P.join(mate, G.key(player), "love")
    A.share()
    H.expect(mate.yourCh == nil, "not near you: they don't know your channel")
    mate.x = 8160 RT.bodies[mate.id] = H.java("IsoZombie", { getX = function() return 8160 end, getY = function() return 11661 end, getZ = function() return 0 end })
    set.ch = 101400 A.share()
    H.expect(mate.yourCh == 101400 and R.channelOf(mate) == 101400, "beside you they turn to yours")
    RT.bodies[mate.id] = nil mate.x = 8600
    H.expect(A.reason(mate, 12) == "check", "apart from you: a word over the radio")
    A.do_(mate, "check") A.do_(mate, "check") A.do_(mate, "check")
    H.expect(#got == 3 and got[3].thought == "air.worried", "called three times with no answer they worry")
    A.say(offer("fine")) pass(12)
    H.expect(mate.air.missed == nil, "you answer: all is well")
    set.ch = 88000
    clear()
end

---------------------------------------------------------------------------
-- 8. The dead man's walkie
---------------------------------------------------------------------------
do
    got = {}
    local ann, bob = person(8300, 11661), person(8900, 11661)
    P.join(bob, ann.id, "love")
    R.set(bob) R.set(ann)
    local ch = R.channelOf(ann)
    local item
    RT.bodies[bob.id] = H.java("IsoZombie", { getCurrentSquare = function() return nil end, clearItemsToSpawnAtDeath = function() end, addItemToSpawnAtDeath = function(_, i) item = i end, getX = function() return 8900 end, getY = function() return 11661 end, getZ = function() return 0 end })
    Ca.onDeath(RT.bodies[bob.id], bob)
    H.expect(item ~= nil and item:getDeviceData():getIsTurnedOn() and item:getDeviceData():getChannel() == ch and item:getModData().HumanNatureWas.id == bob.id, "their walkie lies on the corpse: on, on their channel, and it says whose it was")
    HN.Folk.died(bob, RT.bodies[bob.id])
    RT.bodies[bob.id] = nil S.remove(bob.id) P.touch()
    H.expect(ann.missing ~= nil and ann.gone == nil and pcall(serialize, ann), "the one who was not there does not know")
    set.ch = ch
    A.miss(ann)
    for _ = 1, 400 do pass(1) if #got > 0 then break end end
    H.expect(#got == 1 and got[1].kind == "missing", "with that set you hear them calling (" .. (got[1] ~= nil and got[1].text or "nothing") .. ")")
    H.expect(offer("truth") ~= nil and offer("pose", true) ~= nil, "you can tell them, or say you are him")
    A.say(offer("pose", true)) pass(12)
    H.expect(got[2].thought == "air.relief" and ann.missing.posed ~= nil, "they believe it")
    hours(5) A.miss(ann) pass(10)
    H.expect(#got == 2, "and stop calling")
    hours(40) A.miss(ann)
    H.expect(got[3] ~= nil and got[3].thought == "air.notthem" and G.level(ann, G.key(player)) > 0, "he never came home: they know now, and hold it against you")
    N.set(ann, "hunger", 0) N.set(ann, "thirst", 0)
    A.say(offer("truth")) pass(12)
    H.expect(ann.missing == nil and ann.gone ~= nil and got[4].thought == "air.grief", "told the truth: they grieve")
    -- nobody ever answers
    ann.missing, ann.gone = { id = "x", name = "Bo Hale", first = "Bo", close = true, at = HN.Places.now(), n = 6, ch = 88000 }, nil
    hours(60) A.miss(ann)
    H.expect(ann.missing == nil and ann.gone[1].name == "Bo Hale" and A.last.thought == "air.goodbye", "in the end they say goodbye (" .. A.last.text .. ")")
    set.ch = 88000
    clear()
end

---------------------------------------------------------------------------
-- 8b. News of the world (HN_News is another module: here only as much of it as the radio asks for)
---------------------------------------------------------------------------
do
    got = {}
    local heard = {}
    local a, b, far = person(8300, 11661, { trust = 80, caution = 20 }), person(8350, 11661), person(8159, 11661 + 9000)
    H.expect(A.topic(a, G.key(player)) == nil, "without a news module: nothing changes")
    local pieces = { { o = "n1:1", k = "fight", x = 8159, y = 11661, who = "zz", wn = "Lou Reed", on = "May West", hops = 0, sure = 1 }, { o = "n1:2", k = "hurt", x = 8159, y = 11661, who = "zz", wn = "Lou Reed", hops = 0, sure = 1 } }
    HN.News = { top = function(r, n, now, skip) local out = {} for _, p in ipairs(r == a and pieces or {}) do if not skip(p) then out[#out + 1] = p end end return out end,
        worth = function() return 5 end, bend = function(p) p.x = p.x + 100 return true end, hear = function(o, p, by) heard[#heard + 1] = { o.id, p, by } return p end }
    A.with = { id = a.id, at = HN.now() }
    A.say(offer("news")) pass(12)
    H.expect(got[1] ~= nil and got[1].thought == "air.fight" and string.find(got[1].text, "Lou Reed", 1, true) ~= nil and string.find(got[1].text, "May West", 1, true) ~= nil, "news of the world is told in words (" .. got[1].text .. ")")
    H.expect(#heard == 1 and heard[1][1] == b.id and heard[1][3] == "radio" and heard[1][2].x == 8259 and pieces[1].x == 8159, "whoever hears it knows it, as it was told: bent; the teller's own stays")
    A.say(offer("news")) pass(12)
    H.expect(got[2].thought == "air.nothing", "who is hurt is not for a voice they don't know, and nothing is told twice")
    B.deed(a, G.key(player), "saved", "you")
    A.say(offer("news")) pass(12)
    H.expect(got[3].thought == "air.hurt", "for somebody they trust it is")
    HN.News = nil
    -- a death somebody hears of another way
    local c = person(8300, 11700)
    c.missing = { id = "x", name = "Bo Hale", first = "Bo", close = true, at = HN.Places.now(), n = 1, ch = 88000 }
    c.gone = { { name = "Bo Hale", at = HN.Places.now(), close = true } }
    A.miss(c)
    H.expect(c.missing == nil and #c.gone == 1, "told of it by somebody else, they stop calling")
    clear()
end

---------------------------------------------------------------------------
-- 8c. The name they give you
---------------------------------------------------------------------------
do
    got = {}
    local F, me = HN.Fame, G.key(player)
    local a, b, c, d = person(8165, 11661), person(8170, 11661), person(8175, 11661, { trust = 60 }), person(9000, 11661)
    local function kill(...) for _, r in ipairs({ ... }) do G.add(r, me, 40, nil, { k = "saw", what = "killing Tom Hale" }) end end
    kill(a, b)
    H.expect(F.name() == nil and a.fame == nil, "one killing, seen by two: no name for it yet")
    minutes(60)
    kill(b)
    H.expect(F.name() ~= nil and F.words(F.name().s, F.name().t) == "the Butcher of Rosewood", "a second one: they have a name for you (" .. F.words(F.name().s, F.name().t) .. ")")
    H.expect(a.fame ~= nil and a.fame.own and b.fame.own and c.fame == nil and d.fame == nil, "whoever saw either knows it, nobody else")
    local t0 = B.trust(c, me)
    P.tell(a, c, RT.walkState(a.id), RT.walkState(c.id), HN.Places.now())
    H.expect(c.fame ~= nil and not c.fame.own and B.trust(c, me) < t0 - 10, "told of you by one who likes them: they trust you less before you have met (" .. HN.round(t0) .. " to " .. HN.round(B.trust(c, me)) .. ")")
    H.expect(F.worth(a) == 0, "who saw it has an opinion of their own already")
    local topic, it, k = A.topic(c, d.id)
    H.expect(topic ~= nil and topic.name == "fame", "worth telling on the radio")
    local m = A.tellNews(c, d.id, topic, it, k)
    H.expect(d.fame ~= nil and string.find(m.text, "the Butcher of Rosewood", 1, true) ~= nil or string.find(m.text, "The Butcher of Rosewood", 1, true) ~= nil and d.fame ~= nil, "and heard there (" .. m.text .. ")")
    -- before you
    local said = {}
    local say0, quiet0 = HN.Talk.say, HN.Stance.quiet
    HN.Talk.say = function(id, _, key, args) said[#said + 1] = HN.Talk.text(key, args) return true end
    HN.Stance.quiet = function() return false end
    RT.bodies[c.id] = H.java("IsoZombie", { getCurrentSquare = function() return nil end, getX = function() return 8160 end, getY = function() return 11661 end, getZ = function() return 0 end })
    player.__methods.getCurrentSquare = function() return nil end
    local bo, sn = HN.Places.buildingOf, HN.Feud.seenIn
    HN.Places.buildingOf, HN.Feud.seenIn = function() return nil end, function() end
    HN.Sense.onSee(c, player, 400, RT.walkState(c.id), HN.now())
    H.expect(#said == 0, "far off they do not know you")
    HN.Sense.onSee(c, player, 9, RT.walkState(c.id), HN.now())
    HN.Sense.onSee(c, player, 9, RT.walkState(c.id), HN.now() + 5000)
    H.expect(#said == 1 and string.find(string.lower(said[1]), "the butcher of rosewood", 1, true) ~= nil, "near, they say who they take you for, once (" .. tostring(said[1]) .. ")")
    HN.Talk.say, HN.Stance.quiet, HN.Places.buildingOf, HN.Feud.seenIn = say0, quiet0, bo, sn
    RT.bodies[c.id] = nil
    hours(24 * 31)
    H.expect(F.worth(c) == 0, "a month later what was heard counts for nothing")
    -- another life
    for i = 1, 5 do minutes(60) B.deed(d, me, "treated", "you") end
    H.expect(F.name().s == "angel" and d.fame.s == "angel" and d.fame.own, "do good for longer than you did harm, and the name changes (" .. F.words(F.name().s, F.name().t) .. ")")
    H.expect(a.fame.s == "butcher" and A.topic(a, c.id) == nil or a.fame.s == "butcher", "whoever has not heard still thinks of the old one")
    G.add(a, d.id, 40, nil, { k = "saw", what = "killing Tom Hale" })
    H.expect(F.name().s == "angel", "what others do is not yours")
    G.add(a, me, 5, nil, { k = "told", what = "what they were told" })
    H.expect(F.bad(5, { k = "told", what = "killing x" }) == nil, "hearsay is no deed")
    H.expect(HN.disabled["fame.deed"] == nil and HN.disabled["fame.meet"] == nil and pcall(serialize, live), "nothing failed, and all of it can be saved")
    local th = HN.Thread.context(a.id, a, RT.walkState(a.id), nil, player)
    H.expect(HN.Thread.fact(th, "you.famous") and HN.Thread.fact(th, "heard.of.you") and not HN.Thread.fact(th, "heard.good"), "you can ask them what people say about you")
    HN.Store.houses("fame").name, HN.Store.houses("fame").deeds = nil, nil
    clear()
end

---------------------------------------------------------------------------
-- 8d. Last words
---------------------------------------------------------------------------
do
    local L, H9, me = HN.LastWords, HN.Health, G.key(player)
    local ann, bob, eve = person(8162, 11661), person(8900, 11661), person(8163, 11661)
    P.join(bob, ann.id, "love")
    for _ = 1, 3 do B.deed(eve, bob.id, "saved", "Bob") end
    local said, say0, over0, want0 = {}, HN.Talk.say, H9.overall, H9.wantsBandage
    HN.Talk.say = function(id, _, key, args) said[#said + 1] = HN.Talk.text(key, args) return true end
    local hp, bleeds = 60, true
    H9.overall = function(r) return r == ann and hp or 100 end
    H9.wantsBandage = function(r) return r == ann and bleeds and 1 or nil end
    local body = H.java("IsoZombie", { getCurrentSquare = function() return nil end, getX = function() return 8162 end, getY = function() return 11661 end, getZ = function() return 0 end })
    ann.hp = {}
    RT.bodies[ann.id] = body
    local st = RT.walkState(ann.id)
    st.seesPlayer = true
    A.watch(HN.now())
    H.expect(#said == 0, "hurt, but not dying: nothing")
    hp = 15 bleeds = false A.watch(HN.now())
    H.expect(#said == 0, "bandaged, they will live")
    bleeds = true A.watch(HN.now()) A.watch(HN.now() + 5000)
    H.expect(#said == 1 and string.find(said[1], S.fullName(bob), 1, true) ~= nil, "bleeding out beside you: once, and they want somebody to know (" .. tostring(said[1]) .. ")")
    H.expect(L.forOne(bob) == nil, "while they live there is nothing to tell")
    RT.bodies[ann.id] = nil
    HN.Folk.died(ann, nil) S.remove(ann.id) P.touch()
    local c = HN.Thread.context(bob.id, bob, RT.walkState(bob.id), nil, player)
    H.expect(HN.Thread.fact(c, "word.for.them") and HN.Thread.slot(c, "from") == S.fullName(ann), "dead: there is something to tell the other")
    H.expect(L.forOne(eve) == nil, "and nobody else")
    local t0 = B.trust(bob, me)
    HN.Thread.effects["bringword"](c)
    H.expect(B.trust(bob, me) > t0 + 5 and L.forOne(bob) == nil and bob.missing == nil and #bob.gone >= 1, "told: they know now, and will not forget who came")
    local n = 0
    for i = 1, #bob.gone do if bob.gone[i].name == S.fullName(ann) then n = n + 1 end end
    H.expect(n == 1, "and mourn them once")
    -- nobody to tell
    local lou = person(8162, 11661)
    lou.hp, said = {}, {}
    H9.overall = function(r) return r == lou and 10 or 100 end
    H9.wantsBandage = function(r) return r == lou and 1 or nil end
    RT.bodies[lou.id] = body RT.walkState(lou.id).seesPlayer = true
    A.watch(HN.now())
    H.expect(#said == 1 and string.find(said[1], "{", 1, true) == nil and next(player:getModData().HumanNatureWords) == nil, "with nobody left they only want you to stay (" .. tostring(said[1]) .. ")")
    HN.Talk.say, H9.overall, H9.wantsBandage = say0, over0, want0
    H.expect(HN.disabled["last.look"] == nil, "nothing failed")
    clear()
end

---------------------------------------------------------------------------
-- 8e. What two readers found (each was so, once)
---------------------------------------------------------------------------
do
    local me, mc = G.key(player), getCell
    local FFS = HN.Body.findFreeSquare
    -- told to wait, then called
    local w = person(8300, 11661)
    P.join(w, me, "love") w.party.stay = { x = 1, y = 1, z = 0 }
    C.start(w, 8159, 11661, 0, me, "call")
    H.expect(w.party.stay == nil and C.score(w, {}) > 60, "told to wait, and called later: the call is the newer word")
    clear()
    -- to the edge of the loaded ground, and on
    local g = person(8159, 11661)
    C.start(g, 9000, 11661, 0, "nobody", "aid")
    HN.Body.findFreeSquare = function(x, y, z) if x > 8175 then return nil end return H.java("IsoGridSquare", { getX = function() return x end, getY = function() return y end, getZ = function() return z end }) end
    local went, go0 = nil, HN.Goals.go
    HN.Goals.go = function(_, _, _, _, x) went = x end
    C.own(H.java("IsoZombie", { getX = function() return 8159 end, getY = function() return 11661 end, getZ = function() return 0 end }), g, {}, {}, HN.now())
    H.expect(went ~= nil and went > 8165 and went <= 8175, "a long way: as far as the loaded ground goes, and on from there on paper (" .. tostring(went) .. ")")
    HN.Goals.go, HN.Body.findFreeSquare = go0, FFS
    clear()
    -- a death right beside them; and a second one
    local a, b, c = person(8300, 11661), person(8302, 11661), person(8800, 11661)
    P.join(b, a.id, "love") P.join(c, a.id, "love")
    HN.Folk.died(b, nil) S.remove(b.id) P.touch()
    H.expect(a.missing == nil and #a.gone == 1, "somebody who dies at their side needs no calling")
    local n = person(8900, 11661) P.join(n, a.id, "love")
    HN.Folk.died(c, nil) S.remove(c.id) P.touch()
    H.expect(a.missing ~= nil and a.missing.id == c.id, "far off: they wonder")
    HN.Folk.died(n, nil) S.remove(n.id) P.touch()
    H.expect(a.missing.id == n.id and a.gone[#a.gone].name == S.fullName(c), "a second one: the first is mourned, not forgotten")
    clear()
    -- food offered, and it is they who turn back
    local f = person(8400, 11661)
    W.promise(f, me, "food") C.start(f, 8159, 11661, 0, me, "food") C.stop(f, "too hungry or thirsty to go on")
    hours(48) W.look(f)
    H.expect(G.level(f, me) == 0, "they turned back by themselves: you broke no promise")
    W.promise(f, me, "food") C.start(f, 8159, 11661, 0, me, "food") C.stop(f, "nobody came")
    hours(48) W.look(f)
    H.expect(G.level(f, me) > 0, "they came, and you were not there: you did")
    clear()
    -- in need, and had to move on
    getCell = function() return H.java("IsoCell", { getGridSquare = function() return nil end }) end
    local poor, good = person(8300, 11661), person(8600, 11661)
    C.start(good, poor.x, poor.y, 0, poor.id, "aid")
    C.step(HN.now()) minutes(5) poor.x = 8200
    for _ = 1, 60 do C.step(HN.now()) minutes(5) if good.come == nil then break end end
    H.expect(good.come == nil and C.last.what == "has come" and math.abs(good.x - 8200) < 20 and G.level(good, poor.id) == 0, "whoever comes to help goes after them")
    -- those who go with somebody go along
    local lead, tail = person(8600, 11661), person(8600, 11661)
    P.join(tail, lead.id, "love")
    C.start(lead, 8159, 11661, 0, me, "call") C.step(HN.now()) minutes(20) C.step(HN.now())
    H.expect(lead.x < 8590 and tail.x == lead.x, "their people come with them")
    clear()
    getCell = mc
    -- beside you
    got = {}
    local near = person(8161, 11661, { trust = 90, loner = 5 })
    RT.bodies[near.id] = H.java("IsoZombie", { getX = function() return 8161 end, getY = function() return 11661 end, getZ = function() return 0 end })
    local _, k = A.say(offer("anyone")) pass(12)
    H.expect(k == 0 and #got == 0, "whoever stands beside you does not answer by radio")
    RT.bodies[near.id] = nil
    clear()
    -- marks
    local marks = 0
    W.markHook = function() marks = marks + 1 end
    for _ = 1, 6 do A.mark("other", 8300, 11661) end A.mark("other", 8900, 11661) A.mark("dead", 8300, 11661)
    H.expect(marks == 3, "one mark for one thing in one place")
    -- another channel
    local x = person(8300, 11661)
    A.speak(x, "air.call", nil, { ch = 88000 })
    H.expect(A.talkingTo() == x, "you hear them: that is who you talk to")
    set.ch = 90000
    H.expect(A.talkingTo() == nil and offer("who") == nil, "turned to another channel, they are not there")
    set.ch = 88000
    H.expect(A.known()[1].open and A.known()[1].ch == 88000, "the open channel is always in the list")
    clear() player:getModData().HumanNatureRadio = nil
    H.expect(#A.known() == 1 and A.known()[1].open and #A.known()[1].names == 0, "before you have heard anybody, too")
    -- you walk on with the window open
    local o = offer("help")
    set.x = 8159 set.y = 10900
    A.say(o)
    H.expect(string.find(A.log[#A.log].text, "north of Rosewood", 1, true) ~= nil, "where you are is where you are as you say it (" .. A.log[#A.log].text .. ")")
    set.y = 11661
    clear()
end

---------------------------------------------------------------------------
-- 9. Whole days, everybody at once: nothing breaks, the air is not full
---------------------------------------------------------------------------
do
    got = {}
    A.GREY = 8
    HN.FarFolk.ON, HN.Mood.ON = true, true
    getCell = function() return H.java("IsoCell", { getGridSquare = function() return nil end }) end
    ArrayList = { new = function() return H.java("ArrayList", { size = function() return 0 end, get = function() return nil end }) end }
    local l = {}
    for i = 1, 30 do
        local r = person(8159 + (HN.mod(i * 397, 3000) - 1500), 11661 + (HN.mod(i * 811, 3000) - 1500), { trust = HN.mod(i * 37, 100), kindness = HN.mod(i * 53, 100), loner = HN.mod(i * 71, 100), caution = HN.mod(i * 29, 100), honesty = HN.mod(i * 91, 100), nerve = HN.mod(i * 13, 100) }, i <= 20 and "WalkieTalkie2" or false)
        l[i] = r
        if HN.mod(i, 7) == 0 then cold[r.id] = true end
    end
    P.join(l[2], l[1].id, "love") P.join(l[4], l[3].id, "need")
    for hr = 1, 72 do
        for i = 1, 30 do
            local r = S.get(l[i].id)
            if r ~= nil then
                if HN.mod(hr, 9) == 0 then N.set(r, "thirst", 0) N.set(r, "hunger", 0.2) N.set(r, "fatigue", 0) end
                A.hour(r.id)
                if r.missing ~= nil then A.miss(r) end
            end
        end
        for _ = 1, 6 do pass(26) minutes(10) C.step(HN.now()) end
    end
    local bad = nil
    for k in pairs(HN.disabled) do if string.find(k, "^air") or string.find(k, "^come") or string.find(k, "^radio") or string.find(k, "^folk") then bad = k end end
    H.expect(bad == nil, "three days of 30 people: nothing switched off (" .. tostring(bad) .. ")")
    local a = A.count.sent / 72
    H.expect(a > 0.2 and a < 12, "20 sets: " .. math.floor(a * 10) / 10 .. " things said in a game hour")
    H.expect(#A.queue < 40, "nothing piles up (" .. #A.queue .. ")")
    H.expect(pcall(serialize, live), "all of it can be saved")
end
---------------------------------------------------------------------------
-- 10. The window
---------------------------------------------------------------------------
do
    HN.FarFolk.ON, HN.Mood.ON = false, false
    A.GREY, A.willHook = 0, nil
    local keep = { getText, getCore, getModStorage }
    local px = 16
    Keyboard = { KEY_T = 20, KEY_K = 37, KEY_CAPITAL = 58, KEY_COMMA = 51, KEY_ESCAPE = 1, KEY_1 = 2 }
    Joypad = { AButton = 0, BButton = 1, XButton = 2 }
    UIFont = { Small = "small", Medium = "medium" }
    local opt = { addKeyBind = function(_, id, name, v) return { getValue = function() return v end } end, addComboBox = function() return { addItem = function() end, getValue = function() return RADIO_LOOK or 1 end } end,
        addTickBox = function() return { getValue = function() return false end } end, addButton = function() end }
    PZAPI = { ModOptions = { create = function() return opt end, getOptions = function() return opt end, load = function() end } }
    getKeyName = function(k) return k == 51 and "COMMA" or "?" end
    getCore = function() return H.java("Core", { getScreenWidth = function() return 1920 end, getScreenHeight = function() return 1080 end }) end
    local function wide(fo, t) return math.floor(#t * (fo == "medium" and px + 6 or px) * 0.42) end
    getTextManager = function() return H.java("TextManager", { getFontHeight = function(_, fo) return fo == "medium" and px + 6 or px end, MeasureStringX = function(_, fo, t) return wide(fo, t) end }) end
    getTexture = function(n) return n end
    local files, drawn, up, mouse = {}, {}, {}, { 0, 0, false }
    getModStorage = function() return { exists = function(_, n) return files[n] ~= nil end, reader = function(_, n) return { readLine = function() return (string.gsub(files[n], "\n.*", "")) end, close = function() end } end,
        writer = function(_, n) files[n] = "" return { write = function(_, t) files[n] = files[n] .. t end, close = function() end } end } end
    ISPanel = {}
    ISPanel.__index = ISPanel
    function ISPanel:derive() local c = setmetatable({}, { __index = self }) c.__index = c return c end
    function ISPanel.new(c, x, y, w, h) return setmetatable({ x = x, y = y, width = w, height = h }, c) end
    for _, n in ipairs({ "initialise", "createChildren", "setVisible", "bringToTop", "setWantKeyEvents" }) do ISPanel[n] = function() end end
    function ISPanel:addToUIManager() up[self] = true end
    function ISPanel:removeFromUIManager() up[self] = nil end
    function ISPanel:setX(v) self.x = v end function ISPanel:setY(v) self.y = v end function ISPanel:setWidth(v) self.width = v end function ISPanel:setHeight(v) self.height = v end
    function ISPanel:getMouseX() return mouse[1] end function ISPanel:getMouseY() return mouse[2] end function ISPanel:isMouseOver() return mouse[3] end
    function ISPanel:drawRect(x, y, w, h, a, r, g, b) assert(x and y and w and h and a and r and g and b, "a rect with a hole in it") drawn[#drawn + 1] = { "rect", x, y, w, h, a, r, g, b } end
    function ISPanel:drawRectBorder(x, y, w, h, a, r, g, b) drawn[#drawn + 1] = { "border", x, y, w, h, a, r, g, b } end
    function ISPanel:drawText(t, x, y, r, g, b, a, fo) assert(type(t) == "string", "text") drawn[#drawn + 1] = { "text", x, y, t, fo, a, r, g, b } end
    function ISPanel:drawTextCentre(t, x, y, r, g, b, a, fo) drawn[#drawn + 1] = { "text", x - wide(fo, t) / 2, y, t, fo, a, r, g, b } end
    function ISPanel:drawTextureScaled() end
    package.loaded["RadioCom/ISRadioWindow"] = true
    package.loaded["ISUI/ISPanel"], package.loaded["HumanNature/HN_TalkUI"] = true, true
    HN.TalkUI = { wrap = function(text, fo, w)
        local out, line = {}, nil
        for word in string.gmatch(text, "%S+") do
            local try = line == nil and word or line .. " " .. word
            if line ~= nil and wide(fo, try) > w then out[#out + 1] = line line = word else line = try end
        end
        if line ~= nil then out[#out + 1] = line end
        return out
    end }
    for _, m in ipairs({ "HN_Options", "HN_Style", "HN_RadioUI" }) do package.loaded["HumanNature/" .. m] = nil end
    clear() got = {}
    player:getModData().HumanNatureRadio = nil
    -- your own walkie, as the game has it
    local d, ds = device(RADIOS.WalkieTalkie4, true)
    local bag, hand = {}, nil
    player.__methods.getEquipedRadio = function() return hand end
    player.__methods.getVehicle = function() return nil end
    player.__methods.getInventory = function() return H.java("ItemContainer", { getItems = function() return jlist(bag) end, getAllEvalRecurse = function(_, fn) local o = {} for _, it in ipairs(bag) do if fn(it) then o[#o + 1] = it end end return jlist(o) end }) end
    getZomboidRadio = function() return H.java("ZomboidRadio", { getDevices = function() return jlist({}) end, SendTransmission = function(_, x, y, ch, text, guid, codes, r, g, b, range, tv)
        assert(guid == "" and string.find(codes, "^HNR=%d+$") and tv == false and range > 0, "what the game is handed")
        if BADWEATHER then codes, text = "", "h..lo <bzzt>" end
        if hand ~= nil and ds.on and ds.ch == ch then fire("OnDeviceText", "", codes, -1, -1, -1, text, hand) end
    end }) end
    package.loaded["HumanNature/HN_Air"] = nil
    A = require "HumanNature/HN_Air"
    A.GREY = 0
    A.toYou0 = A.toYou
    local RU = require "HumanNature/HN_RadioUI"
    RT.active = true
    fire("OnKeyPressed", 20)
    H.expect(not RU.open, "another key: nothing")
    fire("OnKeyPressed", 51)
    local w = RU.win
    H.expect(RU.open and up[w] and w.s.why == "none" and #w.offers == 0 and string.find(w.said[1].text, "You need a radio", 1, true) ~= nil, "no walkie at all: it says what you need")
    local slot = -1
    bag[1] = H.java("Radio", { getDeviceData = function() return d end, getAttachedSlot = function() return slot end })
    ds.on = false
    ISInventoryPaneContextMenu = { equipWeapon = function(it) hand = it end }
    d.__methods.playSoundSend = function() end d.__methods.getIsBatteryPowered = function() return true end
    w.lookAt = nil w:prerender()
    H.expect(w.s.why == "bag" and w.rows[1] == "Take out your walkie-talkie", "one in your bag: it offers to take it out")
    w:pick(1)
    H.expect(hand == bag[1] and ds.on and w.s.why == nil and w.big == "88.0", "one click: in your hand, switched on, on 88.0")
    H.expect(w.rows[1] == "Is anybody out there?", "and you can talk")
    -- somebody answers through the game's own radio
    local ann = person(8400, 11661, { trust = 85, loner = 10, caution = 20 })
    ann.first, ann.last, ann.female = "Ann", "Hale", true
    w:pick(1) pass(12) w.lookAt = nil w:prerender()
    H.expect(#A.log == 2 and A.log[2].name == "A woman's voice" and #w.said >= 2 and w.said[1].you, "you call, a voice answers, both are in the window")
    H.expect(w.rows[1] == "Who am I talking to?" and #w.chans == 1 and w.chans[1].mhz == "88.0", "now there is somebody to ask, and the channel is in the list (" .. w.rows[1] .. ", " .. #w.chans .. ")")
    w:pick(1) pass(12) w.lookAt = nil w:prerender()
    H.expect(w.chans[1].names == "Ann Hale", "with a name, once you have it")
    -- places
    local L = w.L
    H.expect(w.x + L.w <= 1920 and w.y + L.h <= 1080 and L.h <= 1080 * RU.MOST_H + 60, "on the screen, and not all over it (" .. L.w .. " x " .. L.h .. ")")
    H.expect(w:under(L.dialX + 10, L.dialY + 5) == "dial" and w:under(L.rowX + 20, L.rowsY + 3) == "row" and w:under(L.pad + 5, L.midY + px * 1.6) == "chan", "what is under the mouse")
    w:onMouseDown(L.dialX + math.floor(L.dialW * 0.5), L.dialY + 5) w:onMouseUp(L.dialX + math.floor(L.dialW * 0.5), L.dialY + 5)
    H.expect(ds.ch > 110000 and ds.ch < 126000 and HN.mod(ds.ch, 200) == 0, "a click on the dial tunes to there (" .. w.big .. ")")
    local cx = L.dialX + math.floor(L.dialW * RU.at(88000)) + 3
    w:onMouseDown(cx, L.dialY + 5) w:onMouseUp(cx, L.dialY + 5)
    H.expect(ds.ch == 88000, "a click beside a mark means the mark")
    mouse[1], mouse[2] = L.dialX + 50, L.dialY + 5
    w:onMouseWheel(-1)
    H.expect(ds.ch == 88200, "the wheel turns it a step")
    -- the scan
    w:does("scan")
    H.expect(RU.scanning, "scanning")
    -- (game time goes on by ms, and the window is drawn)
    local function wait(ms) for _ = 1, ms / 100 do nowMs = nowMs + 100 HN.tick(getTimestampMs(), 1, false) w:prerender() end end
    w:prerender()
    H.expect(ds.ch == 88200, "the first step waits its moment too")
    RU.scan() RU.scan() RU.scan() RU.scan()
    w:prerender()
    H.expect(RU.scanning and ds.ch == 88200, "pressing it over and over gets you nowhere sooner")
    wait(1000)
    H.expect(ds.ch == 88600 and w.big == "88.6", "half a second a channel, and your set is really there (" .. ds.ch .. ")")
    local n0 = #A.log
    A.speak(ann, "air.call", nil, { ch = 88000 })
    H.expect(RU.scanning, "a voice where the needle is not: the scan goes on")
    A.speak(ann, "air.call", nil, { ch = 88600 })
    H.expect(not RU.scanning and ds.ch == 88600 and A.log[#A.log].kind == nil and A.log[#A.log].who == ann.id, "a voice where it is: it stops, and you hear it")
    -- somebody has just been talking there
    A.speak(ann, "air.call", nil, { ch = 89600 })
    n0 = #A.log
    w:does("scan") wait(2400)
    H.expect(RU.scanning and #A.log == n0, "not there yet")
    wait(200)
    H.expect(not RU.scanning and ds.ch == 89600 and #A.log == n0 + 1 and A.log[#A.log].kind == "warm", "it stops where somebody talked a moment ago, and says so (" .. ds.ch .. ")")
    -- by hand: nothing is told you, however fast you turn it
    A.speak(ann, "air.call", nil, { ch = 90200 })
    n0 = #A.log
    for _ = 1, 3 do w:onMouseWheel(1) end
    H.expect(ds.ch == 89000 and #A.log == n0, "the wheel (" .. ds.ch .. ")")
    for _ = 1, 6 do w:onMouseWheel(-1) wait(100) end
    H.expect(ds.ch == 90200 and #A.log == n0, "turned past it by hand: no word that somebody was there")
    w:onMouseWheel(1) w:does("scan") wait(400)
    H.expect(#A.log == n0, "nor by turning next to it and scanning, before its moment is over")
    -- broken off: back where you were; and your own do not follow the needle about
    local from = RU.from
    RU.hot = {}
    local shared, meet = 0, HN.Radio.meetYours
    HN.Radio.meetYours = function() shared = shared + 1 end
    local own9 = A.yourSet
    local asked9 = 0
    A.yourSet = function() asked9 = asked9 + 1 return own9() end
    local yours9 = HN.Radio.yours
    HN.Radio.yours = function() return true end
    RT.bodies[ann.id] = RT.bodies[ann.id] or H.java("IsoZombie", {})
    asked9 = 0
    A.share()
    H.expect(asked9 == 0, "while it scans, nobody follows your set")
    wait(1000)
    H.expect(ds.ch ~= from, "(on its way)")
    w:does("scan")
    H.expect(not RU.scanning and ds.ch == from, "stopped by you: back on the channel you had (" .. ds.ch .. ")")
    asked9 = 0
    A.share()
    H.expect(asked9 == 1, "and they are with you on that one")
    RT.bodies[ann.id] = nil
    A.yourSet, HN.Radio.yours, HN.Radio.meetYours = own9, yours9, meet
    w:does("scan") wait(1000) RU.close()
    H.expect(ds.ch == from, "the window shut: the same")
    RU.show() w = RU.win
    w:does("scan") wait(1000)
    local held = hand
    hand = nil bag[1] = nil
    wait(1000)
    H.expect(not RU.scanning and ds.ch == from, "put away: the same")
    hand = held bag[1] = held
    w:fill() w:does("scan") wait(1000)
    w:onJoypadDirRight()
    H.expect(not RU.scanning and ds.ch == from + 600, "turning it stops the scan, from where it was (" .. ds.ch .. ")")
    -- the whole dial
    RU.hot = {}
    A.speak(ann, "air.call", nil, { ch = 88000 })
    RU.tune(88000) w:fill() w:does("scan")
    local t0 = HN.now()
    while RU.scanning and (ds.ch ~= 88000 or HN.now() - t0 < 1000) and HN.now() - t0 < 400000 do wait(100) end
    H.expect(ds.ch == 88000 and RU.scanning and HN.now() - t0 > 150000 and HN.now() - t0 < 180000, "once round the dial takes minutes; what was said that long ago is gone (" .. (HN.now() - t0) .. ")")
    local own = isGamePaused
    isGamePaused = function() return true end
    local at0 = ds.ch
    for _ = 1, 20 do nowMs = nowMs + 100 w:prerender() end
    isGamePaused = own
    H.expect(ds.ch == at0, "paused: no free scan")
    HN.tick(getTimestampMs(), 1, false)
    w:does("scan") RU.tune(88000) w:fill()
    A.speak(ann, "air.call", nil, { ch = 88000 })
    H.expect(not RU.scanning and A.log[#A.log].who == ann.id, "on your own channel again")
    -- bad weather: the game garbles the words and throws our number away
    local nl = #A.log
    BADWEATHER = true
    A.speak(ann, "air.call", nil, { ch = 88000 })
    BADWEATHER = nil
    H.expect(#A.log == nl + 1 and A.log[#A.log].text == "h..lo <bzzt>", "in a storm you still hear somebody, garbled")
    A.toYou({ id = 1, by = ann.id, x = 8159 + 9000, y = 11661, r = 8000, ch = 88000, text = "x" })
    H.expect(#A.log == nl + 1, "somebody out of range is static, whatever set you sit at")
    -- a set that is on somewhere else
    local m = A.speak(ann, "air.call", nil, { ch = 94200 })
    fire("OnDeviceText", "", "HNR=" .. m.id, 8300, 11661, 0, "x", nil)
    H.expect(#A.log == nl + 1, "a radio you left on at home tells you nothing")
    fire("OnDeviceText", "", "HNR=" .. m.id, 8161, 11661, 0, "x", nil)
    H.expect(#A.log == nl + 2, "one that stands beside you does")
    -- why it is dark
    ds.on = false hand = nil slot = 0
    H.expect(RU.state().why == "off" and RU.state().d == d, "on your belt, switched off: it only has to be switched on")
    d.__methods.getIsBatteryPowered = function() return false end ds.nopower = true
    H.expect(RU.state().why == "nopower", "no power for it: it says so")
    d.__methods.getIsBatteryPowered = function() return true end ds.nopower = nil slot = -1 hand = bag[1] ds.on = true
    -- small screens and big letters
    local tall = nil
    for _, scr in ipairs({ { 1280, 720 }, { 1366, 768 }, { 1920, 1080 }, { 3840, 2160 } }) do
        for _, f9 in ipairs({ 14, 19, 25, 33 }) do
            local q = RU.layout(scr[1], scr[2], f9, HN.Style.get("vanilla"), 5, 12)
            if q.h > scr[2] or q.rows < 2 or q.lines < 2 then tall = scr[1] .. "x" .. scr[2] .. " at " .. f9 .. ": " .. q.h end
        end
    end
    H.expect(tall == nil, "it fits every screen with every size of letters (" .. tostring(tall) .. ")")
    H.expect(RU.layout(1920, 1080, 16, HN.Style.get("sleek"), 5, 12).rows == 7, "with room, seven things to say")
    local wide0 = getTextManager
    px = 36 w:fill()
    local cut, lies = false, 0
    for i, o in ipairs(w.offers) do if o.lie then lies = lies + 1 if string.sub(w.rows[i], -7) ~= "(a lie)" then cut = true end end end
    H.expect(lies >= 1 and not cut, "a lie is marked as one, however big the letters")
    px = 16 w:fill()
    -- keys
    mouse[3] = false
    H.expect(not w:isKeyConsumed(2) and w:isKeyConsumed(1) and w:isKeyConsumed(51), "the numbers stay the hotbar's while the mouse is elsewhere")
    mouse[3] = true
    H.expect(w:isKeyConsumed(2), "with the mouse on it they are the window's")
    -- colours: the third one on the needle, and on the line under the mouse
    w.sel = nil w.lookAt = nil drawn = {} w:prerender()
    local function hot() local n = 0 for _, q in ipairs(drawn) do if q[1] == "rect" and q[7] == 0.886 then n = n + 1 end end return n end
    H.expect(hot() == 1, "the third colour: the needle, nothing else")
    w.sel = 1 drawn = {} w:prerender()
    H.expect(hot() == 2, "and the line you are about to say")
    -- dragged
    w:onMouseDown(3, w.L.headY) w:onMouseMove(-200, 40) w:onMouseUp(3, w.L.headY)
    H.expect(files["HumanNature_radio.txt"] ~= nil and RU.spot ~= nil, "dragged: the place is kept")
    -- a picture of it (RADIO_SHOT = a file): what was drawn, for tools outside
    local shot = os.getenv("RADIO_SHOT")
    if shot ~= nil then
        ann.missing = nil
        A.note({ who = ann.id, name = "Ann Hale", text = "I saw the dead at a church north of Rosewood. Half a dozen of them.", ch = 88000 })
        A.note({ you = true, name = "You", text = "Where are you?", ch = 88000 })
        A.note({ who = ann.id, name = "Ann Hale", text = "I'm at a house in Rosewood. It isn't much, but it's dry.", ch = 88000 })
        local b, c = person(8500, 11700), person(8900, 11700)
        b.first, b.last, c.first, c.last = "Walt", "Greer", "Dolores", "Pike"
        for _, r in ipairs({ b, c }) do HN.Talk.knowName(r, player) end
        A.write(94200, b.id) A.write(94200, c.id) A.write(88000, c.id) A.write(121400, "nobody")
        ds.p = 0.82 w.sel = 3 w:fill() w.sel = 3 drawn = {} Win = nil
        RU.Win.draw(w)
        local h = io.open(shot, "w")
        h:write(w.L.w .. " " .. w.L.h .. "\n")
        for _, q in ipairs(drawn) do for i = 1, #q do q[i] = tostring(q[i]) end h:write(table.concat(q, "\t") .. "\n") end
        h:close()
    end
    fire("OnKeyPressed", 51)
    w:onKeyRelease(51)
    H.expect(not RU.open and up[w] == nil, "the key again: put away")
    -- nothing drawn may fail in any look
    local bad = nil
    for look = 1, 3 do RADIO_LOOK = look RU.show() w.lookAt = nil w.sel = 2 w:prerender() RU.close() end
    for k in pairs(HN.disabled) do if string.find(k, "^radioui") or string.find(k, "^air") then bad = k end end
    H.expect(bad == nil, "all three looks, and nothing failed (" .. tostring(bad) .. ": " .. tostring(H.log[#H.log]) .. ")")
    -- the in-game tests, played here: they must be able to pass, and to fail
    RADIO_LOOK = 1
    HN.TestWindow = { ROWS = {}, ACTIONS = {} }
    package.loaded["HumanNature/HN_TestWindow"] = true
    local XT = require "HumanNature/HN_RadioTest"
    H.expect(#HN.TestWindow.ROWS == 8 and HN.TestWindow.ACTIONS.radio ~= nil, "a page of its own in the test window")
    local answers, later = {}, {}
    RT.say = function(_, t) answers[#answers + 1] = t end
    RT.after = function(s, fn) later[#later + 1] = fn end
    RT.testBusy = function() return false end
    HN.Traits.makePerson = function(r) r.pe, r.tr, r.prof = {}, {}, "none" for k, v in pairs(MID) do r.pe[k] = v end end
    player.__methods.setPrimaryHandItem = function(_, it) hand = it end
    player.__methods.removeFromHands = function() hand = nil return true end
    local inv = H.java("ItemContainer", { AddItem = function() end, getItems = function() return jlist({}) end })
    player.__methods.getInventory = function() return inv end
    local make = instanceItem
    instanceItem = function(n)
        local it = make(n)
        if it ~= nil then
            it.__methods.getContainer = function() return nil end
            if rawget(it, "__class") == "Radio" then local dd = it:getDeviceData() dd.__methods.setDeviceVolume = function() end dd.__methods.playSoundSend = function() end dd.__methods.getIsBatteryPowered = function() return true end end
        end
        return it
    end
    getZomboidRadio = function() return H.java("ZomboidRadio", { getDevices = function() return jlist({}) end, SendTransmission = function(_, x, y, ch, text, guid, codes)
        if hand ~= nil and not DEAF and hand:getDeviceData():getIsTurnedOn() and hand:getDeviceData():getChannel() == ch then fire("OnDeviceText", "", codes, -1, -1, -1, text, hand) end
    end }) end
    clear()
    getCell = function() return H.java("IsoCell", { getGridSquare = function() return nil end }) end
    RT.die = function(rec) HN.Folk.died(rec, nil) S.remove(rec.id) P.touch() end
    local function play(fn)
        answers, later = {}, {}
        fn(player)
        for _ = 1, 120 do
            if #later == 0 then break end
            local l = later later = {}
            pass(1) minutes(0.5) C.step(HN.now())
            for i = 1, #l do l[i]() end
        end
        return tostring(answers[#answers])
    end
    local function scan() -- (drawn ten times a second)
        answers, later = {}, {}
        XT.scan(player)
        for _ = 1, 600 do
            if #later == 0 then break end
            nowMs = nowMs + 100
            HN.tick(getTimestampMs(), 1, false)
            if HN.RadioUI.open then HN.RadioUI.win:prerender() end
            local l = later later = {}
            for i = 1, #l do l[i]() end
        end
        return tostring(answers[#answers])
    end
    local ts = scan()
    H.expect(string.find(ts, "SCAN TEST PASS", 1, true) ~= nil, "the Scan test, played: " .. ts)
    HN.RadioUI.SCAN_MS = 70
    ts = scan()
    H.expect(string.find(ts, "SCAN TEST FAIL", 1, true) ~= nil, "as fast as it was: " .. ts)
    HN.RadioUI.SCAN_MS = 500
    HN.RadioUI.stop, HN.RadioUI.stop9 = function() HN.RadioUI.scanning = false end, HN.RadioUI.stop
    ts = scan()
    H.expect(string.find(ts, "broken off", 1, true) ~= nil, "it does not go back: " .. ts)
    HN.RadioUI.stop = HN.RadioUI.stop9
    local t = play(XT.radio)
    H.expect(string.find(t, "RADIO TEST PASS", 1, true) ~= nil, "the Radio test, played: " .. t)
    H.expect(S.count() == 0 and hand == nil and not RU.open and RT.talkTesting == nil, "and it cleans up after itself")
    DEAF = true
    t = play(XT.radio)
    H.expect(string.find(t, "FAIL", 1, true) ~= nil and string.find(t, "your set gave nothing out", 1, true) ~= nil, "a game that carries nothing to your set: FAIL, and it says so")
    DEAF = nil
    t = play(XT.miss)
    H.expect(string.find(t, "DEAD WALKIE TEST PASS", 1, true) ~= nil, "the Dead walkie test, played: " .. t)
    XT.self(player)
    H.expect(answers[#answers] == "RADIO SELF-TEST: 9 of 9 OK", "the self-test, played: " .. tostring(answers[#answers]))
    getText, getCore, getModStorage = keep[1], keep[2], keep[3]
end
do
    local first = nil
    for i = 1, #H.log do if first == nil and string.find(tostring(H.log[i]), "tried to call nil", 1, true) then first = H.log[i] end end
    H.expect(first == nil, "no call the game does not have (" .. tostring(first) .. ")")
end
H.done()
