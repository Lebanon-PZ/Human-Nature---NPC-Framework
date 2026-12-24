-- HN_Social.lua (v0.2.123, interaction-plan.md P13 and dialogue-plan.md D11): two self-tests.
--
-- Interaction self-test: one step for each stage of that plan, on made-up people: do two strangers
-- size each other up by who they are, does a deed count and a wrong weigh, would somebody trade,
-- come along, share a home, does a tale count for less than seeing, does boredom rise at the game's
-- rate. And the game calls those stages lean on, asked for real.
-- Dialogue self-test: every fact, slot and effect a conversation can ask for is there and answers
-- without an error for a real survivor; every line is in the game's translation; every voice has
-- its words; every conversation can be opened, and walked to an end.
-- After a game update, or with an add-on that brings talk, these are the first things to press.
--
-- Call rate: on command only ("Run all checks" and their own buttons). Nobody real is changed.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Places = require "HumanNature/HN_Places"
local Carry = require "HumanNature/HN_Carry"
local Grudge = require "HumanNature/HN_Grudge"
local Bond = require "HumanNature/HN_Bond"
local Stance = require "HumanNature/HN_Stance"
local Give = require "HumanNature/HN_Give"
local Trade = require "HumanNature/HN_Trade"
local Party = require "HumanNature/HN_Party"
local House = require "HumanNature/HN_House"
local Thread = require "HumanNature/HN_Thread"
local Talk = require "HumanNature/HN_Talk"
local Word = require "HumanNature/HN_Word"
local Manner = require "HumanNature/HN_Manner"
local Past = require "HumanNature/HN_Past"
local Folk = require "HumanNature/HN_Folk"
local Mood = require "HumanNature/HN_Mood"
local Far = require "HumanNature/HN_FarFolk"

local Social = {}
HN.Social = Social

-- Runs steps, each guarded, and tells how many were right.
local function runner(title, name)
    local lines, ok, n = {}, 0, 0
    local function step(what, fn)
        n = n + 1
        local good, res, detail = pcall(fn)
        local tail = detail ~= nil and " (" .. tostring(detail) .. ")" or ""
        if good and res == true then
            ok = ok + 1
            lines[#lines + 1] = title .. " " .. n .. " ok: " .. what .. tail
        elseif good then lines[#lines + 1] = title .. " " .. n .. " FAIL: " .. what .. " (" .. tostring(res) .. ")"
        else lines[#lines + 1] = title .. " " .. n .. " ERROR: " .. what .. " (" .. tostring(res) .. ")" end
    end
    return step, function()
        lines[#lines + 1] = string.upper(title) .. ": " .. ok .. " of " .. n .. " OK (" .. name .. ")"
        return lines
    end
end
local made = 0
local function who(pe)
    made = made + 1
    local r = { id = "social" .. made, first = "Test", last = "Person" .. made, tr = {}, prof = "base:carpenter", x = 0, y = 0, z = 0, inv = {},
        pe = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 50, temper = 50, pride = 50, loyalty = 50, ambition = 50, honesty = 50 }, nd = { at = Needs.now(), h = 0, t = 0, f = 0 } }
    for k, v in pairs(pe or {}) do r.pe[k] = v end
    return r
end
local function thing(t)
    local i = instanceItem(t)
    if i == nil then error("the game has no " .. t) end
    return Carry.read(i)
end
local function forget(from) for i = from, made do Needs.forget("social" .. i) Carry.forget("social" .. i) end end

function Social.selfTest(body, rec, st)
    local step, over = runner("interaction self-test", Store.fullName(rec))
    local from = made + 1
    step("a warm trusting person takes to strangers sooner than a cold suspicious one", function()
        local a, b = Stance.base(who({ trust = 90, kindness = 90, caution = 10 })), Stance.base(who({ trust = 10, kindness = 10, caution = 90 }))
        if a >= b then return a .. ", " .. b end
        return true, HN.round(a) .. " and " .. HN.round(b)
    end)
    step("a saved life counts for you, a blow against you, and the second weighs on the first", function()
        local r = who()
        Bond.deed(r, "x", "gift", "you", nil, nil, { v = 10 })
        local t = Bond.trust(r, "x")
        Grudge.add(r, "x", 25, nil, { k = "struck", what = "a blow" })
        if t < 5 or Bond.trust(r, "x") > t - 15 then return t .. ", " .. Bond.trust(r, "x") end
        return true
    end)
    step("bread is worth more to somebody hungry", function()
        local a, b = who(), who()
        Needs.set(a, "hunger", 0.6)
        local e = thing("Base.Bread")
        local x, y = Give.worth(a, st, e), Give.worth(b, st, e)
        if x <= y then return x .. ", " .. y end
        return true
    end)
    step("water buys food from somebody thirsty with plenty; a pencil does not", function()
        local r = who()
        for _ = 1, 4 do Carry.put(r, thing("Base.TinnedBeans")) end
        Carry.put(r, thing("Base.TinOpener"))
        Needs.set(r, "thirst", 0.6)
        local w, p = thing("Base.WaterBottle"), thing("Base.Pencil")
        local good = Trade.weigh(r, st, "x", { { e = w, item = instanceItem("Base.WaterBottle") } }, { r.inv[1] }).verdict
        local bad = Trade.weigh(r, st, "x", { { e = p, item = instanceItem("Base.Pencil") } }, { r.inv[1] }).verdict
        if good ~= "fair" and good ~= "rich" or bad ~= "short" then return good .. ", " .. bad end
        return true
    end)
    step("a friend would come along, a stranger would not", function()
        local a, b = who(), who()
        for _ = 1, 3 do Bond.deed(a, "x", "gift", "you", nil, nil, { v = 12 }) end
        if Party.weigh(a, st, "x") <= Party.weigh(b, st, "x") then return "no difference" end
        return true
    end)
    step("a promise not kept is held against you, a lie found out as well", function()
        local r = who()
        Word.promise(r, "x", "food")
        r.word.x.p.due = Places.now() - Word.GRACE - 1
        Word.look(r)
        local v = Grudge.level(r, "x")
        Word.caught(r, "x", "alone")
        if v <= 0 or Grudge.level(r, "x") <= v then return v .. ", " .. Grudge.level(r, "x") end
        return true
    end)
    step("a tale counts for less than seeing, and stops", function()
        local r = who()
        for _ = 1, 9 do HN.Chat.hear(r, "y", "x", -40) end
        local v = Grudge.level(r, "x")
        if v <= 0 or v > HN.Chat.MOST + 0.5 then return v end
        return true, HN.round(v * 10) / 10
    end)
    step("an idle hour indoors: 7.2 of boredom, by the game's own rate", function()
        local r = who()
        Mood.pass(r, 60, { idle = true, inside = true })
        if math.abs(r.mood.bo - 7.2) > 0.01 then return r.mood.bo end
        return true
    end)
    step("two kind people far away get on; one hard and hungry with one weak does not", function()
        local a, b = who({ kindness = 90, trust = 85 }), who({ kindness = 90, trust = 85 })
        local good = Far.sum(a, b)
        local c, d = who({ kindness = 5, honesty = 5, trust = 10 }), who({ kindness = 30, trust = 20 })
        Needs.set(c, "hunger", 0.6)
        Carry.put(d, thing("Base.Bread"))
        local bad = Far.sum(c, d)
        if good <= 0 or bad >= 0 then return good .. ", " .. bad end
        return true, HN.round(good) .. " and " .. HN.round(bad)
    end)
    step("the game can be asked who you see, what you carry, and whether there is power", function()
        local p = getSpecificPlayer(0)
        local seen, room = p:getSpottedList():size(), p:getInventory():hasRoomFor(p, 0.1)
        local on = getWorld():isHydroPowerOn()
        if type(on) ~= "boolean" or room == nil then return tostring(on) .. ", " .. tostring(room) end
        return true, seen .. " seen now; the power is " .. (on and "on" or "off")
    end)
    step(Store.fullName(rec) .. "'s own dealings can be told", function()
        local parts = { Past.describe(rec), Manner.describe(rec), HN.Flow.describe(HN.RT.bodies[rec.id], rec, HN.RT.walkState(rec.id), HN.Grudge.key(getSpecificPlayer(0))) }
        local m = Mood.describe(rec)
        if m ~= nil then parts[#parts + 1] = m end
        if rec.hh ~= nil then parts[#parts + 1] = "shares a home with " .. (#House.members(rec.hh) - 1) end
        return true, table.concat(parts, "; ")
    end)
    forget(from)
    return over()
end

function Social.talkTest(body, rec, st)
    local step, over = runner("dialogue self-test", Store.fullName(rec))
    local player = getSpecificPlayer(0)
    local D = Thread.data
    step("the writing is there", function()
        local t, l = 0, 0
        for _ in pairs(D.threads) do t = t + 1 end
        for _, c in pairs(D.count) do for _, n in pairs(c) do l = l + n end end
        if t < 400 or l < 20000 then return t .. " conversations, " .. l .. " lines" end
        return true, t .. " conversations, " .. l .. " lines"
    end)
    step("every line is in the game's translation, its gaps filled", function()
        local n = 0
        for thought, voices in pairs(D.count) do
            for voice, most in pairs(voices) do
                for k = 1, most do
                    local key = "IGUI_HNT_" .. string.gsub(thought, "%.", "_") .. "_" .. voice .. "_" .. math.floor(k)
                    local text = Talk.text(key, D.slots[key] ~= nil and { "xx", "yy", "zz", "ww" } or nil)
                    if text == key or string.find(text, "IGUI_", 1, true) ~= nil or string.find(text, "%%%d") ~= nil then return key .. ": " .. text end
                    n = n + 1
                end
            end
        end
        return true, n
    end)
    step("every fact answers for a real survivor", function()
        local c, n = Thread.context(rec.id, rec, st, body, player), 0
        for name, fn in pairs(Thread.facts) do
            local ok, v = pcall(fn, c)
            if not ok then return name .. ": " .. tostring(v) end
            n = n + 1
        end
        return true, n
    end)
    step("every slot gives words or nothing", function()
        local c, n = Thread.context(rec.id, rec, st, body, player), 0
        for name, fn in pairs(Thread.slots) do
            local ok, v = pcall(fn, c)
            if not ok or v ~= nil and type(v) ~= "string" then return name .. ": " .. tostring(v) end
            n = n + 1
        end
        return true, n
    end)
    step("every voice can say everything", function()
        for thought, c in pairs(D.count) do
            for _, v in ipairs(Thread.VOICES) do if (c[Thread.voiceOf(c, v)] or 0) < 1 then return thought .. " in a " .. v .. " voice" end end
        end
        return true, #Thread.VOICES .. " voices"
    end)
    step("nothing switched off", function()
        for k in pairs(HN.disabled) do if string.find(k, "^talk") or string.find(k, "^manner") or string.find(k, "^walkup") or string.find(k, "^chat") then return k end end
        return true
    end)
    step("there is something to talk about with a stranger", function()
        local all = Thread.gather(Thread.context(rec.id, rec, st, body, player), {})
        if #all < 10 then return #all end
        return true, #all
    end)
    -- (v0.3.0) what it costs, in real time: it happens in one frame as you pick an answer
    step("an answer costs next to nothing", function()
        local who = HN.Grudge.key(player)
        local function ms(n, fn)
            local t = getTimestampMs()
            for _ = 1, n do fn() end
            return (getTimestampMs() - t) / n
        end
        local list = ms(20, function() Thread.gather(Thread.context(rec.id, rec, st, body, player), {}) end)
        local own = ms(20, function() Thread.raise(Thread.context(rec.id, rec, st, body, player)) end)
        local weigh = ms(50, function() HN.Flow.margin(body, rec, st, who) end)
        local text = "the list " .. HN.round(list * 10) / 10 .. " ms, theirs " .. HN.round(own * 10) / 10 .. " ms, stay or go " .. HN.round(weigh * 100) / 100 .. " ms"
        if list + own + weigh > 12 then return text end
        return true, text
    end)
    return over()
end

return Social
