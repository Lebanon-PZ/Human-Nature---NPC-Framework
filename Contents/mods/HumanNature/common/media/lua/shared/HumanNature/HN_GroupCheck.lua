-- HN_GroupCheck.lua (groups-plan.md G7): the Groups self-test.
--
-- One step for each part of the groups work, on made-up people far off the map: are two under one
-- roof a group, does the group remember a blow at one of them, do the stores take and give, does
-- a hungry house value food more, would friends give and strangers not, is an apple worth more to
-- the hungry, does a fight far away leave real wounds. And the game calls the stores lean on,
-- asked for real: an item made and read, its type, whether ground is loaded, how long a walk is.
-- After a game update, or with an add-on that changes groups, this is the first thing to press.
--
-- Everything it makes it takes away again (the people, their house, their group), also when a
-- step fails. Nobody real is changed.
--
-- To run it: HumanNature.groupsTest() in the console; or a button that calls
-- HN.GroupCheck.selfTest() and shows the lines it returns. The last line is
-- "GROUPS SELF-TEST: n of m OK".
--
-- Call rate: on command only.

local HN = require "HumanNature/HN_Core"
local Store = require "HumanNature/HN_Store"
local Needs = require "HumanNature/HN_Needs"
local Health = require "HumanNature/HN_Health"
local Carry = require "HumanNature/HN_Carry"
local Grudge = require "HumanNature/HN_Grudge"
local Meet = require "HumanNature/HN_Meet"
local Give = require "HumanNature/HN_Give"
local Paper = require "HumanNature/HN_Paper"
local Group = require "HumanNature/HN_Group"
local Commons = require "HumanNature/HN_Commons"
local Envoy = require "HumanNature/HN_Envoy"
local Barter = require "HumanNature/HN_Barter"
local War = require "HumanNature/HN_War"

local Check = {}
HN.GroupCheck = Check

Check.X, Check.Y = -9000, -9000 -- where the made-up people are: off the map
Check.running = false

function Check.selfTest()
    local title = "groups self-test"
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
    if Check.running or not Store.ready() then return { "GROUPS SELF-TEST: not now" } end
    Check.running = true
    local people, houses = {}, {}
    Group.sync() -- (a group whose people are gone already goes now, not halfway through the test)
    local before, groupsBefore = Store.count(), 0
    for _ in pairs(Group.all()) do groupsBefore = groupsBefore + 1 end
    local now = Group.now()
    local function who(pe, x)
        local r = { id = Store.newId(), first = "Test", last = "Person", tr = {}, prof = "none", x = x, y = Check.Y, z = 0, inv = {}, born = 7,
            pe = { trust = 50, kindness = 50, caution = 50, loner = 50, nerve = 50, temper = 50, pride = 50, loyalty = 50, ambition = 50, honesty = 50 } }
        for k, v in pairs(pe or {}) do r.pe[k] = v end
        Store.add(r)
        people[#people + 1] = r
        return r
    end
    local function house(x, list)
        local id = "selftest" .. x
        Store.houses("hh")[id] = { b = id, x = x, y = Check.Y, z = 0, q = 30, at = now }
        houses[#houses + 1] = id
        for i = 1, #list do
            list[i].hh, list[i].hhAt, list[i].hhWhy = id, now, "love"
            list[i].home = { b = id, x = x, y = Check.Y, z = 0, q = 30, at = now }
        end
        if HN.House ~= nil then HN.House.touch() end
    end
    local function thing(t)
        local i = instanceItem(t)
        if i == nil then error("the game has no " .. t) end
        return Carry.read(i)
    end

    local a1, a2, a3 = who(nil, Check.X), who(nil, Check.X), who(nil, Check.X)
    local b1, b2 = who(nil, Check.X + 100), who(nil, Check.X + 100)
    local out = who(nil, Check.X + 300)
    local ga, gb = nil, nil
    local all = pcall(function()
        house(Check.X, { a1, a2, a3 })
        house(Check.X + 100, { b1, b2 })
        Group.sync(now)
        ga, gb = a1.grp, b1.grp

        step("people under one roof are a group, and somebody alone is not", function()
            if ga == nil or a2.grp ~= ga or gb == nil or gb == ga or out.grp ~= nil then return tostring(ga) .. ", " .. tostring(gb) end
            return true, Group.size(ga) .. " and " .. Group.size(gb)
        end)
        step("whoever the others think most of speaks for them", function()
            for _ = 1, 3 do Grudge.deed(a1, a2.id, "saved"); Grudge.deed(a3, a2.id, "saved") end
            Group.touch()
            if Group.voice(ga) ~= a2.id then return tostring(Group.voice(ga)) end
            return true
        end)
        step("a blow at one of them is the group's reason too, once it is told", function()
            Meet.face(a1, out.id, math.floor(now))
            Grudge.add(a1, out.id, 20, nil, { k = "struck", what = "a blow" })
            local rs = Group.reasons(ga, out.id)
            if #rs ~= 1 or rs[1].v >= 0 then return #rs end
            Group.passOn(ga, now)
            if not rs[1].r.told then return "not told" end
            return true
        end)
        step("the game makes an item, and it can be read, put by, counted and used up", function()
            local e = thing("Base.Plank")
            if e.t ~= "Base.Plank" then return tostring(e.t) end
            if not Commons.put(ga, e) or Commons.count(ga, "Base.Plank") ~= 1 then return "not put by" end
            if #Commons.use(ga, "Base.Plank", 1) ~= 1 or Commons.count(ga, "Base.Plank") ~= 0 then return "not used" end
            return true, tostring(e.d)
        end)
        step("what the group asks for, one of them would pick up (the game is asked for the item's type)", function()
            -- (one they would leave where it lies as things are: a plank is firewood on a cold day)
            local item = nil
            for _, t in ipairs({ "Base.Plank", "Base.Doorknob", "Base.Hinge", "Base.Glue", "Base.Woodglue", "Base.DuctTape" }) do
                local i = instanceItem(t)
                if item == nil and i ~= nil and Carry.wants(a1, { ppl = {} }, i) ~= true then item = i end
            end
            if item == nil then return "they want everything there is" end
            Commons.ask(ga, "selftest", item:getFullType(), 2, "a test")
            local want = Carry.wants(a1, { ppl = {} }, item)
            Commons.unask(ga, "selftest")
            if want ~= true then return tostring(want) end
            if Carry.wants(a1, { ppl = {} }, item) == true then return "still wanted after the wish was taken back" end
            return true
        end)
        step("one of a hungry house values food more than somebody alone", function()
            Needs.set(a1, "hunger", 0); Needs.set(out, "hunger", 0)
            local x, y = Give.short(a1, "food"), Give.short(out, "food")
            if x <= y then return x .. ", " .. y end
            return true
        end)
        step("with food put by they are less short of it", function()
            local s0 = Commons.short(gb, "food")
            for _ = 1, 30 do Commons.put(gb, thing("Base.TinnedBeans"), true) end
            Commons.reset()
            local s1 = Commons.short(gb, "food")
            if s1 >= s0 or s1 >= Envoy.SPARE then return s0 .. ", " .. s1 end
            return true
        end)
        step("friends would give when asked; people who think little of the askers would not", function()
            Group.note(gb, ga, { k = "selftest", v = 20, what = "a test" })
            Commons.reset()
            local yes = Envoy.wouldGive(gb, ga, "food", now + 60)
            local g = Group.get(gb)
            g.mem[ga].l = {}
            Group.note(gb, ga, { k = "selftest", v = -60, what = "a test" })
            local no = Envoy.wouldGive(gb, ga, "food", now + 120)
            g.mem[ga].l = {}
            if yes <= 0 or no >= 0 then return HN.round(yes) .. ", " .. HN.round(no) end
            return true
        end)
        step("a tin of beans is worth more to the hungry house than to the full one", function()
            local e = thing("Base.TinnedBeans")
            local x, y = Barter.worth(ga, e, "food", now + 180), Barter.worth(gb, e, "food", now + 180)
            if x <= y then return x .. ", " .. y end
            return true
        end)
        step("the game says how long a walk takes, and that ground far off the map is not loaded", function()
            local m = Paper.walkMinutes(100)
            if type(m) ~= "number" or m <= 0 then return tostring(m) end
            if getCell():getGridSquare(Check.X, Check.Y, 0) ~= nil then return "loaded" end
            return true, HN.round(m) .. " game minutes for 100 tiles"
        end)
        step("somebody would go on an errand; nobody goes to people they are terrified of", function()
            for _, r in ipairs({ a1, a2, a3 }) do Meet.face(r, b1.id, math.floor(now)).h = b1.home.b end
            local go = Envoy.willing(a2, gb, now)
            Grudge.scare(a2, b1.id, 90)
            local afraid = Envoy.willing(a2, gb, now)
            if go <= 0 or afraid >= go then return go .. ", " .. afraid end
            return true
        end)
        step("a fight far away leaves real wounds, and somebody breaks", function()
            Carry.put(a1, thing("Base.Axe")); Carry.put(a3, thing("Base.Axe"))
            local res = War.fight({ a1, a3 }, { b2 }, false, a1.id, b2.id, now)
            if res.won ~= "att" and res.won ~= "def" then return tostring(res.won) end
            if res.hurtA + res.hurtD < 1 then return "nobody was hurt" end
            if b2.hp == nil and a1.hp == nil and a3.hp == nil then return "no wound written down" end
            return true, res.won == "att" and "those who came won" or "those who came were beaten off"
        end)
    end)
    -- everything made is taken away again
    local tidy = pcall(function()
        for gid, g in pairs(Group.all()) do
            if gid == ga or gid == gb then Group.all()[gid] = nil end
        end
        for _, id in ipairs(houses) do Store.houses("hh")[id] = nil end
        for _, r in ipairs(people) do
            Store.remove(r.id)
            Needs.forget(r.id)
            Carry.forget(r.id)
        end
        for _, g in pairs(Group.all()) do
            for side in pairs(g.mem or {}) do
                for _, r in ipairs(people) do if side == r.id then g.mem[side] = nil end end
                if side == ga or side == gb then g.mem[side] = nil end
            end
        end
        if HN.House ~= nil then HN.House.touch() end
        if HN.Party ~= nil then HN.Party.touch() end
        Group.touch()
        Commons.reset()
    end)
    step("nothing of the test is left behind", function()
        local groups = 0
        for _ in pairs(Group.all()) do groups = groups + 1 end
        if not all then return "a step broke off" end
        if not tidy or Store.count() ~= before or groups ~= groupsBefore then return Store.count() .. " people, was " .. before .. "; " .. groups .. " groups, was " .. groupsBefore end
        return true
    end)
    Check.running = false
    lines[#lines + 1] = "GROUPS SELF-TEST: " .. ok .. " of " .. n .. " OK"
    for i = 1, #lines do HN.log(lines[i]) end
    return lines, ok, n
end

-- Console: HumanNature.groupsTest()
function HN.groupsTest() return Check.selfTest() end

return Check
