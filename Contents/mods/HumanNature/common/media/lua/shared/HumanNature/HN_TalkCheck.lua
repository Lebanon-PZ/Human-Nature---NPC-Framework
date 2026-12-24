-- HN_TalkCheck.lua (v0.2.110, dialogue-plan.md D2): is a thread of talk sound?
--
-- Plain table work, no game call and no other module, because it runs in three places: in the
-- tool that builds the lines (tools/talk.lua: nothing broken is ever written), in the test
-- rig, and in the game when the lines are read or an add-on brings its own (a broken thread is
-- named in the console and left out; the rest go on).
--
-- The fault that hid half of the talk in an earlier mod was a thread waiting on a fact nothing
-- ever set. So everything a thread names has to exist, and everything in it has to be
-- reachable. Check.run refuses:
--   * a fact, a slot or an effect nobody has;
--   * a step nothing leads to, a step with no way out, a pick or a hand-over to nowhere;
--   * a pick with no answer (a step where they may have nothing to say);
--   * a thought with no words, or too few for a voice that can reach it;
--   * a line too long for the game's bubble, or written twice (v0.2.112: "No." and the like may
--     be an answer to more than one thing, though never twice among the wordings of one);
--   * a thread with no opening words that nothing hands over to.
--
-- Call rate: once per set of lines, as it is read.

local Check = {}

Check.LONG = 75      -- letters in a line, the game's bubble
Check.SLOT = 14      -- letters a filled-in slot is taken to be
Check.LEAST = 2      -- wordings of a thought per voice
Check.SHORT = 16     -- a line of up to so many letters may be said about more than one thing

local function sorted(t)
    local k = {}
    for key in pairs(t) do k[#k + 1] = key end
    table.sort(k)
    return k
end

-- Every fact in a condition: { { "a", "-b" }, { "c" } } = a and not b, or c.
local function facts(cond, fn)
    if cond == nil then return end
    for i = 1, #cond do
        for j = 1, #cond[i] do
            local f = cond[i][j]
            if string.sub(f, 1, 1) == "-" then f = string.sub(f, 2) end
            fn(f)
        end
    end
end

-- data: { threads = { id = thread }, count = { thought = { voice = n } }, text = { key = words }
-- (text: only in the tool and the rig; the game has it in its translation file), slots = { key =
-- { names } } }. known: { fact = fn(name) -> bool, slot = fn, effect = fn, voices = { names } }.
-- Returns a list of { id = thread or nil, text = what is wrong }.
function Check.run(data, known)
    local bad = {}
    local function no(id, text) bad[#bad + 1] = { id = id, text = (id ~= nil and id .. ": " or "") .. text } end
    local handed = {} -- threads somebody hands over to
    for _, id in ipairs(sorted(data.threads)) do
        for _, s in pairs(data.threads[id].steps) do
            for _, p in ipairs(s.picks or {}) do
                local t = string.match(p.to, "^(.-)/")
                if t ~= nil then handed[t] = true end
            end
        end
    end
    local function thought(id, name)
        local c = data.count[name]
        if c == nil then return no(id, "no words called " .. name) end
        for _, v in ipairs(known.voices) do
            local n = c[v] or known.near ~= nil and c[known.near[v]] or c.any or 0
            if n < Check.LEAST then no(id, name .. " has " .. n .. " line(s) for a " .. v .. " voice, and needs " .. Check.LEAST) end
        end
    end
    for _, id in ipairs(sorted(data.threads)) do
        local t = data.threads[id]
        local function fact(f) if not known.fact(f) then no(id, "nothing says whether \"" .. f .. "\" is true") end end
        local function does(list)
            for _, e in ipairs(list or {}) do
                if not known.effect(e[1]) then no(id, "no effect called " .. e[1]) end
                facts(e.cond, fact)
            end
        end
        facts(t.when, fact)
        facts(t.raise, fact)
        for _, p in ipairs(t.press) do facts(p.cond, fact) end
        if t.ask == nil and t.raise == nil and not t.own and not handed[id] then no(id, "no words to open it with, and nothing hands over to it") end
        -- (v0.3.0) where it leads: you can only be led to what you could open, they to what they would raise
        local function onward(o)
            for _, l in ipairs(o.leads or {}) do
                facts(l.cond, fact)
                local x = data.threads[l.to]
                if x == nil then no(id, "leads to " .. l.to .. ", which is not there") elseif x.ask == nil then no(id, "leads to " .. l.to .. ", which you can't open (it has no \"ask\")") elseif l.to == id then no(id, "leads to itself") end
            end
            for _, l in ipairs(o.turns or {}) do
                facts(l.cond, fact)
                local x = data.threads[l.to]
                if x == nil then no(id, "turns to " .. l.to .. ", which is not there") elseif x.raise == nil then no(id, "turns to " .. l.to .. ", which they never bring up (it has no \"raise\")") elseif l.to == id then no(id, "turns to itself") end
            end
        end
        onward(t)
        for _, s in pairs(t.steps) do onward(s) end
        if t.steps[t.start or "?"] == nil then
            no(id, "no step to start with")
        else
            -- what can be reached, and what has a way out
            local reach, out, list = { [t.start] = true }, {}, { t.start }
            local i = 1
            while list[i] ~= nil do
                local s = t.steps[list[i]]
                for _, p in ipairs(s.picks or {}) do
                    if string.find(p.to, "/", 1, true) == nil and t.steps[p.to] ~= nil and not reach[p.to] then
                        reach[p.to] = true
                        list[#list + 1] = p.to
                    end
                end
                i = i + 1
            end
            local more = true
            while more do
                more = false
                for name, s in pairs(t.steps) do
                    if not out[name] then
                        local free = s.picks == nil or #s.picks == 0 or s.leave == true
                        for _, p in ipairs(s.picks or {}) do
                            if string.find(p.to, "/", 1, true) ~= nil or out[p.to] then free = true end
                        end
                        if free then out[name], more = true, true end
                    end
                end
            end
            for _, name in ipairs(sorted(t.steps)) do
                local s = t.steps[name]
                if not reach[name] then no(id, "nothing leads to step " .. name) end
                if not out[name] then no(id, "no way out of step " .. name) end
                if s.they == nil or #s.they == 0 then
                    no(id, "nothing is said in step " .. name)
                elseif s.they[#s.they].cond ~= nil then
                    no(id, "in step " .. name .. " they may have nothing to say: the last line must need no fact")
                end
                for _, l in ipairs(s.they or {}) do
                    facts(l.cond, fact)
                    thought(id, l.t)
                end
                does(s.does)
                for _, p in ipairs(s.picks or {}) do
                    facts(p.cond, fact)
                    does(p.does)
                    local other, step = string.match(p.to, "^(.-)/(.*)$")
                    if other ~= nil then
                        local o = data.threads[other]
                        if o == nil or (step ~= "" and o.steps[step] == nil) then no(id, "in step " .. name .. " a pick leads to " .. p.to .. ", which is not there") end
                    elseif t.steps[p.to] == nil then
                        no(id, "in step " .. name .. " a pick leads to " .. p.to .. ", which is not there")
                    end
                end
            end
            -- a step whose picks all need something may leave you with nothing to say: that ends
            -- the thread, which is a way out, and is allowed
        end
    end
    -- the words themselves
    for _, key in ipairs(sorted(data.slots or {})) do
        for _, s in ipairs(data.slots[key]) do
            if not known.slot(s) then no(nil, key .. ": nothing fills {" .. s .. "}") end
        end
    end
    if data.text ~= nil then
        local seen = {}
        for _, key in ipairs(sorted(data.text)) do
            local w = data.text[key]
            local n = #(string.gsub(w, "%%%d", string.rep("x", Check.SLOT)))
            -- (the options screen has room for more)
            if n > Check.LONG and string.sub(key, 1, 9) == "IGUI_HNT_" then no(nil, key .. " is " .. n .. " letters long, and " .. Check.LONG .. " fit: " .. w) end
            if data.spoken ~= nil and data.spoken[key] then
                -- (a short one is only compared with the other wordings of its own thought and voice)
                local id = w
                if #w <= Check.SHORT then id = w .. "|" .. string.gsub(key, "_%d+$", "") end
                if seen[id] ~= nil then no(nil, key .. " is the same line as " .. seen[id] .. ": " .. w) end
                seen[id] = key
            end
        end
    end
    return bad
end

return Check
