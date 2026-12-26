-- HN_BaseMode.lua (v0.3.10, bases-plan.md): looking after your base, standing in it.
--
-- (Joe, 2026-12-25: "look at jeems extension with its nice tabs. Look at rimworld with its nice ui. Look
-- at fallout 4 with its mechanics".) Not a window but a mode: the world stays in sight and you can walk
-- about in it. One key opens it, the same key or Esc ends it.
--
--   along the foot   tabs, and what is in the open one as pictures: things to build by kind, zones, people,
--                    stores, plans, the land. At its left the base: its name, its people, its floor plan
--                    (HN_BasePlan). At its right a card about the picture you point at or picked: what it
--                    takes and what there is of it, who can do it, and the keys that count now
--   over it, right   what there is to build with. Everything that lies or is stored in the base counts,
--                    and what you carry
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
require "HumanNature/HN_Zone"
require "HumanNature/HN_BasePlan"
require "HumanNature/HN_Setup"
require "ISUI/ISPanel"
require "ISUI/ISTextBox"
require "ISUI/ISModalDialog"
require "ISUI/ISUI3DModel"

local HN = HumanNature
local Style, Options, Base, Watch, Build, Ghost, Work, RT, Store, Grudge, Plan = HN.Style, HN.Options, HN.Base, HN.Watch, HN.Build, HN.Ghost, HN.Work, HN.RT, HN.Store, HN.Grudge, HN.BasePlan

local BM = {}
HN.BaseMode = BM

BM.FILL_MS = 500
BM.SCAN_MS = 20000          -- how old what is known of the stores may be while you look
BM.SHARE = 0.90            -- of the screen's width, at most
BM.ALPHA = 0.97            -- see-through this much: read before pretty
BM.ROWS = 2
BM.MOST = 150              -- ghosts under the pointer at once
BM.R = 30                  -- building it yourself: so far round you
BM.LAND, BM.YARD = Plan.MAIN, Plan.YARD
BM.NO = { 0.80, 0.16, 0.12 }
BM.on, BM.tab, BM.kind, BM.tool = false, "home", "wall", nil
BM.order = { "build", "zones", "people", "stores", "plans", "land" }
BM.tabs = {}
BM.KINDS = { "wall", "door", "board", "fence", "floor", "box", "stairs", "other", "whole" }
local BIG, MID, SMALL = UIFont.NewLarge or UIFont.Large, UIFont.NewMedium, UIFont.NewSmall
local PATH = "media/ui/HumanNature/base_"

local function me() return getSpecificPlayer(0) end
local said = {} -- (words without a number in them: looked up once)
local function T(k, a, b) if a == nil then if said[k] == nil then said[k] = getText("IGUI_HNB_" .. k) end return said[k] elseif b == nil then return getText("IGUI_HNB_" .. k, a) end return getText("IGUI_HNB_" .. k, a, b) end
local function key() return Grudge.key(me()) end

-- What can be marked in a base (HN_Base parts). c: its colour, on the ground, on the plan and under its
-- picture. room: a room or a rectangle, not a spot. An add-on puts its own in.
BM.ZONES = {
    { k = "store", pic = "food", c = { 0.88, 0.64, 0.24 }, head = "stores" },
    { k = "store", s = "arms", pic = "arms", c = { 0.79, 0.33, 0.25 }, head = "stores" },
    { k = "store", s = "ammo", pic = "ammo", c = { 0.87, 0.55, 0.40 }, head = "stores" },
    { k = "store", s = "meds", pic = "meds", c = { 0.44, 0.77, 0.64 }, head = "stores" },
    { k = "store", s = "tools", pic = "tools", c = { 0.54, 0.65, 0.79 }, head = "stores" },
    { k = "store", s = "mats", pic = "mats", c = { 0.73, 0.54, 0.33 }, head = "stores" },
    { k = "store", s = "clothes", pic = "clothes", c = { 0.71, 0.54, 0.75 }, head = "stores" },
    { k = "store", s = "drop", pic = "drop", c = { 0.93, 0.90, 0.82 }, head = "stores" },
    { k = "store", s = "trade", pic = "trade", c = { 0.60, 0.80, 0.88 }, head = "stores" },
    { k = "beds", room = true, pic = "beds", c = { 0.37, 0.62, 0.88 }, head = "places" },
    { k = "sick", room = true, pic = "sick", c = { 0.40, 0.80, 0.74 }, head = "places" },
    { k = "mineonly", room = true, pic = "mineonly", c = { 0.81, 0.78, 0.68 }, head = "places" },
    { k = "post", pic = "post", c = { 0.94, 0.82, 0.31 }, head = "places" },
    { k = "patrol", pic = "patrol", c = { 0.96, 0.70, 0.20 }, head = "places" },
    { k = "stand", pic = "stand", c = { 0.86, 0.84, 0.90 }, head = "places" }, -- (v0.3.48, HN_Points)
    { k = "sit", pic = "sit", c = { 0.72, 0.68, 0.92 }, head = "places" },
    { k = "cook", pic = "pot", c = { 0.96, 0.52, 0.42 }, head = "places" },
    { k = "dump", pic = "dump", c = { 0.63, 0.29, 0.25 }, head = "places" },
    { k = "garden", room = true, pic = "garden", c = { 0.52, 0.78, 0.36 }, head = "places" },
    { k = "wood", room = true, pic = "wood", c = { 0.35, 0.60, 0.30 }, head = "places" },
}
function BM.zone(p) for i = 1, #BM.ZONES do local z = BM.ZONES[i] if z.k == p.k and z.s == p.s then return z end end return nil end
function BM.colour(p) local z = BM.zone(p) return z ~= nil and z.c or BM.LAND end
Plan.colour = BM.colour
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

-- (for tabs in files of their own: HN_BaseHome)
BM.BIG, BM.MID, BM.SMALL = BIG, MID, SMALL
BM.T, BM.me, BM.key, BM.icon, BM.width, BM.cut = T, me, key, icon, width, cut
-- Things to build. Their pictures are the game's own.
-- (v0.3.43) with the whole pieces open the kinds at the left are theirs: what each piece is for
BM.PIECES = { "back", "all", "mine", "wall", "open", "fence", "sleep", "food", "store", "work" }
BM.piece = "all"
BM.tabs.build = {
    kinds = function()
        local whole = BM.kind == "whole"
        BM.tabs.build.kindKey = whole and "piece" or "kind"
        return whole and BM.PIECES or BM.KINDS, whole and "piece_" or "sort_"
    end,
    pickKind = function(k)
        if BM.kind ~= "whole" then BM.kindWas, BM.kind, BM.piece = BM.kind, k, "all"
        elseif k == "back" then BM.kind = BM.kindWas ~= "whole" and BM.kindWas or BM.KINDS[1]
        else BM.piece = k end
        BM.top, BM.sel = 0, 1
    end,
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
-- BM.copy (HN_BaseCopy, v0.3.48): your own among them, and making them.
function BM.wholes(add)
    local U = BM.copy
    if U ~= nil and U.now ~= nil then return U.tiles(add) end
    local all, list, last = HN.Module.all(), {}, nil
    if U ~= nil and (BM.piece == "all" or BM.piece == "mine") then U.first(add) last = "mine" end
    for _, k in ipairs(BM.PIECES) do for i = 1, #all do if all[i].type == k and (BM.piece == "all" or BM.piece == k) then list[#list + 1] = all[i] end end end
    for i = 1, #list do
        local m = list[i]
        local head = BM.piece == "all" and m.type ~= last and T("piece_" .. m.type) or nil
        last = m.type
        local can = true
        for k = 1, #m.one.steps do local t = m.one.steps[k].thing if can and not BM.youKnow(t) and BM.who(t) == nil then can = false end end
        if m.pics == nil and m.mine and U ~= nil then m.pics = U.picture(m) end
        if m.pics == nil then
            m.pics = {}
            for k = 1, #m.one.steps do
                local s = m.one.steps[k]
                local t = s.thing.faces[s.f].tiles
                for j = 1, #t do m.pics[#m.pics + 1] = { s = t[j].s, x = s.x + t[j].x, y = s.y + t[j].y, z = s.z + t[j].z } end
            end
        end
        add({ key = "m:" .. m.key, head = head, list = m.pics, name = m.name, dull = not can, note = not can and m.skill ~= nil and m.skill.perk:getName() .. " " .. math.floor(m.lv) or nil, act = function() if U ~= nil then U.last = m.mine and m.key or nil end BM.placeWhole(m) end, card = function(c)
            c.title(m.name)
            c.line(T("card_steps", #m.one.steps))
            if m.mine and U ~= nil then U.card(m.raw, c) end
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
    if U ~= nil and BM.piece == "mine" then U.about(add) end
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

local function landTiles(add, head)
    local b = BM.base
    local many = #b.areas >= Base.AREAS and "many" or nil
    add({ key = "more", pic = "house", tint = BM.LAND, head = head, name = T("zone_land"), act = function() BM.draw(BM.id) end, off = many, card = function(c) c.title(T("zone_land")) c.line(T("about_land")) end })
    add({ key = "yard", pic = "yard", tint = BM.YARD, name = T("zone_yard"), act = function() BM.draw(BM.id, "yard") end, off = many, card = function(c) c.title(T("zone_yard")) c.line(T("about_yard")) end })
end
-- What was suggested (HN_Setup), before anything is marked: each a picture, a click leaves it out.
function BM.suggest()
    BM.prop = HN.Setup.look(BM.id, #BM.living())
    BM.tab, BM.top = "zones", 0
end
local function proposal(add)
    local p = BM.prop
    local n = p.land ~= nil and not p.noLand and 1 or 0
    for i = 1, #p.marks do if not p.marks[i].no then n = n + 1 end end
    add({ key = "take", pic = "mine", head = T("head_setup"), name = T("setup_take"), on = n > 0, off = n == 0 and "nothing" or nil, act = function() HN.Setup.take(BM.id, p) BM.prop = nil end, card = function(c)
        c.title(T("setup_take"))
        c.line(T("about_setup_take", n))
        for i = 1, math.min(5, #p.lacks) do c.line(T("lacks_" .. p.lacks[i]), true) end
    end })
    add({ key = "nope", pic = "away", name = T("setup_no"), act = function() BM.prop = nil end, card = function(c) c.title(T("setup_no")) c.line(T("about_setup_no")) end })
    if p.land ~= nil then
        add({ key = "s_land", pic = "yard", tint = BM.YARD, name = T("zone_yard"), dull = p.noLand, note = p.noLand and T("setup_out") or nil, light = { { x = p.land[1], y = p.land[2], x2 = p.land[3], y2 = p.land[4], z = 0 } }, act = function() p.noLand = not p.noLand end,
            card = function(c) c.title(T("zone_yard")) c.line(T("about_yard")) c.line(T(p.noLand and "setup_click_in" or "setup_click_out")) end })
    end
    for i = 1, #p.marks do
        local m = p.marks[i]
        local z = BM.zone(m)
        local w = m.s or m.k
        local at = {}
        if m.rects ~= nil then for k = 1, #m.rects do local r = m.rects[k] at[k] = { x = r[1], y = r[2], x2 = r[3], y2 = r[4], z = m.z } end else at[1] = m end
        add({ key = "s_" .. i, pic = z ~= nil and z.pic or "zones", tint = z ~= nil and z.c or nil, name = T("zone_" .. w), dull = m.no, note = m.no and T("setup_out") or nil, light = at, act = function() m.no = not m.no end,
            card = function(c) c.title(T("zone_" .. w)) c.line(T("about_" .. w)) c.line(T(m.no and "setup_click_in" or "setup_click_out")) end })
    end
end
local function setupTile(add, head)
    add({ key = "setup", pic = "go", head = head, name = T("setup_do"), act = function() BM.suggest() end, card = function(c) c.title(T("setup_do")) c.line(T("about_setup_do")) end })
end
BM.tabs.zones = { fill = function(add)
    if BM.prop ~= nil then return proposal(add) end
    local head = nil
    for i = 1, #BM.ZONES do
        local z = BM.ZONES[i]
        local n = z.room and Base.rooms(BM.base, z.k) or #Base.parts(BM.base, z.k, z.s)
        local w = z.s or z.k
        add({ key = w, pic = z.pic, tint = z.c, head = z.head ~= head and T("head_" .. z.head) or nil, name = T("zone_" .. w), note = n > 0 and tostring(n) or nil, light = n > 0 and Base.parts(BM.base, z.k, z.s) or nil, act = function() if z.room then BM.setRoom(z.k) elseif z.k == "patrol" then BM.setPatrol() else BM.setPart(z.k, z.s) end end,
            card = function(c) c.title(T("zone_" .. w)) c.line(T("about_" .. w)) if z.card ~= nil then z.card(c) end end })
        head = z.head
    end
    setupTile(add, nil)
    if #Watch.posts(BM.base) > 0 then add({ key = "tag", pic = "name", name = T("zone_tag"), act = function() BM.tagPost() end, card = function(c) c.title(T("zone_tag")) c.line(T("about_tag")) end }) end
    landTiles(add, nil)
end }

-- The people who live there. Pick one, then a post on the ground: it is theirs.
local function doing(r, st)
    if RT.bodies[r.id] == nil then return T("do_away") end
    if st.asleep then return T("do_sleep") end
    if st.fleeing or st.stand then return T("do_danger") end
    local g = st.goal
    if g == nil then return T("do_idle") end
    if g.name == "watch" or g.name == "build" or g.name == "stock" or g.name == "eat" or g.name == "drink" or g.name == "sleep" or g.name == "rest" or g.name == "stash" or g.name == "company" or g.name == "gear" or g.name == "sort" or g.name == "clear" or g.name == "chop" or g.name == "spot" then return T("do_" .. g.name) end
    return T("do_busy")
end
BM.doing = doing
function BM.living()
    local out = {}
    for id, r in pairs(Store.records()) do if r.home ~= nil and BM.base.b[r.home.b] ~= nil and HN.Feud.together(r, BM.base.who) then out[#out + 1] = r end end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end
-- At the left their work: whose picture is picked gets it.
BM.jobKinds = { "any", "watch", "build", "sort", "clear", "chop", "farm", "out" }
function BM.setJob(k)
    local r = Store.get(BM.person)
    if r == nil then return end
    if k == "any" then if r.job ~= nil then HN.Zone.setJob(r, r.job) end elseif r.job ~= k then HN.Zone.setJob(r, k) end
end
BM.tabs.people = { wide = true, kinds = function()
    local r = Store.get(BM.person)
    if r == nil or r.home == nil or BM.base.b[r.home.b] == nil then BM.person = nil end
    BM.job = BM.person ~= nil and (r.job or "any") or nil
    return BM.jobKinds, "job_"
end, kindKey = "job", pickKind = function(k) BM.setJob(k) end, fill = function(add)
    for _, r in ipairs(BM.living()) do
        local st = RT.walkState(r.id)
        local post = nil
        for i, p in ipairs(Watch.posts(BM.base)) do if p.by == r.id then post = p.n or T("zone_" .. p.k) end end
        add({ key = r.id, pic = "people", who = r.id, name = HN.Talk.nameFor(r, me()), sub = doing(r, st), note = post ~= nil and post or r.job ~= nil and T("job_" .. r.job) or nil, on = BM.person == r.id, act = function() BM.person = r.id BM.assign(r) end,
            card = function(c)
                c.title(HN.Talk.nameFor(r, me()))
                c.line(doing(r, st))
                local why = HN.BaseHome ~= nil and HN.BaseHome.why(r, st) or nil
                if why ~= nil then c.line(why) end
                local hp = HN.Health.overall(r)
                if hp < 70 then c.line(T(hp < 40 and "is_badlyhurt" or "is_hurt"), true) end
                if HN.Ill.level(r) >= 2 then c.line(T("is_ill"), true) end
                if RT.bodies[r.id] ~= nil and HN.Needs.level(r, "hunger") >= 2 then c.line(T("is_hungry"), true) end
                if RT.bodies[r.id] ~= nil and HN.Needs.level(r, "thirst") >= 2 then c.line(T("is_thirsty"), true) end
                local l = {}
                for _, k in ipairs({ "Woodwork", "Axe", "Blunt", "Aiming", "Doctor", "Farming", "Cooking", "MetalWelding", "Tailoring" }) do local v = HN.Skills.level(r, k) if v > 0 then l[#l + 1] = { k, v } end end
                table.sort(l, function(a, b) return a[2] > b[2] end)
                for i = 1, math.min(3, #l) do local pk = Perks[l[i][1]] c.need(nil, pk ~= nil and PerkFactory.getPerkName(pk) or l[i][1], tostring(math.floor(l[i][2]))) end
                if r.bunk ~= nil then c.line(T("card_bunk")) end
                c.line(T("card_assign"))
            end })
    end
end, none = "none_people" }

-- What lies in the base, the most of it first.
BM.SORTS = { "all", "food", "arms", "ammo", "meds", "tools", "mats", "clothes", "stuff" }
local function sortOf(t)
    local k = HN.Zone.sortOf(t)
    return k == "rest" and "stuff" or k
end
BM.sort = "all"
-- (v0.3.43; Joe: "instead of giant pictures, should be small thumbnails, then listed, with a sorting feature")
-- A line for each kind of thing. A click on the head of a column sorts by it, the same again turns it round.
-- tab.list: what BM.fill, dockAt and paintDock go by: { k = its word, w = how much of the width, right }.
BM.by = { k = "n", down = true }
local BY = { name = function(q) return q.name end, type = function(q) return q.rank end, n = function(q) return -q.n end, at = function(q) return -#q.light end }
BM.tabs.stores = { kinds = function() return BM.SORTS, "stores_" end, kindKey = "sort",
    list = { { k = "name", w = 0.50 }, { k = "type", w = 0.22 }, { k = "n", w = 0.14, right = true }, { k = "at", w = 0.14, right = true } },
    fill = function(add)
        local s, now = Work.supply[BM.id], getTimestampMs()
        local c = BM.storeList
        -- (put in order when the look through the base is new, or something was picked; and every five seconds: what is taken meanwhile)
        if c == nil or c.of ~= (s ~= nil and s.list or nil) or c.id ~= BM.id or c.sort ~= BM.sort or c.k ~= BM.by.k or c.down ~= BM.by.down or now - c.t >= 5000 then
            c = { of = s ~= nil and s.list or nil, id = BM.id, sort = BM.sort, k = BM.by.k, down = BM.by.down, t = now }
            local rank = {}
            for i, k in ipairs(BM.SORTS) do rank[k] = i end
            for t, places in pairs(c.of or {}) do
                local n = 0
                for i = 1, #places do n = n + places[i].n end
                local k = sortOf(t)
                if n > 0 and (BM.sort == "all" or k == BM.sort) then
                    c[#c + 1] = { key = t, tex = item(t).tex, name = item(t).name, n = n, rank = rank[k] or 99, light = places,
                        cells = { item(t).name, T("stores_" .. k), tostring(math.floor(n)), tostring(#places) },
                        card = function(q) q.title(item(t).name) q.need(nil, T("card_there"), tostring(math.floor(n))) q.line(T("card_where", #places)) end }
                end
            end
            local by, down = BY[c.k], c.down == (c.k == "n" or c.k == "at") -- (numbers begin with the most, words with A)
            table.sort(c, function(a, b)
                local p, q = by(a), by(b)
                if p ~= q then if down then return p < q end return p > q end
                if a.name ~= b.name then return a.name < b.name end
                return a.key < b.key
            end)
            BM.storeList = c
        end
        for i = 1, #c do add(c[i]) end
    end, none = "none_stores" }
-- Sort by this column (k nil: the next one, for a controller).
function BM.sortBy(k)
    local l = BM.tabs[BM.tab].list
    if l == nil then return end
    if k == nil then for i = 1, #l do if l[i].k == BM.by.k then k = l[HN.mod(i, #l) + 1].k end end end
    if BM.by.k == k then BM.by.down = not BM.by.down else BM.by.k, BM.by.down = k, k == "n" or k == "at" end
    BM.top, BM.sel, BM.filledAt = 0, 1, 0
end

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
    add({ key = "wish", pic = "people", name = T("plan_wish"), note = T(BM.base.wish and "plan_on" or "plan_off"), tint = BM.base.wish and BM.YARD or nil, act = function() BM.base.wish = not BM.base.wish or nil end, card = function(c)
        c.title(T("plan_wish"))
        c.line(T("about_wish"))
        c.line(T(BM.base.wish and "plan_ison" or "plan_isoff"))
    end })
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
        landTiles(add, T("head_land"))
        add({ key = "size", pic = "size", name = T("land_size"), act = function() BM.resize() end, card = function(c) c.title(T("land_size")) c.line(T("about_size")) end })
        add({ key = "off", pic = "away", name = T("land_off"), off = #b.areas < 2 and "last" or nil, act = function() BM.takeOff() end, card = function(c) c.title(T("land_off")) c.line(T("about_off")) end })
        add({ key = "name", pic = "name", head = T("head_base"), name = T("land_name"), act = function() BM.rename() end, card = function(c) c.title(b.n) c.line(T("about_name")) end })
    end
    if b == nil or def ~= nil and why == nil then
        add({ key = "house", pic = "house", name = T("land_here"), off = why, act = function() local id = Base.here(p) if id ~= nil then BM.id = id BM.base = Base.get(id) BM.suggest() end end, card = function(c) c.title(T("land_here")) c.line(T("about_here")) end })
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

BM.alerts = {}               -- hooks: fn(base, id, add(text, at, hot, help)) for more of them (help: the word after "fix_", what to do about it)
BM.alerts[1] = function(b, id, add)
    local people = BM.living()
    local posts = Watch.posts(b)
    local on = Watch.there(b)
    local manned = {}
    for _, p in pairs(on) do manned[p] = true end
    if #people > 0 then for i, p in ipairs(posts) do if not manned[p] then add(p.n ~= nil and T("warn_postn", p.n) or T("warn_post", i), { { x = p.x, y = p.y, z = p.z } }, nil, "post") break end end end
    if #people > 0 and #Base.parts(b, "store") == 0 then add(T("warn_store"), nil, nil, "store") end
    -- (v0.3.32) the dead on your land, as one of yours has seen it
    local a = HN.Zone.alarms[id]
    BM.bad = nil
    if a ~= nil and HN.now() - a.at < HN.Zone.SHOW_MS then
        BM.bad = { a }
        add(T("warn_alarm_" .. a.k), { a }, true, "alarm")
    end
    local s = Work.supply[id]
    if s ~= nil and (s.short or 0) > 0 and HN.Zone.has(b, "beds") then add(T("warn_beds", math.floor(s.short)), nil, nil, "beds") end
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
    for _, q in pairs(need) do local has = BM.count(q.types, q) if has < q.n and n < 3 then n = n + 1 add(q.keep and T("warn_tool", item(q.types[1]).name) or T("warn_short", math.floor(q.n - has), item(q.types[1]).name), nil, nil, "short") end end
    for s, at in pairs(skill) do add(T("warn_skill", s), { at }, nil, "skill") end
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

local function tex(n) if texs[n] == nil then texs[n] = getTexture("media/ui/HumanNature/" .. n .. ".png") or false end return texs[n] or nil end
-- The look, for reading over a busy world: nearly solid, and the quiet words not grey on black.
local looks = {}
function BM.look()
    local S = Style.get(Options.look())
    if looks[S] == nil then
        local o = {}
        for k, v in pairs(S) do o[k] = v end
        local t, d = S.text, S.dim
        o.dim = { d[1] + (t[1] - d[1]) * 0.55, d[2] + (t[2] - d[2]) * 0.55, d[3] + (t[3] - d[3]) * 0.55, 1 }
        looks[S] = o
    end
    return looks[S]
end
local function back(ui, S, x, y, w, h, line, a)
    local c = S.fill
    a = a or BM.ALPHA
    if (S.round or 0) > 0 then Style.fill(ui, { c[1], c[2], c[3], a }, x, y, w, h, S.round) else ui:drawRect(x, y, w, h, a, c[1], c[2], c[3]) end
    ui:drawTextureScaled(tex("shade_down"), x, y, w, math.floor(h * 0.7), 0.075, 1, 1, 1)
    Style.border(ui, S.border, x, y, w, h, S.round)
    if line then ui:drawRect(x, y, w, 2, 1, S.line[1], S.line[2], S.line[3]) end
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

-- Sizes, from the player's own font. From the left: the base and its plan, the kinds (when the tab has
-- any: without them the pictures get their room), the pictures, the card.
function BM.layout(sw, sh, f, s)
    local L = { f = f, s = s }
    L.pad = math.floor(f * 0.7)
    L.tile = math.floor(f * 4.9)
    L.gap = 6
    L.head = s + 7
    L.rowH = L.tile + L.head + L.gap
    L.leftW, L.kindW, L.cardW = math.floor(f * 12.5), math.floor(f * 6.6), math.floor(f * 13)
    L.kindH = f + (sh < 800 and 2 or 5)
    local fixed = L.leftW + L.kindW + L.cardW + L.pad * 5
    L.cols = math.max(3, math.min(9, math.floor((math.floor(sw * BM.SHARE) - fixed) / (L.tile + L.gap))))
    L.gridW = L.cols * (L.tile + L.gap)
    L.w = fixed + L.gridW
    L.h = math.max((sh < 800 and 1 or BM.ROWS) * L.rowH - L.gap, 10 * L.kindH) + L.pad * 2
    L.rows = math.max(1, math.floor((L.h - L.pad * 2 + L.gap) / L.rowH))
    L.tabH = f + math.floor(f * 0.9)
    L.x, L.y = math.floor((sw - L.w) / 2), sh - L.h - L.tabH
    L.kindX = L.leftW + L.pad
    L.gridX = L.kindX + L.kindW + L.pad
    L.cardX = L.gridX + L.gridW + L.pad * 2
    L.wide = math.floor((L.gridW + L.kindW + L.pad) / (L.tile + L.gap))
    L.listH, L.listTop = f + 7, s + 9 -- (a line of a list, and the head over it)
    L.lines = math.max(1, math.floor((L.h - L.pad * 2 - L.listTop) / L.listH))
    return L
end
-- Where the pictures of the open tab begin, and how many stand in a row.
local function grid() if BM.kindList ~= nil then return BM.L.gridX, BM.L.cols end return BM.L.kindX, BM.L.wide end

function BM.fill()
    local now = getTimestampMs()
    BM.filledAt, BM.known = now, nil
    local p = me()
    BM.S = BM.look()
    local tm, core = getTextManager(), getCore()
    BM.L = BM.layout(core:getScreenWidth(), core:getScreenHeight(), tm:getFontHeight(MID), tm:getFontHeight(SMALL))
    if Base.get(BM.id) == nil or Base.get(BM.id).who ~= key() then
        local id, b = Base.at(p:getX(), p:getY())
        BM.id = b ~= nil and b.who == key() and id or Base.of(key())[1]
    end
    BM.base = Base.get(BM.id)
    if BM.base == nil then BM.tab = "land" elseif BM.tabs[BM.tab] == nil then BM.tab = "build" end
    local tab = BM.tabs[BM.tab]
    BM.kindList, BM.kindWord = nil, nil
    if tab.kinds ~= nil and BM.base ~= nil then BM.kindList, BM.kindWord = tab.kinds() end
    BM.own, BM.list = tab.paint, tab.list
    local tiles, L = {}, BM.L
    tab.fill(function(t)
        if tab.list ~= nil then tiles[#tiles + 1] = t return end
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
    -- who stands where: a heading begins a row
    local _, cols = grid()
    if BM.list ~= nil then cols = 1 end
    local r, c = 0, cols
    BM.heads, BM.headed = {}, false
    for i = 1, #tiles do
        local t = tiles[i]
        if c >= cols or t.head ~= nil then r, c = r + 1, 0 BM.heads[r] = t.head end
        if t.head ~= nil then BM.headed = true end
        t.r, t.c, c = r, c, c + 1
    end
    BM.nRows = r
    BM.shownRows = BM.own ~= nil and math.min(r, tab.rows or 0) or BM.list ~= nil and L.lines or L.rows -- (the tab draws the rest itself)
    BM.top = math.max(0, math.min(BM.top or 0, r - BM.shownRows))
    -- the base itself
    BM.stats, BM.mats, BM.warn = {}, {}, {}
    if BM.base ~= nil then
        local people = BM.living()
        BM.folk = {}
        for i = 1, #people do BM.folk[i] = people[i].id end
        if BM.own ~= nil and tab.none == "none_people" and #people > 0 then BM.none = nil end -- (v0.3.43: these draw people, not pictures; the words flashed up twice a second)
        local on = 0
        for _ in pairs(Watch.there(BM.base)) do on = on + 1 end
        local houses = 0
        for _ in pairs(BM.base.b) do houses = houses + 1 end
        local planned = 0
        for _, q in pairs(Ghost.all()) do if Work.baseOf(q.e, q.f, q.x, q.y) == BM.id then planned = planned + 1 end end
        BM.stats = { { #people, T("stat_people") }, { on, T("stat_guard") }, { houses, T("stat_houses") }, { planned, T("stat_planned") }, { Work.supply[BM.id] ~= nil and Work.supply[BM.id].beds or 0, T("stat_beds") } }
        for _, t in ipairs({ "Base.Plank", "Base.Nails", "Base.Log", "Base.Hinge", "Base.Doorknob", "Base.SheetMetal", "Base.RippedSheets", "Base.Hammer", "Base.Saw" }) do
            local n = BM.count({ t })
            if n > 0 or t == "Base.Plank" or t == "Base.Nails" then BM.mats[#BM.mats + 1] = { tex = item(t).tex, name = item(t).name, n = n, v = tostring(math.floor(n)) } end
        end
        for i = 1, #BM.alerts do HN.tryOnce("basemode.alert" .. i, BM.alerts[i], BM.base, BM.id, function(text, at, hot, help) if hot then table.insert(BM.warn, 1, { text = text, at = at, hot = true, help = help }) elseif #BM.warn < 6 then BM.warn[#BM.warn + 1] = { text = text, at = at, help = help } end end) end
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
local function floorNow() return BM.floor or math.floor(me():getZ()) end
function BM.nextFloor()
    local n, l = Plan.now, {}
    if n == nil then return end
    for f in pairs(n.floors) do l[#l + 1] = f end
    table.sort(l)
    local z, to = floorNow(), l[1]
    for i = 1, #l do if l[i] > z then to = l[i] break end end
    BM.floor = to
end
local function dockAt(x, y)
    local L = BM.L
    if y < L.tabH then
        for i = 1, #BM.tabAt do if x >= BM.tabAt[i][1] and x < BM.tabAt[i][1] + BM.tabAt[i][2] then return "tab", BM.tabAt[i][3] end end
        for i = 1, #(BM.matAt or {}) do if x >= BM.matAt[i][1] and x < BM.matAt[i][1] + BM.matAt[i][2] then return "mat", i end end
        return nil
    end
    if x < L.leftW then
        local b, p = BM.floorAt, BM.planAt
        if b ~= nil and x >= b[1] and x < b[1] + b[3] and y >= b[2] and y < b[2] + b[4] then return "floor", 0 end
        if p ~= nil and x >= p[1] and x < p[1] + p[3] and y >= p[2] and y < p[2] + p[4] then return "plan", 0 end
        return nil
    end
    y = y - L.tabH - L.pad
    if BM.kindList ~= nil and x >= L.kindX and x < L.kindX + L.kindW then
        local i = math.floor(y / L.kindH) + 1
        return BM.kindList[i] ~= nil and y >= 0 and "kind" or nil, i
    end
    local gx, cols = grid()
    if BM.list ~= nil then
        if x < gx or x >= gx + cols * (L.tile + L.gap) - L.gap or y < 0 then return nil end
        if y < L.listTop then
            local at = gx
            for i = 1, #BM.list do at = at + BM.list[i].w * (cols * (L.tile + L.gap) - L.gap) if x < at or i == #BM.list then return "column", i end end
        end
        local i = math.floor((y - L.listTop) / L.listH) + 1
        return i <= BM.shownRows and BM.tiles[i + BM.top] ~= nil and "tile" or nil, i + BM.top
    end
    if x >= gx and x < gx + cols * (L.tile + L.gap) and y >= 0 and y < BM.shownRows * L.rowH then
        local c, r = math.floor((x - gx) / (L.tile + L.gap)), math.floor(y / L.rowH) + 1 + BM.top
        for i = 1, #BM.tiles do if BM.tiles[i].r == r and BM.tiles[i].c == c then return "tile", i end end
    end
    if BM.own ~= nil and x >= gx and x < gx + cols * (L.tile + L.gap) and y >= BM.shownRows * L.rowH then return "own", 0 end
    return nil
end
-- What can be pressed now: { key, what it does }, ...
function BM.keys()
    local t, pad = BM.tool, HN.Pad ~= nil and HN.Pad.on()
    local out = {}
    if t ~= nil then
        out[1] = { pad and "A" or T("key_left"), T(t.one and "do_set" or "do_drag") }
        if t.turns ~= nil and #t.turns > 1 then out[#out + 1] = { pad and "X" or "R", T("do_turn") } end
        out[#out + 1] = { pad and "B" or T("key_right"), T("do_put") }
    else
        if pad then out[1] = { "LB RB", T("do_tabs") } if BM.kindList ~= nil then out[2] = { "Y", T("do_kind") } end if BM.list ~= nil then out[#out + 1] = { "X", T("do_sort") } end elseif BM.tab == "build" or BM.tab == "plans" then out[1] = { "X", T("do_takeaway") } end
        out[#out + 1] = { pad and "B" or "Esc", T("do_leave") }
    end
    return out
end
local DARK = { 0.11, 0.12, 0.09, 1 }
BM.DARK = DARK

-- The left of it: the base.
local function paintBase(ui, y0, over)
    local S, L, tm = BM.S, BM.L, getTextManager()
    local fb = tm:getFontHeight(BIG)
    BM.floorAt, BM.planAt = nil, nil
    ui:drawRect(L.leftW, y0 + L.pad, 1, L.h - L.pad * 2, 0.16, S.line[1], S.line[2], S.line[3])
    if BM.base == nil then
        pic(ui, icon("house"), L.pad, y0 + L.pad, L.f * 2, L.f * 2, 1, S.text)
        return
    end
    local z = floorNow()
    local word = z < 0 and T("floor_down") or T("floor", math.floor(z) + 1)
    local bw = width(word, SMALL) + L.f
    local y = y0 + L.pad
    Style.text(ui, S, S.text, cut(BM.base.n, BIG, L.leftW - L.pad * 3 - bw), L.pad, y, BIG)
    BM.floorAt = { L.leftW - L.pad - bw, y + math.floor((fb - L.s - 6) / 2), bw, L.s + 6 }
    local b = BM.floorAt
    ui:drawRect(b[1], b[2], b[3], b[4], over == "floor" and 0.30 or 0.12, S.line[1], S.line[2], S.line[3])
    Style.text(ui, S, S.text, word, b[1] + math.floor(L.f / 2), b[2] + 3, SMALL)
    y = y + fb + 3
    -- (numbers with their words, on as many lines as they take)
    local x, r = L.pad, L.leftW - L.pad
    for i = 1, #BM.stats do
        local e = BM.stats[i]
        if e.v == nil then e.v = tostring(math.floor(e[1])) e.vw, e.w = width(e.v, SMALL), width(e[2], SMALL) end
        if x > L.pad and x + e.vw + 4 + e.w > r then x, y = L.pad, y + L.s + 2 end
        Style.text(ui, S, S.text, e.v, x, y, SMALL)
        Style.text(ui, S, S.dim, e[2], x + e.vw + 4, y, SMALL)
        x = x + e.vw + e.w + 4 + math.floor(L.f * 0.6)
    end
    y = y + L.s + 7
    local w, h = L.leftW - L.pad * 2, y0 + L.h - L.pad - y
    if h < L.f * 2 then return end
    local n = Plan.make(BM.id, BM.base, z, w, h)
    BM.planAt = { L.pad, y, w, h }
    local hot, tx, ty = nil, nil, nil
    if over == "plan" then
        local mx, my = ui:getMouseX() - L.pad, ui:getMouseY() - y
        hot, tx, ty = Plan.markAt(n, mx, my), Plan.tile(n, mx, my)
        if type(hot) ~= "table" then hot = nil end
        BM.light = { hot ~= nil and hot.p or { x = tx, y = ty, z = z } }
    end
    BM.planHot = hot
    local folk = {}
    for i = 1, #(BM.folk or {}) do local o = RT.bodies[BM.folk[i]] if o ~= nil then folk[#folk + 1] = { x = o:getX(), y = o:getY(), z = math.floor(o:getZ()) } end end
    Plan.draw(ui, S, n, L.pad, y, folk, math.floor(me():getZ()) == z and me() or nil, BM.bad, hot)
    for i = 1, BM.prop ~= nil and #BM.prop.marks or 0 do
        local m = BM.prop.marks[i]
        if not m.no and m.z == z then for _, r in ipairs(m.rects or { { m.x, m.y, m.x, m.y } }) do Plan.outline(ui, n, L.pad, y, r, BM.colour(m), 0.9) end end
    end
end

-- One picture.
local function paintTile(ui, q, cx, cy, h, on, hot)
    local S, L = BM.S, BM.L
    local w = L.tile
    if on then ui:drawRect(cx, cy, w, h, 1, S.rowHot[1], S.rowHot[2], S.rowHot[3])
    else
        ui:drawRect(cx, cy, w, h, hot and 0.14 or 0.05, S.line[1], S.line[2], S.line[3])
        ui:drawTextureScaled(tex("shade_down"), cx, cy, w, h, hot and 0.16 or 0.09, S.line[1], S.line[2], S.line[3])
        if hot then ui:drawRectBorder(cx, cy, w, h, 0.55, S.line[1], S.line[2], S.line[3]) end
    end
    if q.tint ~= nil then ui:drawRect(cx, cy + h - 3, w, 3, q.dull and 0.45 or 1, q.tint[1], q.tint[2], q.tint[3]) end
    local a = q.dull and 0.55 or 1
    local m = math.floor(w * 0.08)
    local foot = L.s * (q.sub ~= nil and 2 or 1) + 7
    if q.big ~= nil then -- (a number with its picture)
        local s = math.floor(L.f * 1.3)
        local fb = getTextManager():getFontHeight(BIG)
        pic(ui, icon(q.pic), cx + m + 2, cy + m + 2, s, s, a, on and S.textHot or S.dim)
        local c = q.bad and RED or S.text
        ui:drawText(q.big, cx + math.floor((w - width(q.big, BIG)) / 2), cy + math.floor((h - foot - fb) / 2) + math.floor(s * 0.35), c[1], c[2], c[3], 1, BIG)
    end
    local ph = h - m - foot
    local up = q.note ~= nil and q.list ~= nil and math.floor(L.s * 0.8) or 0
    if q.big ~= nil then
    elseif q.list ~= nil then group(ui, q.list, cx + m, cy + m + up, w - m * 2, ph - up, a)
    elseif q.pic ~= nil then
        local s = math.floor(math.min(ph * 0.74, w * 0.46))
        pic(ui, icon(q.pic), cx + math.floor((w - s) / 2), cy + math.floor((h - foot - s) / 2) + 3, s, s, a, on and S.textHot or S.text)
    else pic(ui, q.tex, cx + m, cy + m, w - m * 2, ph, a) end
    local c = on and S.textHot or q.dull and S.dim or S.text
    local ty = cy + h - foot + 2
    ui:drawText(q.show, cx + math.floor((w - q.showW) / 2), ty, c[1], c[2], c[3], 1, SMALL)
    if q.sub ~= nil then
        local d = (on or q.long) and c or S.dim
        ui:drawText(q.subS, cx + math.floor((w - q.subW) / 2), ty + L.s, d[1], d[2], d[3], 1, SMALL)
    end
    if q.note ~= nil then ui:drawText(q.note, cx + w - q.noteW - 6, cy + 3, c[1], c[2], c[3], 1, SMALL) end
end

-- (v0.3.43) A list: the heads of its columns, and a thin line for each thing with a small picture.
function BM.paintList(ui, x, y, w, over, n, sel)
    local S, L = BM.S, BM.L
    local cx = x
    for i = 1, #BM.list do
        local c = BM.list[i]
        local cw = math.floor(c.w * w)
        local on, word = BM.by.k == c.k, T("by_" .. c.k)
        if over == "column" and n == i then ui:drawRect(cx, y - 2, cw - 2, L.listTop - 3, 0.14, S.line[1], S.line[2], S.line[3]) end
        local tx = c.right and cx + cw - 20 - width(word, SMALL) or cx + 6
        Style.text(ui, S, on and S.text or S.dim, word, tx, y, SMALL)
        if on then -- (an arrow: which way it is sorted)
            local ax, ay = tx + width(word, SMALL) + 5, y + math.floor(L.s / 2) - 2
            for k = 0, 3 do ui:drawRect(ax + k, BM.by.down and ay + k or ay + 3 - k, 7 - k * 2, 1, 1, S.line[1], S.line[2], S.line[3]) end
        end
        cx = cx + cw
    end
    ui:drawRect(x, y + L.listTop - 4, w, 1, 0.25, S.line[1], S.line[2], S.line[3])
    for i = 1, math.min(BM.shownRows, #BM.tiles - BM.top) do
        local q, ry = BM.tiles[i + BM.top], y + L.listTop + (i - 1) * L.listH
        local hot = over == "tile" and n == i + BM.top or sel == i + BM.top
        ui:drawRect(x, ry, w, L.listH - 1, hot and 0.20 or HN.mod(i + BM.top, 2) == 0 and 0.03 or 0.07, S.line[1], S.line[2], S.line[3])
        pic(ui, q.tex, x + 4, ry + 1, L.listH - 3, L.listH - 3)
        cx = x
        for k = 1, #BM.list do
            local c = BM.list[k]
            local cw = math.floor(c.w * w)
            local first = k == 1 and L.listH + 6 or 6
            local text = cut(q.cells[k], SMALL, cw - first - 6)
            Style.text(ui, S, (k == 1 or c.k == "n") and S.text or S.dim, text, c.right and cx + cw - 20 - width(text, SMALL) or cx + first, ry + math.floor((L.listH - 1 - L.s) / 2), SMALL)
            cx = cx + cw
        end
    end
end

-- Somebody's face in the card, when there is room for it and they are about.
function BM.showFace(ui, id, x, y, w, h, low)
    local body = id ~= nil and RT.bodies[id] or nil
    if body == nil or y < low then if BM.face ~= nil and BM.faceOf ~= nil then BM.face:setVisible(false) BM.faceOf = nil end return end
    if BM.face == nil and ISUI3DModel ~= nil then
        HN.tryOnce("basemode.face", function()
            local f = ISUI3DModel:new(x, y, w, h)
            for _, k in ipairs({ "onMouseDown", "onMouseUp", "onMouseMove", "onMouseMoveOutside", "onMouseUpOutside" }) do f[k] = function() return false end end
            ui:addChild(f)
            f:setState("idle")
            f:setDirection(IsoDirections.S)
            f:setIsometric(false)
            f:setAnimateWhilePaused(true)
            f:setZoom(14)
            f:setYOffset(-0.85)
            BM.face = f
        end)
    end
    local f, S = BM.face, BM.S
    if f == nil then return end
    ui:drawRect(x, y, w, h, 0.10, S.line[1], S.line[2], S.line[3])
    ui:drawRectBorder(x, y, w, h, 0.25, S.line[1], S.line[2], S.line[3])
    if BM.faceOf ~= body then
        BM.faceOf = body
        HN.tryOnce("basemode.setface", function() f:setX(x) f:setY(y) f:setWidth(w) f:setHeight(h) f:setCharacter(body) f:setVisible(true) end)
    end
end

-- The words for the card when it is about no picture: a key for it, its title, a line.
local function tabAbout(over, n)
    local tab = over == "tab" and n or BM.tab
    if over == "own" and BM.tabs[tab].about ~= nil or BM.tabs[tab].about ~= nil and HN.Pad ~= nil and HN.Pad.on() then -- (a tab that knows what is pointed at)
        local k, a, b = BM.tabs[tab].about()
        if k ~= nil then return k, a, b end
    end
    if over == "column" then return "column" .. n, T("by_" .. BM.list[n].k), T("about_by") end
    if over == "kind" and BM.kindList ~= nil and BM.kindList[n] ~= nil then
        local w = BM.kindWord .. BM.kindList[n]
        return w, T(w), T("about_" .. w)
    elseif over == "floor" then return "floor", T("tip_floor"), T("about_floor")
    elseif over == "plan" then return "plan", T("tip_plan"), T("about_plan")
    elseif BM.help ~= nil then return "help" .. BM.help[1], BM.help[1], BM.help[2] end
    return "tab_" .. tab .. (BM.base == nil and "0" or ""), T("tab_" .. tab), T(BM.base == nil and "tababout_nobase" or "tababout_" .. tab)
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
    BM.light = nil
    -- tabs (not room enough for all their names: only the open one's)
    BM.tabAt = {}
    local x, all = L.leftW, 0
    for _, k in ipairs(BM.order) do all = all + (BM.tabs[k].debug and not HN.debug and 0 or width(T("tab_" .. k), MID)) + math.floor(L.f * 2.9) + 2 end
    local tight = all > L.w - L.leftW - L.f * 12
    local ink = (S.line[1] + S.line[2] + S.line[3]) > 1.5 and DARK or S.text
    for _, k in ipairs(BM.order) do
        if (BM.base ~= nil or k == "land") and (not BM.tabs[k].debug or HN.debug) then
            local name = T("tab_" .. k)
            local on = BM.tab == k
            local bare = tight and not on -- (its name is in the card: a tab that grows under the mouse pushes the others about)
            local w = bare and math.floor(L.f * 2.3) or width(name, MID) + math.floor(L.f * 2.9)
            local c = S.fill
            if on then ui:drawRect(x, 0, w, L.tabH, 1, S.line[1], S.line[2], S.line[3])
            else
                ui:drawRect(x, 3, w, L.tabH - 3, 0.90, c[1], c[2], c[3])
                if over == "tab" and n == k then ui:drawRect(x, 3, w, L.tabH - 3, 0.16, S.line[1], S.line[2], S.line[3]) end
            end
            local col = on and ink or S.text
            local s = math.floor(L.f * 1.1)
            pic(ui, icon(k), x + math.floor(L.f * 0.6), math.floor((L.tabH - s) / 2), s, s, 1, col)
            if not bare then ui:drawText(name, x + math.floor(L.f * 2.1), math.floor((L.tabH - L.f) / 2), col[1], col[2], col[3], 1, MID) end
            BM.tabAt[#BM.tabAt + 1] = { x, w, k }
            x = x + w + 2
        end
    end
    -- what there is to build with, at the right of them
    BM.matAt, BM.matTip = {}, nil
    if BM.base ~= nil and #BM.mats > 0 then
        local s, w = L.f + 4, L.pad
        for i = 1, #BM.mats do local e = BM.mats[i] if e.vw == nil then e.vw = width(e.v, MID) end e.w = s + 5 + e.vw + math.floor(L.f * 0.7) end
        local many = 0
        for i = 1, #BM.mats do if x + 10 + w + BM.mats[i].w <= L.w then w, many = w + BM.mats[i].w, i end end
        local mx = L.w - w
        local c = S.fill
        if many > 0 then ui:drawRect(mx, 3, w, L.tabH - 3, 0.90, c[1], c[2], c[3]) end
        mx = mx + L.pad
        for i = 1, many do
            local e = BM.mats[i]
            pic(ui, e.tex, mx, math.floor((L.tabH - s) / 2) + 1, s, s, e.n > 0 and 1 or 0.6)
            Style.text(ui, S, e.n > 0 and S.text or RED, e.v, mx + s + 5, math.floor((L.tabH - L.f) / 2) + 1, MID)
            BM.matAt[i] = { mx, e.w }
            mx = mx + e.w
        end
        if over == "mat" then BM.matTip = BM.mats[n] end
    end
    local y0 = L.tabH
    back(ui, S, 0, y0, L.w, L.h, true)
    paintBase(ui, y0, over)
    -- kinds
    local ty = y0 + L.pad
    local gx, cols = grid()
    if BM.kindList ~= nil then
        local field = BM.tabs[BM.tab].kindKey or "kind"
        for i = 1, #BM.kindList do
            local k, y = BM.kindList[i], ty + (i - 1) * L.kindH
            if BM[field] == k then ui:drawRect(L.kindX, y, L.kindW, L.kindH - 1, S.line[4], S.line[1], S.line[2], S.line[3])
            elseif over == "kind" and n == i then ui:drawRect(L.kindX, y, L.kindW, L.kindH - 1, 0.12, S.line[1], S.line[2], S.line[3]) end
            local c = BM[field] == k and ink or S.text
            ui:drawText(T(BM.kindWord .. k), L.kindX + math.floor(L.f * 0.5), y + 2, c[1], c[2], c[3], 1, MID)
        end
    end
    -- the pictures
    local t = BM.tool
    local sel = HN.Pad ~= nil and HN.Pad.on() and t == nil and (BM.sel or 1) or nil
    local head = BM.headed and L.head or 0
    local th = L.rowH - L.gap - head
    local rows = BM.shownRows
    for r = BM.top + 1, BM.top + rows do
        if BM.heads[r] ~= nil then Style.text(ui, S, S.dim, BM.heads[r], gx, ty + (r - 1 - BM.top) * L.rowH, SMALL) end
    end
    if BM.list ~= nil then BM.paintList(ui, gx, ty, cols * (L.tile + L.gap) - L.gap, over, n, sel) end
    for i = 1, BM.list == nil and #BM.tiles or 0 do
        local q = BM.tiles[i]
        if q.r > BM.top and q.r <= BM.top + rows then
            paintTile(ui, q, gx + q.c * (L.tile + L.gap), ty + (q.r - 1 - BM.top) * L.rowH + head, th, t ~= nil and t.pic == q.key or t == nil and q.on == true, over == "tile" and n == i or sel == i)
        end
    end
    if BM.none ~= nil then Style.text(ui, S, S.dim, BM.none, gx, ty + L.f, MID) end
    if BM.own ~= nil then
        local oy = ty + rows * L.rowH
        BM.ownAt = { gx, oy, cols * (L.tile + L.gap) - L.gap, y0 + L.h - L.pad - oy }
        HN.tryOnce("basemode.own." .. BM.tab, BM.own, ui, BM.ownAt[1], BM.ownAt[2], BM.ownAt[3], BM.ownAt[4], over == "own")
    end
    -- more of them: a thin bar at the side
    if BM.own == nil and BM.nRows > rows then
        local h = L.rows * L.rowH - L.gap
        local bh, bx = math.max(12, math.floor(h * rows / BM.nRows)), L.gridX + L.gridW + math.floor(L.pad / 2)
        ui:drawRect(bx, ty, 3, h, 0.10, 1, 1, 1)
        ui:drawRect(bx, ty + math.floor((h - bh) * BM.top / (BM.nRows - rows)), 3, bh, 0.75, S.line[1], S.line[2], S.line[3])
    end
    -- the card: of the mark on the plan, the picture pointed at, or the one in the hand
    local q = over == "tile" and BM.tiles[n] or sel ~= nil and BM.tiles[sel] or nil
    local mark = BM.planHot ~= nil and BM.zone(BM.planHot.p) or nil
    if mark ~= nil then for i = 1, #BM.tiles do if BM.tiles[i].key == (mark.s or mark.k) then q = BM.tiles[i] end end end
    local other = over == "tab" and n ~= BM.tab or over == "kind" or over == "floor" or over == "column" or BM.help ~= nil
    if q == nil and not other then for i = 1, #BM.tiles do if t ~= nil and BM.tiles[i].key == t.pic or t == nil and BM.tiles[i].on == true then q = BM.tiles[i] end end end
    ui:drawRect(L.cardX - L.pad, ty, 1, L.h - L.pad * 2, 0.16, S.line[1], S.line[2], S.line[3])
    if BM.light == nil and q ~= nil then BM.light = q.light end
    local foot = y0 + L.h - L.pad - L.s - 5
    local y = ty
    if mark ~= nil and q == nil then
        Style.text(ui, S, S.text, cut(BM.planHot.p.n or T("zone_" .. (mark.s or mark.k)), BIG, L.cardW), L.cardX, y, BIG)
        Style.text(ui, S, S.dim, cut(T("about_mark"), SMALL, L.cardW), L.cardX, y + getTextManager():getFontHeight(BIG) + 4, SMALL)
    elseif BM.matTip ~= nil then
        Style.text(ui, S, S.text, cut(BM.matTip.name, BIG, L.cardW), L.cardX, y, BIG)
        Style.text(ui, S, S.dim, cut(T("about_mat"), SMALL, L.cardW), L.cardX, y + getTextManager():getFontHeight(BIG) + 4, SMALL)
    elseif q ~= nil then
        if BM.cardOf ~= q then BM.cardOf, BM.cardIs = q, card(q) end
        local c = BM.cardIs
        if c.title ~= nil then Style.text(ui, S, S.text, c.title, L.cardX, y, BIG) y = y + getTextManager():getFontHeight(BIG) + 4 end
        for i = 1, #c.lines do
            local e = c.lines[i]
            local h = e.name ~= nil and L.f + 7 or L.s + 2
            if y + h > foot - 4 then break end
            if e.name ~= nil then
                ui:drawRect(L.cardX, y, L.cardW - L.pad, 1, 0.10, S.line[1], S.line[2], S.line[3])
                pic(ui, e.tex, L.cardX, y + 3, L.f + 2, L.f + 2)
                Style.text(ui, S, S.text, e.name, L.cardX + (e.tex ~= nil and L.f + 9 or 0), y + 3, MID)
                Style.text(ui, S, e.bad and RED or S.text, e.v, L.cardX + L.cardW - L.pad - e.vw, y + 3, MID)
            else Style.text(ui, S, e.bad and RED or S.dim, e.text, L.cardX, y, SMALL) end
            y = y + h
        end
    else -- (what the open tab is for, or the one pointed at, or what is pointed at anywhere else)
        local k, a, b = tabAbout(over, n)
        if BM.tabCard == nil or BM.tabCard.k ~= k or BM.tabCard.S ~= S or BM.tabCard.w ~= L.cardW then
            BM.tabCard = card({ card = function(c) c.title(a) c.line(b) end })
            BM.tabCard.k, BM.tabCard.S, BM.tabCard.w = k, S, L.cardW
        end
        Style.text(ui, S, S.text, BM.tabCard.title, L.cardX, y, BIG)
        y = y + getTextManager():getFontHeight(BIG) + 4
        for i = 1, #BM.tabCard.lines do Style.text(ui, S, S.dim, BM.tabCard.lines[i].text, L.cardX, y + (i - 1) * (L.s + 2), SMALL) end
    end
    BM.showFace(ui, q ~= nil and q.who or nil, L.cardX + L.cardW - L.pad - math.floor(L.f * 4.6), foot - math.floor(L.f * 5.4), math.floor(L.f * 4.6), math.floor(L.f * 5.2), y)
    -- the keys that count now
    local keys, kx = BM.keys(), L.cardX
    for i = 1, #keys do
        local k, w = keys[i], nil
        w = width(k[1], SMALL)
        if kx + w + 12 + width(k[2], SMALL) > L.w then break end
        ui:drawRect(kx, foot, w + 8, L.s + 4, 0.92, S.line[1], S.line[2], S.line[3])
        ui:drawText(k[1], kx + 4, foot + 2, ink[1], ink[2], ink[3], 1, SMALL)
        Style.text(ui, S, S.dim, k[2], kx + w + 13, foot + 2, SMALL)
        kx = kx + w + 13 + width(k[2], SMALL) + math.floor(L.f * 0.6)
    end
    if BM.world ~= nil then HN.tryOnce("basemode.world", BM.world) end
end

-- Top middle: what to do with what is in your hand. Gone with it.
function BM.hintOf()
    local t = BM.tool
    if t == nil then return nil end
    local name, k = nil, t.pic
    for i = 1, #BM.tiles do if BM.tiles[i].key == t.pic then name = BM.tiles[i].name end end
    if t.hint ~= nil then return name or t.name, T(t.hint) end
    if t.turns ~= nil then return name or t.name, T(#t.turns > 1 and "hint_turn" or "hint_build") end
    for i = 1, #BM.ZONES do
        local z = BM.ZONES[i]
        if (z.s or z.k) == k then return name or T("zone_" .. k), T(z.k == "store" and "hint_store" or z.k == "wood" and "hint_wood" or z.room and "hint_room" or "hint_" .. z.k) end
    end
    if BM.tab == "people" then return name, T("hint_assign") end
    return name, T("hint_" .. k)
end
local function paintBar(ui)
    local S, L = BM.S, BM.L
    local name, hint = nil, nil
    if S ~= nil then name, hint = BM.hintOf() end
    if hint == nil then return ui:put(0, -60, 10, 10) end
    name = name or ""
    local nw, hw = name ~= "" and width(name, MID) + L.f or 0, width(hint, SMALL)
    local w, h = nw + hw + L.f * 2, L.f + math.floor(L.f * 0.9)
    ui:put(math.floor((getCore():getScreenWidth() - w) / 2), 42, w, h)
    back(ui, S, 0, 0, w, h, true)
    if nw > 0 then ui:drawText(name, L.f, math.floor((h - L.f) / 2), S.text[1], S.text[2], S.text[3], 1, MID) end
    Style.text(ui, S, S.dim, hint, L.f + nw, math.floor((h - L.s) / 2), SMALL)
end

-- Top right: what is wrong. What is dangerous comes first, with a bright edge.
local function paintWarn(ui)
    local S, L = BM.S, BM.L
    BM.help = nil
    if S == nil or #(BM.warn or {}) == 0 then return ui:put(0, -50, 10, 10) end
    local w, rh = 0, L.f + math.floor(L.f * 0.8)
    for i = 1, #BM.warn do w = math.max(w, width(BM.warn[i].text, MID)) end
    w = w + L.f * 3
    ui:put(getCore():getScreenWidth() - w - 16, 14, w, #BM.warn * (rh + 4))
    local over = ui:isMouseOver() and math.floor(ui:getMouseY() / (rh + 4)) + 1 or nil
    for i = 1, #BM.warn do
        local e, y = BM.warn[i], (i - 1) * (rh + 4)
        if over == i and e.help ~= nil then BM.help = { e.text, T("fix_" .. e.help) } end
        back(ui, S, 0, y, w, rh, false)
        if e.hot then ui:drawRect(0, y, 4, rh, 1, S.rowHot[1], S.rowHot[2], S.rowHot[3]) end
        if over == i then
            ui:drawRect(0, y, w, rh, 0.10, 1, 1, 1)
            if e.at ~= nil then BM.light = e.at end
        end
        pic(ui, icon(e.hot and "bell" or "warn"), math.floor(L.f * 0.6), y + math.floor((rh - L.f) / 2), L.f, L.f, 1, S.text)
        Style.text(ui, S, S.text, e.text, math.floor(L.f * 2), y + math.floor((rh - L.f) / 2), MID)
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
    if BM.tool ~= nil and BM.tool.map ~= nil then return BM.tool.map(a) end
    return a
end
local function overUs() for _, u in ipairs(BM.parts or {}) do if u:isMouseOver() then return true end end return false end
local function light(a, z, c, al) addAreaHighlightForPlayer(0, a[1], a[2], a[3] + 1, a[4] + 1, z, c[1], c[2], c[3], al) end

function BM.world()
    local p = me()
    local z = math.floor(p:getZ())
    local b = BM.base
    if b ~= nil then
        local pulls = BM.tool ~= nil and BM.tool.pulls
        for i = 1, #b.areas do
            local a = b.areas[i]
            light(a, z, a.k == "yard" and BM.YARD or BM.LAND, 0.14)
            if pulls then for _, q in ipairs({ { a[1], a[2] }, { a[3], a[2] }, { a[1], a[4] }, { a[3], a[4] } }) do light({ q[1], q[2], q[1], q[2] }, z, a.k == "yard" and BM.YARD or BM.LAND, 0.85) end end
        end
        for i = 1, b.parts ~= nil and #b.parts or 0 do
            local q = b.parts[i]
            if q.z == z then
                if q.pts ~= nil then for j = 1, #q.pts do light({ q.pts[j][1], q.pts[j][2], q.pts[j][1], q.pts[j][2] }, z, BM.colour(q), 0.65) end
                else light({ q.x, q.y, q.x2 or q.x, q.y2 or q.y }, z, BM.colour(q), q.x2 ~= nil and 0.22 or 0.65) end
            end
        end
    end
    if BM.prop ~= nil then
        local al, p = 0.42 + 0.10 * math.sin(getTimestampMs() / 420), BM.prop
        if p.land ~= nil and not p.noLand then light(p.land, z, BM.YARD, 0.18) end
        for i = 1, #p.marks do
            local m = p.marks[i]
            if not m.no and m.z == z then
                local c = BM.colour(m)
                if m.rects ~= nil then for k = 1, #m.rects do light(m.rects[k], z, c, al * 0.6) end else light({ m.x, m.y, m.x, m.y }, z, c, al + 0.25) end
            end
        end
    end
    if BM.light ~= nil then
        local al = 0.5 + 0.12 * math.sin(getTimestampMs() / 420)
        for i = 1, math.min(40, #BM.light) do local q = BM.light[i] light({ q.x, q.y, q.x2 or q.x, q.y2 or q.y }, q.z, { 1, 1, 1 }, al) end
    end
    local t = BM.tool
    if t == nil then return end
    BM.tip = nil
    if overUs() and BM.x1 == nil and BM.padX == nil then Ghost.cursor = nil return end
    local a = area()
    local why = (t.one or t.live or t.pulls or t.hover or BM.x1 ~= nil) and t.check ~= nil and t.check(a) or nil
    if t.show ~= nil then t.show(a) end
    light(a, z, why ~= nil and BM.NO or t.tint or BM.LAND, t.live and 0.16 or t.soft and 0.40 or (t.one or BM.x1 == nil) and 0.75 or 0.45)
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
    if t.map ~= nil then area() end -- (what is under the pointer now is what is taken hold of)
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
    local t = { pic = "m:" .. m.key, turns = m.turns, turn = 1, live = true, one = true, good = 0, hint = #m.turns > 1 and "hint_whole" or "hint_whole1" }
    function t.spread(a)
        local sum = a[6] .. "," .. a[7] .. "," .. a[5] .. "," .. t.turn .. "," .. Ghost.n .. "," .. Base.n
        if t.sum ~= sum then
            t.sum, t.good, t.why = sum, 0, nil
            t.x, t.y, t.to = a[6], a[7], nil
            local rule = nil
            if BM.copy ~= nil then t.x, t.y, t.to, rule = BM.copy.snap(m, m.turns[t.turn], a[6], a[7], a[5]) end -- (v0.3.48: onto its neighbour)
            t.list = HN.Module.spread(m.faces[m.turns[t.turn]], t.x, t.y, a[5])
            for i = 1, #t.list do
                local e = t.list[i]
                local why = Ghost.no(e.thing, e.f, e.x, e.y, e.z)
                -- (a wall of it on a frame of it: that is no trouble)
                if why == "frame" or why == "doorway" or why == "ground" and e.z > a[5] then why = nil end
                if why == nil and Work.baseOf(e.thing.id, e.f, e.x, e.y) ~= BM.id then why = "outside" end
                e.bad = why ~= nil and why ~= "there" and why ~= "planned"
                if e.bad then t.why = why else t.good = t.good + 1 end
            end
            if t.why == nil then t.why = rule end
        end
        Ghost.cursor = t.list
        return t.list
    end
    -- (all of it has to go there: half a room is no room)
    t.check = function(a) t.spread(a) return t.why end
    t.say = function() return t.to ~= nil and T("tip_joins", t.to) or m.name end
    t.done = function(a)
        t.spread(a)
        local n, set = HN.Module.plan(key(), m.faces[m.turns[t.turn]], t.x, t.y, a[5])
        if n > 0 and HN.Points ~= nil then HN.Points.placed(BM.id, m, m.turns[t.turn], t.x, t.y, a[5], set) end
        t.sum = nil
        return true
    end
    BM.take(t)
end
function BM.setPart(k, s)
    BM.take({ pic = s or k, one = true, tint = BM.colour({ k = k, s = s }), check = function(a) return Base.noPart(BM.id, k, a[1], a[2], a[5], s) end,
        done = function(a) local set = Base.set(BM.id, k, a[1], a[2], a[5], s) return Base.most(k, s) > 1 or not set end })
end
-- The post or patrol on this square, or nil.
function BM.postAt(x, y, z)
    for _, p in ipairs(Base.parts(BM.base, "post")) do if p.z == z and p.x == x and p.y == y then return p end end
    for _, p in ipairs(Base.parts(BM.base, "patrol")) do for i = 1, #p.pts do if p.z == z and p.pts[i][1] == x and p.pts[i][2] == y then return p end end end
    return nil
end
function BM.tagPost()
    BM.take({ pic = "tag", one = true, tint = BM.colour({ k = "post" }), check = function(a) return BM.postAt(a[1], a[2], a[5]) == nil and "nopost" or nil end, done = function(a)
        local id, p, core = BM.id, BM.postAt(a[1], a[2], a[5]), getCore()
        local box = ISTextBox:new(core:getScreenWidth() / 2 - 160, core:getScreenHeight() / 2 - 70, 320, 140, T("ask_tag"), p.n or "", nil, function(_, button)
            if button.internal == "OK" then Base.tag(id, p, button.parent.entry:getText()) end
        end, 0)
        box:initialise()
        box:addToUIManager()
    end })
end
-- A room: a click takes the room it is in, a drag what is drawn. A click on one takes it away.
function BM.setRoom(k)
    local t = { pic = k, soft = true, hover = true, tint = BM.colour({ k = k }) }
    t.map = function(a)
        t.rects = nil
        t.old = (BM.x1 == nil or a[1] == a[3] and a[2] == a[4]) and Base.roomAt(BM.base, k, a[6], a[7], a[5]) or nil
        if a[1] ~= a[3] or a[2] ~= a[4] or t.old ~= nil or k == "wood" then return a end
        local sq = getCell():getGridSquare(a[1], a[2], a[5])
        local room = sq ~= nil and sq:getRoom() or nil
        local rs = room ~= nil and room:getRoomDef():getRects() or nil
        if rs == nil then return a end
        local x1, y1, x2, y2 = nil, nil, nil, nil
        t.rects = {}
        for i = 0, rs:size() - 1 do
            local r = rs:get(i)
            local q = { r:getX(), r:getY(), r:getX() + r:getW() - 1, r:getY() + r:getH() - 1 }
            t.rects[i + 1] = q
            x1, y1, x2, y2 = math.min(x1 or q[1], q[1]), math.min(y1 or q[2], q[2]), math.max(x2 or q[3], q[3]), math.max(y2 or q[4], q[4])
        end
        return { x1, y1, x2, y2, a[5], a[6], a[7] }
    end
    t.check = function(a)
        if t.old ~= nil then return nil end
        if t.rects ~= nil then
            for i = 1, #t.rects do
                local why = Base.noRoom(BM.id, k, t.rects[i], a[5])
                if why ~= nil and not (why == "small" and #t.rects > 1) then return why end
            end
            return nil
        end
        if BM.x1 == nil then return nil end
        return Base.noRoom(BM.id, k, a, a[5])
    end
    t.say = function(a) if t.old ~= nil then return T("tip_away") end return t.rects ~= nil and T("tip_room") or BM.x1 ~= nil and (a[3] - a[1] + 1) .. " x " .. (a[4] - a[2] + 1) or T("tip_drag") end
    t.done = function(a)
        if t.old ~= nil then Base.dropRoom(BM.id, t.old.g) return true end
        local l = t.rects or { { a[1], a[2], a[3], a[4] } }
        table.sort(l, function(p, q) return (p[3] - p[1] + 1) * (p[4] - p[2] + 1) > (q[3] - q[1] + 1) * (q[4] - q[2] + 1) end)
        Base.setRoom(BM.id, k, l, a[5])
        return true
    end
    BM.take(t)
end
-- A patrol: one spot after the other. A click on a spot of one there is, with none begun: away with it.
function BM.setPatrol()
    local t = { pic = "patrol", one = true, tint = BM.colour({ k = "patrol" }) }
    t.check = function(a)
        t.old = t.p == nil and BM.postAt(a[1], a[2], a[5]) or nil
        if t.old ~= nil and t.old.pts == nil then t.old = nil end
        if t.old ~= nil then return nil end
        if Base.at(a[1], a[2]) ~= BM.id then return "outside" end
        local sq = getCell():getGridSquare(a[1], a[2], a[5])
        if sq == nil or not HN.Body.isStandable(sq) then return "blocked" end
        return t.p == nil and #Base.parts(BM.base, "patrol") >= Base.most("patrol") and "enough" or t.p ~= nil and (t.p.z ~= a[5] and "floor" or #t.p.pts >= Base.POINTS and "enough") or nil
    end
    t.say = function() return t.old ~= nil and T("tip_away") or T(t.p == nil and "tip_first" or "tip_next") end
    t.done = function(a)
        if t.old ~= nil then Base.dropPart(BM.id, t.old) else t.p = Base.walkTo(BM.id, t.p, a[1], a[2], a[5]) or t.p end
        return true
    end
    BM.take(t)
end
function BM.assign(rec)
    BM.take({ pic = rec.id, one = true, check = function(a) return BM.postAt(a[1], a[2], a[5]) == nil and "nopost" or nil end, tint = BM.colour({ k = "post" }),
        done = function(a)
            local p = BM.postAt(a[1], a[2], a[5])
            local was = p.by
            for _, q in ipairs(Watch.posts(BM.base)) do if q.by == rec.id then q.by = nil end end
            p.by = was ~= rec.id and rec.id or nil
            Base.touch(BM.id)
        end })
end
-- Land drawn. id: more of this base (k: "yard" or main); nil: a new base.
function BM.draw(id, k)
    BM.take({ pic = id == nil and "draw" or k or "more", tint = k == "yard" and BM.YARD or nil, check = function(a) return Base.no(a, id) end, done = function(a)
        if id ~= nil then Base.add(id, { a[1], a[2], a[3], a[4] }, k) else BM.id = Base.found(key(), { a[1], a[2], a[3], a[4] }, nil, (a[1] + a[3]) / 2, (a[2] + a[4]) / 2, nil) BM.tab = "build" end
    end })
end
-- An edge or a corner of the land, pulled to where it should be. It stays in the hand.
function BM.resize()
    local t = { pic = "size", pulls = true }
    t.map = function(a)
        if BM.x1 == nil then t.grab = Base.edgeAt(BM.id, a[6], a[7], 1) end
        local g = t.grab
        local p = g ~= nil and BM.base.areas[g.i] or nil
        if p == nil then return a end
        local q = BM.x1 == nil and { g.x and p[g.x] or p[1], g.y and p[g.y] or p[2], g.x and p[g.x] or p[3], g.y and p[g.y] or p[4] } or { p[1], p[2], p[3], p[4] }
        if BM.x1 ~= nil then
            if g.x then q[g.x] = a[6] end
            if g.y then q[g.y] = a[7] end
            q = Base.rect(q[1], q[2], q[3], q[4])
        end
        q[5], q[6], q[7] = a[5], a[6], a[7]
        return q
    end
    t.check = function(a) if t.grab == nil then return "noedge" end return BM.x1 ~= nil and Base.no(a, BM.id, t.grab.i) or nil end
    t.say = function(a) if BM.x1 ~= nil then return (a[3] - a[1] + 1) .. " x " .. (a[4] - a[2] + 1) end return t.grab ~= nil and T("tip_pull") or nil end
    t.done = function(a) if t.grab ~= nil then Base.size(BM.id, t.grab.i, a) end return true end
    BM.take(t)
end
-- A piece of land taken off again.
function BM.takeOff()
    local t = { pic = "off", one = true, soft = true, tint = BM.NO }
    t.map = function(a)
        t.i = Base.pieceAt(BM.id, a[6], a[7])
        local p = t.i ~= nil and BM.base.areas[t.i] or nil
        return p ~= nil and { p[1], p[2], p[3], p[4], a[5], a[6], a[7] } or a
    end
    t.check = function() return t.i == nil and "nopiece" or Base.noDrop(BM.id, t.i) end
    t.done = function() Base.drop(BM.id, t.i) end
    BM.take(t)
end
function BM.takeAway()
    BM.take({ pic = "away", tint = BM.NO, done = function(a)
        local l = {}
        for pid, p in pairs(Ghost.all()) do if p.who == key() and p.x >= a[1] and p.x <= a[3] + 1 and p.y >= a[2] and p.y <= a[4] + 1 and p.z == a[5] then l[#l + 1] = pid end end
        for i = 1, #l do HN.Setup.unwished(Ghost.get(l[i])) Ghost.drop(l[i]) end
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
function Dock:onMouseDown(x, y)
    self.down = true
    local tab = BM.tabs[BM.tab]
    if tab ~= nil and tab.press ~= nil and BM.L ~= nil and x ~= nil and dockAt(x, y) == "own" then HN.tryOnce("basemode.press", tab.press, x - BM.ownAt[1], y - BM.ownAt[2]) end
    return true
end
function Dock:onMouseUp(x, y)
    local down = self.down
    self.down = nil
    if BM.tabs[BM.tab] ~= nil and BM.tabs[BM.tab].release ~= nil then HN.tryOnce("basemode.release", BM.tabs[BM.tab].release) end
    if BM.x1 ~= nil then BM.x1, BM.y1 = nil, nil return true end
    if not down then return true end
    local what, n = dockAt(x, y)
    if what == "tab" then BM.go(n)
    elseif what == "kind" then
        BM.pickKind(n)
    elseif what == "tile" then BM.click(n)
    elseif what == "column" then BM.sortBy(BM.list[n].k)
    elseif what == "floor" then BM.nextFloor() end
    return true
end
function Dock:onMouseWheel(del)
    if BM.L == nil then return true end
    local tab = BM.tabs[BM.tab]
    if tab.wheel ~= nil then HN.tryOnce("basemode.wheel", tab.wheel, del > 0 and 1 or -1) return true end
    BM.top = math.max(0, math.min(BM.nRows - BM.shownRows, BM.top + (del > 0 and 1 or -1) * (BM.list ~= nil and 3 or 1)))
    return true
end
function BM.down() if BM.on and BM.padX == nil then press() end end
function Dock:onMouseUpOutside() self.down = nil if BM.tabs[BM.tab] ~= nil and BM.tabs[BM.tab].release ~= nil then BM.tabs[BM.tab].release() end if BM.on and BM.tool ~= nil and not BM.tool.one and BM.padX == nil then BM.finish() end end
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
-- With a controller: LB, RB the tabs; Y the kinds; the pad the pictures, or the mark on the ground; A, B.
function Dock:onJoypadDown(b)
    if b == Joypad.LBumper or b == Joypad.RBumper then
        local at = 1
        for i, k in ipairs(BM.order) do if k == BM.tab then at = i end end
        local by = b == Joypad.RBumper and 1 or -1
        for i = 1, #BM.order do -- (the next one that is there)
            local k = BM.order[HN.mod(at - 1 + by * i, #BM.order) + 1]
            if not BM.tabs[k].debug or HN.debug then BM.go(k) break end
        end
    elseif b == Joypad.BButton then if BM.tool ~= nil then BM.put() else BM.close() end
    elseif b == Joypad.XButton then if BM.list ~= nil and BM.tool == nil then BM.sortBy(nil) else BM.turn(1) end
    elseif b == Joypad.YButton and BM.kindList ~= nil then -- (the next kind of thing, or the next work for whoever is picked)
        local tab, at = BM.tabs[BM.tab], 0
        for i = 1, #BM.kindList do if BM.kindList[i] == BM[tab.kindKey or "kind"] then at = i end end
        BM.pickKind(HN.mod(at, #BM.kindList) + 1)
        HN.tryOnce("basemode.fill", BM.fill)
    elseif b == Joypad.AButton then
        if BM.tool == nil and BM.tabs[BM.tab].padA ~= nil then HN.tryOnce("basemode.padA", BM.tabs[BM.tab].padA) elseif BM.tool == nil then BM.click(BM.sel or 1) elseif BM.tool.one or BM.x1 ~= nil then BM.finish() else press() end
    end
end
local function move(dx, dy)
    if BM.padX ~= nil then BM.padX, BM.padY = BM.padX + dx, BM.padY + dy return end
    if BM.tabs[BM.tab].padMove ~= nil then HN.tryOnce("basemode.padMove", BM.tabs[BM.tab].padMove, dx, dy) return end
    local at = math.max(1, math.min(#BM.tiles, (BM.sel or 1) + dx))
    if dy ~= 0 and BM.tiles[at] ~= nil then -- (the one below or above, or the last of that row)
        local r, c, to = BM.tiles[at].r + dy, BM.tiles[at].c, nil
        for i = 1, #BM.tiles do local q = BM.tiles[i] if q.r == r and q.c <= c then to = i end end
        at = to or at
    end
    BM.sel = at
    if BM.list ~= nil then BM.top = math.max(0, math.min(at - 1, math.max(at - BM.shownRows, BM.top))) return end
    BM.top = math.max(0, math.min(BM.nRows - BM.shownRows, (BM.tiles[at] ~= nil and BM.tiles[at].r or 1) - 1))
end
function Dock:onJoypadDirUp() move(0, -1) end
function Dock:onJoypadDirDown() move(0, 1) end
function Dock:onJoypadDirLeft() move(-1, 0) end
function Dock:onJoypadDirRight() move(1, 0) end

function BM.pickKind(n)
    local tab = BM.tabs[BM.tab]
    if tab.pickKind ~= nil then HN.tryOnce("basemode.kind", tab.pickKind, BM.kindList[n]) else BM[tab.kindKey or "kind"], BM.top, BM.sel = BM.kindList[n], 0, 1 end
    BM.filledAt = 0
end
function BM.turn(by)
    local t = BM.tool
    if t ~= nil and t.turns ~= nil then t.turn, t.sum = HN.mod(t.turn - 1 + by, #t.turns) + 1, nil end
end
function BM.go(tab)
    if BM.tabs[tab] == nil or BM.tabs[tab].debug and not HN.debug or BM.base == nil and tab ~= "land" then return end
    BM.put()
    BM.person, BM.prop = nil, nil
    if BM.copy ~= nil then BM.copy.stop() end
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
        BM.parts = { BM.dock, make(Panel, "warn", paintWarn), make(Panel, "bar", paintBar) }
        BM.tipBox = make(Panel, "tip", paintTip)
    end
    BM.on, BM.top, BM.filledAt, BM.L, BM.id, BM.floor, BM.help, BM.tabCard, BM.prop = true, 0, 0, nil, nil, nil, nil, nil, nil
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
    if BM.copy ~= nil then BM.copy.stop() end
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
Events.OnGameStart.Add(function() wide, wideN, said = {}, 0, {} BM.guard() BM.close() BM.parts, BM.id, BM.building, BM.told, BM.face, BM.faceOf, BM.person = nil, nil, false, {}, nil, nil, nil end)

return BM
