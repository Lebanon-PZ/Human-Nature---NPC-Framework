-- HN_WordTest.lua (v0.2.120): the one-press test of what is said counting (test window, People
-- page). Debug tool: a player never runs this. What it lends you is taken back at the end.
--
-- Word test. Somebody hungry is made beside you, at ease with you, through the real talk window:
--   1. You promise food (a real conversation that offers it is found and picked): they expect it.
--   2. You hand over food: kept, and it counts for you.
--   3. You tell them where water is (a place put into what you know): they know of it, as told by
--      you.
--   4. Somebody comes to follow you, and you say you are on your own: marked as a lie; they see
--      the other one, and say so.
--  * PASS: all four. FAIL: which. NOT RUN: no open ground, or they can't talk just now.
--
-- Call rate: on command only; a look every quarter second for under a minute.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_SidePanel"
require "HumanNature/HN_PeopleTest"

local HN = HumanNature
local RT, Store, Talk, Thread, UI, Word, Party, Grudge, Give, Carry, Needs, Places = HN.RT, HN.Store, HN.Talk, HN.Thread, HN.TalkUI, HN.Word, HN.Party, HN.Grudge, HN.Give, HN.Carry, HN.Needs, HN.Places
local PT = HN.PeopleTest

local WT = {}
HN.WordTest = WT

local function shot(name) if HN.Auto ~= nil and HN.Auto.run ~= nil then getCore():TakeFullScreenshot("HN_" .. name .. ".png") end end
local function done(c, text)
    HN.Stance.test, HN.Stance.testYou, Word.yours = nil, nil, c.yours
    if UI.open ~= nil then UI.close("closed") end
    for i = 1, #c.made do local r = Store.get(c.made[i]) if r ~= nil then r.party = nil end end
    Party.touch()
    if c.item ~= nil and c.item:getContainer() ~= nil then c.item:getContainer():Remove(c.item) end
    PT.finish(c, text)
end
-- A conversation that starts with this to pick (effect, word): opened, and the row of the pick.
local function find(c, rec, body, effect, word)
    local ids = {}
    for id in pairs(Thread.data.threads) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local t = Thread.data.threads[id]
        for _, p in ipairs(t.steps[t.start].picks or {}) do
            for _, e in ipairs(p.does or {}) do
                if e[1] == effect and e[2] == word then
                    local x = Thread.context(c.id, rec, RT.walkState(c.id), body, c.player)
                    if Thread.holds(x, t.ask ~= nil and t.when or t.raise) and Thread.holds(x, p.cond) then
                        Talk.bring(c.id, id)
                        UI.refill()
                        for i, q in ipairs(Talk.view(c.id).picks) do if q.key == p.key then return i, id, q end end
                    end
                end
            end
        end
    end
    return nil
end
local function says() return table.concat(UI.win.lines, " ") end

local function step()
    local c = RT.talkTesting
    if c == nil or c.kind0 ~= "word" then return end
    local rec, body = Store.get(c.id), RT.bodies[c.id]
    if rec == nil or body == nil then return done(c, "WORD TEST NOT RUN: they went away") end
    local n, now, st = c.n, HN.now(), RT.walkState(c.id)
    local function fail(text) shot("word_fail") return done(c, "WORD TEST FAIL: " .. text .. (#c.did > 0 and " (so far: " .. table.concat(c.did, "; ") .. ")" or "")) end
    if now - c.at < 1300 then return RT.after(0.25, step) end
    local w = Word.of(rec, c.who) or {}
    if n == 0 then
        local why = UI.talkTo(c.id)
        if why ~= nil then return done(c, "WORD TEST NOT RUN: they can't talk now (" .. why .. ")") end
        local i, id = find(c, rec, body, "promise", "food")
        if i == nil then return fail("somebody hungry, and nothing to say that promises food") end
        c.did[1] = "\"" .. UI.win.picks[i] .. "\" (" .. id .. ")"
        Talk.choose(c.id, i)
        UI.refill()
    elseif n == 1 then
        shot("word1")
        if w.p == nil or w.p.k ~= "food" then return fail("promised, and they do not expect it") end
        c.did[1] = c.did[1] .. ": \"" .. says() .. "\""
        local ok, why = Give.fromYou(c.id, c.player, c.item)
        if not ok then return fail("they would not take it (" .. tostring(why) .. ")") end
        w = Word.of(rec, c.who)
        if w.p ~= nil or w.how ~= "kept" or Grudge.goodLevel(rec, c.who) <= 0 then return fail("brought, and the promise still stands") end
        c.did[2] = "brought it: kept"
    elseif n == 2 then
        Word.yours = function(kind) return kind == "water" and { x = math.floor(body:getX()) + 40, y = math.floor(body:getY()), z = 0, b = "test" } or nil end
        rec.places = nil
        local i = find(c, rec, body, "tell", "water")
        if i == nil then -- (told by the opening line itself)
            Talk.bring(c.id, "telling.water")
            UI.refill()
        else Talk.choose(c.id, i) UI.refill() end
        local p = rec.places ~= nil and rec.places[1] or nil
        if p == nil or p.told ~= c.who then return fail("told of water, and they do not know of it (" .. tostring(st.talk ~= nil and st.talk.told) .. "): " .. says()) end
        c.did[3] = "told of water: \"" .. says() .. "\""
    elseif n == 3 then
        shot("word2")
        local o = Store.get(c.made[2])
        Party.join(o, c.who, "love")
        local i, id, q = find(c, rec, body, "about", "alone")
        if i == nil then return fail("nothing to say about being on your own") end
        if q.lie ~= true then return fail("\"" .. UI.win.picks[i] .. "\" with somebody beside you, and it is not marked as a lie") end
        c.line = UI.win.picks[i]
        Talk.choose(c.id, i)
        UI.refill()
        shot("word3")
    elseif n == 4 then
        UI.close("closed")
        body:faceLocationF(RT.bodies[c.made[2]]:getX(), RT.bodies[c.made[2]]:getY())
        st.wordAt = nil
    elseif n == 5 then
        if w.caught == nil then
            if now - c.at > 20000 then return fail("\"" .. c.line .. "\", with somebody beside you in plain sight, and they never noticed") end
            return RT.after(0.25, step)
        end
        shot("word4")
        c.did[4] = "\"" .. c.line .. "\": found out"
        return done(c, "WORD TEST PASS: " .. table.concat(c.did, "; "))
    end
    c.n, c.at = n + 1, now
    RT.after(0.25, step)
end

function WT.word(player)
    player = player or getSpecificPlayer(0)
    if player == nil or not RT.active then return end
    if RT.testBusy() then return RT.say(player, "Word test: a test is already running") end
    local rec = RT.spawnInSight(player, 1)
    local o = rec ~= nil and RT.spawnInSight(player, 3) or nil
    if o == nil then return RT.say(player, "Word test NOT RUN: no open ground beside you") end
    for _, r in ipairs({ rec, o }) do
        for k, v in pairs({ trust = 62, kindness = 60, caution = 40, loner = 40, nerve = 55, temper = 35, pride = 35, honesty = 60 }) do r.pe[k] = v end
        r.hp, r.gr, r.met, r.home, r.party, r.word, r.inv, r.tk = nil, nil, nil, nil, nil, nil, nil, nil
        HN.Flow.glad[r.id] = true
        Carry.touch(r)
        RT.standBy(r.id)
        RT.walkState(r.id).gThinkAt = HN.now() + 200000
        HN.Goals.pending[r.id] = nil
    end
    Needs.set(rec, "hunger", 0.5)
    local item = instanceItem("Base.Bread")
    player:getInventory():AddItem(item)
    HN.Defend.testHostile, HN.Stance.test, HN.Stance.testYou = false, "ease", {}
    RT.talkTesting = { kind0 = "word", player = player, made = { rec.id, o.id }, id = rec.id, n = 0, did = {}, at = HN.now(), who = Grudge.key(player), item = item, yours = Word.yours }
    RT.say(player, "Word test: stand still and read along; under half a minute")
    RT.after(0.5, step)
end

return WT
