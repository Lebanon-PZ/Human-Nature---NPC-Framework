-- HN_Pad.lua (v0.2.124, ui-plan.md U5): everything from the couch, with a controller.
--
-- Facing a survivor, the game's own interact button (A at first) says Talk, unless there is a
-- door or a window to be used there and they stand further off than that. In the talk window: up
-- and down, A to say it, B to leave, X for a swap, Y to see to their wounds. In a panel beside it:
-- up and down, A to take a row, B back to the talk; in the swap also left and right between the
-- two columns, X to take one back, Y to swap. LB and RB move between the talk and the panel.
-- What the buttons do stands at the foot of the window while a controller is in use.
--
-- Nothing of the game's is replaced: its prompt function is called first, and ours fills the
-- button in when there is nothing better to do there.
--
-- Call rate: the game asks for its prompts each frame with a controller on; ours is one compare
-- then (who is meant is worked out by HN_TalkUI four times a second). Else on a press.
-- Read from vanilla 42.23: ISButtonPrompt (getBestInteractButtonAction, setButtonBindingPrompt),
-- JoypadState.players, setJoypadFocus, getJoypadFocus.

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

Pad.NEAR = 2                -- nearer than this, talking comes before a door
function Pad.on() return JoypadState ~= nil and JoypadState.players ~= nil and JoypadState.players[1] ~= nil end
local function focus(w) if Pad.on() then setJoypadFocus(0, w) end end

---------------------------------------------------------------------------
-- In the street
---------------------------------------------------------------------------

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

---------------------------------------------------------------------------
-- The talk window
---------------------------------------------------------------------------

local TW = UI.Win
local down = TW.onJoypadDown
function TW:onJoypadDown(button)
    if button == Joypad.XButton and Side.open == nil then HN.Talk.bring(UI.open, "trade.swap") UI.refill()
    elseif button == Joypad.YButton and Side.open == nil then HN.Talk.bring(UI.open, "aid.tend") UI.refill()
    elseif (button == Joypad.RBumper or button == Joypad.LBumper) and Side.open ~= nil then focus(Side.win)
    else down(self, button) end
end
-- (the feet of the window: HN_TalkUI asks)
UI.footHook = function(kind)
    if not Pad.on() then return nil end
    if kind == nil then return getText("IGUI_HNT_pad_answer"), getText("IGUI_HNT_pad_leave") end
    return getText(kind == "trade" and "IGUI_HNT_pad_trade" or "IGUI_HNT_pad_side"), getText("IGUI_HNT_pad_close")
end
-- (v0.2.124: their buttons work with the clock stopped for the talk)
Side.Win.activeWhilePaused = true

---------------------------------------------------------------------------
-- The panels
---------------------------------------------------------------------------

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
    if c ~= 3 then -- (in sight)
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

-- A panel that opens takes the controller; one that closes gives it back to the talk.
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

-- The checklist (test window): what to try by hand; nothing here can press a real button.
Pad.LIST = { "Walk up to a survivor and face them: the interact button says Talk", "Press it: the talk opens; up and down, A to say it, B to leave",
    "X in the talk: the swap; left and right between the columns, A to add, X to take back, Y to swap", "Y in the talk: their wounds; A picks a part and what to do about it",
    "LB or RB: from the panel to the talk and back", "Facing somebody with a door between you: the door comes first unless they are right beside you" }
function Pad.checklist(player)
    for i = 1, #Pad.LIST do HN.log("CONTROLLER " .. i .. ": " .. Pad.LIST[i]) end
    HN.RT.say(player or getSpecificPlayer(0), Pad.on() and "Controller checklist: " .. #Pad.LIST .. " things to try, in the console" or "Controller checklist: no controller in use (the list is in the console)")
end

return Pad
