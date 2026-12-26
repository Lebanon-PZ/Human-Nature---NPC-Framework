-- HN_TradePanel.lua (v0.2.117, ui-plan.md U4): the swap panel beside the talk window.
--
-- Two columns, yours and theirs. Click a thing and one of it goes into the swap; click again for
-- one more, and past the last of them none; the right button takes one back. What they think of
-- it so far stands at the top, in their own way of talking (HN_Trade weighs it on every click); under
-- it, dimmer, what makes a thing in it dear or cheap to them, when there is something to tell (HN_Price).
-- When they would take it, the Swap button lights up; click it and it changes hands. They say
-- something about it in the talk window, and the panel stays for the next one.
--
-- The colours by the rule for all our windows: the third colour is on the Swap button, when it can
-- be pressed, and nowhere else. The row under the mouse and what is in the swap are only lighter.
-- Mouse only until the controller pass (U5).
--
-- Call rate: drawn each frame while open, with nothing made in that. Your pockets and theirs are
-- read when it opens, on a click, and when a look once a second finds that something changed.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_SidePanel"

local HN = HumanNature
local Side, Style, UI, Talk, Trade, Hands, Store, Carry, Grudge = HN.SidePanel, HN.Style, HN.TalkUI, HN.Talk, HN.Trade, HN.Hands, HN.Store, HN.Carry, HN.Grudge

local TP = {}
HN.TradePanel = TP

TP.WIDE = 38             -- times the font's height ...
TP.WIDE_MOST = 0.42      -- ... and at most this much of the screen
TP.LEAST_ROWS, TP.MOST_ROWS = 6, 14

local FONT = UIFont.Small
local Win = Side.Win:derive("HNTradePanel")
TP.Win = Win

local Tr = { live = true, Win = Win }
Side.kinds.trade = Tr

---------------------------------------------------------------------------
-- What is there, and what is in the swap
---------------------------------------------------------------------------

function Tr.begin(s)
    s.rec = Store.get(s.id)
    s.inn = { yours = {}, theirs = {} } -- key -> how many
    s.read = {}                         -- a thing of yours -> what it is (Carry.read)
    s.topL, s.topR = 1, 1
end
function Tr.title() return getText("IGUI_HN_trade_title") end
local function count(s) return s.player:getInventory():getItems():size() end
-- Has something changed under it?
function Tr.stale(s) return s.ver ~= Carry.version(s.rec) or s.n ~= count(s) end

local function gather(s)
    s.ver, s.n = Carry.version(s.rec), count(s)
    s.left, s.right = Side.yourThings(s.player), Trade.theirs(s.rec)
    for side, list in pairs({ yours = s.left, theirs = s.right }) do
        local have = {}
        for i = 1, #list do have[list[i].key] = #list[i].items end
        for key, n in pairs(s.inn[side]) do s.inn[side][key] = have[key] ~= nil and math.min(n, have[key]) or nil end
    end
end
-- The two lists that would change hands.
function TP.offer(s)
    local yours, theirs = {}, {}
    for i = 1, #s.left do
        local g = s.left[i]
        for k = 1, s.inn.yours[g.key] or 0 do
            local item = g.items[k]
            s.read[item] = s.read[item] or Carry.read(item)
            yours[#yours + 1] = { e = s.read[item], item = item }
        end
    end
    for i = 1, #s.right do
        local g = s.right[i]
        for k = 1, s.inn.theirs[g.key] or 0 do theirs[#theirs + 1] = g.items[k] end
    end
    return yours, theirs
end
-- What they make of it.
local function think(s)
    local yours, theirs = TP.offer(s)
    local st = HN.RT.walkState(s.id)
    local r = Trade.weigh(s.rec, st, Grudge.key(s.player), yours, theirs)
    local v = r.verdict
    if (v == "fair" or v == "rich") and not Trade.youCan(s.player, yours, theirs) then v = "full" end
    if v ~= s.verdict then -- (one way of saying it for as long as they think it)
        s.verdict = v
        if v == "full" then s.mind = getText("IGUI_HN_trade_full")
        else s.mind = "\"" .. Talk.text(Talk.wording("swap" .. v, Talk.manner(s.rec, st))) .. "\"" end
    end
    s.ready, s.need = v == "fair" or v == "rich", r.need
    -- (prices-plan.md) why: Hammer: "We need that to build with."
    local why = v ~= "full" and r.why or nil
    if why ~= s.whyKey or r.what ~= s.whyOf then
        s.whyKey, s.whyOf = why, r.what
        s.why = why ~= nil and tostring(r.what) .. ": \"" .. Talk.text(Talk.wording("why_" .. why, Talk.manner(s.rec, st))) .. "\"" or nil
    end
end

---------------------------------------------------------------------------
-- Laying it out
---------------------------------------------------------------------------

function TP.layout(sw, sh, f, S, rows, lines)
    local L = {}
    L.pad = math.floor(f * 0.9)
    L.w = math.floor(math.max(340, math.min(f * TP.WIDE, sw * TP.WIDE_MOST)))
    L.bar = S.bar ~= nil and f + 8 or 0
    L.headY = L.bar + L.pad
    L.mindY = L.headY + (S.bar == nil and f + 4 or 0)
    L.colY = L.mindY + lines * (f + 2) + math.floor(f * 0.5)
    L.listY = L.colY + f + math.floor(f * 0.3)
    L.step = f + math.floor(f * 0.45)
    L.btnH = f + 12
    local gap = math.floor(f * 0.6)
    L.colW = math.floor((L.w - L.pad * 2 - gap) / 2)
    L.leftX, L.rightX = L.pad, L.w - L.pad - L.colW
    local room = math.floor((sh * Side.MOST_H - L.listY - L.pad * 2 - L.btnH) / L.step)
    L.rows = math.max(2, math.min(room, TP.MOST_ROWS, math.max(rows, TP.LEAST_ROWS)))
    L.btnY = L.listY + L.rows * L.step + math.floor(L.pad / 2)
    L.h = L.btnY + L.btnH + L.pad
    return L
end

function Win:fill()
    local s = Side.open
    if s == nil then return end
    self.lookId = HN.Options.look()
    local S = Style.get(self.lookId)
    self.S = S
    local tm, core = getTextManager(), getCore()
    local f = tm:getFontHeight(FONT)
    self.f = f
    self.title = Tr.title()
    self.titleW = tm:MeasureStringX(FONT, self.title)
    gather(s)
    think(s)
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    local n = math.max(#s.left, #s.right)
    local L = TP.layout(sw, sh, f, S, n, 4)
    self.L = L
    self.mind = Side.wrap(s.mind, L.w - L.pad * 2, 2)
    self.why = s.why ~= nil and Side.wrap(s.why, L.w - L.pad * 2, 2) or {}
    self.cols = {}
    for c, list in ipairs({ s.left, s.right }) do
        local inn, out = c == 1 and s.inn.yours or s.inn.theirs, {}
        for i = 1, #list do
            local g = list[i]
            local k, all = inn[g.key] or 0, #g.items
            local tail = all > 1 and (k > 0 and getText("IGUI_HN_trade_of", tostring(k), tostring(all)) or tostring(all)) or nil
            local tw = tail ~= nil and tm:MeasureStringX(FONT, tail) or 0
            out[i] = { text = Side.cut(g.name, L.colW - f - tw - (tail ~= nil and math.floor(f / 2) or 0)), tail = tail, tw = tw, on = k > 0, g = g }
        end
        self.cols[c] = out
    end
    s.topL = math.max(1, math.min(s.topL, #s.left - L.rows + 1))
    s.topR = math.max(1, math.min(s.topR, #s.right - L.rows + 1))
    self.rows = {} -- (the base window asks for it)
    self:setWidth(L.w)
    self:setHeight(L.h)
    self:place()
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function column(self, S, L, f, c, x, top, head)
    local list = self.cols[c]
    Style.text(self, S, S.dim, head, x, L.colY, FONT)
    if #list == 0 then Style.text(self, S, S.dim, self.none, x + math.floor(f / 2), L.listY + 3, FONT) end
    for r = 1, L.rows do
        local row = list[top + r - 1]
        if row == nil then break end
        local y = L.listY + (r - 1) * L.step
        if row.on then Style.fill(self, S.row or S.face, x, y, L.colW, L.step - 2, S.round) Style.fill(self, S.face, x, y, L.colW, L.step - 2, S.round) end
        if self.hotC == c and self.hotI == top + r - 1 then self:drawRect(x, y, L.colW, L.step - 2, 0.1, 1, 1, 1) end
        local ty = y + math.floor((L.step - 2 - f) / 2)
        Style.text(self, S, row.on and S.line or S.dim, row.text, x + math.floor(f / 2), ty, FONT)
        if row.tail ~= nil then Style.text(self, S, row.on and S.line or S.dim, row.tail, x + L.colW - row.tw - math.floor(f / 2), ty, FONT) end
    end
    if #list > L.rows then
        local h = L.rows * L.step
        self:drawRect(x + L.colW + 1, L.listY + math.floor(h * (top - 1) / #list), 2, math.floor(h * L.rows / #list), 0.6, S.dim[1], S.dim[2], S.dim[3])
    end
end

function Win.paint(self)
    local S, L, f, s = self.S, self.L, self.f, Side.open
    if L == nil or s == nil then return end
    Style.frame(self, S, 0, 0, L.w, L.h)
    Style.bar(self, S, 0, 0, L.w, L.bar, self.title, self.titleW, FONT, f)
    if S.bar == nil then
        Style.text(self, S, S.dim, self.title, L.pad, L.headY, FONT)
        self:drawTextCentre("x", L.w - L.pad, L.headY - 1, S.dim[1], S.dim[2], S.dim[3], 1, FONT)
    end
    for i = 1, #self.mind do Style.text(self, S, S.line, self.mind[i], L.pad, L.mindY + (i - 1) * (f + 2), FONT) end
    for i = 1, #self.why do Style.text(self, S, S.dim, self.why[i], L.pad, L.mindY + (#self.mind + i - 1) * (f + 2), FONT) end
    column(self, S, L, f, 1, L.leftX, s.topL, self.headL)
    column(self, S, L, f, 2, L.rightX, s.topR, self.headR)
    -- the button: the one thing in the third colour
    local on, x, w = s.ready and s.doing == nil, L.pad, L.w - L.pad * 2
    if on then Style.fill(self, S.rowHot, x, L.btnY, w, L.btnH, S.round) else Style.fill(self, S.row or S.face, x, L.btnY, w, L.btnH, S.round) end
    Style.border(self, S.rowBorder, x, L.btnY, w, L.btnH, S.round)
    if on and self.hotC == 3 then self:drawRect(x, L.btnY, w, L.btnH, 0.12, 1, 1, 1) end
    local now = Hands.now
    if s.doing ~= nil and now ~= nil and now.action.action ~= nil then
        local c = S.rowHot
        self:drawRect(x, L.btnY + L.btnH - 3, math.floor(w * math.min(1, now.action:getJobDelta())), 3, 1, c[1], c[2], c[3])
    end
    Style.text(self, S, on and S.textHot or S.dim, self.go, x + math.floor((w - self.goW) / 2), L.btnY + math.floor((L.btnH - f) / 2), FONT)
end
function Win:prerender()
    if HN.disabled["trade.draw"] then return Side.close() end
    if self.go == nil then -- (once a session)
        self.go, self.headL, self.headR, self.none = getText("IGUI_HN_trade_do"), getText("IGUI_HN_trade_yours"), getText("IGUI_HN_trade_theirs"), getText("IGUI_HN_trade_none")
        self.goW = getTextManager():MeasureStringX(FONT, self.go)
    end
    HN.tryOnce("trade.draw", Win.paint, self)
end

---------------------------------------------------------------------------
-- The mouse
---------------------------------------------------------------------------

-- Column (1 yours, 2 theirs, 3 the button) and row, or nil.
function Win:spot(x, y)
    local L, s = self.L, Side.open
    if L == nil or s == nil then return nil end
    if y >= L.btnY and y < L.btnY + L.btnH and x >= L.pad and x < L.w - L.pad then return 3, 1 end
    if y < L.listY then return nil end
    local r = math.floor((y - L.listY) / L.step) + 1
    if r > L.rows then return nil end
    for c, cx in ipairs({ L.leftX, L.rightX }) do
        if x >= cx and x < cx + L.colW then
            local i = (c == 1 and s.topL or s.topR) + r - 1
            if self.cols[c][i] ~= nil then return c, i end
            return c, nil
        end
    end
    return nil
end

-- by: 1 more, or -1 back.
function TP.click(c, i, by)
    local s, w = Side.open, Side.win
    if s == nil or s.doing ~= nil then return end
    if c == 3 then
        if s.ready and by == 1 then TP.swap(s) end
        return
    end
    local row = w.cols[c][i]
    if row == nil then return end
    local side = c == 1 and "yours" or "theirs"
    local inn = s.inn[side]
    local n, all = inn[row.g.key] or 0, 0
    for _, k in pairs(inn) do all = all + k end
    if by == 1 then
        if n >= #row.g.items then n = 0
        elseif all >= Trade.MOST then return
        else n = n + 1 end
    else n = math.max(0, n - 1) end
    inn[row.g.key] = n > 0 and n or nil
    w:fill()
end

function TP.swap(s)
    local yours, theirs = TP.offer(s)
    s.doing = true
    UI.work()
    local things = {}
    for i = 1, #yours do things[i] = yours[i].item end
    Hands.swap(s.player, s.id, things, function()
        s.doing = nil
        local v, r = Trade.seal(s.id, s.player, yours, theirs)
        if v ~= nil then
            s.inn = { yours = {}, theirs = {} }
            Talk.tell(s.id, r.forced and "swapsour" or v == "rich" and "swaprichdone" or "swapdone")
        elseif r ~= "gone" and r ~= "full" then Talk.tell(s.id, "swap" .. r) end
        UI.refill()
        if Side.open == s then Side.again() end
    end, function()
        s.doing = nil
        if Side.open == s then Side.again() end
    end)
end

-- (v0.2.124: pressed and let go on the same thing, see the panel this is made from)
function Win:under(x, y)
    if self:closeAt(x, y) then return "close" end
    local c, i = self:spot(x, y)
    return c ~= nil and i ~= nil and c * 10000 + i or nil
end
function Win:onMouseUp(x, y)
    local on = self.downOn
    self.downOn = nil
    if on == nil or on ~= self:under(x, y) then return true end
    if on == "close" then Side.close() return true end
    local c, i = self:spot(x, y)
    HN.tryOnce("trade.click", TP.click, c, i, 1)
    return true
end
function Win:onRightMouseDown(x, y) self.downRight = self:under(x, y) return true end
function Win:onRightMouseUp(x, y)
    local on = self.downRight
    self.downRight = nil
    if on == nil or on == "close" or on ~= self:under(x, y) then return true end
    local c, i = self:spot(x, y)
    HN.tryOnce("trade.click", TP.click, c, i, -1)
    return true
end
function Win:onMouseMove() self.hotC, self.hotI = self:spot(self:getMouseX(), self:getMouseY()) return true end
function Win:onMouseMoveOutside() self.hotC, self.hotI = nil, nil end
function Win:onMouseWheel(del)
    local s, L = Side.open, self.L
    if s == nil or L == nil then return true end
    local right = self:getMouseX() >= L.rightX
    local list, top = right and s.right or s.left, right and s.topR or s.topL
    top = math.max(1, math.min(#list - L.rows + 1, top + (del > 0 and 1 or -1)))
    if right then s.topR = top else s.topL = top end
    return true
end

-- For the talk: what lies between you (HN_Moment), and doing it.
HN.Moment.deal = function()
    local s = Side.open
    if s == nil or s.kind ~= "trade" or s.doing ~= nil then return nil end
    local yours, theirs = TP.offer(s)
    if #yours == 0 or #theirs == 0 then return nil end
    return { id = s.id, yours = yours[1].e.d, theirs = theirs[1].d, verdict = s.verdict, need = s.need }
end
HN.Moment.swap = function() local s = Side.open if s ~= nil and s.kind == "trade" and s.ready and s.doing == nil then TP.swap(s) end end

return TP
