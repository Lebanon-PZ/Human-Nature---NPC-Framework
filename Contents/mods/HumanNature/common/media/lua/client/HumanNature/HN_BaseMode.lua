-- HN_BaseMode.lua (v0.3.10, bases-plan.md): looking after your base, standing in it.
--
-- (Joe, 2026-12-25: "look at jeems extension with its nice tabs. Look at rimworld with its nice ui. Look
-- at fallout 4 with its mechanics".) Not a window but a mode: the world stays in sight and you can walk
-- about in it. One key opens it, the same key or Esc ends it.
--
--   along the foot   tabs, and what is in the open one as pictures: things to build by kind, zones, people,
--                    stores, plans, the land. At its right a card about the one you point at or picked:
--                    what it takes and what there is of it, who can do it
--   top left         the base: people, guards, food; under it what there is to build with. Everything that
--                    lies or is stored in the base counts, and what you carry
--   top right        what is wrong or missing. Point at one and the place lights up
--   on the ground    the grounds; guard posts and stores; and what you are placing
--
-- Placing: pick a picture, then a click, or press and drag (walls: a line, or all four sides of a room;
-- floors: the whole of it). R turns it. The right button puts it down again; the mode stays. X: take
-- plans away. A person picked, then a post clicked: that post is theirs.
--
-- A tool: { pic = key, one = a square a click, check(a) -> why not, show(a), done(a), turns, turn, title }.
-- a = { x1, y1, x2, y2, z, x, y (where the pointer is) }.
-- (or a.list = the things of a whole piece: { { s = picture, x, y } }.)
-- BM.tabs[key] = { fill(b) -> tiles, kinds }; a tile = { pic (texture) or tex, name, sub, off (why it can't be
-- now), on (picked), act = fn, card = fn(add) }. An add-on puts its own in with BM.addTab.
--
-- Call rate: only while it is open. Drawn each frame, as every window's parts are. What is in it is
-- worked out twice a second (BM.FILL_MS), and at once on a click. What lies in the base is looked
-- through 250 squares a frame until done, again every 20 s (HN_Work.scan). Closed: one compare a key.
--
-- Read from vanilla 42.23 (ISAddDesignationAnimalZoneUI): addAreaHighlightForPlayer (the far corner
-- is one past; forgotten after each frame), screenToIsoX/Y, onMouseDownOutside and its sisters,
-- disableWorldMenu; ISBuildIsoEntity:new, tryBuild (building it yourself); getTexture on a tile's name.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Style"
require "HumanNature/HN_Options"
require "HumanNature/HN_Base"
require "HumanNature/HN_Watch"
require "HumanNature/HN_Work"
require "ISUI/ISPanel"
require "ISUI/ISTextBox"
require "ISUI/ISModalDialog"

local HN = HumanNature
local Style, Options, Base, Watch, Build, Ghost, Work, RT, Store, Grudge = HN.Style, HN.Options, HN.Base, HN.Watch, HN.Build, HN.Ghost, HN.Work, HN.RT, HN.Store, HN.Grudge

local BM = {}
HN.BaseMode = BM

BM.FILL_MS = 500
BM.SCAN_MS = 20000          -- how old what is known of the stores may be while you look
BM.SHARE = 0.72            -- of the screen's width, at most
BM.ALPHA = 0.90            -- see-through this much: read before pretty
BM.ROWS = 2
BM.MOST = 150              -- ghosts under the pointer at once
BM.R = 30                  -- building it yourself: so far round you
BM.LAND = { 0.925, 0.898, 0.824 }
BM.NO = { 0.80, 0.16, 0.12 }
BM.on, BM.tab, BM.kind, BM.tool = false, "build", "wall", nil
BM.order = { "build", "zones", "people", "stores", "plans", "land" }
BM.tabs = {}
BM.KINDS = { "wall", "door", "board", "fence", "floor", "box", "stairs", "other", "whole" }
local BIG, MID, SMALL = UIFont.NewLarge or UIFont.Large, UIFont.NewMedium, UIFont.NewSmall
local PATH = "media/ui/HumanNature/base_"

local function me() return getSpecificPlayer(0) end
local said = {} -- (words without a number in them: looked up once)
local function T(k, a, b) if a == nil then if said[k] == nil then said[k] = getText("IGUI_HNB_" .. k) end return said[k] elseif b == nil then return getText("IGUI_HNB_" .. k, a) end return getText("IGUI_HNB_" .. k, a, b) end
local function key() return Grudge.key(me()) end
local texs = {}
local function icon(n) if texs[n] == nil then texs[n] = getTexture(PATH .. n .. ".png") or false end return texs[n] or nil end
local function tileTex(n) if texs[n] == nil then texs[n] = getTexture(n) or false end return texs[n] or nil end
-- (how wide a text is does not change: measured once for each; the few hundred there are)
local wide, wideN = {}, 0
local function width(text, font)
    local l = wide[font]
    if l == nil then l = {} wide[font] = l end
    local w = l[text]
    if w == nil then
        if wideN > 3000 then wide, wideN = { [font] = {} }, 0 l = wide[font] end
        w = getTextManager():MeasureStringX(font, text)
        l[text], wideN = w, wideN + 1
    end
    return w
end
local function cut(text, font, w)
    if width(text, font) <= w then return text end
    local n = string.len(text)
    while n > 1 and width(string.sub(text, 1, n) .. "...", font) > w do n = n - 1 end
    return string.sub(text, 1, n) .. "..."
end

-- What an item is called, and its picture.
local items = {}
local function item(t)
    if items[t] == nil then
        local s = ScriptManager.instance:getItem(t)
        items[t] = { name = s ~= nil and s:getDisplayName() or t, drain = s ~= nil and s:isItemType(ItemType.DRAINABLE), tex = s ~= nil and HN.tryOnce("basemode.tex", function() return s:getNormalTexture() end) or nil }
    end
    return items[t]
end
BM.item = item

---------------------------------------------------------------------------
-- What there is in the base
---------------------------------------------------------------------------

-- How many of these types: in the base and on you.
function BM.count(types, need) -- need: what for; of what runs out, the uses count
    local s, n, p = Work.supply[BM.id], 0, me()
    local uses = need ~= nil and need.uses
    for i = 1, #types do
        local l = s ~= nil and s.list[types[i]] or nil
        for k = 1, l ~= nil and #l or 0 do n = n + Work.worth(l[k], need) end
        local inv = p:getInventory()
        local c = inv:getItemCountRecurse(types[i])
        if uses and c > 0 then c = math.max(inv:getUsesTypeRecurse(types[i]), item(types[i]).drain and 0 or c) end
        n = n + c
    end
    return n
end
-- Who of the base can build this: the best of them, or nil. False for you when you can yourself.
function BM.who(thing)
    if BM.known == nil then BM.known, BM.crew = {}, Watch.people(BM.base) end -- (worked out once for every BM.fill)
    if BM.known[thing.id] ~= nil then return BM.known[thing.id] or nil end
    local best, bestL = nil, -1
    for _, id in ipairs(BM.crew) do
        local r = Store.get(id)
        if Work.knows(r, thing) then
            local l = thing.skills[1] ~= nil and HN.Skills.level(r, thing.skills[1].id) or 0
            if l > bestL then best, bestL = r, l end
        end
    end
    BM.known[thing.id] = best or false
    return best
end
function BM.youKnow(thing)
    for i = 1, #thing.skills do if me():getPerkLevel(thing.skills[i].perk) < thing.skills[i].level then return false end end
    return true
end
local function skillText(thing)
    local s = thing.skills[1]
    if s == nil or s.level < 1 then return nil end
    return s.perk:getName() .. " " .. math.floor(s.level)
end

---------------------------------------------------------------------------
-- The tabs
---------------------------------------------------------------------------

function BM.addTab(k, tab, at) BM.tabs[k] = tab if at == nil then BM.order[#BM.order + 1] = k else table.insert(BM.order, at, k) end end

-- Things to build. Their pictures are the game's own.
BM.tabs.build = {
    kinds = function() return BM.KINDS, "sort_" end,
    fill = function(add)
        if BM.kind == "whole" then return BM.wholes(add) end
        local _, list = Build.all()
        local l = {}
        for i = 1, #list do
            local t = list[i]
            if t.kind == BM.kind then
                local can = BM.youKnow(t) or BM.who(t) ~= nil
                l[#l + 1] = { t = t, can = can, lv = t.skills[1] ~= nil and t.skills[1].level or 0 }
            end
        end
        table.sort(l, function(a, b) if a.can ~= b.can then return a.can end if a.lv ~= b.lv then return a.lv < b.lv end return a.t.label < b.t.label end)
        for i = 1, #l do
            local t = l[i].t
            local f = t.faces.s or t.faces.n or t.faces.w or t.faces.e or t.faces.single
            add({ key = t.id, list = BM.shape(t, f), name = t.label, note = not l[i].can and skillText(t) or nil, dull = not l[i].can,
                act = function() BM.place(t) end, card = function(c) BM.thingCard(t, c) end })
        end
    end,
}
-- All the tiles of a thing as one picture, once.
function BM.shape(t, f)
    if t.shape == nil then
        t.shape = {}
        for i = 1, #f.tiles do local q = f.tiles[i] t.shape[i] = { s = q.s, x = q.x, y = q.y, z = q.z } end
    end
    return t.shape
end
-- Whole pieces (HN_Module): a room, a gate, a stretch of wall, as one picture and one click.
function BM.wholes(add)
    local list = HN.Module.all()
    for i = 1, #list do
        local m = list[i]
        local can = true
        for k = 1, #m.one.steps do local t = m.one.steps[k].thing if can and not BM.youKnow(t) and BM.who(t) == nil then can = false end end
        if m.pics == nil then
            m.pics = {}
            for k = 1, #m.one.steps do
                local s = m.one.steps[k]
                local t = s.thing.faces[s.f].tiles
                for j = 1, #t do m.pics[#m.pics + 1] = { s = t[j].s, x = s.x + t[j].x, y = s.y + t[j].y, z = s.z + t[j].z } end
            end
        end
        add({ key = "m:" .. m.key, list = m.pics, name = m.name, dull = not can, note = not can and m.skill ~= nil and m.skill.perk:getName() .. " " .. math.floor(m.lv) or nil, act = function() BM.placeWhole(m) end, card = function(c)
            c.title(m.name)
            c.line(T("card_steps", #m.one.steps))
            for k = 1, math.min(6, #m.one.order) do
                local q = m.one.need[m.one.order[k]]
                local has = BM.count(q.types, q)
                c.need(item(q.types[1]).tex, item(q.types[1]).name, q.keep and T(has > 0 and "card_have" or "card_tool") or T("card_of", math.floor(q.n), math.floor(has)), has < q.n)
            end
            if #m.one.bring > 0 then c.line(T("card_bring", table.concat(m.one.bring, ", "))) end
            if m.one.left > 0 then c.line(T("card_left", m.one.left)) end
            if not can then c.line(T("card_nobody", m.skill ~= nil and m.skill.perk:getName() .. " " .. math.floor(m.lv) or ""), true) end
        end })
    end
end
function BM.thingCard(t, c)
    c.title(t.label)
    if #t.prev > 0 then c.line(T("card_frame")) end
    for i = 1, #t.needs do
        local q = t.needs[i]
        local has, want = BM.count(q.types, q), q.keep and 1 or q.n
        -- (the kind of it there is most of, or the first)
        local best, n = q.types[1], 0
        for k = 1, #q.types do local m = BM.count({ q.types[k] }) if m > n then best, n = q.types[k], m end end
        c.need(item(best).tex, item(best).name, q.keep and T(has > 0 and "card_have" or "card_tool") or T("card_of", math.floor(want), math.floor(has)), has < want)
    end
    local who = BM.who(t)
    if who ~= nil then c.line(T("card_who", HN.Talk.nameFor(who, me())))
    elseif BM.youKnow(t) then c.line(T("card_you"))
    else c.line(T("card_nobody", skillText(t) or ""), true) end
end

BM.tabs.zones = { fill = function(add)
    local b = BM.base
    add({ key = "store", pic = "food", name = T("zone_store"), note = #Base.parts(b, "store") > 0 and "1" or nil, act = function() BM.setPart("store") end, card = function(c) c.title(T("zone_store")) c.line(T("about_store")) end })
    add({ key = "post", pic = "post", name = T("zone_post"), note = #Base.parts(b, "post") > 0 and tostring(#Base.parts(b, "post")) or nil, act = function() BM.setPart("post") end, card = function(c) c.title(T("zone_post")) c.line(T("about_post")) end })
    add({ key = "land", pic = "more", name = T("zone_land"), act = function() BM.draw(BM.id) end, off = #b.areas >= Base.AREAS and "many" or nil, card = function(c) c.title(T("zone_land")) c.line(T("about_land")) end })
end }

-- The people who live there. Pick one, then a post on the ground: it is theirs.
local function doing(r, st)
    if RT.bodies[r.id] == nil then return T("do_away") end
    if st.asleep then return T("do_sleep") end
    if st.fleeing or st.stand then return T("do_danger") end
    local g = st.goal
    if g == nil then return T("do_idle") end
    if g.name == "watch" or g.name == "build" or g.name == "stock" or g.name == "eat" or g.name == "drink" or g.name == "sleep" or g.name == "rest" or g.name == "stash" or g.name == "company" then return T("do_" .. g.name) end
    return T("do_busy")
end
function BM.living()
    local out = {}
    for id, r in pairs(Store.records()) do if r.home ~= nil and BM.base.b[r.home.b] ~= nil and HN.Feud.together(r, BM.base.who) then out[#out + 1] = r end end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end
BM.tabs.people = { wide = true, fill = function(add)
    for _, r in ipairs(BM.living()) do
        local st = RT.walkState(r.id)
        local post = nil
        for i, p in ipairs(Base.parts(BM.base, "post")) do if p.by == r.id then post = i end end
        add({ key = r.id, pic = "people", name = HN.Talk.nameFor(r, me()), sub = doing(r, st), note = post ~= nil and T("zone_post") or nil, act = function() BM.assign(r) end,
            card = function(c)
                c.title(HN.Talk.nameFor(r, me()))
                c.line(doing(r, st))
                local l = {}
                for _, k in ipairs({ "Woodwork", "Axe", "Blunt", "Aiming", "Doctor", "Farming", "Cooking", "MetalWelding", "Tailoring" }) do local v = HN.Skills.level(r, k) if v > 0 then l[#l + 1] = { k, v } end end
                table.sort(l, function(a, b) return a[2] > b[2] end)
                for i = 1, math.min(3, #l) do local pk = Perks[l[i][1]] c.need(nil, pk ~= nil and PerkFactory.getPerkName(pk) or l[i][1], tostring(math.floor(l[i][2]))) end
                c.line(T("card_assign"))
            end })
    end
end, none = "none_people" }

-- What lies in the base, the most of it first.
BM.SORTS = { "all", "food", "arms", "meds", "stuff" }
local sorts = {}
local function sortOf(t)
    if sorts[t] == nil then
        local s = ScriptManager.instance:getItem(t)
        local c = s ~= nil and string.lower(tostring(s:getDisplayCategory() or "")) or ""
        local k = "stuff"
        if string.find(c, "food", 1, true) or string.find(c, "water", 1, true) or string.find(c, "cooking", 1, true) then k = "food"
        elseif string.find(c, "weapon", 1, true) or string.find(c, "ammo", 1, true) then k = "arms"
        elseif string.find(c, "aid", 1, true) or string.find(c, "medic", 1, true) or string.find(c, "bandage", 1, true) then k = "meds" end
        sorts[t] = k
    end
    return sorts[t]
end
BM.sort = "all"
BM.tabs.stores = { kinds = function() return BM.SORTS, "stores_" end, kindKey = "sort", fill = function(add)
    local s, l = Work.supply[BM.id], {}
    for t, places in pairs(s ~= nil and s.list or {}) do
        local n = 0
        for i = 1, #places do n = n + places[i].n end
        if n > 0 and (BM.sort == "all" or sortOf(t) == BM.sort) then l[#l + 1] = { t = t, n = n, at = places } end
    end
    table.sort(l, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.t < b.t end)
    for i = 1, math.min(#l, 120) do
        local e = l[i]
        add({ key = e.t, tex = item(e.t).tex, name = item(e.t).name, note = tostring(math.floor(e.n)), light = e.at,
            card = function(c) c.title(item(e.t).name) c.need(nil, T("card_there"), tostring(math.floor(e.n))) c.line(T("card_where", #e.at)) end })
    end
end, none = "none_stores" }

-- What is planned, one picture for each kind of thing.
BM.tabs.plans = { fill = function(add)
    local by, l = {}, {}
    for pid, p in pairs(Ghost.all()) do
        if Work.baseOf(p.e, p.f, p.x, p.y) == BM.id then
            if by[p.e] == nil then by[p.e] = { e = p.e, n = 0, at = {} } l[#l + 1] = by[p.e] end
            local q = by[p.e]
            q.n, q.at[#q.at + 1] = q.n + 1, { x = p.x, y = p.y, z = p.z }
            q.why = Work.why[pid] or q.why
            if Ghost.work[pid] ~= nil then q.who = Ghost.work[pid] end
        end
    end
    if #l > 0 then
        add({ key = "mine", pic = "mine", name = T("plan_mine"), act = function() BM.building, BM.at = true, nil BM.close() BM.mine() end, card = function(c) c.title(T("plan_mine")) c.line(T("about_mine")) end })
        add({ key = "away", pic = "away", name = T("plan_away"), act = function() BM.takeAway() end, card = function(c) c.title(T("plan_away")) c.line(T("about_away")) end })
    end
    table.sort(l, function(a, b) return a.e < b.e end)
    for i = 1, #l do
        local q, t = l[i], Build.get(l[i].e)
        if t ~= nil then
            local f = t.faces.s or t.faces.n or t.faces.w or t.faces.e or t.faces.single
            add({ key = "p" .. q.e, list = BM.shape(t, f), name = t.label, note = "x " .. math.floor(q.n), light = q.at, act = function() BM.tab = "build" BM.kind = t.kind BM.place(t) end,
                card = function(c)
                    BM.thingCard(t, c)
                    if q.who ~= nil and Store.get(q.who) ~= nil then c.line(T("card_at", HN.Talk.nameFor(Store.get(q.who), me()))) elseif q.why ~= nil then c.line(T("why_" .. q.why), true) end
                end })
        end
    end
end, none = "none_plans" }

BM.tabs.land = { fill = function(add)
    local p, b = me(), BM.base
    local def, why = Base.canHere(p)
    if b ~= nil then
        add({ key = "name", pic = "name", name = T("land_name"), act = function() BM.rename() end, card = function(c) c.title(b.n) c.line(T("about_name")) end })
        add({ key = "more", pic = "more", name = T("zone_land"), act = function() BM.draw(BM.id) end, off = #b.areas >= Base.AREAS and "many" or nil, card = function(c) c.title(T("zone_land")) c.line(T("about_land")) end })
    end
    if b == nil or def ~= nil and why == nil then
        add({ key = "house", pic = "house", name = T("land_here"), off = why, act = function() local id = Base.here(p) if id ~= nil then BM.id = id BM.tab = "build" end end, card = function(c) c.title(T("land_here")) c.line(T("about_here")) end })
    end
    add({ key = "draw", pic = "draw", name = T("land_draw"), act = function() BM.draw(nil) end, card = function(c) c.title(T("land_draw")) c.line(T("about_draw")) end })
    if b ~= nil then
        for _, id in ipairs(Base.of(key())) do
            local o = Base.get(id)
            if id ~= BM.id then add({ key = id, pic = "land", name = o.n, sub = T("land_go"), act = function() BM.id = id end, card = function(c) c.title(o.n) c.line(T("about_go")) end }) end
        end
        add({ key = "leave", pic = "leave", name = T("land_leave"), act = function() BM.giveUp() end, card = function(c) c.title(T("land_leave")) c.line(T("about_leave")) end })
    end
end }

---------------------------------------------------------------------------
-- What is wrong
---------------------------------------------------------------------------

BM.alerts = {}               -- hooks: fn(base, id, add(text, at)) for more of them
BM.alerts[1] = function(b, id, add)
    local people = BM.living()
    local posts = Base.parts(b, "post")
    local on = Watch.there(b)
    local manned = {}
    for _, p in pairs(on) do manned[p] = true end
    if #people > 0 then for i, p in ipairs(posts) do if not manned[p] then add(T("warn_post", i), { { x = p.x, y = p.y, z = p.z } }) break end end end
    if #people > 0 and #Base.parts(b, "store") == 0 then add(T("warn_store")) end
    local need, stuff, skill = {}, false, {}
    for pid, p in pairs(Ghost.all()) do
        if Work.baseOf(p.e, p.f, p.x, p.y) == id then
            local t = Build.get(p.e)
            for i = 1, t ~= nil and #t.needs or 0 do
                local q = t.needs[i]
                local k = q.types[1]
                if need[k] == nil then need[k] = { types = q.types, n = 0, keep = q.keep, uses = q.uses } end
                need[k].n = q.keep and 1 or need[k].n + q.n
            end
            if t ~= nil and not BM.youKnow(t) and BM.who(t) == nil then skill[skillText(t) or "?"] = { x = p.x, y = p.y, z = p.z } end
        end
    end
    local n = 0
    for _, q in pairs(need) do local has = BM.count(q.types, q) if has < q.n and n < 3 then n = n + 1 add(q.keep and T("warn_tool", item(q.types[1]).name) or T("warn_short", math.floor(q.n - has), item(q.types[1]).name)) end end
    for s, at in pairs(skill) do add(T("warn_skill", s), { at }) end
end

---------------------------------------------------------------------------
-- The parts on the screen
---------------------------------------------------------------------------

local Panel = ISPanel:derive("HNBasePanel")
BM.Panel = Panel
function Panel:new()
    local o = ISPanel.new(self, 0, 0, 10, 10)
    o.background = false
    return o
end
BM.cost = nil                -- the Base test sets it: { ms, frames }, what drawing the mode takes
function Panel:prerender()
    if not BM.on or self.paint == nil then return end
    local c = BM.cost
    local t = c ~= nil and getTimestampMs() or 0
    HN.tryOnce("basemode." .. self.what, self.paint, self)
    if c ~= nil then
        c.ms = c.ms + getTimestampMs() - t
        if self.what == "dock" then c.frames = c.frames + 1 end
    end
end
function Panel:onMouseDown() return true end
function Panel:onMouseUp() BM.x1, BM.y1 = nil, nil return true end -- (dragged onto the screen's own parts: nothing)
function Panel:onMouseMove() return true end
function Panel:onRightMouseDown() return true end
function Panel:onRightMouseUp() return true end
function Panel:put(x, y, w, h)
    if self.x ~= x then self:setX(x) end
    if self.y ~= y then self:setY(y) end
    if self.width ~= w then self:setWidth(w) end
    if self.height ~= h then self:setHeight(h) end
end

local function back(ui, S, x, y, w, h, line)
    local c = S.fill
    if (S.round or 0) > 0 then Style.fill(ui, { c[1], c[2], c[3], BM.ALPHA }, x, y, w, h, S.round) else ui:drawRect(x, y, w, h, BM.ALPHA, c[1], c[2], c[3]) end
    Style.border(ui, S.border, x, y, w, h, S.round)
    if line and S.topLine ~= nil then ui:drawRect(x, y, w, 2, S.topLine[4], S.topLine[1], S.topLine[2], S.topLine[3]) end
end
-- Several tiles as one picture, the way they stand in the world: { s, x, y }, ... in a box of w by h.
local function group(ui, l, x, y, w, h, a)
    if l.box == nil then
        local x1, y1, x2, y2 = nil, nil, nil, nil
        for i = 1, #l do
            local t = tileTex(l[i].s)
            if t ~= nil then
                l[i].px, l[i].py = (l[i].x - l[i].y) * 64 + t:getOffsetX(), (l[i].x + l[i].y) * 32 - (l[i].z or 0) * 192 + t:getOffsetY()
                l[i].w, l[i].h = t:getWidth(), t:getHeight()
                x1, y1 = math.min(x1 or l[i].px, l[i].px), math.min(y1 or l[i].py, l[i].py)
                x2, y2 = math.max(x2 or l[i].px + l[i].w, l[i].px + l[i].w), math.max(y2 or l[i].py + l[i].h, l[i].py + l[i].h)
            end
        end
        if x1 == nil then l.box = false else l.box = { x1, y1, x2, y2 } end
        table.sort(l, function(p, q) if (p.z or 0) ~= (q.z or 0) then return (p.z or 0) < (q.z or 0) end return p.x + p.y < q.x + q.y end)
    end
    if not l.box then return end
    local b = l.box
    local k = math.min(w / (b[3] - b[1]), h / (b[4] - b[2]), 1.2)
    local ox, oy = x + (w - (b[3] - b[1]) * k) / 2, y + (h - (b[4] - b[2]) * k) / 2
    for i = 1, #l do
        local e = l[i]
        if e.px ~= nil then ui:drawTextureScaled(tileTex(e.s), ox + (e.px - b[1]) * k, oy + (e.py - b[2]) * k, e.w * k, e.h * k, a, 1, 1, 1) end
    end
end
local function pic(ui, tex, x, y, w, h, a, c) if tex ~= nil then ui:drawTextureScaledAspect(tex, x, y, w, h, a or 1, c and c[1] or 1, c and c[2] or 1, c and c[3] or 1) end end

-- Sizes, from the player's own font.
function BM.layout(sw, sh, f, s)
    local L = { f = f, s = s }
    L.pad = math.floor(f * 0.6)
    L.tile = math.floor(f * 5.4)
    L.gap = 5
    L.kindW, L.cardW = math.floor(f * 6.6), math.floor(f * 13)
    local most = math.floor(sw * BM.SHARE)
    L.cols = math.max(3, math.min(10, math.floor((most - L.kindW - L.cardW - L.pad * 4) / (L.tile + L.gap))))
    L.gridW = L.cols * (L.tile + L.gap)
    L.w = L.kindW + L.gridW + L.cardW + L.pad * 4
    L.rows = sh < 800 and 1 or BM.ROWS
    L.gridH = L.rows * (L.tile + L.gap)
    L.h = math.max(L.gridH, 7 * (f + 6)) + L.pad * 2
    L.tabH = f + math.floor(f * 0.8)
    L.x, L.y = math.floor((sw - L.w) / 2), sh - L.h - L.tabH
    L.gridX = L.pad * 2 + L.kindW
    L.cardX = L.gridX + L.gridW + L.pad
    return L
end

function BM.fill()
    local now = getTimestampMs()
    BM.filledAt, BM.known = now, nil
    local p = me()
    BM.S = Style.get(Options.look())
    local tm, core = getTextManager(), getCore()
    BM.L = BM.layout(core:getScreenWidth(), core:getScreenHeight(), tm:getFontHeight(MID), tm:getFontHeight(SMALL))
    if Base.get(BM.id) == nil or Base.get(BM.id).who ~= key() then
        local id, b = Base.at(p:getX(), p:getY())
        BM.id = b ~= nil and b.who == key() and id or Base.of(key())[1]
    end
    BM.base = Base.get(BM.id)
    if BM.base == nil then BM.tab = "land" end
    local tab = BM.tabs[BM.tab]
    BM.kindList, BM.kindWord = nil, nil
    if tab.kinds ~= nil and BM.base ~= nil then BM.kindList, BM.kindWord = tab.kinds() end
    local tiles, L = {}, BM.L
    tab.fill(function(t)
        -- (a long name on two lines, unless there is a line under it already)
        local w, a, b = L.tile - 6, t.name, t.sub
        if b == nil and width(a, SMALL) > w then
            for i = string.len(a), 2, -1 do
                if string.sub(a, i, i) == " " and width(string.sub(a, 1, i - 1), SMALL) <= w then a, b = string.sub(a, 1, i - 1), string.sub(a, i + 1) t.long = true break end
            end
        end
        t.sub = b
        t.show = cut(a, SMALL, w)
        t.showW = width(t.show, SMALL)
        if t.sub ~= nil then t.subS = cut(t.sub, SMALL, w) t.subW = width(t.subS, SMALL) end
        if t.note ~= nil then t.noteW = width(t.note, SMALL) end
        if t.off ~= nil then t.dull = true end
        tiles[#tiles + 1] = t
    end)
    BM.tiles = tiles
    BM.none = #tiles == 0 and tab.none ~= nil and T(tab.none) or nil
    BM.top = math.max(0, math.min(BM.top or 0, math.ceil(#tiles / L.cols) - L.rows))
    -- the base itself
    BM.stats, BM.mats, BM.warn = {}, {}, {}
    if BM.base ~= nil then
        local people = BM.living()
        local on = 0
        for _ in pairs(Watch.there(BM.base)) do on = on + 1 end
        local houses = 0
        for _ in pairs(BM.base.b) do houses = houses + 1 end
        local planned = 0
        for _, q in pairs(Ghost.all()) do if Work.baseOf(q.e, q.f, q.x, q.y) == BM.id then planned = planned + 1 end end
        BM.stats = { { #people, T("stat_people") }, { on, T("stat_guard") }, { houses, T("stat_houses") }, { planned, T("stat_planned") } }
        for _, t in ipairs({ "Base.Plank", "Base.Nails", "Base.Log", "Base.Hinge", "Base.Doorknob", "Base.SheetMetal", "Base.RippedSheets", "Base.Hammer", "Base.Saw" }) do
            local n = BM.count({ t })
            if n > 0 or t == "Base.Plank" or t == "Base.Nails" then BM.mats[#BM.mats + 1] = { tex = item(t).tex, name = item(t).name, n = n } end
        end
        for i = 1, #BM.alerts do HN.tryOnce("basemode.alert" .. i, BM.alerts[i], BM.base, BM.id, function(text, at) if #BM.warn < 6 then BM.warn[#BM.warn + 1] = { text = text, at = at } end end) end
    end
    BM.seen = Base.n + Ghost.n * 1000
end

-- The card: what is in it, for the tile pointed at or picked.
local function card(tile)
    local out = { lines = {} }
    if tile == nil or tile.card == nil then return out end
    local L = BM.L
    tile.card({
        title = function(t) out.title = cut(t, BIG, L.cardW - L.pad) end,
        line = function(t, bad) -- (wrapped)
            local w, now = L.cardW - L.pad, ""
            for word in string.gmatch(t, "%S+") do
                local try = now == "" and word or now .. " " .. word
                if width(try, SMALL) > w and now ~= "" then out.lines[#out.lines + 1] = { text = now, bad = bad } now = word else now = try end
            end
            if now ~= "" then out.lines[#out.lines + 1] = { text = now, bad = bad } end
        end,
        need = function(tex, name, v, bad) out.lines[#out.lines + 1] = { tex = tex, name = cut(name, MID, L.cardW - L.pad * 3 - width(v, MID) - L.f), v = v, vw = width(v, MID), bad = bad } end,
    })
    if tile.off ~= nil then out.lines[#out.lines + 1] = { text = T("no_" .. tile.off), bad = true } end
    return out
end
local RED = { 1, 0.55, 0.45, 1 }

-- The dock.
local function dockAt(x, y)
    local L = BM.L
    if y < L.tabH then
        for i = 1, #BM.tabAt do if x >= BM.tabAt[i][1] and x < BM.tabAt[i][1] + BM.tabAt[i][2] then return "tab", BM.tabAt[i][3] end end
        return nil
    end
    y = y - L.tabH - L.pad
    if BM.kindList ~= nil and x < L.kindW + L.pad then
        local i = math.floor(y / (L.f + 6)) + 1
        return BM.kindList[i] ~= nil and y >= 0 and "kind" or nil, i
    end
    if x >= L.gridX and x < L.gridX + L.gridW and y >= 0 and y < L.gridH then
        local c, r = math.floor((x - L.gridX) / (L.tile + L.gap)), math.floor(y / (L.tile + L.gap))
        local i = (r + BM.top) * L.cols + c + 1
        return BM.tiles[i] ~= nil and "tile" or nil, i
    end
    return nil
end
local function paintDock(ui)
    local now = getTimestampMs()
    -- (dead, asleep or at the wheel: no more of this)
    local p = me()
    if p == nil or p:isDead() or p:isAsleep() or p:getVehicle() ~= nil then return BM.close() end
    if BM.base ~= nil and Work.scan(BM.id, BM.base, HN.now(), BM.SCAN_MS) and BM.scanned ~= Work.supply[BM.id].list then BM.scanned = Work.supply[BM.id].list BM.filledAt = 0 end
    if BM.L == nil or now - (BM.filledAt or 0) >= BM.FILL_MS or BM.seen ~= Base.n + Ghost.n * 1000 then BM.fill() end
    local S, L = BM.S, BM.L
    ui:put(L.x, L.y, L.w, L.h + L.tabH)
    local over, n = nil, nil
    if ui:isMouseOver() then over, n = dockAt(ui:getMouseX(), ui:getMouseY()) end
    -- tabs
    BM.tabAt = {}
    local x = 0
    for _, k in ipairs(BM.order) do
        if BM.base ~= nil or k == "land" then
            local name = T("tab_" .. k)
            local w = width(name, MID) + L.f * 3
            local on = BM.tab == k
            local c = S.fill
            ui:drawRect(x, on and 0 or 3, w, L.tabH - (on and 0 or 3), on and BM.ALPHA or 0.72, c[1], c[2], c[3])
            if on then ui:drawRect(x, 0, w, 2, 1, S.line[1], S.line[2], S.line[3]) elseif over == "tab" and n == k then ui:drawRect(x, 3, w, L.tabH - 3, 0.10, 1, 1, 1) end
            local col = on and S.text or S.dim
            pic(ui, icon(k), x + math.floor(L.f * 0.6), math.floor((L.tabH - L.f) / 2), L.f, L.f, 1, col)
            Style.text(ui, S, col, name, x + math.floor(L.f * 1.9), math.floor((L.tabH - L.f) / 2), MID)
            BM.tabAt[#BM.tabAt + 1] = { x, w, k }
            x = x + w + 3
        end
    end
    local y0 = L.tabH
    back(ui, S, 0, y0, L.w, L.h, false)
    -- the keys that count now
    local t = BM.tool
    local keys = t ~= nil and (t.turns ~= nil and #t.turns > 1 and T("keys_turn") or T("keys_tool")) or T("keys")
    Style.text(ui, S, S.text, keys, L.w - width(keys, SMALL) - 4, L.tabH - L.s - 6, SMALL)
    -- kinds
    local ty = y0 + L.pad
    if BM.kindList ~= nil then
        local field = BM.tabs[BM.tab].kindKey or "kind"
        for i = 1, #BM.kindList do
            local k, y = BM.kindList[i], ty + (i - 1) * (L.f + 6)
            if BM[field] == k then ui:drawRect(L.pad, y, L.kindW, L.f + 5, S.line[4], S.line[1], S.line[2], S.line[3])
            elseif over == "kind" and n == i then ui:drawRect(L.pad, y, L.kindW, L.f + 5, 0.10, 1, 1, 1) end
            local c = BM[field] == k and { 0.11, 0.12, 0.09, 1 } or S.text
            ui:drawText(T(BM.kindWord .. k), L.pad + math.floor(L.f * 0.5), y + 2, c[1], c[2], c[3], 1, MID)
        end
    end
    -- the pictures
    for i = 1, L.cols * L.rows do
        local q = BM.tiles[i + BM.top * L.cols]
        local cx, cy = L.gridX + HN.mod(i - 1, L.cols) * (L.tile + L.gap), ty + math.floor((i - 1) / L.cols) * (L.tile + L.gap)
        if q == nil then if i <= L.cols * L.rows and #BM.tiles > 0 then ui:drawRect(cx, cy, L.tile, L.tile, 0.03, 1, 1, 1) end
        else
            local on = t ~= nil and t.pic == q.key
            local hot = over == "tile" and n == i + BM.top * L.cols
            if on then ui:drawRect(cx, cy, L.tile, L.tile, 1, S.rowHot[1], S.rowHot[2], S.rowHot[3]) else ui:drawRect(cx, cy, L.tile, L.tile, hot and 0.17 or 0.075, S.line[1], S.line[2], S.line[3]) end
            local a = q.dull and 0.6 or 1
            local m = math.floor(L.tile * 0.09)
            local ph = L.tile - m * 2 - L.s - (q.long and math.floor(L.s * 0.8) or 0)
            local up = q.note ~= nil and q.list ~= nil and math.floor(L.s * 0.8) or 0
            if q.list ~= nil then group(ui, q.list, cx + m, cy + m + up, L.tile - m * 2, ph - up, a) elseif q.pic ~= nil then pic(ui, icon(q.pic), cx + math.floor((L.tile - ph * 0.72) / 2), cy + math.floor(m * 1.8), math.floor(ph * 0.72), math.floor(ph * 0.72), a, on and S.textHot or S.text) else pic(ui, q.tex, cx + m, cy + m, L.tile - m * 2, ph, a) end
            local c = on and S.textHot or q.dull and S.dim or S.text
            if q.sub ~= nil then
                ui:drawText(q.show, cx + math.floor((L.tile - q.showW) / 2), cy + L.tile - L.s * 2 - 2, c[1], c[2], c[3], 1, SMALL)
                ui:drawText(q.subS, cx + math.floor((L.tile - q.subW) / 2), cy + L.tile - L.s - 2, q.long and c[1] or S.dim[1], q.long and c[2] or S.dim[2], q.long and c[3] or S.dim[3], 1, SMALL)
            else ui:drawText(q.show, cx + math.floor((L.tile - q.showW) / 2), cy + L.tile - L.s - 3, c[1], c[2], c[3], 1, SMALL) end
            if q.note ~= nil then ui:drawText(q.note, cx + L.tile - q.noteW - 5, cy + 3, c[1], c[2], c[3], 1, SMALL) end
        end
    end
    if BM.none ~= nil then Style.text(ui, S, S.dim, BM.none, L.gridX, ty + L.f, MID) end
    -- more of them: a thin bar at the side
    local all = math.ceil(#BM.tiles / L.cols)
    if all > L.rows then
        local bh = math.max(12, math.floor(L.gridH * L.rows / all))
        ui:drawRect(L.gridX + L.gridW - 1, ty, 3, L.gridH, 0.10, 1, 1, 1)
        ui:drawRect(L.gridX + L.gridW - 1, ty + math.floor((L.gridH - bh) * BM.top / (all - L.rows)), 3, bh, 0.75, S.line[1], S.line[2], S.line[3])
    end
    -- the card
    local q = over == "tile" and BM.tiles[n] or nil
    if q == nil and t ~= nil then for i = 1, #BM.tiles do if BM.tiles[i].key == t.pic then q = BM.tiles[i] end end end
    ui:drawRect(L.cardX - math.floor(L.pad / 2), ty, 1, L.h - L.pad * 2, 0.16, S.line[1], S.line[2], S.line[3])
    BM.light = q ~= nil and q.light or nil
    if q ~= nil then
        if BM.cardOf ~= q then BM.cardOf, BM.cardIs = q, card(q) end
        local c, y = BM.cardIs, ty
        if c.title ~= nil then Style.text(ui, S, S.text, c.title, L.cardX, y, BIG) y = y + getTextManager():getFontHeight(BIG) + 4 end
        for i = 1, #c.lines do
            local e = c.lines[i]
            if e.name ~= nil then
                pic(ui, e.tex, L.cardX, y, L.f + 2, L.f + 2)
                Style.text(ui, S, S.text, e.name, L.cardX + (e.tex ~= nil and L.f + 9 or 0), y + 1, MID)
                Style.text(ui, S, e.bad and RED or S.text, e.v, L.cardX + L.cardW - L.pad - e.vw, y + 1, MID)
                y = y + L.f + 5
            else
                Style.text(ui, S, e.bad and RED or S.dim, e.text, L.cardX, y, SMALL)
                y = y + L.s + 2
            end
        end
    end
    if BM.world ~= nil then HN.tryOnce("basemode.world", BM.world) end
end

-- Top left: the base, and what there is to build with.
local function paintPlate(ui)
    local S, L = BM.S, BM.L
    if S == nil or BM.base == nil then return ui:put(0, -50, 10, 10) end
    local fb = getTextManager():getFontHeight(BIG)
    local w = L.f * 13
    local h = fb + L.f + L.s + L.pad * 3
    local mh = #BM.mats * (L.f + 6) + L.pad
    local x0 = math.floor(getCore():getScreenWidth() * 0.035)
    ui:put(x0, 14, w, h + 6 + mh)
    back(ui, S, 0, 0, w, h, true)
    Style.text(ui, S, S.text, cut(BM.base.n, BIG, w - L.pad * 2), L.pad, L.pad, BIG)
    local cw = math.floor((w - L.pad * 2) / #BM.stats)
    for i = 1, #BM.stats do
        local e = BM.stats[i]
        Style.text(ui, S, S.text, tostring(math.floor(e[1])), L.pad + (i - 1) * cw, L.pad + fb + 6, MID)
        Style.text(ui, S, S.dim, e[2], L.pad + (i - 1) * cw, L.pad + fb + 6 + L.f, SMALL)
    end
    local mw = L.f * 9
    back(ui, S, 0, h + 6, mw, mh, false)
    for i = 1, #BM.mats do
        local e, y = BM.mats[i], h + 6 + math.floor(L.pad / 2) + (i - 1) * (L.f + 6)
        pic(ui, e.tex, L.pad - 2, y, L.f + 4, L.f + 4)
        Style.text(ui, S, S.text, cut(e.name, MID, mw - L.f * 5), L.pad + L.f + 9, y + 2, MID)
        local v = tostring(math.floor(e.n))
        Style.text(ui, S, e.n > 0 and S.text or RED, v, mw - L.pad - width(v, MID), y + 2, MID)
    end
end

-- Top right: what is wrong.
local function paintWarn(ui)
    local S, L = BM.S, BM.L
    if S == nil or #(BM.warn or {}) == 0 then return ui:put(0, -50, 10, 10) end
    local w, rh = 0, L.f + math.floor(L.f * 0.8)
    for i = 1, #BM.warn do w = math.max(w, width(BM.warn[i].text, MID)) end
    w = w + L.f * 3
    ui:put(getCore():getScreenWidth() - w - 16, 14, w, #BM.warn * (rh + 5))
    local over = ui:isMouseOver() and math.floor(ui:getMouseY() / (rh + 5)) + 1 or nil
    for i = 1, #BM.warn do
        local y = (i - 1) * (rh + 5)
        back(ui, S, 0, y, w, rh, false)
        if over == i then
            ui:drawRect(0, y, w, rh, 0.10, 1, 1, 1)
            if BM.warn[i].at ~= nil then BM.light = BM.warn[i].at end
        end
        pic(ui, icon("warn"), math.floor(L.f * 0.6), y + math.floor((rh - L.f) / 2), L.f, L.f, 1, S.text)
        Style.text(ui, S, S.text, BM.warn[i].text, math.floor(L.f * 2), y + math.floor((rh - L.f) / 2), MID)
    end
end

---------------------------------------------------------------------------
-- In the world
---------------------------------------------------------------------------

local function square()
    local z = math.floor(me():getZ())
    if BM.padX ~= nil then return BM.padX, BM.padY, z end
    return math.floor(screenToIsoX(0, getMouseX(), getMouseY(), z)), math.floor(screenToIsoY(0, getMouseX(), getMouseY(), z)), z
end
local function area()
    local x, y, z = square()
    local a = BM.x1 ~= nil and Base.rect(BM.x1, BM.y1, x, y) or { x, y, x, y }
    a[5], a[6], a[7] = z, x, y
    return a
end
local function overUs() for _, u in ipairs(BM.parts or {}) do if u:isMouseOver() then return true end end return false end
local function light(a, z, c, al) addAreaHighlightForPlayer(0, a[1], a[2], a[3] + 1, a[4] + 1, z, c[1], c[2], c[3], al) end

function BM.world()
    local p = me()
    local z = math.floor(p:getZ())
    local b = BM.base
    if b ~= nil then
        for i = 1, #b.areas do light(b.areas[i], z, BM.LAND, 0.16) end
        for _, q in ipairs(Base.parts(b, "post")) do if q.z == z then light({ q.x, q.y, q.x, q.y }, z, { 1, 0.85, 0.35 }, 0.65) end end
        for _, q in ipairs(Base.parts(b, "store")) do if q.z == z then light({ q.x, q.y, q.x, q.y }, z, { 0.45, 0.85, 1 }, 0.55) end end
    end
    if BM.light ~= nil then
        local al = 0.45 + 0.25 * math.sin(getTimestampMs() / 180)
        for i = 1, math.min(40, #BM.light) do local q = BM.light[i] light({ q.x, q.y, q.x, q.y }, q.z, { 1, 1, 1 }, al) end
    end
    local t = BM.tool
    if t == nil then return end
    BM.tip = nil
    if overUs() and BM.x1 == nil and BM.padX == nil then Ghost.cursor = nil return end
    local a = area()
    local why = (t.one or t.live or BM.x1 ~= nil) and t.check ~= nil and t.check(a) or nil
    if t.show ~= nil then t.show(a) end
    light(a, z, why ~= nil and BM.NO or t.tint or BM.LAND, t.live and 0.16 or (t.one or BM.x1 == nil) and 0.75 or 0.45)
    BM.tip = why ~= nil and T("no_" .. why) or t.say ~= nil and t.say(a) or BM.x1 ~= nil and (a[3] - a[1] + 1) .. " x " .. (a[4] - a[2] + 1) or nil
    BM.tipBad = why ~= nil
end
-- By the pointer: what it would be, or why not.
local function paintTip(ui)
    if BM.tip == nil or BM.L == nil then return ui:put(0, -50, 10, 10) end
    local S, L = BM.S, BM.L
    local w = width(BM.tip, MID) + L.f
    ui:put(getMouseX() + 22, getMouseY() + 14, w, L.f + 10)
    back(ui, S, 0, 0, w, L.f + 10, false)
    Style.text(ui, S, BM.tipBad and RED or S.text, BM.tip, math.floor(L.f / 2), 5, MID)
end

local function press()
    local t = BM.tool
    if t == nil or BM.padX == nil and overUs() then return end
    if t.one then return BM.finish() end
    BM.x1, BM.y1 = square()
end
function BM.finish()
    local t = BM.tool
    if t == nil or not t.one and BM.x1 == nil then return end
    local a = area()
    BM.x1, BM.y1 = nil, nil
    if t.check ~= nil and t.check(a) ~= nil then return end
    if t.done(a) ~= true then BM.put() end
    HN.tryOnce("basemode.fill", BM.fill)
end
function BM.take(tool)
    BM.put()
    BM.tool = tool
    if HN.Pad ~= nil and HN.Pad.on() then BM.padX, BM.padY = math.floor(me():getX()), math.floor(me():getY()) end
end
-- The tool is put down; the mode stays.
function BM.put()
    BM.tool, BM.x1, BM.y1, BM.padX, BM.padY, BM.tip = nil, nil, nil, nil, nil, nil
    Ghost.cursor = nil
end

-- What a rectangle of a thing is: { { thing, f, x, y, z }, ... }. f: the way it was turned.
function BM.spread(thing, f, a)
    local out, z = {}, a[5]
    local w, h = a[3] - a[1] + 1, a[4] - a[2] + 1
    local function add(face, x, y) if thing.faces[face] ~= nil and #out < BM.MOST then out[#out + 1] = { thing = thing, f = face, x = x, y = y, z = z } end end
    if Build.EDGE[thing.kind] and thing.kind ~= "door" and thing.faces.n ~= nil and thing.faces.w ~= nil and #thing.faces.n.tiles == 1 and w * h > 1 then
        if h == 1 then for x = a[1], a[3] do add("n", x, a[2]) end
        elseif w == 1 then for y = a[2], a[4] do add("w", a[1], y) end
        else
            for x = a[1], a[3] do add("n", x, a[2]) add("n", x, a[4] + 1) end
            for y = a[2], a[4] do add("w", a[1], y) add("w", a[3] + 1, y) end
        end
    elseif thing.kind == "floor" and w * h > 1 then
        for y = a[2], a[4] do for x = a[1], a[3] do add(f, x, y) end end
    else add(f, a[6] or a[3], a[7] or a[4]) end
    return out
end
function BM.place(thing)
    local turns = Build.turns(thing)
    local t = { pic = thing.id, turns = turns, turn = 1, live = true, good = 0 }
    function t.spread(a)
        local sum = a[1] .. "," .. a[2] .. "," .. a[3] .. "," .. a[4] .. "," .. a[5] .. "," .. a[6] .. "," .. a[7] .. "," .. t.turn .. "," .. Ghost.n
        if t.sum ~= sum then
            t.sum, t.good, t.why = sum, 0, nil
            t.list = BM.spread(thing, turns[t.turn], a)
            for i = 1, #t.list do
                local e = t.list[i]
                local why = Ghost.no(thing, e.f, e.x, e.y, e.z)
                if why == "frame" then why = nil end
                if why == nil and Work.baseOf(thing.id, e.f, e.x, e.y) ~= BM.id then why = "outside" end
                e.bad = why ~= nil
                if why == nil then t.good = t.good + 1 else t.why = why end
            end
        end
        Ghost.cursor = t.list
        return t.list
    end
    t.check = function(a) t.spread(a) return t.good == 0 and t.why or nil end
    t.say = function()
        local l = {}
        for i = 1, #thing.needs do local q = thing.needs[i] if not q.keep then l[#l + 1] = math.floor(q.n * t.good) .. " " .. item(q.types[1]).name end end
        return t.good .. " x   " .. table.concat(l, ", ")
    end
    t.done = function(a)
        local l = t.spread(a)
        for i = 1, #l do if not l[i].bad then Ghost.plan(key(), thing.id, l[i].f, l[i].x, l[i].y, l[i].z) end end
        t.sum = nil
        return true
    end
    BM.take(t)
end
function BM.placeWhole(m)
    local t = { pic = "m:" .. m.key, turns = m.turns, turn = 1, live = true, one = true, good = 0 }
    function t.spread(a)
        local sum = a[6] .. "," .. a[7] .. "," .. a[5] .. "," .. t.turn .. "," .. Ghost.n
        if t.sum ~= sum then
            t.sum, t.good, t.why = sum, 0, nil
            t.list = HN.Module.spread(m.faces[m.turns[t.turn]], a[6], a[7], a[5])
            for i = 1, #t.list do
                local e = t.list[i]
                local why = Ghost.no(e.thing, e.f, e.x, e.y, e.z)
                -- (a wall of it on a frame of it: that is no trouble)
                if why == "frame" or why == "doorway" or why == "ground" and e.z > a[5] then why = nil end
                if why == nil and Work.baseOf(e.thing.id, e.f, e.x, e.y) ~= BM.id then why = "outside" end
                e.bad = why ~= nil and why ~= "there" and why ~= "planned"
                if e.bad then t.why = why else t.good = t.good + 1 end
            end
        end
        Ghost.cursor = t.list
        return t.list
    end
    -- (all of it has to go there: half a room is no room)
    t.check = function(a) t.spread(a) return t.why end
    t.say = function() return m.name end
    t.done = function(a) t.spread(a) HN.Module.plan(key(), m.faces[m.turns[t.turn]], a[6], a[7], a[5]) t.sum = nil return true end
    BM.take(t)
end
function BM.setPart(k)
    BM.take({ pic = k, one = true, tint = k == "store" and { 0.45, 0.85, 1 } or { 1, 0.85, 0.35 }, check = function(a) return Base.noPart(BM.id, k, a[1], a[2], a[5]) end,
        done = function(a) local set = Base.set(BM.id, k, a[1], a[2], a[5]) return Base.MOST[k] > 1 or not set end })
end
function BM.assign(rec)
    BM.take({ pic = rec.id, one = true, check = function(a) local i = Base.partAt(BM.base, "post", a[1], a[2], a[5]) return i == nil and "nopost" or nil end, tint = { 1, 0.85, 0.35 },
        done = function(a)
            local p = BM.base.parts[Base.partAt(BM.base, "post", a[1], a[2], a[5])]
            local was = p.by
            for _, q in ipairs(Base.parts(BM.base, "post")) do if q.by == rec.id then q.by = nil end end
            p.by = was ~= rec.id and rec.id or nil
            Base.touch(BM.id)
        end })
end
function BM.draw(id)
    BM.take({ pic = id == nil and "draw" or BM.tab == "land" and "more" or "land", check = function(a) return Base.no(a, id) end, done = function(a)
        if id ~= nil then Base.add(id, { a[1], a[2], a[3], a[4] }) else BM.id = Base.found(key(), { a[1], a[2], a[3], a[4] }, nil, (a[1] + a[3]) / 2, (a[2] + a[4]) / 2, nil) BM.tab = "build" end
    end })
end
function BM.takeAway()
    BM.take({ pic = "away", tint = BM.NO, done = function(a)
        local l = {}
        for pid, p in pairs(Ghost.all()) do if p.who == key() and p.x >= a[1] and p.x <= a[3] + 1 and p.y >= a[2] and p.y <= a[4] + 1 and p.z == a[5] then l[#l + 1] = pid end end
        for i = 1, #l do Ghost.drop(l[i]) end
        return true
    end })
end

function BM.rename()
    local core, id = getCore(), BM.id
    local box = ISTextBox:new(core:getScreenWidth() / 2 - 160, core:getScreenHeight() / 2 - 70, 320, 140, T("ask_name"), BM.base.n, nil, function(_, button)
        if button.internal == "OK" then Base.rename(id, button.parent.entry:getText()) end
    end, 0)
    box:initialise()
    box:addToUIManager()
end
function BM.giveUp()
    local core, id = getCore(), BM.id
    local box = ISModalDialog:new(core:getScreenWidth() / 2 - 175, core:getScreenHeight() / 2 - 75, 350, 150, T("ask_giveup", BM.base.n), true, nil, function(_, button)
        if button.internal == "YES" then Base.giveUp(id) end
    end, 0)
    box:initialise()
    box:addToUIManager()
end

---------------------------------------------------------------------------
-- With your own hands: the nearest you have everything for, then the next
---------------------------------------------------------------------------

function BM.next(p)
    local best, bestD = nil, nil
    local cs = ISInventoryPaneContextMenu.getContainers(p)
    for id, q in pairs(Ghost.all()) do
        local d = HN.dist2(p:getX(), p:getY(), q.x, q.y)
        if q.who == key() and q.z == math.floor(p:getZ()) and d <= BM.R * BM.R and (bestD == nil or d < bestD) and Ghost.ready(q) then
            local thing = Build.get(q.e)
            local sq = getCell():getGridSquare(q.x, q.y, q.z)
            local f, n = q.f, nil
            if thing ~= nil and thing.board ~= nil then -- (the game's own, a plank at a time, on the side ours would be)
                local e, far = sq ~= nil and Build.opening(sq, q.f) or nil, nil
                if e ~= nil then n, far = Build.boards(e) end
                if far then f, sq = f == "n" and "s" or "e", f == "n" and sq:getN() or sq:getW() end
            end
            local info = SpriteConfigManager.GetObjectInfo(thing ~= nil and thing.board ~= nil and "BarricadePlanks" or q.e)
            local o = info ~= nil and ISBuildIsoEntity:new(p, info, ({ w = 1, n = 2, e = 3, s = 4, single = 1 })[f], cs) or nil
            if o ~= nil then
                o.player = 0
                o:getSprite()
                if sq ~= nil and o:isValid(sq) then best, bestD = { id = id, p = q, o = o, sq = sq, n = n }, d end
            end
        end
    end
    return best
end
function BM.mine()
    local p = me()
    if p == nil or not BM.building then return end
    if not p:getCharacterActions():isEmpty() or p:isPlayerMoving() then return RT.after(0.5, BM.mine) end
    local was = Ghost.get(BM.at)
    if was ~= nil then
        local sq = getCell():getGridSquare(was.x, was.y, was.z)
        local e = BM.nails ~= nil and sq ~= nil and Build.opening(sq, was.f) or nil
        if Build.stands(was.e, was.f, was.x, was.y, was.z) ~= nil then Ghost.drop(BM.at) elseif e ~= nil and Build.boards(e) > BM.nails then BM.nails = nil else BM.building, BM.at = false, nil return end -- (you broke it off)
    end
    local q = BM.next(p)
    if q == nil then
        p:setHaloNote(T(BM.at == nil and "mine_none" or "mine_done"), 235, 229, 210, 300)
        BM.building, BM.at = false, nil
        return
    end
    BM.at, BM.nails = q.id, q.n
    HN.tryOnce("basemode.mine", function() q.o.dragNilAfterPlace = true q.o:tryBuild(q.sq:getX(), q.sq:getY(), q.sq:getZ()) end)
    RT.after(0.8, BM.mine)
end

---------------------------------------------------------------------------
-- The mode
---------------------------------------------------------------------------

local Dock = Panel:derive("HNBaseDock")
function Dock:onMouseDown() self.down = true return true end
function Dock:onMouseUp(x, y)
    local down = self.down
    self.down = nil
    if BM.x1 ~= nil then BM.x1, BM.y1 = nil, nil return true end
    if not down then return true end
    local what, n = dockAt(x, y)
    if what == "tab" then BM.go(n)
    elseif what == "kind" then BM[BM.tabs[BM.tab].kindKey or "kind"], BM.top, BM.filledAt = BM.kindList[n], 0, 0
    elseif what == "tile" then BM.click(n) end
    return true
end
function Dock:onMouseWheel(del)
    if BM.L == nil then return true end
    BM.top = math.max(0, math.min(math.ceil(#BM.tiles / BM.L.cols) - BM.L.rows, BM.top + (del > 0 and 1 or -1)))
    return true
end
function BM.down() if BM.on and BM.padX == nil then press() end end
function Dock:onMouseUpOutside() self.down = nil if BM.on and BM.tool ~= nil and not BM.tool.one and BM.padX == nil then BM.finish() end end
function Dock:onRightMouseDownOutside() if BM.tool ~= nil then self.ending = true end end
function Dock:onRightMouseUpOutside() if self.ending then self.ending = nil BM.put() end end
function Dock:isKeyConsumed(k)
    return k == Keyboard.KEY_ESCAPE or k == Options.baseKey() or k == Keyboard.KEY_X or BM.tool ~= nil and BM.tool.turns ~= nil and k == Keyboard.KEY_R
end
function Dock:onKeyRelease(k)
    if k == Keyboard.KEY_ESCAPE and BM.tool ~= nil then BM.put()
    elseif k == Keyboard.KEY_ESCAPE or k == Options.baseKey() then BM.close()
    elseif k == Keyboard.KEY_X then if BM.base ~= nil then BM.takeAway() end
    elseif k == Keyboard.KEY_R then BM.turn(1) end
end
-- With a controller: LB, RB the tabs; the pad the pictures, or the mark on the ground; A, B.
function Dock:onJoypadDown(b)
    if b == Joypad.LBumper or b == Joypad.RBumper then
        local at = 1
        for i, k in ipairs(BM.order) do if k == BM.tab then at = i end end
        BM.go(BM.order[HN.mod(at - 1 + (b == Joypad.RBumper and 1 or -1), #BM.order) + 1])
    elseif b == Joypad.BButton then if BM.tool ~= nil then BM.put() else BM.close() end
    elseif b == Joypad.XButton then BM.turn(1)
    elseif b == Joypad.AButton then
        if BM.tool == nil then BM.click(BM.sel or 1) elseif BM.tool.one or BM.x1 ~= nil then BM.finish() else press() end
    end
end
local function move(dx, dy)
    if BM.padX ~= nil then BM.padX, BM.padY = BM.padX + dx, BM.padY + dy return end
    BM.sel = math.max(1, math.min(#BM.tiles, (BM.sel or 1) + dx + dy * BM.L.cols))
    BM.top = math.max(0, math.min(math.ceil(#BM.tiles / BM.L.cols) - BM.L.rows, math.floor((BM.sel - 1) / BM.L.cols)))
end
function Dock:onJoypadDirUp() move(0, -1) end
function Dock:onJoypadDirDown() move(0, 1) end
function Dock:onJoypadDirLeft() move(-1, 0) end
function Dock:onJoypadDirRight() move(1, 0) end

function BM.turn(by)
    local t = BM.tool
    if t ~= nil and t.turns ~= nil then t.turn, t.sum = HN.mod(t.turn - 1 + by, #t.turns) + 1, nil end
end
function BM.go(tab)
    if BM.tabs[tab] == nil or BM.base == nil and tab ~= "land" then return end
    BM.put()
    BM.tab, BM.top, BM.sel = tab, 0, 1
    HN.tryOnce("basemode.fill", BM.fill)
end
function BM.click(n)
    local q = BM.tiles[n]
    if q == nil or q.off ~= nil or q.act == nil then return end
    if BM.tool ~= nil and BM.tool.pic == q.key then return BM.put() end
    HN.tryOnce("basemode.act", q.act)
    if BM.on then HN.tryOnce("basemode.fill", BM.fill) end
end

function BM.open()
    local p = me()
    if BM.on or p == nil or p:isDead() or not RT.active or p:getVehicle() ~= nil or HN.TalkUI ~= nil and HN.TalkUI.open ~= nil then return false end
    if BM.parts == nil then
        local function make(cls, what, paint)
            local u = cls:new()
            u.what, u.paint = what, paint
            u:initialise()
            return u
        end
        BM.dock = make(Dock, "dock", paintDock)
        BM.dock:setWantKeyEvents(true)
        BM.parts = { BM.dock, make(Panel, "plate", paintPlate), make(Panel, "warn", paintWarn) }
        BM.tipBox = make(Panel, "tip", paintTip)
    end
    BM.on, BM.top, BM.filledAt, BM.L, BM.id = true, 0, 0, nil, nil
    BM.fill()
    ISWorldObjectContextMenu.disableWorldMenu = true -- (the right button puts a tool down, and opens nothing here)
    for _, u in ipairs(BM.parts) do u:addToUIManager() u:setVisible(true) end
    BM.tipBox:addToUIManager()
    BM.tipBox:setVisible(true)
    if HN.Pad ~= nil and HN.Pad.on() then setJoypadFocus(0, BM.dock) end
    return true
end
function BM.close()
    if not BM.on then return end
    BM.put()
    BM.on, BM.closedAt = false, getTimestampMs()
    ISWorldObjectContextMenu.disableWorldMenu = false
    for _, u in ipairs(BM.parts) do u:setVisible(false) u:removeFromUIManager() end
    BM.tipBox:setVisible(false)
    BM.tipBox:removeFromUIManager()
    if HN.Pad ~= nil and HN.Pad.on() then setJoypadFocus(0, nil) end
end
function BM.onKey(k)
    if k ~= Options.baseKey() or BM.on or BM.closedAt ~= nil and getTimestampMs() - BM.closedAt < 200 then return end
    if MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance:isReallyVisible() then return end
    HN.tryOnce("basemode.open", BM.open)
end
-- (when the key is let go: the letting go of a key that opened it at the press would close it again)
Events.OnKeyPressed.Add(BM.onKey)
Events.OnPlayerDeath.Add(function() BM.close() end)
Events.OnResolutionChange.Add(function() wide, wideN = {}, 0 end)
-- A click that no window took: only then is it for the ground.
Events.OnMouseDown.Add(function() BM.down() end)
-- With something in your hand a click places it, and does not open the door that stands there.
function BM.guard()
    local h = ISObjectClickHandler
    if h == nil or h.hnBase then return end
    h.hnBase = true
    local special, click = h.doClickSpecificObject, h.doClick
    h.doClickSpecificObject = function(...) if BM.on and BM.tool ~= nil then return true end return special(...) end
    h.doClick = function(...) if BM.on and BM.tool ~= nil then return end return click(...) end
end

-- You have been in this house for hours, and it is nobody's: say once that there is a key for it.
BM.told = {}
function BM.hint(player)
    if player == nil or not RT.active then return end
    local _, b = HN.Places.buildingOf(player:getCurrentSquare())
    local mine = b ~= nil and Store.houses("yb")[Grudge.key(player)] or nil
    if mine == nil or (mine[b] or 0) ~= HN.Feud.BASE_HOURS or BM.told[b] or #Base.of(Grudge.key(player)) > 0 then return end
    BM.told[b] = true
    player:setHaloNote(T("tip", Options.keyName(Options.baseKey())), 235, 229, 210, 500)
end
Events.EveryHours.Add(function() HN.tryOnce("basemode.hint", BM.hint, me()) end)
Events.OnGameStart.Add(function() wide, wideN, said = {}, 0, {} BM.guard() BM.close() BM.parts, BM.id, BM.building, BM.told = nil, nil, false, {} end)

return BM
