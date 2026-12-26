-- tools/talk.lua (v0.2.110): turns the writing into what the game reads.
--   lua5.1 tools/talk.lua          (from the HumanNature folder)
-- Reads writing/*.txt (writing/said.txt says how they are written), checks everything
-- (HN_TalkCheck.lua), and writes two files, or none when something is wrong:
--   shared/Translate/EN/IG_UI.json     every wording, the game's own way
--   shared/HumanNature/HN_TalkData.lua the threads, and how many wordings each thought has
-- The test rig loads this file too (it returns a table when required) and refuses a build in
-- which the two are not what the writing says.

local T = {}
T.ROOT = "Contents/mods/HumanNature/common/media/lua"
T.FILES = { "ui", "said", "gab", "aid", "road", "roof", "trade", "radio", "squads", "fame", "last", "land",
    "flow", "round1/said", "round1/meeting", "round1/now", "round1/light", "round1/asking", "round2/help", "round2/deals", "round2/hard", "round2/telling", "round2/youthem", "round3/together", "round3/home", "round3/before", "round3/feelings", "round3/people", "groups", "people", "values", "why", "kin" }
-- (v0.2.120) Written in eight voices: the three rounds. In three, said by the nearest: the rest (Thread.NEAR).

-- "a and not b or c" -> { { "a", "-b" }, { "c" } }
local function cond(text, where)
    if text == nil or text == "" then return nil end
    local out, cur, neg = {}, {}, false
    for w in string.gmatch(text, "%S+") do
        if w == "or" then out[#out + 1] = cur; cur = {}
        elseif w == "not" then neg = true
        elseif w ~= "and" then
            cur[#cur + 1] = (neg and "-" or "") .. w
            neg = false
        end
    end
    out[#out + 1] = cur
    for i = 1, #out do if #out[i] == 0 then error(where .. ": half a condition: " .. text, 0) end end
    return out
end

local function trim(s) return (string.gsub(string.gsub(s, "^%s+", ""), "%s+$", "")) end

-- text with {slot} -> text with %1, and the slots in order
local function slotted(text)
    local list, n = {}, 0
    local out = string.gsub(text, "{(%a+)}", function(name)
        for i = 1, n do if list[i] == name then return "%" .. i end end
        n = n + 1
        list[n] = name
        return "%" .. n
    end)
    return out, n > 0 and list or nil
end

local function minutes(text, where)
    if text == "once" then return -1 elseif text == "always" then return 0 end
    local n, unit = string.match(text, "^(%d+)%s+(%a+)$")
    if unit == "hours" or unit == "hour" then return n * 60 end
    if unit == "days" or unit == "day" then return n * 1440 end
    error(where .. ": again what? " .. text, 0)
end

-- Read one file's text into data.
function T.read(data, text, file)
    local family, thread, step, words = nil, nil, nil, nil
    local ln = 0
    local function put(key, line, spoken)
        local t, slots = slotted(line)
        if data.text[key] ~= nil then error(file .. ":" .. ln .. ": " .. key .. " twice", 0) end
        data.text[key] = t
        data.order[#data.order + 1] = key
        if slots ~= nil then data.slots[key] = slots end
        if spoken then data.spoken[key] = true end
    end
    local function name(n) -- a thought: here, or family.thought; "said" ones go bare
        if string.find(n, ".", 1, true) ~= nil then return (string.gsub(n, "^said%.", "")) end
        return family == "said" and n or family .. "." .. n
    end
    local function key(n) return (string.gsub(n, "%.", "_")) end
    for line in string.gmatch(text .. "\n", "(.-)\r?\n") do
        ln = ln + 1
        local where = file .. ":" .. ln
        local s = trim(line)
        if s ~= "" and string.sub(s, 1, 1) ~= "#" then
            local w, rest = string.match(s, "^(%S+)%s*(.*)$")
            if string.sub(line, 1, 1) ~= " " then
                step, words = nil, nil
                if w == "family" then family = rest
                elseif w == "text" then
                    local k, v = string.match(rest, "^(%S+)%s*=%s*(.*)$")
                    if k == nil then error(where .. ": text <key> = <words>", 0) end
                    data.text[k] = v
                    data.order[#data.order + 1] = k
                elseif w == "thread" then
                    thread = { id = family .. "." .. rest, press = {}, again = 1440, steps = {} }
                    if data.threads[thread.id] ~= nil then error(where .. ": thread " .. rest .. " twice", 0) end
                    data.threads[thread.id] = thread
                    data.ids[#data.ids + 1] = thread.id
                elseif w == "words" then
                    local own = string.match(rest, "^(%S+)%s+own$") -- (v0.3.0: of their own life: always told the same way)
                    thread, words = nil, name(own or rest)
                    if own ~= nil then data.own[words] = true end
                    if data.count[words] ~= nil then error(where .. ": words " .. rest .. " twice", 0) end
                    data.count[words] = {}
                else error(where .. ": what is \"" .. w .. "\"?", 0) end
            elseif words ~= nil then
                local c = data.count[words]
                for one in string.gmatch(rest .. " / ", "(.-) / ") do -- (several on one line are parted by " / ")
                    c[w] = (c[w] or 0) + 1
                    put("IGUI_HNT_" .. key(words) .. "_" .. w .. "_" .. c[w], trim(one), true)
                end
            elseif thread == nil then error(where .. ": this belongs to no thread and no words", 0)
            elseif w == "ask" then
                thread.ask = "IGUI_HNT_you_" .. key(thread.id)
                put(thread.ask, rest)
            elseif w == "when" then thread.when = cond(rest, where)
            elseif w == "raise" then thread.raise = cond(rest, where) -- (v0.2.112: they bring it up themselves)
            elseif w == "press" then
                local n, c = string.match(rest, "^(%-?%d+)%s*(.*)$")
                if n == nil then error(where .. ": press how much?", 0) end
                thread.press[#thread.press + 1] = { v = n + 0, cond = cond(string.match(c, "^if%s+(.*)$"), where) }
            elseif w == "again" then thread.again = minutes(rest, where)
            elseif w == "own" then thread.own = true -- (v0.3.0: the talk itself brings it up, HN_Flow)
            elseif w == "lead" then -- (v0.3.0) lead family.thread [if facts] : what you say to get there from here
                local head, say = string.match(rest, "^(.-)%s*:%s*(.*)$")
                if head == nil then error(where .. ": lead <family.thread> : <what you say>", 0) end
                local to, c = string.match(head, "^(%S+)%s*(.*)$")
                local o = step or thread
                thread.leadN = (thread.leadN or 0) + 1
                local l = { to = to, cond = cond(string.match(c, "^if%s+(.*)$"), where), key = "IGUI_HNT_you_" .. key(thread.id) .. "_lead_" .. thread.leadN }
                put(l.key, say)
                o.leads = o.leads or {}
                o.leads[#o.leads + 1] = l
            elseif w == "turn" then -- (v0.3.0) turn family.thread [if facts]: they go on to it by themselves
                local to, c = string.match(rest, "^(%S+)%s*(.*)$")
                local o = step or thread
                o.turns = o.turns or {}
                o.turns[#o.turns + 1] = { to = to, cond = cond(string.match(c or "", "^if%s+(.*)$"), where) }
            elseif w == "step" then
                step = { they = {} }
                thread.steps[rest] = step
                thread.start = thread.start or rest
            elseif step == nil then error(where .. ": \"" .. w .. "\" outside a step", 0)
            elseif w == "leave" then step.leave = true
            elseif w == "quiet" then step.quiet = true -- (v0.3.0: it leads nowhere from here: you hurt them)
            elseif w == "they" then
                local t, c = string.match(rest, "^(%S+)%s*(.*)$")
                step.they[#step.they + 1] = { t = name(t), cond = cond(string.match(c, "^if%s+(.*)$"), where) }
            elseif w == "do" then
                local body, c = string.match(rest, "^(.-)%s+if%s+(.*)$")
                local e = {}
                for x in string.gmatch(body or rest, "%S+") do e[#e + 1] = x end
                e.cond = cond(c, where)
                step.does = step.does or {}
                step.does[#step.does + 1] = e
            elseif w == "pick" then
                local head, say = string.match(rest, "^(.-)%s*:%s*(.*)$")
                if head == nil then error(where .. ": pick <step> : <what you say>", 0) end
                local p, mode, c = {}, "to", {}
                for x in string.gmatch(head, "%S+") do
                    if mode == "to" then p.to = x; mode = nil
                    elseif x == "if" then mode = "if"
                    elseif x == "do" then
                        mode = "do"
                        p.does = p.does or {}
                        p.does[#p.does + 1] = {}
                    elseif x == "lie" then p.lie = true; mode = nil
                    elseif mode == "if" then c[#c + 1] = x
                    elseif mode == "do" then local d = p.does[#p.does]; d[#d + 1] = x
                    else error(where .. ": what is \"" .. x .. "\" in this pick?", 0) end
                end
                p.cond = cond(table.concat(c, " "), where)
                step.picks = step.picks or {}
                data.pickN = (data.pickN or 0)
                local n = #step.picks + 1
                local stepName
                for k, v in pairs(thread.steps) do if v == step then stepName = k end end
                p.key = "IGUI_HNT_you_" .. key(thread.id) .. "_" .. stepName .. "_" .. n
                put(p.key, say)
                step.picks[n] = p
            else error(where .. ": what is \"" .. w .. "\"?", 0) end
        end
    end
end

function T.empty() return { threads = {}, own = {}, count = {}, text = {}, slots = {}, spoken = {}, order = {}, ids = {} } end

-- (v0.2.112) A round of writing is drafted in a folder of its own, which nothing in the game
-- reads, until it has been read and marked:
--   lua5.1 tools/talk.lua draft           checks it, and writes nothing
--   lua5.1 tools/talk.lua draft round3    another round; "draft round3 home" one file of it;
--                                         "draft all" every round together
-- It is written for the eight voices of dialogue stage D3 (Joe's choice 3), and may ask for facts
-- and slots that are still to be made in HN_Thread.lua: those are listed.
T.DRAFT = "writing/round1"
T.DRAFT_FILES = { "said", "meeting", "now", "light", "asking" }
T.DRAFT_VOICES = { "terse", "warm", "dry", "nervous", "blunt", "careful", "talkative", "cold" }
T.TO_MAKE = {
    facts = { "they.ill", "they.bitten", "they.loaded", "they.gun", "just.fled", "you.in.home", "night", "morning",
        "evening", "power.out", "met.often", "met.others", "seen.other", "know.water", "know.food", "know.bed", "know.bare" },
    slots = { "waterway", "foodway", "bedway", "otherway" },
    effects = {},
}
-- (2026-12-24) Round 3: the people you travel and live with, their past, what weighs on them, and
-- the others they know. writing/round3/HOW.md says what each of these means.
T.ROUND3 = {
    files = { "together", "home", "before", "feelings", "people" },
    facts = { "together.long", "together.new", "leads.you", "you.fled", "just.fought", "you.hurt.them", "they.saved.you", "you.saved.them",
        "away.long", "home.new", "home.long", "home.many", "home.yours", "home.foodlow", "home.foodfull", "home.waterlow", "home.unsafe",
        "they.brought", "they.open", "they.close", "they.honest", "was.builder", "was.care", "was.law", "was.army", "was.fire", "was.land",
        "was.kitchen", "was.thief", "was.nothing", "was.other", "lost.partner", "lost.parent", "lost.sibling", "lost.friend", "lost.nobody",
        "got.woods", "got.hid", "got.people", "got.alone", "got.fought", "secret.left", "secret.killed", "secret.stole", "secret.lied",
        "shaken", "shaken.badly", "killed.today", "killed.person", "saw.death", "grief.fresh", "grief.old", "feels.low", "feels.good",
        "feels.bored", "they.brave", "they.nervy", "they.loner", "they.fond", "they.fear.you", "has.friend", "has.rival", "has.feared", "has.gone", "other.near", "other.liked",
        "other.disliked", "other.kin", "other.killed", "other.stole", "other.helped", "you.know.other" },
    slots = { "job", "hometown", "lost", "days", "friend", "rival", "feared", "gone", "housemate" },
    effects = { "about", "vouch", "smear" },
}
-- (2026-12-24) Round 2: help, deals, hard talk, telling, you and them. writing/round2/HOW.md.
-- It may use what round 3 asks for as well.
T.ROUND2 = {
    files = { "help", "deals", "hard", "telling", "youthem" },
    facts = { "promise.open", "promise.due", "promise.late", "promise.kept", "promise.broken", "they.promised", "they.owe", "you.owe", "you.have.food", "you.have.water",
        "you.have.care", "you.have.weapon", "they.asked.help", "helped.before", "refused.before", "they.have.food", "they.have.water", "they.have.care", "they.have.rounds",
        "deal.open", "deal.fair", "deal.short", "deal.rich", "deal.good.before", "deal.bad.before", "deal.first", "they.needit",
        "you.stole", "you.stole.seen", "they.stole", "lie.caught", "you.struck", "they.struck", "you.threatened", "you.robbing", "they.robbing", "they.stronger", "you.stronger",
        "gun.on.them", "gun.on.you", "they.warned", "they.sorry", "you.sorry.before", "made.up", "you.know.dead", "you.know.water", "you.know.food", "you.know.bed", "they.knew",
        "news.true", "news.false", "told.alone", "told.family", "told.job", "treated.them", "treated.you", "gift.them", "gift.you", "you.ignored" },
    slots = { "theirs", "yours", "owed", "gift", "stolen", "deadway", "place" },
    effects = { "promise", "swap", "better", "demand", "threaten", "sorry", "yield", "backoff", "lower", "tell", "ask" },
}
-- The files of a round, and what may be asked for in it. one: only this file of it.
function T.round(name, one)
    if name == nil or name == "round1" then return T.load(T.DRAFT, T.DRAFT_FILES) end
    -- "all": every round together, so that no line stands twice anywhere; "all help": rounds 1 and
    -- 3 and that one file of round 2
    local all = name == "all"
    local R = all and T.ROUND2 or assert(T[string.upper(name)], "no such round: " .. name)
    for _, r in ipairs({ T.ROUND2, T.ROUND3 }) do
        for _, kind in ipairs({ "facts", "slots", "effects" }) do for _, n in ipairs(r[kind]) do table.insert(T.TO_MAKE[kind], n) end end
    end
    -- (hellos, thanks and refusals are round 1's: one set for all)
    local list = {}
    for _, f in ipairs(all and T.DRAFT_FILES or { "said" }) do list[#list + 1] = T.DRAFT .. "/" .. f end
    for _, f in ipairs(R.files) do if one == nil or one == f then list[#list + 1] = "writing/" .. (all and "round2" or name) .. "/" .. f end end
    if all then for _, f in ipairs(T.ROUND3.files) do list[#list + 1] = "writing/round3/" .. f end end
    local data = T.empty()
    for _, f in ipairs(list) do
        local h = assert(io.open(f .. ".txt", "r"))
        T.read(data, h:read("*a"), f .. ".txt")
        h:close()
    end
    return data
end

-- All the writing, read. dir: the writing folder.
function T.load(dir, files)
    local data = T.empty()
    for _, f in ipairs(files or T.FILES) do
        local h = assert(io.open(dir .. "/" .. f .. ".txt", "r"))
        T.read(data, h:read("*a"), "writing/" .. f .. ".txt")
        h:close()
    end
    return data
end

function T.json(data)
    local out = {}
    for i, k in ipairs(data.order) do
        out[i] = "  \"" .. k .. "\": \"" .. string.gsub(string.gsub(data.text[k], "\\", "\\\\"), "\"", "\\\"") .. "\""
    end
    return "{\n" .. table.concat(out, ",\n") .. "\n}\n"
end

local WORDS = {} -- (words Lua keeps for itself: a step may be called "end")
for w in string.gmatch("and break do else elseif end false for function if in local nil not or repeat return then true until while", "%a+") do WORDS[w] = true end
-- A table as Lua, keys in order, so that the same writing always gives the same file.
local function lua(v, ind)
    if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
    local keys, n = {}, #v
    for k in pairs(v) do if type(k) ~= "number" then keys[#keys + 1] = k end end
    table.sort(keys)
    local parts, flat = {}, true
    for i = 1, n do
        parts[#parts + 1] = lua(v[i], ind .. "  ")
        if type(v[i]) == "table" and #parts[#parts] > 60 then flat = false end
    end
    for _, k in ipairs(keys) do
        local name = string.match(k, "^[%a_][%w_]*$") and not WORDS[k] and k or "[" .. string.format("%q", k) .. "]"
        parts[#parts + 1] = name .. " = " .. lua(v[k], ind .. "  ")
    end
    local one = "{ " .. table.concat(parts, ", ") .. " }"
    if #parts == 0 then return "{}" end
    if flat and #one + #ind < 150 and string.find(one, "\n", 1, true) == nil then return one end
    return "{\n" .. ind .. "  " .. table.concat(parts, ",\n" .. ind .. "  ") .. "\n" .. ind .. "}"
end
function T.data(data)
    return "-- HN_TalkData.lua: written by tools/talk.lua from the writing folder. Do not change it by hand.\n"
        .. "return " .. lua({ threads = data.threads, count = data.count, own = data.own, slots = data.slots }, "") .. "\n"
end

function T.main()
    package.path = T.ROOT .. "/shared/?.lua;" .. package.path
    local Check = require "HumanNature/HN_TalkCheck"
    if arg[1] == "page" then
        io.stdout:write(T.page(T.round(arg[2])))
        return
    end
    local draft = arg[1] == "draft"
    local data = draft and T.round(arg[2], arg[3]) or T.load("writing")
    -- what the engine knows, read out of its file: every Talk facts / slots / effects name
    local src = T.engine()
    local known = T.known(src)
    if draft then known = T.planned(known, data) end
    local bad = Check.run(data, known)
    if #bad > 0 then
        for _, b in ipairs(bad) do print("WRONG  " .. b.text) end
        print(#bad .. " thing(s) wrong: nothing written")
        os.exit(1)
    end
    if draft then
        local nt, nl = 0, 0
        for _ in pairs(data.threads) do nt = nt + 1 end
        for _ in pairs(data.spoken) do nl = nl + 1 end
        print("DRAFT OK: " .. nt .. " threads, " .. nl .. " spoken lines, all sound. Nothing written")
        print("still to be made for it: " .. table.concat(known.asked(), ", "))
        return
    end
    local function put(path, text)
        local f = assert(io.open(path, "wb"))
        f:write(text)
        f:close()
    end
    put(T.ROOT .. "/shared/Translate/EN/IG_UI.json", T.json(data))
    put(T.ROOT .. "/shared/HumanNature/HN_TalkData.lua", T.data(data))
    local nt, nl = 0, 0
    for _ in pairs(data.threads) do nt = nt + 1 end
    for _ in pairs(data.spoken) do nl = nl + 1 end
    print("OK: " .. nt .. " threads, " .. nl .. " spoken lines, all sound")
end

-- The modules that say what a fact, a slot or an effect is, all their code in one piece.
T.ENGINE = { "HN_Thread", "HN_Word", "HN_Press", "HN_Past", "HN_Folk", "HN_Moment", "HN_Mood", "HN_Flow", "HN_Air", "HN_Fame", "HN_LastWords", "HN_Parley", "HN_Recruit", "HN_Lead", "HN_Missed", "HN_Bitten", "HN_Turned", "HN_Heard", "HN_Band", "HN_YouBit", "HN_Ways" }
function T.engine()
    local out = {}
    for _, n in ipairs(T.ENGINE) do
        local h = assert(io.open(T.ROOT .. "/shared/HumanNature/" .. n .. ".lua", "r"))
        out[#out + 1] = "\n" .. h:read("*a")
        h:close()
    end
    return table.concat(out)
end

-- The names HN_Thread.lua gives a meaning to: Thread.facts["x"] = , Thread.slots.x = ...
function T.known(src)
    local sets = { facts = {}, slots = {}, effects = {} }
    for kind, name in string.gmatch(src, "\nThread%.(%a+)%[\"([%w%.]+)\"%] = ") do if sets[kind] then sets[kind][name] = true end end
    local v = {}
    for x in string.gmatch(string.match(src, "\nThread%.VOICES = {(.-)}"), "\"(%a+)\"") do v[#v + 1] = x end
    local near = {}
    for a, b in string.gmatch(string.match(src, "\nThread%.NEAR = {(.-)}"), "(%a+) = \"(%a+)\"") do near[a] = b end
    return { fact = function(n) return sets.facts[n] == true end, slot = function(n) return sets.slots[n] == true end,
        effect = function(n) return sets.effects[n] == true end, voices = v, near = near }
end

-- The draft for the reading page (tools/reading-page/index.html reads it beside itself):
--   lua5.1 tools/talk.lua page > round.json
function T.page(data)
    local function js(v)
        if type(v) == "string" then return "\"" .. string.gsub(string.gsub(v, "\\", "\\\\"), "\"", "\\\"") .. "\"" end
        if type(v) ~= "table" then return tostring(v) end
        local out = {}
        if #v > 0 or next(v) == nil then
            for i = 1, #v do out[i] = js(v[i]) end
            return "[" .. table.concat(out, ",") .. "]"
        end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys)
        for i, k in ipairs(keys) do out[i] = js(k) .. ":" .. js(v[k]) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    local function said(k) -- the words, with their slots by name again
        return (string.gsub(data.text[k], "%%(%d)", function(n) return "{" .. data.slots[k][n + 0] .. "}" end))
    end
    local threads, order = {}, {}
    for _, id in ipairs(data.ids) do order[#order + 1] = id end
    for i, id in ipairs(order) do
        local t = data.threads[id]
        local steps = {}
        for name, s in pairs(t.steps) do
            local they, picks = {}, {}
            for j, l in ipairs(s.they) do they[j] = { t = l.t, c = l.cond } end
            for j, p in ipairs(s.picks or {}) do picks[j] = { to = p.to, say = said(p.key), c = p.cond, lie = p.lie } end
            steps[name] = { they = they, picks = picks, leave = s.leave }
        end
        threads[i] = js({ id = id, ask = t.ask ~= nil and said(t.ask) or nil, when = t.when, raise = t.raise, press = t.press, start = t.start, steps = steps })
    end
    local words, names = {}, {}
    for n in pairs(data.count) do names[#names + 1] = n end
    table.sort(names)
    for i, n in ipairs(names) do
        local v = {}
        for voice, most in pairs(data.count[n]) do
            v[voice] = {}
            for j = 1, most do v[voice][j] = said("IGUI_HNT_" .. string.gsub(n, "%.", "_") .. "_" .. voice .. "_" .. j) end
        end
        words[i] = js({ n = n, v = v })
    end
    return "{\"threads\":[\n" .. table.concat(threads, ",\n") .. "\n],\"words\":[\n" .. table.concat(words, ",\n") .. "\n]}\n"
end

-- What a draft may ask for: what there is, and what is to be made for it.
function T.planned(known, data)
    local want = { fact = {}, slot = {}, effect = {} }
    for _, n in ipairs(T.TO_MAKE.facts) do want.fact[n] = true end
    for _, n in ipairs(T.TO_MAKE.slots) do want.slot[n] = true end
    for _, n in ipairs(T.TO_MAKE.effects) do want.effect[n] = true end
    local used = {}
    local function also(kind)
        return function(n)
            if known[kind](n) then return true end
            if want[kind][n] then used[n] = true end
            return want[kind][n] == true
        end
    end
    return { fact = also("fact"), slot = also("slot"), effect = also("effect"), voices = T.DRAFT_VOICES,
        asked = function() local l = {} for n in pairs(used) do l[#l + 1] = n end table.sort(l) return l end }
end

if arg ~= nil and string.find(tostring(arg[0]), "talk%.lua$") then T.main() end
return T
