-- HN_BaseCopy.lua (v0.3.48, bases-plan.md B13): making modules of your own, in the base mode.
--
-- (Joe, 2026-12-25: "copy a building in game, something they made, to then turn it into a module in the
-- game"; "Points you put down along with the build, saved with the module"; "a way to set the jigsaw rules in
-- the game: which module may join onto which, and where".) Build, Whole pieces, Yours:
--   Copy a building   click on it (all that is built together), or drag over what you want
--   then              what was read lies marked on the ground, and in the dock are
--                       keep it / never mind
--                       the points: pick a kind, click a square (R: which way they look), again: away
--                       the joins: pick a kind, click or drag along a side; again: away
--                       and for the join you picked, who may join there: anything that fits, or only these
--   Yours             each is placed like any other piece. The last one you picked: change it (it lies on the
--                     ground as a ghost to work on), rename it, as a text, throw it away
-- A module in your hand jumps onto the nearest join that fits (HN_Copy.join).
--
-- U.now = { raw, x, y, z (where its corner lies), old (a kept one, being changed), red, sel (which join) }.
--
-- Call rate: only while the base mode is open. Reading a building: 250 squares a frame till done. Marks: a
-- highlight each frame for each point and join of the one you work on.
--
-- Game calls (vanilla 42.23): Clipboard.getClipboard, setClipboard; ISTextBox, ISModalDialog; those of HN_Copy.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_BaseMode"
require "HumanNature/HN_Copy"
require "HumanNature/HN_Points"

local HN = HumanNature
local BM, Copy, Module, Ghost, Base, Build = HN.BaseMode, HN.Copy, HN.Module, HN.Ghost, HN.Base, HN.Build
local T = BM.T

local N = HN.ModuleName
local U = {}
HN.BaseCopy = U
BM.copy = U

U.now, U.job, U.last = nil, nil, nil
U.PICS = 150                 -- pictures in a thumbnail, at most: it is drawn every frame
U.PIC = { stand = "stand", sit = "sit", guard = "post", cook = "pot", store = "stores", farm = "garden", path = "go", wall = "join", clear = "away" }
U.C = { path = { 0.52, 0.78, 0.36 }, wall = { 0.60, 0.80, 0.88 }, clear = { 0.80, 0.16, 0.12 } }
for k, v in pairs({ stand = "stand", sit = "sit", guard = "post", cook = "cook", farm = "garden" }) do U.C[k] = BM.colour({ k = v }) end
U.C.store = BM.colour({ k = "store" })
U.HOT = { 1, 1, 1 }

local function halo(k, a) BM.me():setHaloNote(T(k, a), 235, 229, 210, 400) end
local function ask(word, text, fn)
    local core = getCore()
    local box = ISTextBox:new(core:getScreenWidth() / 2 - 160, core:getScreenHeight() / 2 - 70, 320, 140, T(word), text, nil, function(_, button)
        if button.internal == "OK" then HN.tryOnce("basecopy.ask", fn, button.parent.entry:getText()) BM.filledAt = 0 end
    end, 0)
    box:initialise()
    box:addToUIManager()
end

---------------------------------------------------------------------------
-- Reading one
---------------------------------------------------------------------------

function U.pick()
    BM.take({ pic = "copy", hint = "hint_copy", soft = true, tint = U.C.wall,
        check = function() return U.job ~= nil and "reading" or nil end,
        say = function(a) if U.job ~= nil then return T("tip_reading") end return BM.x1 ~= nil and (a[3] - a[1] + 1) .. " x " .. (a[4] - a[2] + 1) or T("tip_copy") end,
        done = function(a)
            if a[1] == a[3] and a[2] == a[4] then U.job = Copy.begin(a[1], a[2], nil, nil, a[5]) else U.job = Copy.begin(a[1], a[2], a[3], a[4], a[5]) end
            return true
        end })
end
local function read()
    local j = U.job
    if j == nil then return end
    if HN.tryOnce("basecopy.read", Copy.go, j) == false then return end
    U.job = nil
    if j.raw == nil then return halo("copy_none") end
    U.now = { raw = j.raw, x = j.atX, y = j.atY, z = j.z, red = j.red }
    BM.put()
    BM.tab, BM.kind, BM.top = "build", "whole", 0
    BM.filledAt = 0
end
function U.stop() U.now, U.job = nil, nil end

-- What the card says of one, besides what it takes.
function U.card(raw, c)
    c.line(T("card_size", raw.w .. " x " .. raw.h))
    if #raw.stand > 0 then c.line(T("card_points", #raw.stand)) end
    if #raw.sockets > 0 then c.line(T("card_joins", #raw.sockets)) end
    if N ~= nil and raw.job ~= nil then -- (v0.3.49)
        local why = N.check(raw)
        if #why == 0 then c.line(T("rule_ready", N.make(raw))) end
        for i = 1, #why do c.line(T("rule_" .. why[i]), true) end
    end
end
-- A thumbnail that does not cost more than it shows: of a big one no floor that is under another, and what stands in front.
function U.picture(m)
    local l, over = {}, {}
    for i = 1, #m.one.steps do local s = m.one.steps[i] if s.thing.kind == "floor" then over[s.x .. " " .. s.y .. " " .. s.z] = true end end
    local small = #m.one.steps <= U.PICS / 2
    for i = 1, #m.one.steps do
        local s = m.one.steps[i]
        if small or not over[s.x .. " " .. s.y .. " " .. (s.z + 1)] then
            local t = s.thing.faces[s.f].tiles
            for j = 1, #t do l[#l + 1] = { s = t[j].s, x = s.x + t[j].x, y = s.y + t[j].y, z = s.z + t[j].z } end
        end
    end
    if #l > U.PICS then
        table.sort(l, function(a, b) local p, q = a.x + a.y + a.z * 4, b.x + b.y + b.z * 4 if p ~= q then return p > q end if a.x ~= b.x then return a.x > b.x end return a.s < b.s end)
        for i = #l, U.PICS + 1, -1 do l[i] = nil end
    end
    return l
end

---------------------------------------------------------------------------
-- The dock: yours
---------------------------------------------------------------------------

function U.first(add)
    add({ key = "copy", pic = "copy", head = T("piece_mine"), name = T("copy"), act = U.pick, card = function(c) c.title(T("copy")) c.line(T("about_copy")) end })
    if BM.piece == "mine" then
        add({ key = "again", pic = "go", name = T("mine_again"), act = function() Copy.all(true) halo("mine_read", #Module.own()) end, card = function(c) c.title(T("mine_again")) c.line(T("about_mine_again")) end })
        add({ key = "paste", pic = "text", name = T("mine_paste"), act = function()
            local raw = Copy.parse(Clipboard.getClipboard())
            if raw == nil then return halo("paste_none") end
            Copy.save(raw)
            U.last = raw.id
            halo("paste_done", raw.name)
        end, card = function(c) c.title(T("mine_paste")) c.line(T("about_mine_paste")) end })
    end
end
function U.about(add)
    local raw = U.last ~= nil and Copy.all()[U.last] or nil
    if raw == nil then return end
    add({ key = "change", pic = "size", head = raw.name, name = T("mine_change"), off = raw.fixed and "fixed" or nil, act = function() U.change(raw) end, card = function(c) c.title(T("mine_change")) c.line(T("about_mine_change")) end })
    add({ key = "rename", pic = "name", name = T("mine_rename"), off = raw.fixed and "fixed" or nil, act = function() ask("ask_module", raw.name, function(text) if Copy.clean(text) ~= "" then Copy.save(raw, text) end end) end, card = function(c) c.title(T("mine_rename")) end })
    add({ key = "text", pic = "text", name = T("mine_text"), act = function() Clipboard.setClipboard(Copy.write(raw)) halo("text_done") end, card = function(c) c.title(T("mine_text")) c.line(T("about_mine_text")) c.line(raw.from or raw.id .. ".txt") end })
    add({ key = "drop", pic = "away", name = T("mine_drop"), off = raw.fixed and "fixed" or nil, act = function()
        local core = getCore()
        local box = ISModalDialog:new(core:getScreenWidth() / 2 - 175, core:getScreenHeight() / 2 - 75, 350, 150, T("ask_module_drop", raw.name), true, nil, function(_, button)
            if button.internal == "YES" then BM.put() Copy.drop(raw.id) U.last = nil BM.filledAt = 0 end
        end, 0)
        box:initialise()
        box:addToUIManager()
    end, card = function(c) c.title(T("mine_drop")) c.line(T("about_mine_drop")) end })
end
-- One of yours to work on: put down as a ghost, only to see it.
function U.change(raw)
    local m = Module.find(raw.id)
    local p = m ~= nil and m.faces.n or nil
    if p == nil then return end
    BM.take({ pic = "change", hint = "hint_change", one = true, live = true, show = function(a) Ghost.cursor = Module.spread(p, a[6], a[7], a[5]) end, done = function(a)
        U.now = { raw = Copy.twin(raw), x = a[6], y = a[7], z = a[5], old = true, list = Module.spread(p, a[6], a[7], a[5]) }
        BM.top = 0
    end })
end

---------------------------------------------------------------------------
-- The dock: the one you work on
---------------------------------------------------------------------------

function U.keep()
    local e = U.now
    if e == nil then return end
    local function done(text)
        if e.old and U.now ~= e then return end
        U.last = Copy.save(e.raw, text)
        U.now = nil
        BM.put()
        BM.tab, BM.kind, BM.piece, BM.top = "build", "whole", "mine", 0
        halo("copy_kept", e.raw.name)
    end
    if e.old then return done(e.raw.name) end
    ask("ask_module", T("module_name", math.floor(#Module.own() + 1)), done)
end
local function count(l, field, k) local n = 0 for i = 1, #l do if l[i][field] == k then n = n + 1 end end return n > 0 and tostring(n) or nil end
function U.tiles(add)
    local e = U.now
    local raw = e.raw
    if e.m == nil then e.m = Copy.make(raw) end
    local m = e.m
    add({ key = "keep", pic = "mine", head = e.old and raw.name or T("copy_now"), name = T("copy_keep"), on = true, act = U.keep, card = function(c)
        c.title(e.old and raw.name or T("copy_now"))
        c.line(T("card_steps", #raw.steps))
        U.card(raw, c)
        for k = 1, m ~= nil and math.min(4, #m.one.order) or 0 do
            local q = m.one.need[m.one.order[k]]
            c.need(BM.item(q.types[1]).tex, BM.item(q.types[1]).name, q.keep and T(BM.count(q.types, q) > 0 and "card_have" or "card_tool") or T("card_of", math.floor(q.n), math.floor(BM.count(q.types, q))), false)
        end
        if #raw.bring > 0 then c.line(T("card_bring", table.concat(raw.bring, ", "))) end
        if raw.left > 0 then c.line(T("card_left", raw.left), true) end
        if m ~= nil and #m.turns < 4 then c.line(T("card_turns", #m.turns)) end
    end })
    add({ key = "nope", pic = "away", name = T("setup_no"), act = function() U.now = nil BM.put() end, card = function(c) c.title(T("setup_no")) c.line(T("about_copy_no")) end })
    for i, k in ipairs(Copy.POINTS) do
        add({ key = "pt_" .. k, pic = U.PIC[k], tint = U.C[k], head = i == 1 and T("head_points") or nil, name = T("pt_" .. k), note = count(raw.stand, "action", k), act = function() U.point(k) end, card = function(c) c.title(T("pt_" .. k)) c.line(T("about_pt_" .. k)) end })
    end
    for i, k in ipairs(Copy.JOINS) do
        add({ key = "jo_" .. k, pic = U.PIC[k], tint = U.C[k], head = i == 1 and T("head_joins") or nil, name = T("jo_" .. k), note = count(raw.sockets, "kind", k), act = function() U.joint(k) end, card = function(c) c.title(T("jo_" .. k)) c.line(T("about_jo_" .. k)) end })
    end
    U.rule(add, e)
    local q = raw.sockets[e.sel or 0]
    if q ~= nil and q.kind ~= "clear" then
        add({ key = "any", pic = "join", head = T("head_may", T("side_" .. q.side)), name = T("may_any"), note = q.with == nil and T("may_yes") or nil, dull = q.with ~= nil, act = function() if q.with == nil then q.with = {} else q.with = nil end end, card = function(c) c.title(T("may_any")) c.line(T("about_may_any")) end })
        for _, o in ipairs(Module.all()) do
            local yes = Copy.may(q, o.key)
            if o.pics == nil then o.pics = U.picture(o) end
            add({ key = "w:" .. o.key, list = o.pics, name = o.name, note = yes and T("may_yes") or nil, dull = not yes, act = function()
                if q.with == nil then q.with = { o.key } return end -- (from "anything" to "only this one")
                for i = #q.with, 1, -1 do if q.with[i] == o.key then table.remove(q.with, i) return end end
                q.with[#q.with + 1] = o.key
            end, card = function(c) c.title(o.name) c.line(T(yes and "about_may_yes" or "about_may_no")) end })
        end
    end
end

-- (v0.3.49) So that survivors build it too: what it is for, who made it, and its tier. The name is written by
-- itself when all of it is right (HN_ModuleName).
U.JOBPIC = { sleep = "beds", water = "pot", store = "stores", cook = "pot", guard = "post", farm = "garden", sit = "sit", care = "sick", work = "tools", wall = "join", gate = "go" }
function U.maker() for _, r in pairs(Copy.all()) do if r.maker ~= nil and not r.fixed then return r.maker end end return nil end
function U.rule(add, e)
    if N == nil then return end
    local raw = e.raw
    local takes, skill, lv = N.tier(raw)
    if raw.job ~= nil then
        local why = N.check(raw)
        add({ key = "ru_check", pic = #why == 0 and "mine" or "warn", head = T("head_rule"), name = T(#why == 0 and "rule_good" or "rule_bad"), note = #why > 0 and tostring(#why) or nil, act = function() end, card = function(c)
            c.title(T(#why == 0 and "rule_good" or "rule_bad"))
            if #why == 0 then c.line(T("rule_ready", N.make(raw))) end
            for i = 1, #why do c.line(T("rule_" .. why[i]), true) end
        end })
        local tier = raw.tier or takes
        add({ key = "ru_tier", pic = "size", name = T("rule_tiers", math.floor(tier)), act = function() raw.tier = tier < #N.TIERS and math.max(takes, tier + 1) or takes end, card = function(c)
            c.title(T("rule_tiers", math.floor(tier)))
            c.line(T("about_tier_" .. math.floor(tier)))
            c.line(skill ~= nil and T("tier_why", skill.perk:getName() .. " " .. math.floor(lv), math.floor(takes)) or T("tier_none"))
            c.line(T("about_tier"))
        end })
        add({ key = "ru_maker", pic = "name", name = raw.maker or T("rule_makers"), dull = raw.maker == nil, act = function() ask("ask_maker", raw.maker or "", function(text)
            text = string.sub(string.gsub(string.lower(text), "[^%w]", ""), 1, 16)
            if string.len(text) >= 2 then raw.maker = text end
        end) end, card = function(c) c.title(T("rule_makers")) c.line(T("about_maker")) end })
    end
    for i, k in ipairs(N.JOBS) do
        add({ key = "ru_" .. k, pic = U.JOBPIC[k], head = i == 1 and raw.job == nil and T("head_rule") or nil, name = T("ru_" .. k), note = raw.job == k and T("may_yes") or nil, dull = raw.job ~= nil and raw.job ~= k, act = function()
            if raw.job == k then raw.job = nil return end
            raw.job, raw.maker = k, raw.maker or U.maker()
            raw.tier = math.max(raw.tier or takes, takes)
        end, card = function(c) c.title(T("ru_" .. k)) c.line(T("about_ru_" .. k)) c.line(T("about_rule")) end })
    end
end

-- A point of this kind: a click puts it down, one on it takes it away.
function U.point(k)
    local e = U.now
    local t = { pic = "pt_" .. k, one = true, tint = U.C[k], turns = { "N", "E", "S", "W" }, turn = 3, hint = "hint_point" }
    local function at(a)
        for i = 1, #e.raw.stand do local p = e.raw.stand[i] if p.x == a[1] - e.x and p.y == a[2] - e.y and p.z == a[5] - e.z then return i, p end end
        return nil
    end
    t.check = function(a)
        local x, y = a[1] - e.x, a[2] - e.y
        return (x < 0 or y < 0 or x >= e.raw.w or y >= e.raw.h or a[5] < e.z) and "inside" or nil
    end
    t.say = function(a)
        local _, p = at(a)
        if p ~= nil and p.action == k then return T("tip_away") end
        return T("pt_" .. k) .. ((k == "store" or k == "farm" or k == "cook") and "" or ", " .. T("looks_" .. t.turns[t.turn]))
    end
    t.show = function(a)
        if t.check(a) == nil and k ~= "store" and k ~= "farm" and k ~= "cook" then local d = HN.Points.DIR[t.turns[t.turn]] U.light(a[1] + d[1], a[2] + d[2], a[5], U.C[k], 0.35) end
    end
    t.done = function(a)
        local i, p = at(a)
        if i ~= nil then table.remove(e.raw.stand, i) end
        if p == nil or p.action ~= k then e.raw.stand[#e.raw.stand + 1] = { x = a[1] - e.x, y = a[2] - e.y, z = a[5] - e.z, face = k ~= "store" and k ~= "farm" and k ~= "cook" and t.turns[t.turn] or nil, action = k } end
        e.m = nil
        return true
    end
    BM.take(t)
end

-- Which side of it, and how far along: side, from, to. Nil: not by a side.
function U.side(e, a)
    local w, h = e.raw.w, e.raw.h
    local x1, y1, x2, y2 = a[1] - e.x, a[2] - e.y, a[3] - e.x, a[4] - e.y
    local d = { N = math.abs(y1), S = math.abs(h - 1 - y2), W = math.abs(x1), E = math.abs(w - 1 - x2) }
    if x2 - x1 > y2 - y1 then d.W, d.E = 99, 99 elseif y2 - y1 > x2 - x1 then d.N, d.S = 99, 99 end
    local best = nil
    for _, s in ipairs({ "N", "E", "S", "W" }) do if d[s] <= 1 and (best == nil or d[s] < d[best]) then best = s end end
    if best == nil then return nil end
    local from, to, most = x1, x2, w
    if best == "E" or best == "W" then from, to, most = y1, y2, h end
    from, to = math.max(0, from), math.min(most - 1, to)
    if from > to then return nil end
    return best, from, to
end
function U.joint(k)
    local e = U.now
    local t = { pic = "jo_" .. k, soft = true, hover = true, tint = U.C[k], hint = "hint_joint" }
    local function there(a) -- (a click on one there is)
        if a[1] ~= a[3] or a[2] ~= a[4] then return nil end
        local s, from = U.side(e, a)
        for i = 1, s ~= nil and #e.raw.sockets or 0 do local q = e.raw.sockets[i] if q.side == s and q.kind == k and from >= q.from and from <= q.to then return i, q end end
        return nil
    end
    t.check = function(a) return U.side(e, a) == nil and "noside" or nil end
    t.say = function(a)
        local i = there(a)
        if i ~= nil then return T(i == e.sel and "tip_away" or "tip_pick") end
        local s, from, to = U.side(e, a)
        return s ~= nil and T("jo_" .. k) .. ", " .. T("side_" .. s) .. (to > from and ", " .. math.floor(to - from + 1) or "") or nil
    end
    t.done = function(a)
        local i = there(a)
        if i ~= nil and i ~= e.sel then e.sel = i return true end
        if i ~= nil then table.remove(e.raw.sockets, i) e.sel = nil return true end
        local s, from, to = U.side(e, a)
        e.raw.sockets[#e.raw.sockets + 1] = { side = s, from = from, to = to, kind = k }
        e.sel = #e.raw.sockets
        return true
    end
    BM.take(t)
end

---------------------------------------------------------------------------
-- In the world
---------------------------------------------------------------------------

function U.light(x, y, z, c, al) addAreaHighlightForPlayer(0, x, y, x + 1, y + 1, z, c[1], c[2], c[3], al) end
local world = BM.world
function BM.world()
    world()
    read()
    local e = U.now
    if e == nil or not BM.on then return end
    local raw = e.raw
    if e.list ~= nil and Ghost.cursor == nil then Ghost.cursor = e.list end
    addAreaHighlightForPlayer(0, e.x, e.y, e.x + raw.w, e.y + raw.h, e.z, BM.LAND[1], BM.LAND[2], BM.LAND[3], 0.12)
    for i = 1, e.red ~= nil and #e.red or 0 do U.light(e.red[i].x, e.red[i].y, e.red[i].z, BM.NO, 0.30) end
    local z = math.floor(BM.me():getZ())
    for i = 1, #raw.stand do
        local p = raw.stand[i]
        if p.z + e.z == z then
            U.light(e.x + p.x, e.y + p.y, z, U.C[p.action], 0.70)
            local d = p.face ~= nil and HN.Points.DIR[p.face] or nil
            if d ~= nil then U.light(e.x + p.x + d[1], e.y + p.y + d[2], z, U.C[p.action], 0.22) end
        end
    end
    for i = 1, #raw.sockets do
        local q = raw.sockets[i]
        local x1, y1, x2, y2 = q.from, -1, q.to, -1 -- (just outside: that is where the other one comes)
        if q.side == "S" then y1, y2 = raw.h, raw.h elseif q.side == "W" then x1, y1, x2, y2 = -1, q.from, -1, q.to elseif q.side == "E" then x1, y1, x2, y2 = raw.w, q.from, raw.w, q.to end
        addAreaHighlightForPlayer(0, e.x + x1, e.y + y1, e.x + x2 + 1, e.y + y2 + 1, e.z, U.C[q.kind][1], U.C[q.kind][2], U.C[q.kind][3], i == e.sel and 0.85 or 0.45)
    end
end

-- Where the one in your hand goes: x, y, the name of what it joins, why not.
function U.snap(m, turn, x, y, z)
    if BM.base == nil or BM.base.mods == nil or #BM.base.mods == 0 then return x, y, nil, nil end
    local now = getTimestampMs()
    if U.list == nil or U.listOf ~= BM.id or U.listN ~= Ghost.n or now - U.listAt > 3000 then U.list, U.listOf, U.listN, U.listAt = Copy.placed(BM.base), BM.id, Ghost.n, now end
    local p = m.faces[turn]
    local jx, jy, o = Copy.join(U.list, m, p, x, y, z)
    if jx ~= nil then return jx, jy, o.m.name, nil end
    return x, y, nil, Copy.refuse(U.list, m, p, x, y, z)
end

Events.OnGameStart.Add(function() U.now, U.job, U.last, U.list = nil, nil, nil, nil end)

return U
