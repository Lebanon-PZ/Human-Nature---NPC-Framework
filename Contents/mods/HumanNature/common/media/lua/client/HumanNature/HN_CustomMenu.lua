require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Custom"
require "HumanNature/HN_SetupMenu"
require "ISUI/ISPanel"
require "ISUI/ISTextEntryBox"
require "ISUI/ISUI3DModel"

local HN = HumanNature
local Custom, Wardrobe, Traits, Past, Setup = HN.Custom, HN.Wardrobe, HN.Traits, HN.Past, HN.SetupMenu

local Menu = {}
HN.CustomMenu = Menu

local BACK, WELL, CARD = { 0.172, 0.134, 0.110 }, { 0.118, 0.090, 0.074 }, { 0.250, 0.200, 0.166 }
local CTL, LIFT, WALL = { 0.348, 0.282, 0.234 }, { 0.460, 0.378, 0.314 }, { 0.372, 0.272, 0.200 }
local CREAM, DIM, PAPER = { 0.968, 0.930, 0.862 }, { 0.780, 0.702, 0.610 }, { 0.962, 0.918, 0.828 }
local INK, MUD = { 0.170, 0.122, 0.088 }, { 0.420, 0.318, 0.236 }
local EMBER, HOT, GLOW = { 0.930, 0.520, 0.220 }, { 0.980, 0.610, 0.300 }, { 1.000, 0.760, 0.480 }
local GOOD, BAD, WARN = { 0.620, 0.740, 0.450 }, { 0.880, 0.480, 0.360 }, { 1.000, 0.680, 0.460 }
local WHITE, BLACK = { 1, 1, 1 }, { 0, 0, 0 }
local floor, max, min = math.floor, math.max, math.min
local function T(k, a, b)
    if b ~= nil then return getText("IGUI_HNB_own_" .. k, a, b) end
    if a ~= nil then return getText("IGUI_HNB_own_" .. k, a) end
    return getText("IGUI_HNB_own_" .. k)
end
local function I(n) return string.format("%d", floor(n)) end
local function signed(n) return (n > 0 and "+" or "") .. I(n) end

Menu.PARTS = { "who", "look", "traits", "past" }
Menu.BOXES = { "first", "last", "town", "lostname", "usedto", "keepsake", "someday", "ownwords", "search" }
Menu.FREE = { -20, 60 }
Menu.LESS = 4
Menu.DRAG = 6
Menu.COLOR = { hair = Wardrobe.HAIR, cloth = Wardrobe.CLOTH }

local Screen = ISPanel:derive("HNCustomScreen")
Menu.Screen = Screen

function Menu.lists()
    if not Traits.ready or #Traits.profs == 0 then
        local ok, why = pcall(Traits.readLists)
        if not ok then HN.log("the lists of traits and jobs could not be read on the main menu: " .. tostring(why)) end
        Menu.seen = nil
    end
    if Traits.ready and not Menu.seen then
        Menu.seen = true
        local function pictures(all, byId)
            for i = 0, all:size() - 1 do
                local def = all:get(i)
                local t = byId[tostring(def:getType())]
                if t ~= nil then t.tex = def:getTexture() end
            end
        end
        HN.tryOnce("custom.pic.trait", function() pictures(CharacterTraitDefinition.getTraits(), Traits.byId) end)
        HN.tryOnce("custom.pic.job", function() pictures(CharacterProfessionDefinition.getProfessions(), Traits.profById) end)
    end
    return Traits.ready and #Traits.profs > 0
end
function Screen:dirty() self.L = nil end
function Screen:touch(about)
    self.changed, self.sure, self.about, self.note = true, nil, about or self.about, nil
    self.lines = Custom.preview(self.p, self.turn)
    self:dirty()
end
function Screen:show(p)
    self.shown = p
    if self.fig == nil then return end
    local d = p ~= nil and Wardrobe.known(p) and Wardrobe.desc(p) or nil
    self.figOn = d ~= nil and pcall(function() self.fig:setSurvivorDesc(d) end)
end
Menu.WAYS = { "S", "SE", "E", "NE", "N", "NW", "W", "SW" }
function Screen:turnTo(by)
    self.way = HN.mod((self.way or 1) - 1 + by, 8) + 1
    if self.fig ~= nil then pcall(function() self.fig:setDirection(IsoDirections[Menu.WAYS[self.way]]) end) end
end
function Screen:edit(e, p, isNew)
    self.view, self.e, self.p, self.changed, self.sure, self.note, self.about, self.turn = "form", e, p, isNew == true, nil, nil, nil, 0
    self.part, self.pick, self.top = self.part or "who", nil, 0
    self.badText = {}
    if not Wardrobe.known(p) or p.sex == nil then HN.tryOnce("wardrobe.roll", Wardrobe.roll, p) end
    for i = 1, #Menu.BOXES do local k = Menu.BOXES[i] if k ~= "search" then self:fill(k, p[k] or "") end end
    self.lines = Custom.preview(p, 0)
    self:show(p)
    self:dirty()
end
function Screen:fill(k, text) self.boxes[k]:setText(text) self.was[k] = text end
function Screen:create()
    local e = { people = { { traits = {}, other = {} } }, other = {} }
    self.part = "who"
    self:edit(e, e.people[1])
end
function Screen:surprise()
    local f = Custom.form()
    local p = Custom.surprise(f.free, f.pen)
    if self.view == "form" then
        p.other = self.p.other
        self.e.people[1] = p
        self:edit(self.e, p, true)
    else
        self.part = "who"
        self:edit({ people = { p }, other = {} }, p, true)
    end
end
function Screen:typed()
    for i = 1, #Menu.BOXES do
        local k = Menu.BOXES[i]
        if self.boxes[k].shown then
            local text = self.boxes[k]:getText() or ""
            if text ~= self.was[k] then
                self.was[k] = text
                if k == "search" then self.find, self.top = string.lower(text), 0 self.rowsOf = nil self:dirty()
                else
                    local s, why = Custom.clean(k, text)
                    self.p[k] = s
                    self.badText[k] = why ~= "empty" and why or nil
                    self:touch(k)
                    if self.badText[k] ~= nil then self.note = T("bad_" .. why, I(Custom.MOST[k])) end
                end
            end
        end
    end
end
function Screen:set(k, v)
    if k == "sex" then
        if self.p.sex == v then return end
        self.p.sex = v
        HN.tryOnce("wardrobe.roll", Wardrobe.roll, self.p, true)
        self:show(self.p)
    else self.p[k] = v end
    self:touch(k)
end
function Screen:world(k, by)
    local f = Custom.form()
    if k == "less" then self.less = max(0, min(40, (self.less or Menu.LESS) + by)) return self:dirty() end
    if k == "free" then f.free = max(Menu.FREE[1], min(Menu.FREE[2], f.free + by)) else f.pen = HN.mod(f.pen - 1 + by, 4) + 1 end
    self.formChanged = true
    self:dirty()
end
function Screen:dice(k)
    local v
    if k == "town" then v = Past.TOWNS[ZombRand(#Past.TOWNS) + 1]
    elseif k == "first" then v = HN.Names.first(self.p.sex == "f")
    elseif k == "last" then v = HN.Names.last()
    elseif k == "lostname" then v = HN.Names.first(ZombRand(2) == 0)
    else
        local l = {}
        for one in string.gmatch(T("eg_" .. k), "[^/]+") do l[#l + 1] = Custom.clean(k, one) end
        for _ = 1, 8 do v = l[ZombRand(#l) + 1] if v ~= self.p[k] then break end end
    end
    self.p[k] = Custom.clean(k, v)
    self.badText[k] = nil
    self:fill(k, self.p[k] or "")
    self:touch(k)
end
function Screen:sum()
    local f = Custom.form()
    local prof = Custom.job(self.p)
    local any = prof == nil
    if any then prof = { id = "", name = "", cost = 0, grants = {}, boosts = {} } end
    local pk, no = Traits.choose(prof, self.p.traits)
    return pk, no, Traits.over(pk, f.free, f.pen), any
end
function Screen:toggle(id)
    local l = self.p.traits
    for i = 1, #l do if l[i] == id then table.remove(l, i) return self:touch("job") end end
    l[#l + 1] = id
    self:touch("job")
end
function Screen:goods()
    local good, bad = {}, {}
    for i = 1, #self.p.traits do
        local id = self.p.traits[i]
        local t = Traits.byId[id]
        local l = t ~= nil and t.cost > 0 and good or bad
        l[#l + 1] = { t = t, id = id, i = i }
    end
    return good, bad
end
function Screen:moveTo(k, n)
    local l, g = self.p.traits, self:goods()
    n = max(1, min(#g, n))
    if g[k] == nil or n == k then return false end
    local ids = {}
    for i = 1, #g do ids[i] = g[i].id end
    table.insert(ids, n, table.remove(ids, k))
    for i = 1, #g do l[g[i].i] = ids[i] end
    self:touch("job")
    return true
end
function Screen:setJob(prof)
    self.p.job, self.p.jobname = prof ~= nil and prof.id or nil, prof ~= nil and Custom.clean("jobname", prof.name) or nil
    if prof ~= nil then
        local pk = Traits.choose(prof, {})
        local keep = {}
        for i = 1, #self.p.traits do
            local id = self.p.traits[i]
            local t = Traits.byId[id]
            if not pk.taken[id] and (t == nil or Traits.fits(pk, t, 1000)) then keep[#keep + 1] = id end
        end
        self.p.traits = keep
    end
    self.pick, self.top = nil, 0
    self:touch("job")
end
function Screen:looks() self:show(self.p) self.changed, self.sure, self.note = true, nil, nil self:dirty() end
function Screen:wear(slot, t)
    local e = t ~= nil and Wardrobe.take(t) or nil
    if t ~= nil and e == nil then return end
    local was = self.p.wear
    Wardrobe.put(self.p, slot, e)
    local m = Wardrobe.missing(self.p.wear)
    if m == "legs" and e == nil then self.p.wear = was self.note = T("bare") return self:dirty() end
    Wardrobe.decent(self.p)
    self:looks()
end
function Screen:save()
    for i = 1, #Menu.BOXES do
        local k = Menu.BOXES[i]
        if self.badText[k] ~= nil then self.note = T("bad_" .. self.badText[k], I(Custom.MOST[k])) return self:dirty() end
    end
    local _, _, left = self:sum()
    if left < 0 and Traits.ready then self.note, self.part, self.pick = T("over", I(-left)), "traits", nil return self:dirty() end
    local isNew = self.e.id == nil
    if not Custom.save(self.e) then self.note = T("nokeep") return self:dirty() end
    local room = true
    if isNew then room = Custom.switch(self.e.id, true) end
    self.looked = self.e.id
    self:toList(not room and T("full") or nil)
end
function Screen:toList(note)
    self.view, self.e, self.p, self.top, self.rowsOf, self.note, self.sure, self.changed, self.pick = "list", nil, nil, 0, nil, note, nil, false, nil
    if self.formChanged then self.formChanged = nil Custom.saveOn() end
    self:lookAt(self.looked)
    self:dirty()
end
function Screen:lookAt(id)
    local rows, r = self:rows(), nil
    for i = 1, #rows do if rows[i].id == id then r = rows[i] end end
    r = r or rows[1]
    if r ~= nil and self.looked == r.id and self.shown == r.p then return end
    self.looked, self.lookedRow = r ~= nil and r.id or nil, r
    self.lines = r ~= nil and Custom.preview(r.p, 0) or {}
    self:show(r ~= nil and r.p or nil)
    self:dirty()
end
function Screen:back()
    if self.view == "form" then
        if self.pick ~= nil then self.pick, self.top = nil, 0 return self:dirty() end
        if self.changed and self.sure ~= "leave" then self.sure, self.note = "leave", T("leave") return self:dirty() end
        if self.e.id ~= nil then Custom.all()[self.e.id] = Custom.read(self.e.id) or self.e end
        return self:toList()
    end
    Menu.close()
end

local function width(font, s) return getTextManager():MeasureStringX(font, s) end
local function cut(text, font, w)
    if width(font, text) <= w then return text end
    while string.len(text) > 1 and width(font, text .. "...") > w do text = string.sub(text, 1, string.len(text) - 1) end
    return text .. "..."
end
local function wrap(text, font, w)
    local out, now = {}, ""
    for word in string.gmatch(text, "%S+") do
        local try = now == "" and word or now .. " " .. word
        if now ~= "" and width(font, try) > w then out[#out + 1] = now now = word else now = try end
    end
    if now ~= "" then out[#out + 1] = now end
    return out
end
local function put(L, t, x, y, w, h, c, a, more)
    local q = more or {}
    q.t, q.x, q.y, q.w, q.h, q.c, q.a = t, x, y, w, h, c, a or 1
    L.items[#L.items + 1] = q
    return q
end
local function text(L, x, y, s, c, font, w, more)
    local q = more or {}
    q.t, q.x, q.y, q.text, q.c, q.font = "text", x, y, w ~= nil and cut(s, font, w) or s, c or CREAM, font
    L.items[#L.items + 1] = q
    return q
end
local function box(L, x, y, w, h, c, a, more) return put(L, "box", x, y, w, h, c, a, more) end
local function img(L, tex, x, y, d, c, more) local q = put(L, "img", x, y, d, d, c or CREAM, 1, more) q.tex = tex return q end
local function card(L, x, y, w, h, head)
    local q = put(L, "card", x, y, w, h, CARD, 1, { r = L.r, shadow = true })
    local p = L.u * 2
    if head == nil then return x + p, y + p, w - p * 2, q end
    text(L, x + p, y + p - 2, head, CREAM, L.F.mid, w - p * 2)
    return x + p, y + p + L.m + L.u, w - p * 2, q
end
local function hit(L, id, x, y, w, h, fn, more)
    local q = more or {}
    q.id, q.x, q.y, q.w, q.h, q.fn = id, x, y, w, h, fn
    L.hits[#L.hits + 1] = q
    return q
end
local function button(L, id, x, y, w, h, s, fn, how)
    local q = how or {}
    q.font = q.font or L.F.small
    local r = q.right ~= nil and width(q.font, q.right) + L.u or 0
    local i = q.icon ~= nil and floor(h * 0.68) + L.u or 0
    q.pic = i > 0 and i - L.u or 0
    q.t, q.id, q.x, q.y, q.w, q.h, q.r = "btn", id, x, y, w, h, q.r or min(L.r, floor(h / 2))
    q.text = s ~= "" and cut(s, q.font, w - 8 - r - i - (q.left and L.u * 2 or 0)) or ""
    L.items[#L.items + 1] = q
    if fn ~= nil then return hit(L, id, x, y, w, h, fn, { by = q.by, row = q.row, drag = q.drag }) end
end
local function zone(L, row, x, y, w, h) L.zones[#L.zones + 1] = { x = x, y = y, w = w, h = h, row = row } end
local function label(L, x, y, s, w) text(L, x, y, s, DIM, L.F.small, w) return y + L.s + 5 end
local function choices(L, id, x, y, w, opts, now, fn)
    local cx, h, gap = x, L.rh, floor(L.u * 0.6)
    for i = 1, #opts do
        local o = opts[i]
        local bw = min(w, width(L.F.small, o[2]) + L.u * 3)
        if cx > x and cx + bw > x + w then cx, y = x, y + h + gap end
        button(L, id .. (o[1] or "chance"), cx, y, bw, h, o[2], function() fn(o[1]) end, { on = now == o[1], r = floor(h / 2) })
        cx = cx + bw + gap
    end
    return y + h, cx - gap - x
end
local function arrow(L, id, x, y, h, left, fn, how)
    how = how or {}
    how.icon, how.r = left and "left" or "right", floor(h / 2)
    button(L, id, x, y, h, h, "", fn, how)
end
local function stepper(L, id, x, y, w, word, by)
    local h = L.rh
    put(L, "card", x, y, w, h, WELL, 1, { r = floor(h / 2) })
    arrow(L, id .. "-", x, y, h, true, function() by(-1) end)
    text(L, x + floor(w / 2), y + floor((h - L.s) / 2), cut(word, L.F.small, w - h * 2 - 6), CREAM, L.F.small, nil, { mid = true })
    arrow(L, id .. "+", x + w - h, y, h, false, function() by(1) end, { by = by })
end
function Screen:entry(L, k, x, y, w, noDice)
    local b, h = self.boxes[k], L.rh
    L.boxes[k] = true
    put(L, "card", x, y, w, h, self.badText[k] ~= nil and BAD or WELL, 1, { r = min(L.r, floor(h / 2)) })
    if self.badText[k] ~= nil then put(L, "card", x + 2, y + 2, w - 4, h - 4, WELL, 1, { r = min(L.r, floor(h / 2)) - 1 }) end
    b:setX(x + 5) b:setY(y + 1) b:setWidth(w - 10 - (noDice and 0 or h)) b:setHeight(h - 2)
    if noDice then return end
    zone(L, "in" .. k, x, y, w, h)
    local d = floor(h * 0.6)
    img(L, "dice", x + w - h + floor((h - d) / 2), y + floor((h - d) / 2), d, DIM, { hot = "dice" .. k, row = "in" .. k })
    hit(L, "dice" .. k, x + w - h, y, h, h, function() self:dice(k) end, { row = "in" .. k })
end
function Screen:window(L, n, y, low, h, x)
    L.fit = max(1, floor((low - y) / h))
    self.many = n
    self.top = max(0, min(self.top, n - L.fit))
    if n > L.fit then
        local all = L.fit * h - 4
        put(L, "card", x, y, 5, all, WELL, 1, { r = 2 })
        local d = max(16, floor(all * L.fit / n))
        put(L, "card", x, y + floor((all - d) * self.top / (n - L.fit)), 5, d, DIM, 1, { r = 2 })
    end
end
local pics = {}
local function pic(kind, id, fn)
    local k = kind .. id
    if pics[k] == nil then
        pics[k] = HN.tryOnce("custom.pic." .. kind, fn) or false
    end
    return pics[k] or nil
end
local function itemPic(t) return pic("item", t, function() local i = instanceItem(t) return i ~= nil and i:getTex() or nil end) end

function Screen:layout()
    local tm, sw, sh = getTextManager(), self.width, self.height
    local F = { huge = UIFont.Title or UIFont.Large, big = UIFont.NewLarge or UIFont.Large, mid = UIFont.NewMedium or UIFont.Medium, small = UIFont.NewSmall or UIFont.Small }
    local one = tm:getFontHeight(F.small)
    if sh < one * 42 or sw < one * 74 then F = { huge = F.big, big = F.mid, mid = F.small, small = F.small } end
    local s, m, b = tm:getFontHeight(F.small), tm:getFontHeight(F.mid), tm:getFontHeight(F.big)
    if tm:getFontHeight(F.huge) > s * 3 or tm:getFontHeight(F.huge) < b then F.huge = F.big end
    local t = tm:getFontHeight(F.huge)
    local L = { F = F, s = s, m = m, b = b, t = t, items = {}, hits = {}, zones = {}, boxes = {}, r = floor(s * 0.55) }
    local roomy = sh >= s * 58 and sw >= s * 96
    local tight = min(sh - 16, s * 52) < s * 42
    L.u, L.rh = floor(s * (roomy and 0.75 or tight and 0.45 or 0.6)), floor(s * (roomy and 2.1 or tight and 1.6 or 1.75))
    local P, u = floor(s * (tight and 0.9 or 1.4)), L.u
    L.w, L.h = min(sw - 16, s * (roomy and 100 or 86)), min(sh - 16, s * (roomy and 60 or 52))
    L.x, L.y = floor((sw - L.w) / 2), floor((sh - L.h) / 2)
    L.figW = floor(L.w * (tight and 0.21 or 0.26))
    L.ix, L.iw = L.x + L.figW + P * 2 + u, L.w - L.figW - P * 3 - u
    L.low = L.y + L.h - P
    L.footY = L.low - floor(s * 2.2)
    local fig = { x = L.x + P, y = L.y + P, w = L.figW, h = L.h - P * 2 }
    L.fig = fig
    put(L, "card", fig.x, fig.y, fig.w, fig.h, WALL, 1, { r = L.r, shadow = true })
    local dy, dh = fig.y + floor(fig.h * 0.5), fig.h - floor(fig.h * 0.5) - L.r
    put(L, "img", fig.x, dy, fig.w, dh, BLACK, 0.45, { tex = "dark" })
    put(L, "img", fig.x, dy + dh, L.r, L.r, BLACK, 0.45, { tex = "bl" })
    put(L, "img", fig.x + fig.w - L.r, dy + dh, L.r, L.r, BLACK, 0.45, { tex = "br" })
    box(L, fig.x + L.r, dy + dh, fig.w - L.r * 2, L.r, BLACK, 0.45)
    local g = floor(fig.w * 1.0)
    put(L, "img", fig.x, fig.y + floor(fig.h * 0.40 - g * 0.62), g, floor(g * 1.24), GLOW, 0.60, { tex = "glow" })
    local fh, who = fig.h - L.rh - u * 2, self.shown
    if self.view == "list" and self.lines[1] ~= nil then
        local l = wrap("\"" .. self.lines[1].text .. "\"", F.small, fig.w - u * 5)
        local n = min(4, #l)
        local ch = n * s + u * 2
        fh = fh - ch
        put(L, "card", fig.x + u, fig.y + fh, fig.w - u * 2, ch, PAPER, 1, { r = L.r })
        for i = 1, n do text(L, fig.x + u * 2.5, fig.y + fh + u + (i - 1) * s, l[i], INK, F.small) end
    end
    put(L, "img", fig.x + floor(fig.w * 0.16), fig.y + fh - floor(s * 1.7), floor(fig.w * 0.68), floor(s * 2), BLACK, 0.55, { tex = "glow" })
    if who ~= nil then
        local r = L.rh
        arrow(L, "turnl", fig.x + floor(fig.w / 2) - r - u, fig.y + fig.h - r - u, r, true, function() self:turnTo(-1) end)
        arrow(L, "turnr", fig.x + floor(fig.w / 2) + u, fig.y + fig.h - r - u, r, false, function() self:turnTo(1) end)
    end
    local y = L.y + P
    if self.view == "list" then
        text(L, L.ix, y, T("title"), CREAM, F.huge)
        local n = T("count", I(Custom.count()), I(HN.Spawn.MOST))
        local nw = width(F.small, n) + u * 3
        put(L, "card", L.ix + L.iw - nw, y + floor((t - L.rh) / 2), nw, L.rh, CARD, 1, { r = floor(L.rh / 2) })
        text(L, L.ix + L.iw - nw + floor(u * 1.5), y + floor((t - s) / 2), n, CREAM, F.small)
        y = y + t + 2
        text(L, L.ix, y, T("sub"), DIM, F.small, L.iw)
        y = y + s + u * 2
    else
        if tight then
            local n = cut(self:nameOf(self.p), F.huge, floor(L.iw * 0.6))
            text(L, L.ix, y, n, CREAM, F.huge)
            text(L, L.ix + width(F.huge, n) + u * 2, y + floor((t - m) * 0.7), self:about1(self.p), DIM, F.mid, L.iw - width(F.huge, n) - u * 2)
            y = self:speech(L, y + t + 4)
        else
            text(L, L.ix, y, self:nameOf(self.p), CREAM, F.huge, L.iw)
            y = y + t + 2
            text(L, L.ix, y, self:about1(self.p), DIM, F.mid, L.iw)
            y = self:speech(L, y + m + u)
        end
    end
    L.top = y
    self[self.view .. "View"](self, L)
    if self.note ~= nil then
        local l = wrap(self.note, F.small, L.noteW)
        local n = min(3, #l)
        for i = 1, n do text(L, L.ix, L.footY + floor((L.low - L.footY - s * n) / 2) + (i - 1) * s, l[i], WARN, F.small) end
    end
    for i = 1, #Menu.BOXES do
        local k = Menu.BOXES[i]
        local bx, yes = self.boxes[k], L.boxes[k] == true
        if bx.shown ~= yes then
            if not yes and bx:isFocused() then bx:unfocus() end
            bx.shown = yes bx:setVisible(yes)
        end
    end
    if self.fig ~= nil then
        self.fig:setX(fig.x) self.fig:setY(fig.y + u) self.fig:setWidth(fig.w) self.fig:setHeight(fh - u)
        self.fig:setVisible(self.figOn == true)
    end
    if who ~= nil and not self.figOn then
        img(L, "who", fig.x + floor(fig.w * 0.25), fig.y + floor(fh / 2 - fig.w * 0.3), floor(fig.w * 0.5), DIM)
        text(L, fig.x + floor(fig.w / 2), fig.y + floor(fh / 2 + fig.w * 0.3), cut(T(Wardrobe.known(who) and "nofig" or "anylook"), F.small, fig.w - 8), DIM, F.small, nil, { mid = true })
    end
    self.L = L
    return L
end
function Screen:nameOf(p)
    if p.first == nil and p.last == nil then return T("anyname") end
    return (p.first or "...") .. " " .. (p.last or "...")
end
function Screen:jobOf(p) return p.job ~= nil and Traits.profById[p.job] ~= nil and Traits.profById[p.job].name or p.jobname or p.job ~= nil and Traits.short(p.job) or T("anyjob") end
function Screen:about1(p)
    local s = self:jobOf(p)
    if p.town ~= nil then s = T("from", s, p.town) end
    return s
end
function Screen:speech(L, y)
    local F, line, u = L.F, nil, L.u
    for i = 1, #self.lines do if self.lines[i].about == self.about then line = self.lines[i] end end
    line = line or self.lines[1]
    local bw = width(F.small, T("another")) + u * 3
    local w = L.iw - u * 5 - bw
    local l = line ~= nil and wrap("\"" .. line.text .. "\"", F.big, w) or wrap(T("silent"), F.mid, L.iw - u * 5)
    local font, fh = line ~= nil and F.big or F.mid, line ~= nil and L.b or L.m
    if line ~= nil and #l > 1 then l, font, fh = wrap("\"" .. line.text .. "\"", F.mid, w), F.mid, L.m end
    local n = min(2, #l)
    local h = max(L.b + u * 2, 2 * L.m + u * 2)
    put(L, "card", L.ix, y, L.iw, h, PAPER, 1, { r = L.r, shadow = true })
    put(L, "img", L.ix - u * 2 + 1, y + floor(h / 2) - u, u * 2, u * 2, PAPER, 1, { tex = "tail" })
    for i = 1, n do text(L, L.ix + u * 2, y + floor((h - n * fh) / 2) + (i - 1) * fh, i == 2 and #l > 2 and l[i] .. "..." or l[i], line ~= nil and INK or MUD, font) end
    if line ~= nil then
        self.saying = line.text
        button(L, "another", L.ix + L.iw - bw - u, y + floor((h - L.rh) / 2), bw, L.rh, T("another"), function() self.turn = self.turn + 1 self.about = line.about self.lines = Custom.preview(self.p, self.turn) self:dirty() end, { onPaper = true })
    end
    return y + h + u * 2
end
function Screen:foot(L, list)
    local x, h = L.ix + L.iw, L.low - L.footY
    for i = 1, #list do
        local q = list[i]
        local w = width(L.F.mid, T(q[1])) + L.u * 5 + (q[4] ~= nil and floor(h * 0.68) + L.u or 0)
        x = x - w
        button(L, q[5] or q[1], x, L.footY, w, h, T(q[1]), q[2], { main = q[3], font = L.F.mid, icon = q[4] })
        x = x - L.u
    end
    L.noteW = x - L.ix - L.u
end

function Screen:rows()
    if self.rowsOf ~= nil then return self.rowsOf end
    local out = {}
    for id, e in pairs(Custom.all()) do
        local p = e.people[1]
        local name, job = self:nameOf(p), self:jobOf(p)
        if #e.people > 1 then name = name .. " +" .. I(#e.people - 1) end
        local all = string.lower(name .. " " .. job .. " " .. (p.town or ""))
        if self.find == nil or self.find == "" or string.find(all, self.find, 1, true) ~= nil then out[#out + 1] = { id = id, e = e, p = p, name = name, job = job, town = p.town or "" } end
    end
    table.sort(out, function(x, y) if x.name ~= y.name then return x.name < y.name end return x.id < y.id end)
    self.rowsOf = out
    return out
end
function Screen:traitsOf(p)
    local l = {}
    for i = 1, #p.traits do l[i] = Traits.byId[p.traits[i]] ~= nil and Traits.byId[p.traits[i]].name or Traits.short(p.traits[i]) end
    return table.concat(l, ", ")
end
function Screen:listView(L)
    local F, rh, u, y = L.F, L.rh, L.u, L.top
    local rows = self:rows()
    local sw = L.s * 20
    self:entry(L, "search", L.ix, y, sw, true)
    img(L, "media/ui/HumanNature/search.png", L.ix + sw - rh + floor(rh * 0.2), y + floor(rh * 0.2), floor(rh * 0.6), DIM)
    self.boxes.search:setWidth(sw - 10 - rh)
    if self.find == nil or self.find == "" then text(L, L.ix + u + 4, y + floor((rh - L.s) / 2), T("search"), DIM, F.small) end
    local off, on = width(F.small, T("alloff")) + u * 3, width(F.small, T("allon")) + u * 3
    if #rows > 0 then
        button(L, "alloff", L.ix + L.iw - off, y, off, rh, T("alloff"), function() self:every(false) end, { r = floor(rh / 2) })
        button(L, "allon", L.ix + L.iw - off - on - u, y, on, rh, T("allon"), function() self:every(true) end, { r = floor(rh / 2) })
    end
    y = y + rh + u * 2
    local h = L.m + L.s + u * 3 + 6
    self:window(L, #rows, y, L.footY - u, h, L.ix + L.iw - 5)
    if #rows == 0 then
        local eh = L.footY - u * 2 - y
        put(L, "card", L.ix, y, L.iw, eh, CARD, 1, { r = L.r, shadow = true })
        local l = wrap(T(self.find ~= nil and self.find ~= "" and "nofind" or "none"), F.big, floor(L.iw * 0.7))
        local d = L.s * 4
        local y0 = y + floor((eh - d - u * 2 - #l * L.b) / 2)
        img(L, "who", L.ix + floor((L.iw - d) / 2), y0, d, EMBER)
        for i = 1, #l do text(L, L.ix + floor(L.iw / 2), y0 + d + u * 2 + (i - 1) * L.b, l[i], CREAM, F.big, nil, { mid = true }) end
    end
    local pw, ph = floor(L.s * 2.3), floor(L.s * 1.25)
    local w = L.iw - (#rows > L.fit and 5 + u or 0)
    for i = 1, min(L.fit, #rows - self.top) do
        local r = rows[self.top + i]
        local ry, isOn, id = y + (i - 1) * h, Custom.isOn(r.id), r.id
        local ch = h - 8
        local x, ink = L.ix + u * 2, self.looked == id
        local c1, c2 = isOn and CREAM or DIM, DIM
        zone(L, id, L.ix, ry, w, ch)
        put(L, "card", L.ix, ry, w, ch, ink and CTL or CARD, 1, { r = L.r, shadow = true })
        if ink then put(L, "card", L.ix, ry + L.r, 4, ch - L.r * 2, EMBER, 1, { r = 2 }) end
        L.items[#L.items + 1] = { t = "pill", id = "on" .. id, x = x, y = ry + floor((ch - ph) / 2), w = pw, h = ph, on = isOn }
        hit(L, "on" .. id, L.ix, ry, pw + u * 3, ch, function()
            self.note = nil
            if not Custom.switch(id, not isOn) then self.note = T("full") end
            self:dirty()
        end, { row = id })
        x = x + pw + u * 2
        local d = ch - u * 2
        put(L, "card", x, ry + u, d, d, WELL, 1, { r = floor(d / 2) })
        local tex, e = r.p.job ~= nil and Traits.profById[r.p.job] ~= nil and Traits.profById[r.p.job].tex or nil, floor(d * 0.7)
        img(L, tex or "who", x + floor((d - e) / 2), ry + u + floor((d - e) / 2), e, tex ~= nil and WHITE or DIM)
        x = x + d + u * 2
        local sure = self.sure == id
        local ends = L.ix + w - u * 1.5
        for _, k in ipairs({ "delete", "copy", "edit" }) do
            local word = T(k == "delete" and sure and "sure" or k)
            local bw = width(F.small, word) + u * 3
            ends = ends - bw
            button(L, k .. id, ends, ry + floor((ch - rh) / 2), bw, rh, word, function() self:act(k, r) end, { row = id, main = k == "delete" and sure, raised = true })
            ends = ends - 5
        end
        local col = L.ix + w - x
        local ty = ry + floor((ch - L.m - L.s - 2) / 2)
        text(L, x, ty, r.name, c1, F.mid, floor(col * 0.44))
        text(L, x, ty + L.m + 2, r.town ~= "" and T("from", r.job, r.town) or r.job, c2, F.small, floor(col * 0.44))
        local x2, w2 = x + floor(col * 0.47), floor(col * 0.53) - u * 2
        text(L, x2, ty + floor((L.m - L.s) / 2), T("ag2_" .. (r.p.ag or "chance")), r.p.ag == "sight" and WARN or c1, F.small, w2, { off = id })
        text(L, x2, ty + L.m + 2, self:traitsOf(r.p), c2, F.small, w2, { off = id })
        hit(L, "row" .. id, L.ix + pw + u * 3, ry, max(20, ends - L.ix - pw - u * 3), ch, function() self:act("edit", r) end, { row = id })
    end
    self:foot(L, { { "newone", function() self:create() end, true, "who" }, { "surprise", function() self:surprise() end, nil, "dice" }, { "done", function() self:back() end } })
end
function Screen:act(what, r)
    if what == "edit" then return self:edit(r.e, r.p) end
    if what == "copy" then
        local e = Custom.twin(r.e)
        e.id = nil
        e.people[1].first = nil
        self.part = "who"
        return self:edit(e, e.people[1], true)
    end
    if self.sure ~= r.id then self.sure = r.id return self:dirty() end
    self.sure = nil
    self.note = not Custom.drop(r.id) and T("nokeep") or nil
    self.rowsOf = nil
    self:lookAt(nil)
    self:dirty()
end
function Screen:every(yes)
    local rows, all = self:rows(), true
    for i = 1, #rows do if not Custom.switch(rows[i].id, yes, true) then all = false end end
    Custom.saveOn()
    self.note = not all and T("full") or nil
    self:dirty()
end

local ICON = { who = "who", look = "media/ui/HumanNature/base_clothes.png", traits = "star", past = "book" }
function Screen:formView(L)
    local F, u, y = L.F, L.u, L.top
    local h = floor(L.m + u * 1.6)
    local w = floor((L.iw - 8) / 4)
    put(L, "card", L.ix, y, L.iw, h + 8, WELL, 1, { r = L.r })
    for i = 1, #Menu.PARTS do
        local k = Menu.PARTS[i]
        button(L, "part" .. k, L.ix + 4 + (i - 1) * w, y + 4, w, h, T("part_" .. k), function() self.part, self.pick, self.top, self.note = k, nil, 0, nil self:dirty() end, { quiet = true, on = self.part == k, font = F.mid, icon = ICON[k] })
    end
    L.body, L.end_ = y + h + 8 + floor(u * 1.5), L.footY - floor(u * 1.5)
    self[(self.pick == "job" and "job" or self.part) .. "Part"](self, L, L.ix, L.body, L.iw, L.end_ - L.body)
    self:foot(L, { { "save", function() self:save() end, true }, { "surprise", function() self:surprise() end, nil, "dice" }, { self.pick ~= nil and "ready" or "back", function() self:back() end, nil, nil, "back" } })
end
local function options(k, chance)
    local out = {}
    if chance then out[1] = { nil, T("chance") } end
    for _, v in ipairs(Custom.CHOICES[k]) do out[#out + 1] = { v, T(k .. "_" .. v) } end
    return out
end

function Screen:whoPart(L, x0, y0, w0, h0)
    local u, p = L.u, self.p
    local gap = u * 2
    local function set(k) return function(v) self:set(k, v) end end
    local need = L.s + 5 + L.rh
    local air = max(u, min(floor(u * 2.6), floor((h0 - need * 4 - L.rh - u * 10) / 3)))
    local x, y, w, box1 = card(L, x0, y0, w0, 10)
    local col = floor((w - gap) / 2)
    label(L, x, y, T("f_first"), col)
    local y2 = label(L, x + col + gap, y, T("f_last"), col)
    self:entry(L, "first", x, y2, col)
    self:entry(L, "last", x + col + gap, y2, col)
    y = y + need + air
    y2 = label(L, x, y, T("f_sex"), col)
    choices(L, "sex", x, y2, col, options("sex"), p.sex, set("sex"))
    label(L, x + col + gap, y, T("f_job"), col)
    local prof = Traits.profById[p.job or ""]
    button(L, "job", x + col + gap, y2, col, L.rh, p.job ~= nil and self:jobOf(p) or T("chance"), function() self.pick, self.top = "job", 0 self:dirty() end, { left = true, icon = prof ~= nil and prof.tex or "who", right = prof ~= nil and prof.cost ~= 0 and T("points", signed(prof.cost)) or T("choose") })
    box1.h = y + need + u * 2 - y0
    y0 = y0 + box1.h + floor(u * 1.5)
    x, y, w, box1 = card(L, x0, y0, w0, 10)
    y = choices(L, "ag", x, label(L, x, y, T("f_ag"), w), w, options("ag", true), p.ag, set("ag")) + air
    y = choices(L, "voice", x, label(L, x, y, T("f_voice"), w), w, options("voice", true), p.voice, set("voice"))
    box1.h = y + u * 2 - y0
end
function Screen:jobPart(L, x0, y0, w0, h0)
    Menu.lists()
    local x, y, w = card(L, x0, y0, w0, h0, T("jobsub"))
    local h = L.rh + 6
    local l, all = { false }, {}
    for i = 1, #Traits.profs do all[i] = Traits.profs[i] end
    table.sort(all, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
    for i = 1, #all do l[#l + 1] = all[i] end
    local cols = w > L.s * 48 and 3 or 2
    local cw = floor((w - 10 - (cols - 1) * 6) / cols)
    self:window(L, math.ceil(#l / cols), y, y0 + h0 - L.u, h, x + w - 5)
    for i = 1, L.fit do
        for c = 1, cols do
            local q = l[(self.top + i - 1) * cols + c]
            if q ~= nil then
                button(L, "job" .. (q and q.id or "chance"), x + (c - 1) * (cw + 6), y + (i - 1) * h, cw, L.rh, q and q.name or T("chance"), function() self:setJob(q or nil) end,
                    { left = true, on = (q and q.id or nil) == self.p.job, right = q and signed(q.cost) or nil, icon = q and (q.tex or "who") or "dice" })
            end
        end
    end
end

local function swatch(L, id, x, y, d, c, on, fn)
    if on then put(L, "card", x - 4, y - 4, d + 8, d + 8, CREAM, 1, { r = floor(d / 2) + 4 }) put(L, "card", x - 2, y - 2, d + 4, d + 4, CARD, 1, { r = floor(d / 2) + 2 }) end
    put(L, "card", x, y, d, d, c, 1, { r = floor(d / 2), hot = id })
    hit(L, id, x, y, d, d, fn)
end
local SKIN = { { 0.86, 0.68, 0.56 }, { 0.78, 0.60, 0.46 }, { 0.66, 0.47, 0.34 }, { 0.48, 0.32, 0.23 }, { 0.32, 0.21, 0.16 } }
local function colors(L, id, x, y, w, list, now, fn)
    local d = L.rh - 6
    local cx = x + 4
    for i = 1, #list do
        local c = list[i]
        if cx + d + 4 > x + w then cx, y = x + 4, y + d + 9 end
        swatch(L, id .. I(i), cx, y + 3, d, { c[1] / 255, c[2] / 255, c[3] / 255 }, now ~= nil and now[1] == c[1] and now[2] == c[2] and now[3] == c[3], function() fn(c) end)
        cx = cx + d + 9
    end
    return y + L.rh
end
function Screen:lookPart(L, x0, y0, w0, h0)
    local u, p, F = L.u, self.p, L.F
    local gap = floor(u * 1.5)
    local lw = floor((w0 - gap) * 0.40)
    if p.skin == nil then
        local x, y, w = card(L, x0, y0, w0, h0)
        return text(L, x, y, T("nolook"), DIM, F.mid, w)
    end
    local x, y, w = card(L, x0 + lw + gap, y0, w0 - lw - gap, h0, T("f_wear"))
    local n = floor(#Wardrobe.SLOTS / 2)
    local h = min(floor(L.s * 2 + u * 3), floor((y0 + h0 - u - y) / n))
    local tw = floor((w - 8) / 2)
    for i = 1, #Wardrobe.SLOTS do
        local k = Wardrobe.SLOTS[i]
        local e = Wardrobe.at(p, k)
        local kind = e ~= nil and Wardrobe.kind(e.t) or nil
        local tx, ry, th = x + (i > n and tw + 8 or 0), y + HN.mod(i - 1, n) * h, h - 6
        local on = self.pick == k
        zone(L, "slot" .. k, tx, ry, tw, th)
        put(L, "card", tx, ry, tw, th, on and PAPER or e ~= nil and CTL or WELL, 1, { r = L.r, hot = "wear" .. k })
        local d = th - 8
        put(L, "card", tx + 4, ry + 4, d, d, on and CREAM or e ~= nil and CARD or CARD, e ~= nil and 1 or 0.5, { r = L.r - 2 })
        local tex = e ~= nil and itemPic(e.t) or nil
        local c = WHITE
        if e ~= nil and kind and kind.tint and e.vi.r ~= nil then c = { e.vi.r / 255, e.vi.g / 255, e.vi.l / 255 } end
        if tex ~= nil then img(L, tex, tx + 7, ry + 7, d - 6, c)
        elseif e ~= nil then img(L, ICON.look, tx + 9, ry + 9, d - 10, c == WHITE and DIM or c) end
        local wx = tx + d + 8 + u
        local ww = tw - (wx - tx) - u - (e ~= nil and floor(L.rh * 0.8) or 0)
        local name = e == nil and T("nothing") or kind and kind.name or T("notthere", (string.gsub(e.t, "^.-%.", "")))
        local ty = ry + floor((th - L.s * 2) / 2)
        if th >= L.s * 2 then
            text(L, wx, ty, T("slot_" .. k), on and MUD or DIM, F.small, ww)
            text(L, wx, ty + L.s, name, on and INK or e ~= nil and CREAM or DIM, F.small, ww)
        else text(L, wx, ry + floor((th - L.s) / 2), e ~= nil and name or T("slot_" .. k), on and INK or e ~= nil and CREAM or DIM, F.small, ww) end
        local xw = e ~= nil and L.rh or 0
        hit(L, "wear" .. k, tx, ry, tw - xw, th, function()
            self.pick, self.top = not on and k or nil, 0
            if self.pick ~= nil then self:findIn(Wardrobe.all()[k], e ~= nil and e.t or nil) end
            self:dirty()
        end, { row = "slot" .. k })
        if e ~= nil then button(L, "off" .. k, tx + tw - xw, ry, xw, th, "", function() self:wear(k, nil) end, { quiet = true, icon = "x", row = "slot" .. k, tint = on and INK or DIM, size = floor(L.s * 0.9) }) end
    end
    if self.pick == "hair" or self.pick == "beard" then return self:stylesOf(L, x0, y0, lw, h0) end
    if self.pick ~= nil then return self:clothesOf(L, x0, y0, lw, h0, self.pick) end
    x, y, w = card(L, x0, y0, lw, h0)
    local f, tone = p.sex == "f", tonumber(string.match(p.skin, "Body0(%d)"))
    local y1 = label(L, x, y, T("f_skin"), w)
    local d, cx = L.rh - 6, x + 4
    for i = 1, 5 do
        swatch(L, "skin" .. I(i), cx, y1 + 3, d, SKIN[i], tone == i, function()
            p.skin = (f and "FemaleBody0" or "MaleBody0") .. I(i) .. (string.find(p.skin, "a$") and "a" or "")
            self:looks()
        end)
        cx = cx + d + 9
    end
    if not f then
        local fur = string.find(p.skin, "a$") ~= nil
        local bw = min(x + w - cx - u, width(F.small, T("fur")) + u * 3)
        button(L, "fur", x + w - bw, y1, bw, L.rh, T("fur"), function() p.skin = fur and string.sub(p.skin, 1, -2) or p.skin .. "a" self:looks() end, { on = fur, r = floor(L.rh / 2) })
    end
    local d1, per = L.rh - 6, floor((w - 4) / (L.rh + 3))
    local lines = math.ceil(#Menu.COLOR.hair / per)
    local need = (f and 4 or 5) * (L.s + 5 + L.rh) + (lines - 1) * (d1 + 9)
    local air = max(4, min(u * 2, floor((h0 - u * 4 - need) / (f and 3 or 4))))
    y = y1 + L.rh + air
    local function style(what)
        y = label(L, x, y, T("f_" .. what), w)
        local l, at, h2 = Wardrobe.styles(what, f), 0, L.rh
        for i = 1, #l do if l[i].id == (p[what] or "") then at = i end end
        put(L, "card", x, y, w, h2, WELL, 1, { r = floor(h2 / 2) })
        arrow(L, what .. "-", x, y, h2, true, function() self:style(what, at, -1) end)
        button(L, what .. "list", x + h2, y, w - h2 * 2, h2, at > 0 and l[at].name ~= "" and l[at].name or p[what] ~= nil and p[what] ~= "" and p[what] or T("nothing"), function() self.pick, self.top = what, 0 self:findIn(l, p[what]) self:dirty() end, { quiet = true })
        arrow(L, what .. "+", x + w - h2, y, h2, false, function() self:style(what, at, 1) end, { by = function(dx) self:style(what, at, dx) end })
        y = y + h2 + air
    end
    style("hair")
    y = label(L, x, y, T("f_haircolor"), w)
    local r, g, b = Wardrobe.rgb(p.haircolor)
    y = colors(L, "haircolor", x, y, w, Menu.COLOR.hair, { r, g, b }, function(c) p.haircolor = c[1] .. " " .. c[2] .. " " .. c[3] self:looks() end) + air
    if not f then style("beard") end
    y = label(L, x, y, T("f_outfit"), w)
    local bw = floor((w - 8) / 3)
    for i, k in ipairs({ "job", "day", "road" }) do
        button(L, "outfit" .. k, x + (i - 1) * (bw + 4), y, bw, L.rh, T("outfit_" .. k), function() HN.tryOnce("wardrobe.clothe", Wardrobe.clothe, p, k) self:looks() end)
    end
end
function Screen:style(what, at, by)
    local l = Wardrobe.styles(what, self.p.sex == "f")
    if #l == 0 then return end
    self.p[what] = l[HN.mod(at - 1 + by, #l) + 1].id
    self:looks()
end
function Screen:findIn(l, id) for i = 1, #l do if (l[i].t or l[i].id) == id then self.top = max(0, i - 4) end end end
function Screen:stylesOf(L, x0, y0, w0, h0)
    local what, h = self.pick, L.rh + 4
    local l = Wardrobe.styles(what, self.p.sex == "f")
    local x, y, w = card(L, x0, y0, w0, h0, T("f_" .. what))
    self:window(L, #l, y, y0 + h0 - L.u, h, x + w - 5)
    for i = 1, min(L.fit, #l - self.top) do
        local q = l[self.top + i]
        button(L, "style" .. q.id, x, y + (i - 1) * h, w - 12, L.rh, q.name ~= "" and q.name or T("nothing"), function() self.p[what] = q.id self:looks() end, { left = true, on = (self.p[what] or "") == q.id })
    end
end
function Screen:clothesOf(L, x0, y0, w0, h0, slot)
    local u, p, h = L.u, self.p, L.rh + 4
    local e = Wardrobe.at(p, slot)
    local kind = e ~= nil and Wardrobe.kind(e.t) or false
    local x, y, w = card(L, x0, y0, w0, h0, T("slot_" .. slot))
    if kind and kind.tint then
        local v = e.vi
        y = colors(L, "cloth", x, y, w, Menu.COLOR.cloth, { v.r, v.g, v.l }, function(c) v.r, v.g, v.l = c[1], c[2], c[3] self:looks() end) + u
    end
    if kind and kind.n > 1 then
        local now = max(0, min(kind.n - 1, e.vi[kind.k] or 0))
        stepper(L, "pattern", x, y, w, T("pattern", I(now + 1), I(kind.n)), function(by) e.vi[kind.k] = HN.mod(now + by, kind.n) self:looks() end)
        y = y + L.rh + u
    end
    local l = Wardrobe.all()[slot]
    self:window(L, #l + 1, y, y0 + h0 - u, h, x + w - 5)
    for i = 1, min(L.fit, #l + 1 - self.top) do
        local q = l[self.top + i - 1]
        local ry = y + (i - 1) * h
        if q == nil then button(L, "takenone", x, ry, w - 12, L.rh, T("nothing"), function() self:wear(slot, nil) end, { left = true, on = e == nil, icon = "x" })
        else button(L, "take" .. q.t, x, ry, w - 12, L.rh, q.name, function() self:wear(slot, q.t) end, { left = true, on = e ~= nil and e.t == q.t, icon = itemPic(q.t) or ICON.look }) end
    end
end

local function byCost(a, b) if a.cost ~= b.cost then return math.abs(a.cost) < math.abs(b.cost) end return a.name < b.name end
function Screen:traitsPart(L, x0, y0, w0, h0)
    local u, p, F = L.u, self.p, L.F
    local ready = Menu.lists()
    if not ready then
        local x, y, w = card(L, x0, y0, w0, h0)
        for i, l in ipairs(wrap(T("nolists"), F.mid, w)) do text(L, x, y + (i - 1) * L.m, l, DIM, F.mid) end
        return
    end
    local fm = Custom.form()
    local pk, no, left, any = self:sum()
    local gap = floor(u * 1.5)
    local lw = floor((w0 - gap) * 0.46)
    local x, y, w = card(L, x0, y0, lw, h0)
    local spent = 0
    for i = 1, #pk.ids do local t = Traits.byId[pk.ids[i]] if t.cost > 0 then spent = spent + t.cost end end
    local all = spent + left
    text(L, x, y, T(left < 0 and "toomany" or any and "leftany" or left == 1 and "left1" or "left", I(math.abs(left))), left < 0 and WARN or CREAM, F.mid, w)
    y = y + L.m + 5
    put(L, "card", x, y, w, 8, WELL, 1, { r = 4 })
    local part = left <= 0 and spent > 0 and w or all > 0 and floor(w * spent / all) or 0
    if part >= 8 then put(L, "card", x, y, part, 8, left < 0 and BAD or GOOD, 1, { r = 4 }) end
    y = y + 8 + u
    local good, bad = self:goods()
    self.less = self.less or Menu.LESS
    local _, off, on = Traits.settle(pk.prof, p.traits, fm.free - self.less, fm.pen)
    local goes, clash = {}, {}
    for i = 1, #off do goes[off[i]] = true end
    for i = 1, #no do clash[no[i][1]] = true end
    text(L, x, y, T(#good > 0 and "theirs" or "noneyet"), DIM, F.small, w)
    y = y + L.s + 5
    local foot = y0 + h0 - u * 2 - L.rh - L.s - 6
    if #on > 0 then foot = foot - L.s - 2 end
    if #good == 0 then foot = y0 + h0 - u * 2 end
    local h = max(L.s + 4, min(L.rh + 4, floor((foot - y - u) / max(1, #good + #bad))))
    L.goodY, L.goodH, L.goodN = y, h, #good
    local function row(q, k)
        local id, ry, t, rh = q.id, y, q.t, h - 4
        local held = k ~= nil and self.held == id
        local ink = held and INK or nil
        zone(L, "mine" .. id, x, ry, w, rh)
        put(L, "card", x, ry, w, rh, held and PAPER or CTL, 1, { r = min(L.r, floor(rh / 2)), hot = "mine" .. id, shadow = held })
        local ty, tx = ry + floor((rh - L.s) / 2), x + floor(u * 0.6)
        local d = min(rh - 2, L.s + 4)
        if k ~= nil then img(L, "grip", tx, ry + floor((rh - d) / 2), d, held and MUD or DIM) end
        tx = tx + d + 2
        img(L, t ~= nil and t.tex or "star", tx, ry + floor((rh - d) / 2), d, t ~= nil and t.tex ~= nil and WHITE or k ~= nil and GOOD or BAD, { fade = goes[id] })
        tx = tx + d + u
        local cost = t ~= nil and signed(-t.cost) or "?"
        local cx = x + w - L.rh - width(F.small, "+00")
        local tag = goes[id] and T("goes") or clash[id] and T("clashes") or nil
        local tw = tag ~= nil and width(F.small, tag) + floor(u * 1.6) or 0
        text(L, tx, ty, t ~= nil and t.name or Traits.short(id), ink or goes[id] and DIM or CREAM, F.small, cx - tx - tw - u)
        if tag ~= nil then
            put(L, "card", cx - tw - u + 4, ry + floor((rh - L.s - 2) / 2), tw, L.s + 2, BAD, 1, { r = floor((L.s + 2) / 2) })
            text(L, cx - tw - u + 4 + floor(u * 0.8), ty, tag, INK, F.small)
        end
        text(L, cx, ty, cost, ink or k ~= nil and DIM or GOOD, F.small)
        hit(L, "mine" .. id, x, ry, w - L.rh, rh, function() if k ~= nil then self.held = self.held ~= id and self.pad ~= nil and id or nil self:dirty() end end, { row = "mine" .. id, drag = k })
        button(L, "drop" .. id, x + w - L.rh, ry, L.rh, rh, "", function() self.held = nil self:toggle(id) end, { quiet = true, icon = "x", row = "mine" .. id, tint = ink or DIM, size = floor(L.s * 0.9) })
        y = y + h
    end
    for i = 1, #good do row(good[i], i) end
    if #good > 0 and #bad > 0 then y = y + u end
    for i = 1, #bad do row(bad[i], nil) end
    if #good > 0 then
        local ly = y0 + h0 - u * 2 - L.rh
        if #on > 0 then
            local names = {}
            for i = 1, #on do names[i] = Traits.nameOf(on[i]) end
            text(L, x, ly - L.s * 2 - 8, T("adds", table.concat(names, ", ")), WARN, F.small, w)
        end
        text(L, x, ly - L.s - 5, T(#off == 0 and "allstay" or "less"), DIM, F.small, w)
        stepper(L, "less", x, ly, w, self.less == 0 and T("same") or T("fewer", I(self.less)), function(by) self:world("less", by) end)
    end
    x, y, w = card(L, x0 + lw + gap, y0, w0 - lw - gap, h0)
    local half = floor((w - gap) / 2)
    local y2 = label(L, x, y, T("f_free"), half)
    label(L, x + half + gap, y, T("f_pen"), half)
    stepper(L, "free", x, y2, half, signed(fm.free), function(by) self:world("free", by) end)
    stepper(L, "pen", x + half + gap, y2, half, T("pen_" .. I(fm.pen)), function(by) self:world("pen", by) end)
    y = y2 + L.rh + floor(u * 1.5)
    local aw = floor((w - 10 - 6) / 2)
    text(L, x, y, T("good"), GOOD, F.mid)
    text(L, x + aw + 6, y, T("bad"), BAD, F.mid)
    y = y + L.m + 5
    local G, B, picked, own = {}, {}, {}, {}
    for i = 1, #p.traits do picked[p.traits[i]] = true end
    for i = 1, #pk.prof.grants do own[pk.prof.grants[i]] = true end
    for i = 1, #Traits.list do
        local t = Traits.list[i]
        if not t.free and t.cost ~= 0 and not picked[t.id] then local l = t.cost > 0 and G or B l[#l + 1] = t end
    end
    table.sort(G, byCost)
    table.sort(B, byCost)
    local h2 = L.rh + 4
    self:window(L, max(#G, #B), y, y0 + h0 - u, h2, x + w - 5)
    for i = 1, L.fit do
        for c = 1, 2 do
            local t = (c == 1 and G or B)[self.top + i]
            if t ~= nil then
                local ok, why = true, nil
                if own[t.id] then ok, why = false, "own" else ok, why = Traits.fits(pk, t, fm.free, fm.pen) end
                button(L, "take" .. t.id, c == 1 and x or x + aw + 6, y + (i - 1) * h2, aw, L.rh, t.name, ok and function() self:toggle(t.id) end or function() self.note = T("why_" .. why) self:dirty() end,
                    { left = true, grey = not ok, right = signed(-t.cost), icon = t.tex or "star", tint = t.tex == nil and (c == 1 and GOOD or BAD) or nil })
            end
        end
    end
end

function Screen:pastPart(L, x0, y0, w0, h0)
    local u, p, F = L.u, self.p, L.F
    local function set(k) return function(v) self:set(k, v) end end
    local need = L.s + 5 + L.rh
    local step = L.rh + 6
    local hb = u * 4 + L.m + step * 4
    local air = max(4, min(floor(u * 2.6), floor((h0 - hb - floor(u * 1.5) - u * 4 - need * 3) / 2)))
    local x, y, w, box1 = card(L, x0, y0, w0, 10)
    local tw = min(L.s * 15, floor(w * 0.28))
    self:entry(L, "town", x, label(L, x, y, T("f_town"), tw), tw)
    local gx = x + tw + u * 2
    y = choices(L, "got", gx, label(L, gx, y, T("f_got"), w - tw - u * 2), w - tw - u * 2, options("got", true), p.got, set("got")) + air
    local named = p.lost ~= "nobody"
    local least = named and L.s * 9 + u * 2 or 0
    local y2 = label(L, x, y, T("f_lost"), w - least)
    local low, wide = choices(L, "lost", x, y2, w - least, options("lost", true), p.lost, set("lost"))
    if named then
        tw = low > y2 + L.rh and L.s * 9 or max(L.s * 9, min(L.s * 15, w - wide - u * 2))
        label(L, x + w - tw, y, T("f_lostname"), tw)
        self:entry(L, "lostname", x + w - tw, y2, tw)
    end
    y = low + air
    y = choices(L, "secret", x, label(L, x, y, T("f_secret"), w), w, options("secret", true), p.secret, set("secret"))
    box1.h = y + u * 2 - y0
    y0 = y0 + box1.h + floor(u * 1.5)
    x, y, w, box1 = card(L, x0, y0, w0, 10, T("blanks"))
    local nw = 0
    for _, k in ipairs(Custom.TYPED) do nw = max(nw, width(F.mid, T("f_" .. k)) + u * 2) end
    local cols = y + step * #Custom.TYPED > L.end_ and 2 or 1
    local cw = floor((w - (cols - 1) * u * 2) / cols)
    nw = min(nw, floor(cw * 0.45))
    for i, k in ipairs(Custom.TYPED) do
        local cx = x + HN.mod(i - 1, cols) * (cw + u * 2)
        text(L, cx, y + floor((L.rh - L.m) / 2), T("f_" .. k), CREAM, F.mid, nw - u)
        self:entry(L, k, cx + nw, y, cw - nw)
        if HN.mod(i, cols) == 0 then y = y + step end
    end
    box1.h = y - 6 + floor(u * 1.5) - y0
end

local tex = {}
local function own(n)
    if tex[n] == nil then tex[n] = getTexture(string.find(n, "/", 1, true) ~= nil and n or "media/ui/HumanNature/people_" .. n .. ".png") or false end
    return tex[n]
end
local function rect(ui, x, y, w, h, c, a) ui:drawRect(x, y, w, h, a, c[1], c[2], c[3]) end
local function pictureAt(ui, t, x, y, w, h, c, a, aspect)
    if type(t) == "string" then t = own(t) end
    if not t then return end
    if aspect then ui:drawTextureScaledAspect(t, x, y, w, h, a, c[1], c[2], c[3]) else ui:drawTextureScaled(t, x, y, w, h, a, c[1], c[2], c[3]) end
end
local function round(ui, x, y, w, h, r, c, a)
    r = min(r or 0, floor(w / 2), floor(h / 2))
    if r <= 1 or not own("tl") then return rect(ui, x, y, w, h, c, a) end
    pictureAt(ui, "tl", x, y, r, r, c, a) pictureAt(ui, "tr", x + w - r, y, r, r, c, a)
    pictureAt(ui, "bl", x, y + h - r, r, r, c, a) pictureAt(ui, "br", x + w - r, y + h - r, r, r, c, a)
    if w > r * 2 then rect(ui, x + r, y, w - r * 2, r, c, a) rect(ui, x + r, y + h - r, w - r * 2, r, c, a) end
    if h > r * 2 then rect(ui, x, y + r, w, h - r * 2, c, a) end
end
local function shade(ui, x, y, w, h, d, a)
    x, y, w, h = x + floor(d / 2), y + d, w - floor(d / 2) * 2, h - d - floor(d * 0.3)
    if h < 1 then return end
    pictureAt(ui, "stl", x - d, y - d, d, d, BLACK, a) pictureAt(ui, "str", x + w, y - d, d, d, BLACK, a)
    pictureAt(ui, "sbl", x - d, y + h, d, d, BLACK, a) pictureAt(ui, "sbr", x + w, y + h, d, d, BLACK, a)
    pictureAt(ui, "st", x, y - d, w, d, BLACK, a) pictureAt(ui, "sb", x, y + h, w, d, BLACK, a)
    pictureAt(ui, "sl", x - d, y, d, h, BLACK, a) pictureAt(ui, "sr", x + w, y, d, h, BLACK, a)
end
local function at(l, x, y) for i = 1, #l do local q = l[i] if x >= q.x and x < q.x + q.w and y >= q.y and y < q.y + q.h then return q end end return nil end
function Screen:over(x, y) return self.L ~= nil and at(self.L.hits, x, y) or nil end
function Screen:drawButton(L, q, over)
    local c = (q.main or q.on or q.onPaper) and INK or CREAM
    local r = q.r
    if q.main then round(self, q.x, q.y, q.w, q.h, r, over and HOT or EMBER, 1)
    elseif q.on then round(self, q.x, q.y, q.w, q.h, r, PAPER, 1)
    elseif q.onPaper then round(self, q.x, q.y, q.w, q.h, r, MUD, over and 0.30 or 0.14)
    elseif not q.quiet then round(self, q.x, q.y, q.w, q.h, r, q.raised and LIFT or CTL, q.grey and 0.35 or 1) end
    if over and not q.main and not q.onPaper then round(self, q.x, q.y, q.w, q.h, r, CREAM, 0.16) end
    if over and self.pad ~= nil then round(self, q.x, q.y + q.h - 3, q.w, 3, 1, EMBER, 1) end
    local fh = q.font == L.F.mid and L.m or L.s
    local ty, a = q.y + floor((q.h - fh) / 2), q.grey and 0.45 or 1
    local tw = q.text ~= "" and width(q.font, q.text) or 0
    local d = q.size or q.pic
    local x = q.left and q.x + L.u or q.x + floor((q.w - tw - (q.pic > 0 and (tw > 0 and q.pic + L.u or d) or 0)) / 2)
    if q.pic > 0 then
        local game = type(q.icon) ~= "string"
        local ic = game and WHITE or not q.on and q.tint or c
        pictureAt(self, q.icon, x, q.y + floor((q.h - d) / 2), d, d, ic, a, true)
        x = x + q.pic + L.u
    end
    if tw > 0 then self:drawText(q.text, x, ty, c[1], c[2], c[3], a, q.font) end
    if q.right ~= nil then
        local e = q.on and MUD or DIM
        self:drawText(q.right, q.x + q.w - L.u - width(q.font, q.right), ty, e[1], e[2], e[3], a, q.font)
    end
end
function Screen:prerender()
    local core = getCore()
    if self.width ~= core:getScreenWidth() or self.height ~= core:getScreenHeight() then
        self:setWidth(core:getScreenWidth())
        self:setHeight(core:getScreenHeight())
        self.L = nil
    end
    HN.tryOnce("custom.typed", self.typed, self)
    local L = self.L or self:layout()
    local mx, my = self:getMouseX(), self:getMouseY()
    local hot = self.pad == nil and self:over(mx, my) or self.pad ~= nil and L.hits[self.pad] or nil
    local z = hot ~= nil and hot.row ~= nil and hot or self.pad == nil and at(L.zones, mx, my) or nil
    local row = z ~= nil and z.row or nil
    if self.view == "list" and row ~= nil and row ~= self.looked and self.drag == nil then self:lookAt(row) L = self.L or self:layout() end
    local id = hot ~= nil and hot.id or nil
    rect(self, 0, 0, self.width, self.height, BLACK, 0.55)
    shade(self, L.x, L.y, L.w, L.h, L.s * 2, 0.7)
    round(self, L.x, L.y, L.w, L.h, L.r * 2, BACK, 1)
    pictureAt(self, "glow", L.x, L.y, floor(L.w * 0.9), L.h, GLOW, 0.13)
    for i = 1, #L.items do
        local q = L.items[i]
        if (q.row == nil or q.row == row) and (q.off == nil or q.off ~= row) then
            local over = id ~= nil and (q.id == id or q.hot == id)
            if q.t == "card" then
                if q.shadow then shade(self, q.x, q.y, q.w, q.h, L.s, 0.55) end
                round(self, q.x, q.y, q.w, q.h, q.r, q.c, q.a)
                if over then round(self, q.x, q.y, q.w, q.h, q.r, CREAM, 0.14) end
                if over and self.pad ~= nil then round(self, q.x, q.y + q.h - 3, q.w, 3, 1, EMBER, 1) end
            elseif q.t == "text" then
                local c = q.c
                if q.mid then self:drawTextCentre(q.text, q.x, q.y, c[1], c[2], c[3], 1, q.font) else self:drawText(q.text, q.x, q.y, c[1], c[2], c[3], 1, q.font) end
            elseif q.t == "img" then pictureAt(self, q.tex, q.x, q.y, q.w, q.h, over and CREAM or q.c, q.fade and 0.45 or q.a, q.w == q.h)
            elseif q.t == "pill" then
                round(self, q.x, q.y, q.w, q.h, floor(q.h / 2), q.on and GOOD or WELL, 1)
                if over then round(self, q.x, q.y, q.w, q.h, floor(q.h / 2), CREAM, 0.2) end
                local k = q.h - 6
                round(self, q.on and q.x + q.w - k - 3 or q.x + 3, q.y + 3, k, k, floor(k / 2), q.on and PAPER or DIM, 1)
            elseif q.t == "box" then rect(self, q.x, q.y, q.w, q.h, q.c, q.a)
            else self:drawButton(L, q, over) end
        end
    end
end
function Screen:render() end
function Screen:press(q)
    getSoundManager():playUISound("UIActivateButton")
    if string.sub(q.id, 1, 6) ~= "delete" then self.sure = (q.id == "back" or q.id == "done") and self.sure or nil end
    local ok, why = pcall(q.fn)
    if not ok then HN.log("your people: a button failed: " .. q.id .. ": " .. tostring(why)) end
end
function Screen:onMouseDown(x, y)
    self.pressed = self:over(x, y)
    self.pad, self.held = nil, nil
    self.drag = self.pressed ~= nil and self.pressed.drag ~= nil and { k = self.pressed.drag, y = y } or nil
    return true
end
function Screen:onMouseUp(x, y)
    local q, was, drag = self:over(x, y), self.pressed, self.drag
    self.pressed, self.drag = nil, nil
    if self.held ~= nil then self.held = nil self:dirty() end
    if drag ~= nil and drag.on then return true end
    if q ~= nil and was ~= nil and q.id == was.id then self:press(q) end
    return true
end
function Screen:onMouseUpOutside() self.pressed, self.drag, self.held = nil, nil, nil self:dirty() end
function Screen:onRightMouseDown() return true end
function Screen:onRightMouseUp() return true end
function Screen:onMouseMove()
    self.pad = nil
    local d, L = self.drag, self.L
    if d == nil or L == nil or L.goodY == nil then return true end
    local y = self:getMouseY()
    if not d.on and math.abs(y - d.y) < Menu.DRAG then return true end
    local g = self:goods()
    if g[d.k] == nil then self.drag = nil return true end
    if not d.on then d.on, self.held = true, g[d.k].id self:dirty() end
    local n = max(1, min(#g, floor((y - L.goodY) / L.goodH) + 1))
    if n ~= d.k and self:moveTo(d.k, n) then d.k = n end
    return true
end
function Screen:onMouseMoveOutside() return self:onMouseMove() end
function Screen:onMouseWheel(del)
    local L = self.L
    if L == nil then return true end
    local q = self:over(self:getMouseX(), self:getMouseY())
    if q ~= nil then
        for i = 1, #L.hits do
            local h = L.hits[i]
            if h.by ~= nil and string.sub(h.id, 1, -2) == string.sub(q.id, 1, -2) and (q.id == h.id or string.sub(q.id, -1) == "-") then h.by(del > 0 and 1 or -1) return true end
        end
    end
    local top = max(0, min(max(0, (self.many or 0) - (L.fit or 0)), self.top + (del > 0 and 3 or -3)))
    if L.fit ~= nil and top ~= self.top then self.top = top self:dirty() end
    return true
end
function Screen:isKeyConsumed(k) return k == Keyboard.KEY_ESCAPE end
function Screen:onKeyRelease(k) if k == Keyboard.KEY_ESCAPE then self:back() end end
function Screen:focus(id) local L = self.L or self:layout() for i = 1, #L.hits do if L.hits[i].id == id then self.pad = i return true end end return false end
function Screen:move(dx, dy)
    local L = self.L or self:layout()
    if #L.hits == 0 then return end
    local now = L.hits[self.pad or 1]
    if self.pad == nil or now == nil then
        if not (self.view == "form" and self:focus("part" .. self.part)) then self.pad = 1 end
        return
    end
    if self.held ~= nil and dy ~= 0 then
        local g = self:goods()
        for k = 1, #g do if g[k].id == self.held then self:moveTo(k, k + dy) break end end
        self:focus("mine" .. self.held)
        return
    end
    if dx ~= 0 and now.by ~= nil then now.by(dx) self:focus(now.id) return end
    local best, bestD = nil, nil
    for i = 1, #L.hits do
        local q = L.hits[i]
        if i ~= self.pad and not (string.sub(q.id, -1) == "-" and q.row == nil) then
            local ax, ay = q.x + q.w / 2 - now.x - now.w / 2, q.y + q.h / 2 - now.y - now.h / 2
            if (dy ~= 0 and ay * dy > 4) or (dx ~= 0 and ax * dx > 4 and math.abs(ay) < L.rh) then
                local gapX = max(0, q.x - now.x - now.w, now.x - q.x - q.w)
                local d = dy ~= 0 and math.abs(ay) * 2 + gapX * 3 + math.abs(ax) * 0.1 or math.abs(ax) + math.abs(ay) * 8
                if bestD == nil or d < bestD then best, bestD = i, d end
            end
        end
    end
    if dy ~= 0 and L.fit ~= nil and now.y < L.footY and now.y >= L.top then
        local out = best == nil or L.hits[best].y >= L.footY or L.hits[best].y < (L.body or L.top + L.rh)
        if out and self.top + dy >= 0 and self.top + dy <= (self.many or 0) - L.fit then
            local x, y = now.x, now.y
            self.top = self.top + dy
            self:dirty()
            local M = self:layout()
            local q, d0 = nil, nil
            for i = 1, #M.hits do local h = M.hits[i] local d = math.abs(h.x - x) + math.abs(h.y - y) if d0 == nil or d < d0 then q, d0 = i, d end end
            self.pad = q
            return
        end
    end
    self.pad = best or self.pad
end
function Screen:onJoypadDirUp() self:move(0, -1) end
function Screen:onJoypadDirDown() self:move(0, 1) end
function Screen:onJoypadDirLeft() self:move(-1, 0) end
function Screen:onJoypadDirRight() self:move(1, 0) end
function Screen:onJoypadDown(b)
    if b == Joypad.BButton then if self.held ~= nil then self.held = nil return self:dirty() end return self:back() end
    if b ~= Joypad.AButton then return end
    local q = self.pad ~= nil and self.L ~= nil and self.L.hits[self.pad] or nil
    if q == nil then return self:move(0, 0) end
    self:press(q)
    if not self:focus(q.id) then self.pad = nil self:move(0, 0) end
end
function Screen:onGainJoypadFocus() self:move(0, 0) end
function Screen:onLoseJoypadFocus() end

local function pad() return JoypadState ~= nil and JoypadState.getMainMenuJoypad ~= nil and JoypadState.getMainMenuJoypad() or nil end
function Menu.open()
    local m = MainScreen.instance
    if m == nil or m.inGame or Menu.screen ~= nil then return false end
    Menu.lists()
    Custom.all(true)
    local core = getCore()
    local u = Screen:new(0, 0, core:getScreenWidth(), core:getScreenHeight())
    u.view, u.top, u.find, u.badText, u.lines, u.boxes, u.was, u.turn = "list", 0, "", {}, {}, {}, {}, 0
    u:initialise()
    HN.tryOnce("custom.figure", function()
        local f = ISUI3DModel:new(0, 0, 100, 100)
        u:addChild(f)
        f:setState("idle")
        f:setDirection(IsoDirections.S)
        f:setIsometric(false)
        f:setVisible(false)
        u.fig = f
    end)
    for i = 1, #Menu.BOXES do
        local k = Menu.BOXES[i]
        local b = ISTextEntryBox:new("", 0, 0, 100, 24)
        b.font = UIFont.NewSmall or UIFont.Small
        b.backgroundColor, b.borderColor = { r = 0, g = 0, b = 0, a = 0 }, { r = 0, g = 0, b = 0, a = 0 }
        b:initialise()
        b:instantiate()
        HN.tryOnce("custom.boxMiddle", function() b.javaObject:setCentreVertically(true) end)
        b.onOtherKey = function(box, key) if key == Keyboard.KEY_ESCAPE then box:unfocus() end end
        b:setVisible(false)
        b.shown = false
        u:addChild(b)
        u.boxes[k], u.was[k] = b, ""
    end
    u:setWantKeyEvents(true)
    Menu.screen = u
    u:lookAt(nil)
    local s = Setup.screen
    if s ~= nil then s:setVisible(false) s:removeFromUIManager() end
    u:addToUIManager()
    u:bringToTop()
    local j = pad()
    if j ~= nil then j.focus = u updateJoypadFocus(j) end
    return true
end
function Menu.close()
    local u = Menu.screen
    if u == nil then return end
    Menu.screen = nil
    for i = 1, #Menu.BOXES do
        local bx = u.boxes ~= nil and u.boxes[Menu.BOXES[i]] or nil
        if bx ~= nil and bx:isFocused() then bx:unfocus() end
    end
    u:setVisible(false)
    u:removeFromUIManager()
    local s, j = Setup.screen, pad()
    if s ~= nil then
        s.L = nil
        s:addToUIManager()
        s:setVisible(true)
        s:bringToTop()
        if j ~= nil then j.focus = s updateJoypadFocus(j) end
    end
end

return Menu
