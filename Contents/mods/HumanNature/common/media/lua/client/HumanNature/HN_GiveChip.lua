require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Style"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_SidePanel"
require "HumanNature/HN_Pad"

local HN = HumanNature
local UI, Side, Talk, Style = HN.TalkUI, HN.SidePanel, HN.Talk, HN.Style

local Chip = {}
HN.GiveChip = Chip
local FONT = UIFont.Small

function Chip.any(id, player)
    local rec, st = HN.Store.get(id), HN.RT.walkState(id)
    if rec == nil then return false end
    local list = Side.yourThings(player)
    for i = 1, #list do
        local item = list[i].items[1]
        if HN.Give.offer(rec, st, HN.Carry.read(item), item) then return true end
    end
    return false
end

function Chip.hand()
    local id, player = UI.open, getSpecificPlayer(0)
    local body = id ~= nil and HN.RT.bodies[id] or nil
    if body == nil or player == nil or Side.open ~= nil or UI.handsBusy() then return end
    if not Talk.near(body, player) then
        if Talk.closerHook ~= nil then Talk.closerHook(player) end
        return
    end
    if not HN.Tend.touch(body, player) then Talk.tell(id, "aid.comeround")
    elseif not Chip.any(id, player) then Talk.tell(id, "fixfriends.givenone")
    else Talk.bring(id, "aid.give") end
    UI.refill()
end
function Chip.go()
    UI.ask()
    if UI.open ~= nil then Chip.hand() end
end

local P = UI.Prompt
local new, promptUp = P.new, P.onMouseUp
function P:new()
    local o = new(self)
    table.insert(o.chips, 2, { id = "give" })
    return o
end
function P:onMouseUp(x, y)
    local c = self:chipAt(x, y)
    if c ~= nil and c.id == "give" then
        if c.why == nil then HN.tryOnce("give.go", Chip.go) end
        return true
    end
    return promptUp(self, x, y)
end

local W = UI.Win
local foot, draw, down, up, upOutside, pad = W.foot, W.draw, W.onMouseDown, W.onMouseUp, W.onMouseUpOutside, W.onJoypadDown

function W:foot()
    foot(self)
    self.give = nil
    if self.footL == nil or Side.open ~= nil or HN.Pad.on() then return end
    local tm = getTextManager()
    local words = getText("IGUI_HN_chip_give")
    local lw = tm:MeasureStringX(FONT, words)
    self.give = { words = words, lw = lw, w = lw + math.floor(self.f / 2) * 2, left = tm:MeasureStringX(FONT, self.footL) }
end
function Chip.at(win)
    local g, L = win.give, win.L
    if g == nil or L == nil then return nil end
    local x = L.w - L.pad - win.footW - win.f - g.w
    if x < L.pad + g.left + math.floor(win.f / 2) then return nil end
    return x, L.footY - 2, g.w, win.f + 4
end
local function over(win, x, y)
    local gx, gy, gw, gh = Chip.at(win)
    return gx ~= nil and x >= gx and x < gx + gw and y >= gy and y < gy + gh
end
function W.draw(self)
    draw(self)
    local x, y, w, h = Chip.at(self)
    if x == nil then return end
    local st = HN.RT.walk[UI.open]
    local far = st ~= nil and st.talk ~= nil and st.talk.near == false
    Style.chip(self, self.S, x, y, w, h, nil, self.give.words, self.give.lw, far and "" or nil,
        self:isMouseOver() and over(self, self:getMouseX(), self:getMouseY()), FONT, self.f)
end
function W:onMouseDown(x, y)
    self.downGive = over(self, x, y)
    if not self.downGive then return down(self, x, y) end
    self.downRow, self.downClose, self.moving = nil, false, false
    self:bringToTop()
    return true
end
function W:onMouseUp(x, y)
    if not self.downGive then return up(self, x, y) end
    self.downGive = false
    if over(self, x, y) then HN.tryOnce("give.hand", Chip.hand) end
    return true
end
function W:onMouseUpOutside(x, y)
    self.downGive = false
    return upOutside(self, x, y)
end

function W:onJoypadDown(button)
    if button == Joypad.RBumper and Side.open == nil then return HN.tryOnce("give.hand", Chip.hand) end
    return pad(self, button)
end
local footHook = UI.footHook
UI.footHook = function(kind)
    if footHook == nil then return nil end
    local a, b = footHook(kind)
    if a ~= nil and kind == nil then a = getText("IGUI_HNT_pad_give", a) end
    return a, b
end

return Chip
