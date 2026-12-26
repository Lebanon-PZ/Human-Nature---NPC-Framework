-- HN_RadioTest.lua (radio-plan.md): the radio's tests in the game (test window, page "Radio"; in a
-- self-run "radioSelf", "radio", "radioMiss", and do:radioShow for a picture). Debug tool: a player
-- never runs this. What it lends you, and who it makes, is taken away again at the end.
--
-- Radio self-test: the game's own calls, asked for real: a walkie read and made again with its
--   battery and channel, a battery's charge, where a place is in words, the set you hold, every
--   line of the radio in the game's translation.
-- Radio test: a walkie is put in your hand, switched on, and somebody who has one is made 260 tiles
--   off, where nothing is loaded. You call; they answer through the game's own radio; you ask them
--   to come, and they start walking.
--   * PASS: heard by your set, in the window, and they are nearer after some seconds.
--   * FAIL: which of it was not so. NOT RUN: no walkie in the game, or another test runs.
-- Scan test (radioScan): your set goes from channel to channel. PASS: half a second on each, it stops where
--   somebody has just talked, and a scan broken off goes back where it began.
-- Dead man's walkie test: two people who belong together, far off; one dies. The other calls them,
--   and your set hears it.
-- A person who is awake, trusting and has nothing better to do always answers here (Air.willHook).
--
-- Call rate: on command only; a look every half second for under a minute.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_RadioUI"
require "HumanNature/HN_TestWindow"

local HN = HumanNature
local RT, Store, Air, Radio, Come, Carry, RU, Win = HN.RT, HN.Store, HN.Air, HN.Radio, HN.Come, HN.Carry, HN.RadioUI, HN.TestWindow

local XT = {}
HN.RadioTest = XT
XT.SET = "Base.WalkieTalkie4"
XT.OFF = 260

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end

function XT.self(player)
    local ok, n = 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, more = pcall(fn)
        if good and res == true then ok = ok + 1 end
        HN.log("radio self-test " .. n .. (good and res == true and " ok: " or good and " FAIL: " or " ERROR: ") .. what .. (more ~= nil and " (" .. tostring(more) .. ")" or good and res ~= true and " (" .. tostring(res) .. ")" or not good and " (" .. tostring(res) .. ")" or ""))
    end
    step("a walkie is read, and made again as it was", function()
        local it = instanceItem(XT.SET)
        local d = it:getDeviceData()
        d:setPower(0.5) d:setChannelRaw(94200)
        local e = Carry.read(it)
        if e.rd == nil then return "not taken for a walkie" end
        e.rd.on = true
        local b = Carry.make(e):getDeviceData()
        if b:getChannel() ~= 94200 or math.abs(b:getPower() - 0.5) > 0.01 or not b:getIsTurnedOn() then return b:getChannel() .. ", " .. b:getPower() .. ", " .. tostring(b:getIsTurnedOn()) end
        return true, e.rd.r .. " tiles, channels " .. e.rd.lo .. " to " .. e.rd.hi
    end)
    step("every walkie can be set to the open channel", function()
        for _, t in ipairs({ "WalkieTalkie1", "WalkieTalkie2", "WalkieTalkie3", "WalkieTalkie4", "WalkieTalkie5", "WalkieTalkieMakeShift" }) do
            local d = instanceItem("Base." .. t):getDeviceData()
            if Radio.OPEN < d:getMinChannelRange() or Radio.OPEN > d:getMaxChannelRange() then return t end
        end
        return true
    end)
    step("a battery says how full it is", function() local v = instanceItem("Base.Battery"):getCurrentUsesFloat() return type(v) == "number" and v > 0 and v <= 1 or v end)
    step("a radio that can only listen is not taken for a walkie", function() return Carry.read(instanceItem("Base.RadioBlack")).rd == nil end)
    step("the streets of the map, by name", function()
        local W = HN.Where
        for _, p in ipairs({ { 10900, 9780 }, { 10610, 9400 }, { 8150, 11640 }, { 11920, 6890 }, { 6470, 5330 }, { 12900, 1900 }, { 13500, 5300 }, { 10300, 8000 } }) do HN.log("  (" .. p[1] .. ", " .. p[2] .. "): " .. Air.spot(p[1], p[2])) end
        return W.streets > 0 or "none", W.streets .. " streets"
    end)
    step("where you are, in words", function() local t = Air.spot(player:getX(), player:getY()) return string.find(t, "IGUI", 1, true) == nil and string.find(t, "%%%d") == nil or t, t end)
    step("the set you hold is found, or there is none", function() local d, why = Air.yourDevice(player) return d ~= nil or why ~= nil, tostring(why or "on") end)
    step("every line of the radio is there", function()
        local c = 0
        for thought, voices in pairs(HN.Thread.data.count) do
            if string.sub(thought, 1, 4) == "air." then
                for v, most in pairs(voices) do
                    for i = 1, most do
                        local key = "IGUI_HNT_" .. string.gsub(thought, "%.", "_") .. "_" .. v .. "_" .. math.floor(i)
                        if getText(key) == key then return key end
                        c = c + 1
                    end
                end
            end
        end
        return c > 200, c
    end)
    step("nothing of the radio is switched off", function()
        for k in pairs(HN.disabled) do if string.find(k, "^air") or string.find(k, "^radio") or string.find(k, "^come") then return k end end
        return true
    end)
    RT.say(player, "RADIO SELF-TEST: " .. ok .. " of " .. n .. " OK")
end

---------------------------------------------------------------------------
-- The live ones
---------------------------------------------------------------------------

local function person(c, x, y)
    local rec = { id = Store.newId() }
    HN.Look.newLook(rec) HN.Look.newName(rec)
    rec.x, rec.y, rec.z, rec.born, rec.radioWork = math.floor(x), math.floor(y), 0, HN.Places.now(), true
    Store.add(rec)
    HN.Traits.makePerson(rec)
    rec.tr, rec.inv = {}, {}
    HN.Needs.ensure(rec, HN.Needs.now())
    for _, k in ipairs({ "hunger", "thirst", "fatigue" }) do HN.Needs.set(rec, k, 0) end
    local e = Carry.read(instanceItem(XT.SET))
    e.rd.on = true
    Carry.put(rec, e)
    c.made[#c.made + 1] = rec.id
    return rec
end
local function done(c, text)
    shot("radio_end")
    RT.talkTesting = nil
    Air.willHook = c.will
    for i = 1, #c.made do if Store.get(c.made[i]) ~= nil then Store.remove(c.made[i]) end end
    HN.Party.touch()
    Come.reset()
    RU.close()
    HN.tryOnce("radiotest.hand", function()
        if c.item ~= nil then
            c.player:removeFromHands(c.item)
            if c.item:getContainer() ~= nil then c.item:getContainer():Remove(c.item) end
        end
    end)
    RT.say(c.player, text)
end
local function begin(player, what)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return nil end
    if RT.testBusy() or RT.talkTesting ~= nil then RT.say(player, what .. ": a test is already running") return nil end
    local item = instanceItem(XT.SET)
    if item == nil then RT.say(player, what .. " NOT RUN: the game has no walkie") return nil end
    local c = { player = player, made = {}, n = 0, at = HN.now(), kind0 = "radio", will = Air.willHook, item = item }
    RT.talkTesting = c
    item:getDeviceData():setPower(1)
    item:getDeviceData():setChannelRaw(Radio.OPEN) -- (a new one stands on any channel)
    player:getInventory():AddItem(item)
    player:setPrimaryHandItem(item)
    item:getDeviceData():setIsTurnedOn(true)
    item:getDeviceData():setDeviceVolume(0.5)
    Air.willHook = function(rec) for i = 1, #c.made do if c.made[i] == rec.id then return 200 end end return -400 end -- (nobody else's business)
    return c
end
local function pick(kind) for _, o in ipairs(Air.offers()) do if o.kind == kind and not o.lie then return o end end return nil end
local function last(id) for i = #Air.log, 1, -1 do if Air.log[i].who == id then return Air.log[i] end end return nil end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "radio" then return end
    local rec, now = Store.get(c.made[1]), HN.now()
    if rec == nil then return done(c, "RADIO TEST NOT RUN: they are gone") end
    if c.n == 0 then
        if now - c.at < 1500 then return RT.after(0.5, step) end
        local s, why = Air.yourSet()
        if s == nil then return done(c, "RADIO TEST FAIL: a walkie in your hand, switched on, and it is not found (" .. tostring(why) .. ")") end
        RU.show()
        Air.say(pick("anyone"))
        c.n, c.at = 1, now
    elseif c.n == 1 then
        local l = last(rec.id)
        if l == nil then
            if now - c.at > 15000 then return done(c, "RADIO TEST FAIL: called, and " .. (Air.count.answered > 0 and "they answered, but your set gave nothing out" or "nobody answered")) end
            return RT.after(0.5, step)
        end
        c.heard = l.text
        shot("radio1")
        Air.say(pick("come"))
        c.x, c.n, c.at = rec.x, 2, now
    elseif c.n == 2 then
        if rec.come == nil and now - c.at < 12000 then return RT.after(0.5, step) end
        if rec.come == nil then return done(c, "RADIO TEST FAIL: heard them (\"" .. c.heard .. "\"), asked them to come, and they did not set out") end
        c.n, c.at = 3, now
    elseif c.n == 3 then
        if now - c.at < 14000 then return RT.after(0.5, step) end
        shot("radio2")
        local by = c.x - rec.x
        if by < 5 then return done(c, "RADIO TEST FAIL: on their way, and only " .. by .. " tiles nearer after 14 seconds") end
        return done(c, "RADIO TEST PASS: you called, \"" .. c.heard .. "\"; asked to come, they are " .. by .. " tiles nearer after 14 seconds")
    end
    RT.after(0.5, step)
end
function XT.radio(player)
    local c = begin(player, "RADIO TEST")
    if c == nil then return end
    local rec = person(c, c.player:getX() + XT.OFF, c.player:getY())
    for k, v in pairs({ trust = 90, kindness = 90, caution = 20, loner = 20, nerve = 90 }) do rec.pe[k] = v end
    HN.Bond.deed(rec, HN.Grudge.key(c.player), "saved", "you")
    Air.count.answered = 0
    RT.after(0.5, step)
end

local function scanStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "radio" then return end
    local d, now = c.item:getDeviceData(), HN.now()
    if c.n == 0 then
        if now - c.at < 1500 then return RT.after(0.5, scanStep) end
        RU.show()
        RU.hot = {}
        c.from = d:getChannel()
        RU.scan()
        if not RU.scanning then return done(c, "SCAN TEST FAIL: it does not start (" .. tostring(RU.state().why) .. ")") end
        c.n, c.at = 1, now
    elseif c.n == 1 then
        if now - c.at < 10000 then return RT.after(0.25, scanStep) end
        c.went = HN.round((d:getChannel() - c.from) / RU.STEP)
        shot("radio_scan")
        if c.went < 16 or c.went > 22 then return done(c, "SCAN TEST FAIL: " .. c.went .. " channels in 10 seconds") end
        c.hot = d:getChannel() + RU.STEP * 6
        RU.hot[c.hot] = now
        c.n, c.at = 2, now
    elseif c.n == 2 then
        if RU.scanning and now - c.at < 8000 then return RT.after(0.25, scanStep) end
        if RU.scanning or d:getChannel() ~= c.hot then return done(c, "SCAN TEST FAIL: it goes past somebody who has just talked (" .. Radio.mhz(d:getChannel()) .. ")") end
        RU.scan()
        c.n, c.at = 3, now
    elseif c.n == 3 then
        if now - c.at < 3000 then return RT.after(0.25, scanStep) end
        shot("radio_warm")
        RU.scan()
        if d:getChannel() ~= c.hot then return done(c, "SCAN TEST FAIL: broken off, and it stays on " .. Radio.mhz(d:getChannel())) end
        return done(c, "SCAN TEST PASS: " .. c.went .. " channels in 10 seconds; it stopped on " .. Radio.mhz(c.hot) .. ", where somebody had just talked, and went back there")
    end
    RT.after(0.25, scanStep)
end
function XT.scan(player)
    local c = begin(player, "SCAN TEST")
    if c ~= nil then RT.after(0.5, scanStep) end
end

local function missStep()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "radio" then return end
    local rec, now = Store.get(c.made[1]), HN.now()
    if c.n == 0 then
        if now - c.at < 1500 then return RT.after(0.5, missStep) end
        local other = Store.get(c.made[2])
        c.name = other.first
        RT.die(other, "(a test)")
        if rec.missing == nil then return done(c, "DEAD WALKIE TEST FAIL: the other one knows already") end
        c.item:getDeviceData():setChannel(rec.missing.ch)
        Air.speak(rec, "air.miss", { gone = rec.missing.first }, { kind = "missing", ch = rec.missing.ch })
        c.n, c.at = 1, now
    elseif c.n == 1 then
        local l = last(rec.id)
        if l == nil then
            if now - c.at > 6000 then return done(c, "DEAD WALKIE TEST FAIL: they called, and your set on " .. Radio.mhz(rec.missing.ch) .. " gave nothing out") end
            return RT.after(0.5, missStep)
        end
        c.heard = l.text
        RU.show()
        local o = pick("truth")
        if o == nil then return done(c, "DEAD WALKIE TEST FAIL: heard them, and there is nothing to say to them") end
        shot("radio3")
        Air.say(o)
        c.n, c.at = 2, now
    elseif c.n == 2 then
        if rec.missing ~= nil then
            if now - c.at > 12000 then return done(c, "DEAD WALKIE TEST FAIL: told them, and they go on calling") end
            return RT.after(0.5, missStep)
        end
        if now - c.at < 5000 then return RT.after(0.5, missStep) end
        local l = last(rec.id)
        return done(c, "DEAD WALKIE TEST PASS: \"" .. c.heard .. "\"; told the truth: \"" .. l.text .. "\"")
    end
    RT.after(0.5, missStep)
end
function XT.miss(player)
    local c = begin(player, "DEAD WALKIE TEST")
    if c == nil then return end
    local a, b = person(c, c.player:getX() + XT.OFF, c.player:getY()), person(c, c.player:getX() + XT.OFF + 60, c.player:getY())
    HN.Party.join(b, a.id, "love")
    RT.after(0.5, missStep)
end

---------------------------------------------------------------------------
-- The test window's page
---------------------------------------------------------------------------

if Win.ACTIONS.radio == nil then
    for _, r in ipairs({
        { tab = "Radio", head = "Walkies, and who is on them: stand somewhere quiet" },
        { "Radio self-test: the game's own radio calls", "radioSelf", sp = true },
        { "Radio test: call somebody far off, and ask them to come", "radio", sp = true },
        { "Scan test: how long it takes, and where it stops", "radioScan", sp = true },
        { "Dead walkie test: somebody goes on calling the dead", "radioMiss", sp = true },
        { "Give me a walkie, switched on", "radioGive", sp = true },
        { "Everybody gets a walkie", "radioAll", sp = true },
        { "Open the radio window", "radioShow", sp = true },
    }) do Win.ROWS[#Win.ROWS + 1] = r end
    Win.ACTIONS.radioSelf = function(_, p) XT.self(p) return "Radio self-test: the answer shows over your head; the steps are in the console" end
    Win.ACTIONS.radio = function(_, p) XT.radio(p) return "Radio test: stand still; the answer shows over your head in under a minute" end
    Win.ACTIONS.radioScan = function(_, p) XT.scan(p) return "Scan test: stand still; the answer shows over your head in about twenty seconds" end
    Win.ACTIONS.radioMiss = function(_, p) XT.miss(p) return "Dead walkie test: stand still; the answer shows over your head in under half a minute" end
    Win.ACTIONS.radioGive = function(_, p)
        local it = instanceItem(XT.SET)
        it:getDeviceData():setChannelRaw(Radio.OPEN)
        p:getInventory():AddItem(it)
        p:setPrimaryHandItem(it)
        it:getDeviceData():setIsTurnedOn(true)
        return "A walkie is in your hand, switched on, on 88.0"
    end
    Win.ACTIONS.radioAll = function()
        local n = 0
        for _, rec in pairs(Store.records()) do
            if Radio.mine(rec) == nil then
                local e = Carry.read(instanceItem(XT.SET))
                e.rd.on = true
                Carry.put(rec, e)
                n = n + 1
            end
        end
        return n .. " survivor(s) have a walkie now"
    end
    Win.ACTIONS.radioShow = function() RU.show() return "The radio window is open" end
end

return XT
