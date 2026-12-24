-- HN_SidePanel.lua (v0.2.112, ui-plan.md U3): the panel docked beside the talk window.
--
-- Three things use it (trade has a window of its own, with two columns: HN_TradePanel):
--   medical  their wounds. A figure of them (the game's own, from its health window) with the
--            hurt parts lit; their hurt parts in a list, with what your First Aid lets you see
--            of each; and under the part you picked, what you could do about it with what you
--            have on you. Click a part, click a treatment. The most useful one is first.
--   give     what you have on you. Click a thing and it is handed over; they answer in the talk
--            window beside it, and may not want it.
-- It opens beside the talk window, along the same bottom edge, on the side with room, moves with
-- it and goes with it. Dressed by HN_Style, as every window of ours: the third colour is only on
-- the row you are about to click and the part you are seeing to. Sizes are multiples of the font's
-- height; what does not fit is scrolled.
--
-- Mouse only so far; a controller gets it with the controller pass (U5).
--
-- Call rate: drawn each frame by the game while it is open; no tables or strings are made in
-- that. Once a second while the medical one is open: their wounds are read again (17 parts of a
-- table). What is on you is read when the panel opens, when you pick a part, and after each act.
-- An add-on's own panel: Side.kinds[name] = { title = fn(s), rows = fn(s), click = fn(s, row) }.
--
-- Read from vanilla 42.23: ISBodyPartPanel (the figure's pictures), ISHealthPanel (the texts).

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Style"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_Hands"
require "ISUI/ISPanel"

local HN = HumanNature
local RT, Talk, Tend, Style, Options, UI, Hands, Store = HN.RT, HN.Talk, HN.Tend, HN.Style, HN.Options, HN.TalkUI, HN.Hands, HN.Store

local Side = {}
HN.SidePanel = Side

Side.WIDE = 27           -- times the font's height
Side.MOST_H = 0.5        -- of the screen, at most
Side.LEAST_ROWS = 4
Side.FIGURE = 13         -- the figure: this many times the font's height
Side.REFRESH_MS = 1000
Side.kinds = {}
local wins = {}
Side.open = nil          -- { kind, id, ... } while it is open

local FONT = UIFont.Small
-- the game's pictures, in the order of its body parts (1 to 17)
Side.PARTS = { "left-hand", "right-hand", "lower-left-arm", "lower-right-arm", "upper-left-arm", "upper-right-arm", "chest", "abdomen", "head", "neck", "groin",
    "left-thigh", "right-thigh", "left-calf", "right-calf", "left-foot", "right-foot" }

local Win = ISPanel:derive("HNSidePanel")
Side.Win = Win

function Win:new()
    local o = ISPanel.new(self, 0, 0, 300, 200)
    o.background = false
    o.top, o.sel = 1, nil
    return o
end

---------------------------------------------------------------------------
-- Laying it out
---------------------------------------------------------------------------

-- Plain numbers in, plain numbers out. figure: with the picture of them.
function Side.layout(sw, sh, f, S, rows, figure, heads)
    local L = {}
    L.pad = math.floor(f * 0.9)
    L.w = math.floor(math.max(260, math.min(f * Side.WIDE, sw * 0.3)))
    L.bar = S.bar ~= nil and f + 8 or 0
    L.headY = L.bar + L.pad
    L.listY = L.headY + heads * (f + 2) + math.floor(f * 0.4)
    L.figH = figure and math.floor(f * Side.FIGURE) or 0
    L.figW = figure and math.floor(L.figH * 123 / 302) or 0
    L.listX = figure and L.pad + L.figW + math.floor(f * 0.6) or S.inset * L.pad
    L.listW = L.w - L.listX - S.inset * L.pad
    L.step = f + math.floor(f * 0.45)
    local room = math.floor((sh * Side.MOST_H - L.listY - L.pad) / L.step)
    local least = figure and math.ceil(L.figH / L.step) or Side.LEAST_ROWS
    L.rows = math.max(1, math.min(room, math.max(rows, least)))
    L.h = L.listY + L.rows * L.step + L.pad
    return L
end

function Win:fill()
    local s = Side.open
    if s == nil then return end
    local kind = Side.kinds[s.kind]
    self.lookId = Options.look()
    local S = Style.get(self.lookId)
    self.S = S
    local tm, core = getTextManager(), getCore()
    local f = tm:getFontHeight(FONT)
    self.f = f
    self.title = kind.title(s)
    self.titleW = tm:MeasureStringX(FONT, self.title)
    self.rows, self.heads = kind.rows(s), kind.heads ~= nil and kind.heads(s) or {}
    local n = #self.heads + (S.bar == nil and 1 or 0)
    self.L = Side.layout(core:getScreenWidth(), core:getScreenHeight(), f, S, #self.rows, kind.figure == true, n)
    local L = self.L
    for i = 1, #self.rows do -- (cut to fit, once)
        local r = self.rows[i]
        local room = L.listW - f * 2 - (r.t == "wound" and f or 0)
        r.text = Side.cut(r.text, room)
    end
    self:setWidth(L.w)
    self:setHeight(L.h)
    self.top = math.max(1, math.min(self.top, #self.rows - L.rows + 1))
    if self.sel ~= nil and self.rows[self.sel] == nil then self.sel = nil end
    self:place()
end

function Side.cut(text, w)
    local tm = getTextManager()
    if tm:MeasureStringX(FONT, text) <= w then return text end
    local n = #text
    while n > 1 and tm:MeasureStringX(FONT, string.sub(text, 1, n) .. "...") > w do n = n - 1 end
    return string.sub(text, 1, n) .. "..."
end

-- In lines no wider than w; what is past the last line is cut.
function Side.wrap(text, w, most)
    local tm = getTextManager()
    local out, cur = {}, ""
    for word in string.gmatch(text, "%S+") do
        local try = cur == "" and word or cur .. " " .. word
        if cur ~= "" and tm:MeasureStringX(FONT, try) > w then
            out[#out + 1] = cur
            cur = word
        else cur = try end
    end
    out[#out + 1] = cur
    if #out > most then
        out[most] = Side.cut(table.concat(out, " ", most), w)
        for i = #out, most + 1, -1 do out[i] = nil end
    end
    return out
end

-- Beside the talk window, the bottom edges in line, on the side with room.
function Win:place()
    local w, L = UI.win, self.L
    if w == nil or L == nil then return end
    local core = getCore()
    local gap = math.floor(self.f / 2)
    local x = w.x + w.width + gap
    local sw = core:getScreenWidth()
    if x + L.w > sw then x = w.x - gap - L.w end
    if x < 0 then
        -- (v0.2.124) no room on either side, as on most screens with the wide swap panel: the talk
        -- moves over for as long as the panel is open. The spot you gave it is kept
        if not w.moving then w:setX(math.floor(math.max(0, math.min(w.x, sw - w.width - gap - L.w)))) end
        x = math.min(w.x + w.width + gap, sw - L.w)
    end
    self:setX(math.floor(math.max(0, x)))
    self:setY(math.floor(math.max(0, w.y + w.height - L.h)))
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local pics = {}
local function pic(name)
    local t = pics[name]
    if t == nil then
        t = getTexture("media/ui/BodyParts/" .. name) or false
        pics[name] = t
    end
    return t or nil
end
local function shape(self, name, x, y, k, c, a)
    local t = pic(name)
    if t ~= nil then self:drawTextureScaledUniform(t, x, y, k, a, c[1], c[2], c[3]) end
end

local function figure(self, S, L)
    local s = Side.open
    local sex = s.female and "female" or "male"
    local base = pic(sex .. "_base_white")
    if base == nil then return end
    local k = L.figH / base:getHeightOrig()
    local x, y = L.pad, L.listY
    shape(self, sex .. "_base_white", x, y, k, S.dim, 0.22)
    for i = 1, #Side.PARTS do
        local lit = s.lit ~= nil and s.lit[i] or nil
        if i == s.part then shape(self, s.names[i], x, y, k, S.rowHot, 1)
        elseif lit ~= nil then shape(self, s.names[i], x, y, k, S.line, lit) end
    end
    shape(self, "bps_" .. sex .. "_outlines", x, y, k, S.dim, 0.9)
end

function Win.draw(self)
    local S, L, f = self.S, self.L, self.f
    if L == nil or Side.open == nil then return end
    Style.frame(self, S, 0, 0, L.w, L.h)
    Style.bar(self, S, 0, 0, L.w, L.bar, self.title, self.titleW, FONT, f)
    local y = L.headY
    if S.bar == nil then
        Style.text(self, S, S.dim, self.title, L.pad, y, FONT)
        self:drawTextCentre("x", L.w - L.pad, y - 1, S.dim[1], S.dim[2], S.dim[3], 1, FONT)
        y = y + f + 2
    end
    for i = 1, #self.heads do
        Style.text(self, S, S.line, self.heads[i], L.pad, y, FONT)
        y = y + f + 2
    end
    if L.figH > 0 then figure(self, S, L) end
    local now = Hands.now
    for r = 1, L.rows do
        local i = self.top + r - 1
        local row = self.rows[i]
        if row ~= nil then
            local ry = L.listY + (r - 1) * L.step
            if row.t == "do" then
                Style.row(self, S, L.listX, ry, L.listW, L.step - 2, "", row.text, i == self.sel and now == nil, FONT, f)
                if now ~= nil and row.on == true and now.action.action ~= nil then
                    local c = S.rowHot
                    self:drawRect(L.listX, ry + L.step - 4, math.floor(L.listW * math.min(1, now.action:getJobDelta())), 2, 1, c[1], c[2], c[3])
                end
            elseif row.t == "part" then
                if i == self.sel or row.on then Style.fill(self, S.face, L.listX, ry, L.listW, L.step - 2, S.round) end
                Style.text(self, S, S.text, row.text, L.listX + math.floor(f / 2), ry + math.floor((L.step - 2 - f) / 2), FONT)
            else
                Style.text(self, S, row.good and S.dim or S.note, row.text, L.listX + math.floor(f * 1.5), ry + math.floor((L.step - 2 - f) / 2), FONT)
            end
        end
    end
    if #self.rows > L.rows then -- how far down the list
        local h = L.rows * L.step
        self:drawRect(L.w - 3, L.listY + math.floor(h * (self.top - 1) / #self.rows), 2, math.floor(h * L.rows / #self.rows), 0.6, S.dim[1], S.dim[2], S.dim[3])
    end
end
function Win:prerender()
    if HN.disabled["side.draw"] then return Side.close() end
    HN.tryOnce("side.draw", Win.draw, self)
end
function Win:render() end

---------------------------------------------------------------------------
-- The mouse
---------------------------------------------------------------------------

function Win:rowAt(x, y)
    local L = self.L
    if L == nil or x < L.listX or x >= L.listX + L.listW or y < L.listY then return nil end
    local r = math.floor((y - L.listY) / L.step) + 1
    if r > L.rows then return nil end
    local i = self.top + r - 1
    local row = self.rows[i]
    if row == nil or (row.t ~= "do" and row.t ~= "part") then return nil end
    return i
end
function Win:closeAt(x, y)
    local L = self.L
    if L.bar > 0 then
        local cx, cw = Style.closeAt(self.S, 0, L.w, L.bar)
        return y <= L.bar and x >= cx and x <= cx + cw
    end
    return y <= L.headY + self.f and x >= L.w - L.pad * 2
end
function Win:onMouseDown(x, y)
    self:bringToTop()
    self.downOn = self:under(x, y)
    return true
end
-- (v0.2.124) A click is a press and a letting go on the same thing. Something dragged here out of
-- your bag was let go over some row, and that row was handed over.
function Win:under(x, y) return self:closeAt(x, y) and "close" or self:rowAt(x, y) end
function Win:onMouseUp(x, y)
    local on = self.downOn
    self.downOn = nil
    if on == nil or on ~= self:under(x, y) then return true end
    if on == "close" then Side.close() else Side.click(on) end
    return true
end
function Win:onMouseUpOutside() self.downOn = nil end
function Win:onMouseMove() self.sel = self:rowAt(self:getMouseX(), self:getMouseY()) return true end
function Win:onMouseMoveOutside() self.sel = nil end
function Win:onMouseWheel(del)
    local n = #self.rows - self.L.rows
    if n > 0 then self.top = math.max(1, math.min(n + 1, self.top + (del > 0 and 1 or -1))) end
    return true
end
function Win:onRightMouseUp() return true end
function Win:onRightMouseDown() return true end

---------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------

function Side.show(kind, id, more)
    if UI.open ~= id or Side.kinds[kind] == nil then return end
    Side.close()
    local s = more or {}
    s.kind, s.id, s.player = kind, id, getSpecificPlayer(0)
    Side.open = s
    if Side.kinds[kind].begin ~= nil then Side.kinds[kind].begin(s) end
    local _, ok = HN.try("side.window", function()
        local K = Side.kinds[kind].Win or Win -- (v0.2.117: a kind may bring a window of its own: trade)
        wins[K] = wins[K] or K:new()
        local w = wins[K]
        if w ~= Side.win then
            w:initialise()
            Side.win = w
        end
        w.top, w.sel = 1, nil
        w:addToUIManager()
        w:setVisible(true)
        w:fill()
        w:bringToTop()
    end)
    s.at = HN.now()
    if not ok then Side.close() end
    if UI.win ~= nil then HN.tryOnce("side.foot", UI.win.foot, UI.win) end
end
function Side.close()
    if Side.open == nil then return end
    Side.open = nil
    local w = Side.win
    if w ~= nil then
        HN.tryOnce("side.away", function()
            w:setVisible(false)
            w:removeFromUIManager()
        end)
    end
    -- (the talk goes back to its spot)
    if UI.open ~= nil and UI.win ~= nil then HN.tryOnce("side.back", function() UI.win:foot() if UI.win.L ~= nil then UI.win:place() end end) end
end
function Side.click(i)
    local s, w = Side.open, Side.win
    if s == nil or w.rows[i] == nil then return end
    HN.tryOnce("side.click", Side.kinds[s.kind].click, s, w.rows[i])
    if Side.open == s then w:fill() end
end
local function again()
    if Side.open ~= nil and Side.win ~= nil then HN.tryOnce("side.fill", Side.win.fill, Side.win) end
end
Side.again = again

-- With the talk window: four times a second while it is open (HN_TalkUI).
UI.sideHook = function(now)
    local s, w = Side.open, Side.win
    if s == nil or w == nil then return end
    if w.lookId ~= Options.look() or (Side.kinds[s.kind].live and now - s.at >= Side.REFRESH_MS and (Side.kinds[s.kind].stale == nil or Side.kinds[s.kind].stale(s))) then
        s.at = now
        again()
    else w:place() end
end
UI.moveHook = function() if Side.open ~= nil and Side.win ~= nil then Side.win:place() end end
UI.awayHook = Side.close
Talk.busyHook = function(id) return Side.open ~= nil and Side.open.id == id or Hands.busy(id) or Hands.waiting() end -- (v0.3.0: they wait for that)

---------------------------------------------------------------------------
-- Medical
---------------------------------------------------------------------------

local Med = { figure = true, live = true }
Side.kinds.medical = Med

function Med.begin(s)
    local rec = Store.get(s.id)
    s.female = rec.female == true
    s.names = {}
    for i = 1, #Side.PARTS do s.names[i] = "bps_" .. (s.female and "female" or "male") .. "_" .. Side.PARTS[i] end
    s.H = Tend.yours(s.player)
end
function Med.title(s) return getText("IGUI_HN_med_title", Talk.nameFor(Store.get(s.id), s.player)) end
function Med.heads(s) return { getText(Tend.status(Store.get(s.id))) } end

Med.WORD = { bandage = "ContextMenu_Bandage", unbandage = "ContextMenu_Remove_Bandage", disinfect = "ContextMenu_Disinfect", stitch = "ContextMenu_Stitch",
    unstitch = "ContextMenu_Remove_Stitch", glass = "ContextMenu_Remove_Glass", bullet = "ContextMenu_Remove_Bullet", splint = "ContextMenu_Splint" }
function Med.label(a)
    local word = getText(Med.WORD[a.kind])
    local with = nil
    if a.kind == "stitch" and a.tool ~= nil then with = getText("IGUI_HN_med_and", a.tool.d, a.e.d)
    elseif a.e ~= nil then with = a.e.d
    elseif a.tool ~= nil then with = a.tool.d
    elseif a.kind == "glass" then with = getText("IGUI_HN_med_hands") end
    if with == nil then return word end
    return getText("IGUI_HN_med_with", word, with)
end

-- The hurt parts, the worst first; the one picked opens up.
function Med.rows(s)
    local rec = Store.get(s.id)
    local out = {}
    s.lit = {}
    if rec == nil then return out end
    HN.Health.advance(rec, HN.Health.now())
    local list = {}
    for i = 1, HN.Health.N do
        local ws = Tend.wounds(rec, i, s.H.doc)
        if #ws > 0 then
            local p = rec.hp[i]
            local _, k = HN.Health.open(p)
            local bound = p.ba ~= nil and p.ba.l > 0
            s.lit[i] = bound and 0.4 or 0.95
            list[#list + 1] = { i = i, ws = ws, rank = (k or 20) + (bound and 30 or 0) }
        end
    end
    table.sort(list, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.i < b.i end)
    if s.part ~= nil and s.lit[s.part] == nil then s.part = nil end
    if s.part == nil and list[1] ~= nil and not s.shut then s.part = list[1].i end
    if #list == 0 then
        out[1] = { t = "wound", text = getText("IGUI_HN_med_well"), good = true }
        return out
    end
    for n = 1, #list do
        local x = list[n]
        local on = x.i == s.part
        out[#out + 1] = { t = "part", text = BodyPartType.getDisplayName(BodyPartType.FromIndex(x.i - 1)), i = x.i, on = on }
        for m = 1, #x.ws do
            local w = x.ws[m]
            local text = getText(w.key)
            if w.how ~= nil then text = getText("IGUI_HN_med_how", text, getText(w.how)) end
            out[#out + 1] = { t = "wound", text = text, good = w.good }
        end
        if on then
            local opts = Tend.options(rec, x.i, s.H)
            for m = 1, #opts do
                local a = opts[m]
                out[#out + 1] = { t = "do", text = Med.label(a), a = a, on = s.doing ~= nil and s.doing.kind == a.kind and s.doing.e == a.e and s.doing.tool == a.tool }
            end
            if #opts == 0 then out[#out + 1] = { t = "wound", text = getText("IGUI_HN_med_none"), good = true } end
        end
    end
    return out
end
function Med.click(s, row)
    if row.t == "part" then
        if s.part == row.i then s.part, s.shut = nil, true else s.part, s.shut = row.i, false end
        s.H = Tend.yours(s.player)
        return
    end
    if s.doing ~= nil then return end
    s.doing = row.a
    UI.work()
    local function done(ok, why)
        s.doing = nil
        s.H = Tend.yours(s.player)
        s.did = (s.did or 0) + (ok and 1 or 0)
        if Side.open == s then
            again()
            if ok and (Tend.shows(Store.get(s.id)) == nil or (s.did == 1 and row.a.kind ~= "unbandage")) then
                Talk.tell(s.id, "treated")
                UI.refill()
            end
        end
    end
    Hands.treat(s.player, s.id, row.a, s.H, done, function() done(false, "stopped") end)
end

---------------------------------------------------------------------------
-- Give
---------------------------------------------------------------------------

local Gv = {}
Side.kinds.give = Gv

function Gv.title() return getText("IGUI_HN_give_title") end
-- What you could hand over: everything on you but what you wear and what you have marked as a
-- favourite. The same things together.
function Side.yourThings(player)
    local out, by = {}, {}
    local function look(c, deep)
        local items = c:getItems()
        for n = 0, items:size() - 1 do
            local item = items:get(n)
            local bag = item:IsInventoryContainer()
            local worn = player:isEquippedClothing(item) or (bag and item:isEquipped())
            if bag and deep > 0 and worn then look(item:getInventory(), deep - 1) end
            if not worn and not item:isFavorite() then
                local name = item:getDisplayName()
                local key = item:getFullType() .. "|" .. name
                local g = by[key]
                if g == nil then
                    g = { key = key, name = name, items = {} }
                    by[key] = g
                    out[#out + 1] = g
                end
                g.items[#g.items + 1] = item
            end
        end
    end
    look(player:getInventory(), 2)
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end
function Gv.rows(s)
    local out = {}
    local list = Side.yourThings(s.player)
    for i = 1, #list do
        local g = list[i]
        out[i] = { t = "do", text = #g.items > 1 and getText("IGUI_HN_give_many", g.name, tostring(#g.items)) or g.name, item = g.items[1], on = s.doing == g.items[1] }
    end
    if #out == 0 then out[1] = { t = "wound", text = getText("IGUI_HN_give_none"), good = true } end
    return out
end
function Gv.click(s, row)
    if row.item == nil or s.doing ~= nil then return end
    s.doing = row.item
    UI.work()
    Hands.give(s.player, s.id, row.item, function(ok, why, need)
        s.doing = nil
        if ok then Talk.tell(s.id, need >= 0.6 and "giftneed" or "gift") elseif why ~= "gone" then Talk.tell(s.id, why) end
        UI.refill()
        if Side.open == s then again() end
    end, function()
        s.doing = nil
        if Side.open == s then again() end
    end)
end

---------------------------------------------------------------------------
-- From the talk
---------------------------------------------------------------------------

Talk.panelHook = function(id, what)
    if what == "medical" then
        local player = getSpecificPlayer(0)
        UI.work()
        return Hands.look(player, id, function() Side.show("medical", id) end)
    end
    Side.show(what, id)
end
-- They are done with your wounds.
Tend.doneHook = function(id, n, why)
    if not Talk.held[id] then return end
    Talk.tell(id, why ~= nil and "tendstop" or n > 0 and "tended" or "again")
    UI.refill()
end

return Side
