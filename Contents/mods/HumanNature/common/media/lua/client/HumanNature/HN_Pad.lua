require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_SidePanel"
require "HumanNature/HN_TradePanel"
require "ISUI/ISButtonPrompt"

local HN = HumanNature
local UI, Side, TP = HN.TalkUI, HN.SidePanel, HN.TradePanel

local Pad = {}
HN.Pad = Pad

Pad.NEAR = 2
function Pad.on() return JoypadState ~= nil and JoypadState.players ~= nil and JoypadState.players[1] ~= nil end
local function focus(w) if Pad.on() then setJoypadFocus(0, w) end end

function Pad.talk() UI.ask() end
function Pad.prompt(p)
    if p.player ~= 0 or UI.open ~= nil or UI.who == nil or UI.whoWhy ~= nil then return end
    if p.aPrompt ~= nil then
        local b, me = HN.RT.bodies[UI.who], getSpecificPlayer(0)
        if b == nil or me == nil or me:getVehicle() ~= nil or HN.dist2(b:getX(), b:getY(), me:getX(), me:getY()) > Pad.NEAR * Pad.NEAR then return end
    end
    p:setButtonBindingPrompt(CharacterJoypadButtonBinding.Interact, getText("IGUI_HN_chip_talk"), Pad.talk)
end
if ISButtonPrompt ~= nil and ISButtonPrompt.getBestInteractButtonAction ~= nil and not ISButtonPrompt.hnTalk then
    ISButtonPrompt.hnTalk = true
    local own = ISButtonPrompt.getBestInteractButtonAction
    function ISButtonPrompt:getBestInteractButtonAction(dir)
        own(self, dir)
        HN.tryOnce("pad.prompt", Pad.prompt, self)
    end
end

local TW = UI.Win
local down = TW.onJoypadDown
function TW:onJoypadDown(button)
    if button == Joypad.XButton and Side.open == nil then HN.Talk.bring(UI.open, "trade.swap") UI.refill()
    elseif button == Joypad.YButton and Side.open == nil then HN.Talk.bring(UI.open, "aid.tend") UI.refill()
    elseif (button == Joypad.RBumper or button == Joypad.LBumper) and Side.open ~= nil then focus(Side.win)
    elseif button == Joypad.LBumper then UI.close("closed") Pad.go("orders")
    else down(self, button) end
end
UI.footHook = function(kind)
    if not Pad.on() then return nil end
    if kind == nil then return getText("IGUI_HNB_pad_answer"), getText("IGUI_HNT_pad_leave") end
    return getText(kind == "trade" and "IGUI_HNT_pad_trade" or "IGUI_HNT_pad_side"), getText("IGUI_HNT_pad_close")
end
Side.Win.activeWhilePaused = true

local SW = Side.Win
function SW:padMove(by)
    local n = #self.rows
    local i = self.sel or (by > 0 and 0 or n + 1)
    for _ = 1, n do
        i = i + by
        if i < 1 then i = n elseif i > n then i = 1 end
        local r = self.rows[i]
        if r ~= nil and (r.t == "do" or r.t == "part") then
            self.sel = i
            if i < self.top then self.top = i elseif i > self.top + self.L.rows - 1 then self.top = i - self.L.rows + 1 end
            return
        end
    end
end
function SW:onJoypadDirUp() self:padMove(-1) end
function SW:onJoypadDirDown() self:padMove(1) end
function SW:onJoypadDown(button)
    if button == Joypad.AButton then
        if self.sel ~= nil then Side.click(self.sel) if Side.open ~= nil and (self.sel == nil or self.rows[self.sel] == nil) then self.sel = nil self:padMove(1) end end
    elseif button == Joypad.BButton then Side.close()
    elseif button == Joypad.LBumper or button == Joypad.RBumper then focus(UI.win) end
end

local XW = TP.Win
local function lists(w) local s = Side.open return s ~= nil and w.cols or nil, s end
function XW:padMove(dc, di)
    local cols, s = lists(self)
    if cols == nil then return end
    local c, i = self.hotC, self.hotI
    if c == nil then c, i = #cols[1] > 0 and 1 or 2, 1
    elseif dc ~= 0 then
        if c == 3 then c = dc < 0 and 1 or 2 i = 1 else c = dc < 0 and 1 or 2 end
    elseif c == 3 then if di < 0 then c = self.lastC or 1 i = math.max(1, #cols[c]) end
    else i = i + di end
    if c ~= 3 then
        if i > #cols[c] then self.lastC = c c, i = 3, 1
        elseif i < 1 then i = 1 end
    end
    self.hotC, self.hotI = c, i
    if c ~= 3 then
        local k = c == 1 and "topL" or "topR"
        if i < s[k] then s[k] = i elseif i > s[k] + self.L.rows - 1 then s[k] = i - self.L.rows + 1 end
    end
end
function XW:onJoypadDirUp() self:padMove(0, -1) end
function XW:onJoypadDirDown() self:padMove(0, 1) end
function XW:onJoypadDirLeft() self:padMove(-1, 0) end
function XW:onJoypadDirRight() self:padMove(1, 0) end
function XW:onJoypadDown(button)
    if button == Joypad.AButton then if self.hotC ~= nil then HN.tryOnce("trade.click", TP.click, self.hotC, self.hotI, 1) end
    elseif button == Joypad.XButton then if self.hotC ~= nil and self.hotC ~= 3 then HN.tryOnce("trade.click", TP.click, self.hotC, self.hotI, -1) end
    elseif button == Joypad.YButton then HN.tryOnce("trade.click", TP.click, 3, 1, 1)
    elseif button == Joypad.BButton then Side.close()
    elseif button == Joypad.LBumper or button == Joypad.RBumper then focus(UI.win) end
end

local show, close = Side.show, Side.close
Side.show = function(kind, id, more)
    show(kind, id, more)
    if Side.open ~= nil and Side.win ~= nil and Pad.on() then
        focus(Side.win)
        Side.win:padMove(Side.win == nil and 0 or 1, 1)
    end
end
Side.close = function()
    local had = Side.open ~= nil
    close()
    if had and UI.open ~= nil and UI.win ~= nil then focus(UI.win) end
end
UI.awayHook = Side.close

Pad.OPENS = { orders = function() if HN.Wheel ~= nil then HN.Wheel.show(nil, true) end end }
Pad.MENU = { "orders", "base", "people" }
function Pad.OPENS.people()
    local O = HN.Others
    if O == nil then return end
    if O.open then focus(O.win) else O.show() end
end
function Pad.OPENS.base()
    local B = HN.BaseMode
    if B == nil then return end
    if B.on then focus(B.dock) else B.open() end
end
function Pad.keep(w)
    if not Pad.on() or getJoypadFocus(0) ~= nil then return end
    if MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance:isReallyVisible() then return end
    focus(w)
end
function Pad.go(what)
    HN.RT.after(0.2, function()
        if Pad.on() and HN.RT.active and UI.open == nil then HN.tryOnce("pad.open", Pad.OPENS[what]) end
    end)
end
local function chosen(what) Pad.go(what) end
function Pad.fill(playerNum, context, _, test)
    if test or playerNum ~= 0 or not Pad.on() or not HN.RT.active then return end
    local parent = context:addOption(getText("IGUI_HNB_pad_menu"), nil, nil)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(parent, sub)
    for i = 1, #Pad.MENU do sub:addOption(getText("IGUI_HNB_pad_do_" .. Pad.MENU[i]), Pad.MENU[i], chosen) end
end
Events.OnFillWorldObjectContextMenu.Add(function(...) HN.tryOnce("pad.menu", Pad.fill, ...) end)

Pad.LIST = { "Walk up to a survivor and face them: the interact button says Talk", "Press it: the talk opens; up and down, A to say it, B to leave",
    "X in the talk: the swap; left and right between the columns, A to add, X to take back, Y to swap", "Y in the talk: their wounds; A picks a part and what to do about it",
    "LB or RB: from the panel to the talk and back",
    "LB in a talk with no panel: the wheel of orders; up right down left, A to say it, LB or RB for the other eight, B to leave",
    "The game's own menu of what is round you: Human Nature, and the same from there",
    "X on that wheel: your base; LB, RB the tabs, the pad and A, Y the next kind, X the next floor, B to leave",
    "In it a mark on the ground: the pad moves it, A one corner, A the other; the land and a store marked so",
    "Y on that wheel: the people you know; up and down, A to open a row, B to close", "Facing somebody with a door between you: the door comes first unless they are right beside you" }
function Pad.checklist(player)
    for i = 1, #Pad.LIST do HN.log("CONTROLLER " .. i .. ": " .. Pad.LIST[i]) end
    HN.RT.say(player or getSpecificPlayer(0), Pad.on() and "Controller checklist: " .. #Pad.LIST .. " things to try, in the console" or "Controller checklist: no controller in use (the list is in the console)")
end

return Pad
