-- tools/talksim.lua (v0.2.120, dialogue-plan.md D4 and D11): how often does anybody repeat a line?
--   lua5.1 tools/talksim.lua [days] [talks a day] [people]
-- Joe's target, for a finished copy: over a game month, under 1 line in 100.
--
-- Makes people (a voice, a nature, a past), and lets you talk to them day after day. What is true
-- changes: the hour, the weather, their needs, what happened to them, what they feel for you. The
-- threads come up by their facts, their press and their "again", picks are made at random, and the
-- wording is chosen as the game does it (never heard, else heard longest ago; the last 1,500 kept).
-- (v0.3.0) A talk goes where the last answer leads, they go on by themselves, and it ends when there is
-- no more talk in them (HN_Flow's numbers, by likelihood).
-- It counts a line you have heard before within the last week as a repeat, and lists the threads
-- nobody ever got to. The facts are drawn by likelihood, not by the game: a measure, not a proof.

local T = dofile("tools/talk.lua")
local d = T.load("writing")
local DAYS, TALKS, PEOPLE = tonumber(arg[1]) or 30, tonumber(arg[2]) or 12, tonumber(arg[3]) or 40
local KEEP, DROP = 1500, 400
math.randomseed(tonumber(arg[4]) or 42)
local R = math.random
local function p(x) return R() < x end
local function one(f, l) local k = l[R(#l)] if k ~= "" then f[k] = true end end
local V = { "terse", "warm", "dry", "nervous", "blunt", "careful", "talkative", "cold" }
local NEAR = { terse = "plain", warm = "sweet", dry = "plain", nervous = "sweet", blunt = "rough", careful = "plain", talkative = "sweet", cold = "rough" }

local people = {}
for i = 1, PEOPLE do
    local s = {}
    one(s, { "was.builder", "was.care", "was.law", "was.army", "was.fire", "was.land", "was.kitchen", "was.thief", "was.nothing", "was.other" })
    one(s, { "lost.partner", "lost.parent", "lost.sibling", "lost.friend", "lost.nobody" })
    one(s, { "got.woods", "got.hid", "got.people", "got.alone", "got.fought" })
    one(s, { "secret.left", "secret.killed", "secret.stole", "secret.lied" })
    for k, x in pairs({ ["they.honest"] = 0.6, ["they.brave"] = 0.3, ["they.nervy"] = 0.2, ["they.loner"] = 0.25 }) do if p(x) then s[k] = true end end
    -- how it goes between you: a stranger, somebody you know, who travels or lives with you
    people[i] = { v = V[(i - 1) % 8 + 1], s = s, tk = {}, kind = i <= PEOPLE * 0.1 and "home" or i <= PEOPLE * 0.2 and "road" or i <= PEOPLE * 0.5 and "known" or "stranger", met = 0 }
end

local function facts(a, hour, sky)
    local f = {}
    for k in pairs(a.s) do f[k] = true end
    f[hour < 5 and "night" or hour < 11 and "morning" or hour < 17 and "day" or hour < 22 and "evening" or "night"] = true
    f[sky] = true
    f["power.out"], f["in.reach"], f["would.trade"] = true, true, p(0.7)
    f["first.meeting"] = a.met == 0 f["met.often"] = a.met >= 4 f["name.known"] = a.met >= 2
    local close = a.kind == "home" or a.kind == "road"
    if close then f["they.trust"], f["they.open"], f["they.fond"], f["they.close"] = true, p(0.8), p(0.7), p(0.4)
    elseif a.kind == "known" then f["they.trust"], f["they.open"], f["they.grudge"], f["they.fear.you"] = p(0.5), p(0.2), p(0.15), p(0.1) else f["they.wary"] = p(0.5) end
    if a.kind == "home" then for _, k in ipairs({ "housemate", "they.home", "they.here.home", "indoors" }) do f[k] = true end one(f, { "home.foodlow", "home.foodfull", "" }) one(f, { "home.new", "home.long", "", "" }) f["home.many"], f["home.yours"], f["they.brought"], f["home.unsafe"], f["home.waterlow"] = p(0.4), p(0.5), p(0.25), p(0.1), p(0.2) one(f, { "live.love", "live.love", "live.fear" }) end
    if a.kind == "road" then f["together"] = true one(f, { "together.new", "together.long", "", "" }) one(f, { "for.love", "for.love", "for.fear" }) f["with.others"], f["waiting"], f["you.fled"] = p(0.3), p(0.1), p(0.05) end
    one(f, { "they.hungry", "they.thirsty", "they.tired", "they.hurt", "they.ok", "they.ok", "they.ok", "they.ok" })
    one(f, { "doing.water", "doing.food", "doing.supplies", "doing.home", "doing.nothing", "doing.nothing" })
    one(f, { "feels.low", "feels.good", "feels.bored", "", "", "" })
    for k, x in pairs({ ["they.armed"] = 0.7, ["you.armed"] = 0.5, ["they.alone"] = 0.6, ["dead.near"] = 0.1, ["just.fought"] = 0.08, ["just.fled"] = 0.06, ["killed.today"] = 0.25, ["killed.person"] = 0.04, ["shaken"] = 0.1, ["saw.death"] = 0.05,
        ["you.have.food"] = 0.6, ["you.have.water"] = 0.6, ["you.have.care"] = 0.5, ["you.have.weapon"] = 0.4, ["they.have.food"] = 0.6, ["they.have.water"] = 0.6, ["they.have.care"] = 0.3, ["they.have.rounds"] = 0.15, ["they.ill"] = 0.04, ["they.bitten"] = 0.02,
        ["has.friend"] = 0.4, ["has.rival"] = 0.25, ["has.feared"] = 0.1, ["has.gone"] = 0.25, ["other.near"] = 0.25, ["you.know.water"] = 0.6, ["you.know.food"] = 0.4, ["you.know.dead"] = 0.4, ["you.know.bed"] = 0.5, ["know.water"] = 0.7, ["know.food"] = 0.5, ["know.bed"] = 0.5, ["know.bare"] = 0.6,
        ["met.others"] = 0.6, ["seen.other"] = 0.3, ["you.hurt"] = 0.1, ["you.hungry"] = 0.2, ["you.thirsty"] = 0.2, ["they.stronger"] = 0.2, ["you.stronger"] = 0.2, ["gives.food"] = 0.4, ["gives.water"] = 0.4, ["gives.care"] = 0.3, ["they.tends"] = 0.5, ["they.robbing"] = 0.01, ["they.loaded"] = 0.2 }) do if p(x) then f[k] = true end end
    if f["has.gone"] then one(f, { "grief.fresh", "grief.old", "" }) end
    if f["other.near"] then one(f, { "other.liked", "other.disliked", "" }) one(f, { "other.killed", "other.stole", "other.helped", "", "", "" }) f["other.kin"], f["you.know.other"] = p(0.4), p(0.6) end
    if a.met > 0 then
        one(f, { "promise.open", "promise.due", "promise.late", "", "", "", "", "" }) if f["promise.due"] or f["promise.late"] then f["promise.open"] = true end
        one(f, { "promise.kept", "promise.broken", "", "", "" }) one(f, { "news.true", "news.false", "", "", "", "" }) one(f, { "deal.good.before", "deal.bad.before", "deal.first", "" }) one(f, { "deal.short", "deal.fair", "deal.rich", "", "", "", "", "", "" })
        if f["deal.short"] or f["deal.fair"] or f["deal.rich"] then f["deal.open"] = true end
        for k, x in pairs({ ["you.stole"] = 0.03, ["they.stole"] = 0.03, ["you.struck"] = 0.04, ["they.struck"] = 0.04, ["you.threatened"] = 0.05, ["lie.caught"] = 0.04, ["gift.them"] = 0.25, ["gift.you"] = 0.15, ["treated.them"] = 0.12, ["treated.you"] = 0.1, ["you.saved.them"] = 0.12, ["they.saved.you"] = 0.05,
            ["away.long"] = 0.1, ["you.ignored"] = 0.05, ["they.owe"] = 0.2, ["you.owe"] = 0.1, ["they.asked.help"] = 0.1, ["helped.before"] = 0.25, ["refused.before"] = 0.08, ["told.alone"] = 0.3, ["told.family"] = 0.2, ["told.job"] = 0.2, ["they.warned"] = 0.03, ["you.sorry.before"] = 0.05, ["made.up"] = 0.05, ["they.sorry"] = 0.03 }) do if p(x) then f[k] = true end end
    else f["deal.first"] = true end
    return f
end
local function holds(f, c)
    if c == nil then return true end
    for _, all in ipairs(c) do
        local ok = true
        for _, x in ipairs(all) do
            local want, k = true, x
            if string.sub(x, 1, 1) == "-" then want, k = false, string.sub(x, 2) end
            if (f[k] == true) ~= want then ok = false break end
        end
        if ok then return true end
    end
    return false
end

local heard, n, seq, lastDay, lines, again, weekly = {}, 0, 0, {}, 0, 0, {}
local byThought = {}
local function say(thought, voice, day)
    local c = d.count[thought]
    if c == nil then return end
    if c[voice] == nil then voice = c[NEAR[voice]] ~= nil and NEAR[voice] or "any" end
    local base = "IGUI_HNT_" .. string.gsub(thought, "%.", "_") .. "_" .. voice .. "_"
    local first, best, at = R(c[voice]) - 1, nil, nil
    for k = 0, c[voice] - 1 do
        local key = base .. ((first + k) % c[voice] + 1)
        local h = heard[key] or -1
        if at == nil or h < at then best, at = key, h end
    end
    if heard[best] == nil then
        n = n + 1
        if n > KEEP then
            local l = {}
            for k, v in pairs(heard) do l[#l + 1] = { k, v } end
            table.sort(l, function(a, b) return a[2] < b[2] end)
            for i = 1, DROP do heard[l[i][1]] = nil end
            n = n - DROP
        end
    end
    seq = seq + 1
    heard[best] = seq
    lines = lines + 1
    if lastDay[best] ~= nil and day - lastDay[best] < 7 then again = again + 1 byThought[thought] = (byThought[thought] or 0) + 1 end
    lastDay[best] = day
end

local had = {}
local rests, wraps, led, turned, listed, said = 0, 0, 0, 0, 0, 0
local per = {}
local reached, talks, empty, longest = {}, 0, 0, 0
for day = 1, DAYS do
    local sky = ({ "raining", "foggy", "cold", "hot", "fair", "fair", "fair", "fair" })[R(8)]
    for _ = 1, TALKS do
        -- (you mostly talk to the ones you live and travel with)
        local a = p(0.5) and people[R(math.max(1, math.floor(PEOPLE * 0.2)))] or people[R(PEOPLE)]
        local min = day * 1440 + R(1440)
        local f = facts(a, (min % 1440) / 60, sky)
        talks = talks + 1
        local function due(id, t) local last = a.tk[id] return last == nil or t.again == 0 or (t.again > 0 and min - last >= t.again) end
        local deep = 0
        local function walk(id, step)
            local t = d.threads[id]
            local cur = nil
            reached[id] = true
            a.tk[id] = min
            had[id] = true
            for _ = 1, 9 do
                deep = deep + 1
                local s = t.steps[step or t.start]
                for _, l in ipairs(s.they) do if holds(f, l.cond) then say(l.t, a.v, day) break end end
                local ok = {}
                for _, x in ipairs(s.picks or {}) do if holds(f, x.cond) then ok[#ok + 1] = x end end
                cur = { t, s }
                if #ok == 0 then return cur end
                local to = ok[R(#ok)].to
                local o, st = string.match(to, "^(.-)/(.*)$")
                if o ~= nil then t, step = d.threads[o], st ~= "" and st or nil reached[o] = true a.tk[o] = min else step = to end
            end
            return cur
        end
        local raised, rv, jit = nil, nil, {}
        local function press(t) local v = 0 for _, x in ipairs(t.press) do if holds(f, x.cond) then v = v + x.v end end return v end
        for id, t in pairs(d.threads) do if t.raise ~= nil and due(id, t) and holds(f, t.raise) then local v = press(t) if rv == nil or v > rv or v == rv and id < raised then raised, rv = id, v end end end
        local FREE = { aid = true, road = true, roof = true, trade = true, hard = true }
        local function free(id, v) return FREE[string.match(id, "^(.-)%.")] or (v or 0) >= 25 end
        local kin = a.kind == "home" or a.kind == "road"
        -- (HN_Flow's weighing, by likelihood: what they hold for you and who they are, against what
        -- else they could be doing; "out" is how talked out they are)
        local loner = a.s["they.loner"] and 80 or 45
        a.out = (a.out or 0) * 0.5 ^ (math.max(0, min - (a.at or min)) / (170 * (0.5 + loner / 100)))
        a.at = min
        local will = 29 + (kin and 14 or a.kind == "known" and 6 or 0) - (loner - 50) * 0.3 + (f["feels.bored"] and 9 or 0) - (f["feels.low"] and 6 or 0) - ((f.raining or f.cold) and 8 or 0)
        local other = (f["they.hungry"] or f["they.thirsty"]) and 40 or f["they.tired"] and 70 or f["doing.supplies"] and 22 or 10
        local joy = 0
        local function margin() return will + joy - a.out * 0.6 - other + R() * 8 - 4 end
        local function fill() a.out = a.out + 15 * (0.6 + loner / 125) * (joy > 0 and 1 - joy / 80 or 1) end
        a.left = margin() >= 0 and 1 or 0
        local why = f["they.hungry"] and "bye.eat" or f["they.thirsty"] and "bye.drink" or f["they.tired"] and "bye.sleep" or f["doing.supplies"] and "bye.stock" or a.out > 25 and "bye.out" or f.raining and "bye.wet" or f.cold and "bye.cold" or "bye.out"
        f[why] = true
        local function own(name)
            local t = d.threads[name]
            if t == nil then return end
            for _, l in ipairs(t.steps[t.start].they) do if holds(f, l.cond) then say(l.t, a.v, day) return end end
        end
        local cur = nil
        if a.left < 1 then rests = rests + 1 end
        if raised ~= nil and (a.left >= 1 or free(raised, rv)) then
            cur = walk(raised)
            joy = joy + 6 if not free(raised, rv) then fill() end
            a.left = margin() >= 0 and 1 or 0
        elseif a.left < 1 then own(a.out > 25 and "flow.rested" or "flow.wrap") else say(a.met > 1 and "again" or "open", a.v, day) end
        local rested = a.left < 1
        while a.left >= 1 and not p(0.12) do
            local l = {}
            if cur ~= nil and not cur[2].quiet then
                -- they go on by themselves
                local went = false
                if p(0.45) then for _, x in ipairs(cur[2].turns or cur[1].turns or {}) do
                    local t = d.threads[x.to]
                    if not went and holds(f, x.cond) and due(x.to, t) and holds(f, t.raise) then went = true turned = turned + 1 cur = walk(x.to) joy = joy + 6 fill() a.left = margin() >= 0 and 1 or 0 end
                end end
                if cur ~= nil and a.left >= 1 then for _, x in ipairs(cur[2].leads or cur[1].leads or {}) do
                    local t = d.threads[x.to]
                    if #l < 3 and holds(f, x.cond) and due(x.to, t) and holds(f, t.when) then l[#l + 1] = { x.to, press(t) } end
                end end
                if a.left < 1 then break end
            end
            if #l > 0 and p(0.8) then led = led + 1 joy = math.min(16, joy + 3) else
                l = {}
                for id, t in pairs(d.threads) do if t.ask ~= nil and due(id, t) and holds(f, t.when) then jit[id] = jit[id] or R(16) - 1 l[#l + 1] = { id, press(t) + jit[id] - (had[id] and 16 or 0) } end end
                if #l == 0 then empty = empty + 1 break end
                table.sort(l, function(x, y) if x[2] ~= y[2] then return x[2] > y[2] end return x[1] < y[1] end)
                for k = #l, 7, -1 do l[k] = nil end
                listed = listed + 1
            end
            local x = l[R(#l)]
            cur = walk(x[1])
            if p(0.4) then joy = math.min(16, joy + 6) elseif p(0.1) then joy = joy - 22 end
            if not free(x[1], x[2]) then fill() end
            a.left = margin() >= 0 and 1 or 0
        end
        if a.left < 1 and not rested then own("flow.wrap") wraps = wraps + 1
        elseif not rested and (not kin or p(0.33)) then say("bye", a.v, day) end
        said = said + deep
        per[a.kind] = per[a.kind] or { 0, 0 }
        per[a.kind][1], per[a.kind][2] = per[a.kind][1] + deep, per[a.kind][2] + 1
        a.met = a.met + 1
    end
end
local never = {}
for id in pairs(d.threads) do if not reached[id] then never[#never + 1] = id end end
table.sort(never)
print(string.format("%d days, %d talks, %d lines heard: %d repeated within a week, 1 in %d (%.2f in 100)", DAYS, talks, lines, again, again > 0 and math.floor(lines / again) or lines, again * 100 / lines))
print(string.format("nothing left to talk about: %d times; threads never reached: %d of %d%s", empty, #never, #never, #never > 0 and ": " .. table.concat(never, " ") or ""))
print(string.format("a talk: %.1f of their lines; followed on from the last answer %d times, picked off the list %d, brought up by themselves right after %d; rounded off %d, came back too soon %d", said / talks, led, listed, turned, wraps, rests))
for _, k in ipairs({ "stranger", "known", "road", "home" }) do if per[k] ~= nil then io.write(string.format("%s %.1f lines  ", k, per[k][1] / per[k][2])) end end print("a talk")
local worst = {}
for k, v in pairs(byThought) do worst[#worst + 1] = { k, v } end
table.sort(worst, function(x, y) return x[2] > y[2] end)
local o = {}
for i = 1, math.min(tonumber(arg[5]) or 14, #worst) do o[i] = worst[i][1] .. " " .. worst[i][2] end
print("said again most: " .. table.concat(o, ", "))
