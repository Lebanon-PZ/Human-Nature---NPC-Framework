-- HN_TalkUI.lua (v0.2.105, ui-plan.md U1): the buttons by the hotbar and the talk window.
--
-- The buttons (the prompt). Face a survivor within a few tiles and Talk, Trade and Medical
-- show just above the hotbar. Talk has its key on it (HN_Options; T at first). Trade and
-- Medical are clicked. Medical (v0.2.112) opens the talk at "Let me see to that wound"; Trade
-- (v0.2.117) at "Do you want to swap something?". A button
-- that can't be used now is dimmed and says why in a word. Nobody faced: nothing on screen.
--
-- The window. Their portrait, "Stranger", a grey line for what you notice about them, what
-- they say, and what you can say back, by number, by mouse, or on a controller. It opens
-- above the hotbar and grows upward from there. It can be dragged by anything but the
-- replies, and remembers its spot (Joe, 2026-12-23). A button in the options puts it back.
-- Esc, the Talk key or a goodbye closes it; walking off or danger does too (HN_Talk decides,
-- and tells UI.onEnd).
--
-- Every size is a multiple of the height of the player's own small font, so it follows their
-- font setting and their screen: no wider than two fifths of the screen, no higher than about
-- a third. Replies that don't fit are scrolled.
--
-- The game's clock: it runs on, or stops while the window is open, by the player's option.
--
-- Call rate:
--  * "talk.ui", four times a second, once for all: with no survivor's body in the world, one
--    look at an empty table. With some: one distance each, and for those within 5 tiles one
--    facing sum and one "can I see that square?". Four times, so that it feels at once when
--    you turn to somebody. With the window open instead: six compares, and once a second the
--    hold is renewed.
--  * Drawing: each frame, by the game, only while the prompt or the window is up. No tables
--    and no strings are made in it; texts are measured and wrapped when they change.
--  * Keys: OnKeyPressed fires once per key press: one compare unless it is the Talk key.
--
-- Read from vanilla 42.23: ISPanel, ISUI3DModel (setCharacter takes any IHumanVisual, which a
-- zombie body is), ISHandcraftWindow (isKeyConsumed / onKeyRelease: a window that wants keys
-- gets them before the hotbar and the Esc menu do), ISHotbar (getPlayerHotbar), JoyPadSetup
-- (setJoypadFocus), ISModalDialog (which sets the game back to normal speed as it closes, so
-- it is not used), ModStorage (reader, writer, exists), IsoGridSquare.isCanSee(int).

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Options"
require "HumanNature/HN_Style"
require "ISUI/ISPanel"
require "ISUI/ISUI3DModel"

local HN = HumanNature
local RT, Talk, Style, Options = HN.RT, HN.Talk, HN.Style, HN.Options

local UI = {}
HN.TalkUI = UI

UI.LOOK_MS = 250         -- the prompt's look round
UI.RENEW_MS = 1000       -- the open window renews the hold
UI.PAUSE_AFTER_MS = 700  -- (the option to pause) they have stopped and turned by then
UI.WIDE = 38             -- the window is this many times the font's height wide ...
UI.MOST_W, UI.MOST_H = 0.4, 0.34 -- ... and at most these shares of the screen
UI.MIN_W, UI.MIN_ROWS = 320, 2
UI.FACE_ZOOM, UI.FACE_Y = 14, -0.85 -- the portrait: head and shoulders
UI.FILE = "HumanNature_ui.txt"
UI.who = nil             -- the survivor the buttons are for, or nil
UI.whoWhy = nil          -- why they can't talk now, or nil
UI.open = nil            -- the id of whoever the window is open with, or nil
UI.testLost = false      -- the Talk test: the window forgets to renew the hold

local FONT, FONT_LINE = UIFont.Small, UIFont.Medium
local NUM = { "1", "2", "3", "4", "5", "6", "7", "8", "9" }

---------------------------------------------------------------------------
-- Sizes and places
---------------------------------------------------------------------------

-- Break a text into lines no wider than w. Once per text that changes.
function UI.wrap(text, font, w)
    local tm = getTextManager()
    local out, line = {}, nil
    for word in string.gmatch(text, "%S+") do
        local try = line == nil and word or line .. " " .. word
        if line ~= nil and tm:MeasureStringX(font, try) > w then
            out[#out + 1] = line
            line = word
        else
            line = try
        end
    end
    if line ~= nil then out[#out + 1] = line end
    return out
end

-- Where everything goes. Plain numbers in, a table of plain numbers out.
--   sw, sh: the screen. f, fm: height of the small and the line font. S: the look.
--   notes, lines: how many lines of text each. picks: how many replies.
function UI.layout(sw, sh, f, fm, S, notes, lines, picks)
    local L = {}
    L.pad = math.floor(f * 0.9)
    L.w = UI.width(sw, f)
    L.bar = S.bar ~= nil and f + 8 or 0
    L.faceW, L.faceH = math.floor(f * 5.6), math.floor(f * 6.4)
    L.faceX, L.faceY = L.pad, L.bar + L.pad
    L.textX = L.pad * 2 + L.faceW
    local y = L.faceY
    L.nameY = y
    if S.bar == nil then y = y + f + math.floor(f * 0.5) end -- (with a title bar the name is in it)
    L.noteY = y
    y = y + notes * f + math.floor(f * 0.3)
    L.lineY = y
    y = y + lines * fm
    L.rowsY = math.max(y, L.faceY + L.faceH) + L.pad
    L.rowX = S.inset * L.pad
    L.rowW = L.w - L.rowX * 2
    L.rowH = f + math.floor(f * 0.7)
    L.step = L.rowH + S.gap * 4
    L.foot = f + L.pad
    local room = math.floor((sh * UI.MOST_H - L.rowsY - L.foot) / L.step)
    L.rows = math.min(picks, math.max(UI.MIN_ROWS, room))
    L.footY = L.rowsY + L.rows * L.step + math.floor(L.pad / 2)
    L.h = L.rowsY + L.rows * L.step + L.foot
    return L
end

function UI.width(sw, f)
    return math.floor(math.max(UI.MIN_W, math.min(f * UI.WIDE, sw * UI.MOST_W)))
end

-- Just above the hotbar: the middle, and the lowest a thing of ours may reach.
function UI.home()
    local core = getCore()
    local x, y = math.floor(core:getScreenWidth() / 2), core:getScreenHeight()
    local bar = getPlayerHotbar(0)
    if bar ~= nil and bar:getIsVisible() then
        x = math.floor(bar:getX() + bar:getWidth() / 2)
        y = bar:getY()
    end
    return x, math.floor(y - 8)
end

-- The spot the player dragged it to: the middle and the bottom edge, as shares of the
-- screen; or nil. Read once per session, written when a drag ends.
UI.spot, UI.spotRead = nil, false
function UI.loadSpot()
    if UI.spotRead then return end
    UI.spotRead = true
    HN.tryOnce("talkui.loadSpot", function()
        local store = getModStorage()
        if not store:exists(UI.FILE) then return end
        local r = store:reader(UI.FILE)
        if r == nil then return end
        local text = r:readLine()
        r:close()
        local x, y = string.match(text or "", "^talk (%d+) (%d+)")
        if x ~= nil then UI.spot = { x = tonumber(x) / 10000, y = tonumber(y) / 10000 } end
    end)
end
function UI.saveSpot()
    HN.tryOnce("talkui.saveSpot", function()
        local w = getModStorage():writer(UI.FILE)
        if UI.spot ~= nil then w:write("talk " .. math.floor(UI.spot.x * 10000 + 0.5) .. " " .. math.floor(UI.spot.y * 10000 + 0.5) .. "\n")
        else w:write("home\n") end
        w:close()
    end)
end

-- What the place depends on, as one number: changed, and it is worked out again.
local function placeSum()
    local x, y = UI.home()
    return x * 10000 + y
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local Win = ISPanel:derive("HNTalkWindow")
UI.Win = Win

function Win:new()
    local o = ISPanel.new(self, 0, 0, 400, 200)
    o.background = false
    o.sel, o.top = 1, 1
    o.activeWhilePaused = true -- (v0.2.124: a controller's buttons, with the clock stopped for the talk)
    o:setWantKeyEvents(true)
    return o
end

function Win:createChildren()
    ISPanel.createChildren(self)
    HN.tryOnce("talkui.face", function()
        local face = ISUI3DModel:new(0, 0, 100, 100)
        -- (the game's portrait turns when dragged; ours is part of what the window is dragged by)
        face.onMouseDown = function() return false end
        face.onMouseUp = function() return false end
        face.onMouseMove = function() return false end
        face.onMouseMoveOutside = function() return false end
        face.onMouseUpOutside = function() return false end
        self:addChild(face)
        face:setState("idle")
        face:setDirection(IsoDirections.S)
        face:setIsometric(false)
        face:setAnimateWhilePaused(true)
        face:setZoom(UI.FACE_ZOOM)
        face:setYOffset(UI.FACE_Y)
        self.face = face
    end)
end

function Win:showFace(body)
    self.faceOf = nil
    if self.face == nil then return end
    HN.tryOnce("talkui.character", function()
        self.face:setCharacter(body)
        self.faceOf = body
    end)
    self.face:setVisible(self.faceOf ~= nil)
end

-- Take in what is said now and lay it out. On opening, on an answer, on a change of look or
-- screen.
function Win:fill()
    local v = Talk.view(UI.open)
    if v == nil then return end
    self.viewN, self.lookId = v.n, Options.look()
    local S = Style.get(self.lookId)
    self.S = S
    local tm, core = getTextManager(), getCore()
    local f, fm = tm:getFontHeight(FONT), tm:getFontHeight(FONT_LINE)
    self.f, self.fm = f, fm
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    local pad = math.floor(f * 0.9)
    local textW = UI.width(sw, f) - pad * 3 - math.floor(f * 5.6)
    self.title = v.who or getText("IGUI_HNT_stranger")
    self.titleW = tm:MeasureStringX(FONT, self.title)
    local note
    if v.arm ~= nil then note = getText(v.noteKey or "IGUI_HNT_note_" .. v.note, v.arm) else note = getText(v.noteKey or "IGUI_HNT_note_" .. v.note) end
    self.notes = UI.wrap(note, FONT, textW)
    self.lines = UI.wrap(Talk.text(v.line, v.args), FONT_LINE, textW)
    if v.also ~= nil then -- (v0.3.0: in the same breath)
        for _, l in ipairs(UI.wrap(Talk.text(v.also, v.alsoArgs), FONT_LINE, textW)) do self.lines[#self.lines + 1] = l end
    end
    self.picks = {}
    for i = 1, #v.picks do
        local p = v.picks[i]
        self.picks[i] = Talk.text(p.key, p.args)
        if p.lie then self.picks[i] = getText("IGUI_HNT_lie", self.picks[i]) end -- (marked for you; they can't tell)
    end
    self:foot()
    local L = UI.layout(sw, sh, f, fm, S, #self.notes, #self.lines, #self.picks)
    self.L = L
    self.sel, self.top = 1, 1
    self:setWidth(L.w)
    self:setHeight(L.h)
    if self.face ~= nil then
        self.face:setX(L.faceX)
        self.face:setY(L.faceY)
        self.face:setWidth(L.faceW)
        self.face:setHeight(L.faceH)
    end
    self:place()
end

-- The line at the bottom: what the keys do just now. On a new line said, and when a panel opens or
-- closes beside it.
function Win:foot()
    if self.picks == nil then return end
    self.footL = getText("IGUI_HNT_answer", tostring(#self.picks))
    self.footR = getText("IGUI_HNT_leave")
    local kind = HN.SidePanel ~= nil and HN.SidePanel.open ~= nil and HN.SidePanel.open.kind or nil
    if kind == "trade" then self.footL = getText("IGUI_HNT_foot_trade") end
    if UI.footHook ~= nil then -- (v0.2.124: with a controller, HN_Pad)
        local a, b = UI.footHook(kind)
        if a ~= nil then self.footL, self.footR = a, b end
    end
    self.footW = getTextManager():MeasureStringX(FONT, self.footR)
end

-- Its bottom edge stays where it is; it grows upward. Never off the screen.
function Win:place()
    local core = getCore()
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    local cx, by = UI.home()
    if UI.spot ~= nil then cx, by = UI.spot.x * sw, UI.spot.y * sh end
    self:setX(math.floor(math.max(0, math.min(sw - self.L.w, cx - self.L.w / 2))))
    self:setY(math.floor(math.max(0, math.min(sh - self.L.h, by - self.L.h))))
    self.placed = placeSum()
    if UI.moveHook ~= nil then UI.moveHook() end
end

-- (v0.2.124) Is the reply in the third colour? With a panel open beside it only while the mouse, or
-- the controller, is on this window: one thing at a time stands out.
function Win:hot()
    if HN.SidePanel == nil or HN.SidePanel.open == nil then return true end
    if JoypadState ~= nil and JoypadState.players[1] ~= nil then return getJoypadFocus(0) == self end
    return self:isMouseOver() == true
end

function Win.draw(self)
    local S, L, f = self.S, self.L, self.f
    if L == nil then return end
    Style.frame(self, S, 0, 0, L.w, L.h)
    Style.bar(self, S, 0, 0, L.w, L.bar, self.title, self.titleW, FONT, f)
    Style.fill(self, S.face, L.faceX, L.faceY, L.faceW, L.faceH, S.round)
    Style.border(self, S.faceBorder, L.faceX, L.faceY, L.faceW, L.faceH, S.round)
    if S.bar == nil then Style.text(self, S, S.dim, self.title, L.textX, L.nameY, FONT) end
    for i = 1, #self.notes do Style.text(self, S, S.note, self.notes[i], L.textX, L.noteY + (i - 1) * f, FONT) end
    for i = 1, #self.lines do Style.text(self, S, S.line, self.lines[i], L.textX, L.lineY + (i - 1) * self.fm, FONT_LINE) end
    local hot = self:hot()
    for r = 1, L.rows do
        local i = self.top + r - 1
        if self.picks[i] ~= nil then
            Style.row(self, S, L.rowX, L.rowsY + (r - 1) * L.step, L.rowW, L.rowH, NUM[i] or "", self.picks[i], hot and i == self.sel, FONT, f)
        end
    end
    if #self.picks > L.rows then -- (v0.2.124) there is more: how far down
        local h = L.rows * L.step
        self:drawRect(L.w - 3, L.rowsY + math.floor(h * (self.top - 1) / #self.picks), 2, math.floor(h * L.rows / #self.picks), 0.6, S.dim[1], S.dim[2], S.dim[3])
    end
    Style.text(self, S, S.dim, self.footL, L.pad, L.footY, FONT)
    Style.text(self, S, S.dim, self.footR, L.w - L.pad - self.footW, L.footY, FONT)
end
-- A drawing fault shows as no window: it is put away, or they would stand there held.
function Win:prerender()
    if HN.disabled["talkui.draw"] then
        UI.close("closed")
        return
    end
    HN.tryOnce("talkui.draw", Win.draw, self)
end
function Win:render() end

-- The reply under a point, or nil.
function Win:rowAt(x, y)
    local L = self.L
    if L == nil or x < L.rowX or x >= L.rowX + L.rowW or y < L.rowsY then return nil end
    local r = math.floor((y - L.rowsY) / L.step) + 1
    if r > L.rows or y >= L.rowsY + (r - 1) * L.step + L.rowH then return nil end
    local i = self.top + r - 1
    if self.picks[i] == nil then return nil end
    return i
end
function Win:closeUnder(x, y)
    local L = self.L
    if y >= L.footY - 4 and x >= L.w - L.pad * 2 - self.footW then return true end
    if L.bar == 0 or y > L.bar then return false end
    local cx, cw = Style.closeAt(self.S, 0, L.w, L.bar)
    return x >= cx and x <= cx + cw
end

function Win:pick(i)
    if self.picks == nil or self.picks[i] == nil then return end
    if Talk.choose(UI.open, i) == true then
        self:fill()
        if UI.handsBusy() then UI.work() end
    end
end
-- (v0.2.112) What is said has changed from outside (a gift taken, a wound seen to).
function UI.refill()
    if UI.open ~= nil and UI.win ~= nil then HN.tryOnce("talkui.refill", Win.fill, UI.win) end
end

function Win:select(i)
    local n = #self.picks
    if n == 0 then return end
    if i < 1 then i = n elseif i > n then i = 1 end
    self.sel = i
    if i < self.top then self.top = i elseif i > self.top + self.L.rows - 1 then self.top = i - self.L.rows + 1 end
end

function Win:onMouseDown(x, y)
    self.downRow = self:rowAt(x, y)
    self.downClose = self.downRow == nil and self:closeUnder(x, y)
    self.moving = self.downRow == nil and not self.downClose
    self.moved = false
    self:bringToTop()
    return true
end
function Win:onMouseUp(x, y)
    if self.moving then return self:dropped() end
    local row, close = self.downRow, self.downClose
    self.downRow, self.downClose = nil, false
    if row ~= nil and self:rowAt(x, y) == row then self:pick(row)
    elseif close and self:closeUnder(x, y) then UI.close("closed") end
    return true
end
function Win:onMouseUpOutside(x, y)
    self.downRow, self.downClose = nil, false
    if self.moving then self:dropped() end
end
function Win:dropped()
    self.moving = false
    if not self.moved then return true end
    local core = getCore()
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    -- (twice: the first puts it back on the screen, the second is the spot that is kept)
    for _ = 1, 2 do
        UI.spot = { x = (self.x + self.L.w / 2) / sw, y = (self.y + self.L.h) / sh }
        self:place()
    end
    UI.saveSpot()
    return true
end
function Win:drag(dx, dy)
    if dx == 0 and dy == 0 then return end
    self.moved = true
    self:setX(self.x + dx)
    self:setY(self.y + dy)
    if UI.moveHook ~= nil then UI.moveHook() end
end
function Win:onMouseMove(dx, dy)
    if self.moving then self:drag(dx, dy) return true end
    if dx ~= 0 or dy ~= 0 then
        local i = self:rowAt(self:getMouseX(), self:getMouseY())
        if i ~= nil then self.sel = i end
    end
    return true
end
function Win:onMouseMoveOutside(dx, dy)
    if self.moving then self:drag(dx, dy) end
end
function Win:onMouseWheel(del)
    local n = #self.picks - self.L.rows
    if n <= 0 then return true end
    self.top = math.max(1, math.min(n + 1, self.top + (del > 0 and 1 or -1)))
    return true
end
function Win:onRightMouseUp() return true end
function Win:onRightMouseDown() return true end

-- Its keys while it is open: every number (or the hotbar would swap your weapon), Esc (or
-- the game's menu would open) and the Talk key.
function Win:isKeyConsumed(key)
    return key == Keyboard.KEY_ESCAPE or key == Options.talkKey() or (key >= Keyboard.KEY_1 and key < Keyboard.KEY_1 + 9)
end
function Win:onKeyRelease(key)
    if key == Keyboard.KEY_ESCAPE or key == Options.talkKey() then
        UI.close("closed")
    elseif key >= Keyboard.KEY_1 and key < Keyboard.KEY_1 + 9 then
        self:pick(key - Keyboard.KEY_1 + 1)
    end
end

function Win:onJoypadDown(button)
    if button == Joypad.AButton then self:pick(self.sel) elseif button == Joypad.BButton then UI.close("closed") end
end
function Win:onJoypadDirUp() self:select(self.sel - 1) end
function Win:onJoypadDirDown() self:select(self.sel + 1) end

---------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------

-- (v0.2.112) Something is being done with hands (yours, or theirs on you): the clock must run,
-- whatever the option says; it is stopped again when they are still.
function UI.handsBusy()
    if UI.open == nil then return false end
    local st = RT.walk[UI.open]
    return HN.Hands ~= nil and (HN.Hands.busy() or HN.Hands.waiting()) or st ~= nil and st.tend ~= nil
end
function UI.work()
    if UI.paused ~= nil then UI.unpause() end
    UI.wasPaused = false
    UI.workAt = HN.now()
end
UI.sideHook, UI.moveHook, UI.awayHook = nil, nil, nil -- the panel beside it (HN_SidePanel)

-- Talk to this survivor. Returns nil when the window is open, else why not.
-- thread: straight to this (the Medical button).
function UI.talkTo(id, thread)
    if UI.open ~= nil then return "busy" end
    local player = getSpecificPlayer(0)
    if player == nil then return "far" end
    local why = Talk.begin(id, player)
    if why ~= nil then return why end
    -- (v0.2.124) nobody talks on fast forward: back to the ordinary pace. (On the fastest, the hold on
    -- them ran out between two looks, and the window shut at once.)
    HN.tryOnce("talkui.pace", function()
        local sc = UIManager.getSpeedControls()
        if sc:getCurrentGameSpeed() > 1 then sc:SetCurrentGameSpeed(1) end
    end)
    UI.loadSpot()
    UI.hidePrompt()
    UI.open = id
    UI.openAt, UI.renewAt, UI.paused, UI.wasPaused = HN.now(), HN.now() + UI.RENEW_MS, nil, false
    local _, ok = HN.try("talkui.window", function()
        if UI.win == nil then
            UI.win = Win:new()
            UI.win:initialise()
        end
        local w = UI.win
        w:addToUIManager()
        w:setVisible(true)
        w:showFace(RT.bodies[id])
        w:fill()
        w:bringToTop()
        if JoypadState ~= nil and JoypadState.players[1] ~= nil then setJoypadFocus(0, w) end
    end)
    if not ok then UI.close("closed") return nil end
    -- (v0.2.117: with the window up: a panel can only open beside it)
    if thread ~= nil then
        Talk.bring(id, thread)
        UI.refill()
    end
    return nil
end

function UI.close(why)
    local id = UI.open
    if id == nil then return end
    UI.putAway()
    Talk.finish(id, why)
end

-- The window goes; the game's speed is put back if the window stopped it.
function UI.putAway()
    UI.open = nil
    if UI.awayHook ~= nil then HN.tryOnce("talkui.side", UI.awayHook) end
    local w = UI.win
    if w ~= nil then
        w.moving = false
        HN.tryOnce("talkui.away", function()
            w:setVisible(false)
            w:removeFromUIManager()
            -- (v0.2.124: or on the panel that went with it, or every button would go to a window that is gone;
            -- and the game never takes back "works while paused" by itself)
            local pad = JoypadState ~= nil and JoypadState.players[1] or nil
            if pad ~= nil then
                local at = getJoypadFocus(0)
                if at ~= nil and (at == w or HN.SidePanel ~= nil and at == HN.SidePanel.win) then
                    setJoypadFocus(0, nil)
                    pad.activeWhilePaused = nil
                end
            end
        end)
    end
    if UI.paused ~= nil then UI.unpause() end
end
function UI.unpause()
    local speed = UI.paused
    UI.paused = nil
    HN.tryOnce("talkui.unpause", function()
        local sc = UIManager.getSpeedControls()
        if sc:getCurrentGameSpeed() == 0 then sc:SetCurrentGameSpeed(speed) end
        UIManager.setShowPausedMessage(true)
    end)
end

-- HN_Talk ended it (you walked off, danger ...).
function UI.onEnd(id, why)
    if UI.open == id then UI.putAway() end
end
Talk.endHook = UI.onEnd

-- Four times a second while the window is open.
function UI.watch(now)
    local w = UI.win
    if not Talk.held[UI.open] then return UI.putAway() end
    if now >= UI.renewAt and not UI.testLost then
        UI.renewAt = now + UI.RENEW_MS
        Talk.renew(UI.open)
    end
    if w.lookId ~= Options.look() then w:fill()
    elseif not w.moving and w.placed ~= placeSum() then w:place() end
    if UI.sideHook ~= nil then HN.tryOnce("talkui.sideWatch", UI.sideHook, now) end
    if UI.paused == nil and not UI.wasPaused and Options.pause() and now - math.max(UI.openAt, UI.workAt or 0) >= UI.PAUSE_AFTER_MS and not UI.handsBusy() then
        UI.wasPaused = true -- (once per talk: a player who starts the clock again means it)
        HN.tryOnce("talkui.pause", function()
            local sc = UIManager.getSpeedControls()
            local speed = sc:getCurrentGameSpeed()
            if speed == 0 then return end
            UIManager.setShowPausedMessage(false)
            sc:SetCurrentGameSpeed(0)
            UI.paused = speed
        end)
    end
end

---------------------------------------------------------------------------
-- The prompt
---------------------------------------------------------------------------

local Prompt = ISPanel:derive("HNTalkPrompt")
UI.Prompt = Prompt

function Prompt:new()
    local o = ISPanel.new(self, 0, 0, 100, 20)
    o.background = false
    o.chips = { { id = "talk" }, { id = "trade" }, { id = "medical" } }
    return o
end

-- Measure and place the buttons. When what they say changes, or the look, or the place.
function Prompt:fill(why)
    local tm = getTextManager()
    local f = tm:getFontHeight(FONT)
    self.f, self.why, self.lookId, self.keyCode = f, why, Options.look(), Options.talkKey()
    self.S = Style.get(self.lookId)
    local h = f + 12
    local gap, x = math.floor(f / 2), 0
    for i = 1, #self.chips do
        local c = self.chips[i]
        c.label = getText("IGUI_HN_chip_" .. c.id)
        c.key, c.why = nil, nil
        if c.id ~= "talk" and why ~= nil then c.why = "" end -- (dimmed as Talk is, which says why)
        if c.id == "talk" then
            c.key = getKeyName(self.keyCode)
            if why ~= nil then c.why = getText("IGUI_HN_why_" .. why) end
        end
        c.labelW = tm:MeasureStringX(FONT, c.label)
        c.x = x
        c.w = c.labelW + gap * 2
        if c.key ~= nil then c.w = c.w + 4 + h - 8 end
        if c.why ~= nil and c.why ~= "" then c.w = c.w + gap + tm:MeasureStringX(FONT, c.why) end
        x = x + c.w + gap
    end
    self:setWidth(x - gap)
    self:setHeight(h)
    local cx, by = UI.home()
    self:setX(math.floor(cx - self.width / 2))
    self:setY(by - h)
    self.placed = placeSum()
end

function Prompt:chipAt(x, y)
    if y < 0 or y > self.height then return nil end
    for i = 1, #self.chips do
        local c = self.chips[i]
        if c.x ~= nil and x >= c.x and x < c.x + c.w then return c end
    end
    return nil
end
function Prompt.draw(self)
    if self.S == nil then return end
    local over = nil
    if self:isMouseOver() then over = self:chipAt(self:getMouseX(), self:getMouseY()) end
    for i = 1, #self.chips do
        local c = self.chips[i]
        Style.chip(self, self.S, c.x, 0, c.w, self.height, c.key, c.label, c.labelW, c.why, over == c, FONT, self.f)
    end
end
function Prompt:prerender() HN.tryOnce("talkui.drawPrompt", Prompt.draw, self) end
function Prompt:render() end
function Prompt:onMouseDown() return true end
function Prompt:onMouseUp(x, y)
    local c = self:chipAt(x, y)
    if c ~= nil and c.id == "talk" then UI.ask() elseif c ~= nil and c.id == "medical" and c.why == nil then UI.ask("aid.tend") elseif c ~= nil and c.id == "trade" and c.why == nil then UI.ask("trade.swap") end
    return true
end

function UI.hidePrompt()
    UI.who, UI.whoWhy = nil, nil
    local p = UI.prompt
    if p == nil or not p.up then return end
    p.up = false
    p:setVisible(false)
    p:removeFromUIManager()
end

function UI.showPrompt(id, why)
    UI.who, UI.whoWhy = id, why
    local p = UI.prompt
    if p == nil then
        p = Prompt:new()
        p:initialise()
        UI.prompt = p
    end
    if not p.up then
        p.up = true
        p:addToUIManager()
        p:setVisible(true)
        p.lookId = nil
    end
    if p.why ~= why or p.lookId ~= Options.look() or p.keyCode ~= Options.talkKey() or p.placed ~= placeSum() then p:fill(why) end
end

-- (v0.2.120) What you have heard is kept with your character.
if HN.Manner ~= nil then HN.Manner.store = function()
    local p = getSpecificPlayer(0)
    if p == nil then return nil end
    local md = p:getModData()
    md.HumanNatureHeard = md.HumanNatureHeard or {}
    return md.HumanNatureHeard
end end

-- The Talk key or its button.
function UI.ask(thread)
    if UI.open ~= nil or UI.who == nil then return end
    UI.talkTo(UI.who, thread)
end

local function seen(body)
    local sq = body:getCurrentSquare()
    return sq ~= nil and sq:isCanSee(0) == true
end
UI.seen = seen

function UI.lookRound(now)
    local any = false
    for _ in pairs(RT.bodies) do any = true break end
    if not any then return UI.hidePrompt() end
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() or p:isAsleep() or p:getVehicle() ~= nil then return UI.hidePrompt() end
    local id = Talk.pick(p:getX(), p:getY(), p:getZ(), p:getForwardDirectionX(), p:getForwardDirectionY(), RT.bodies, UI.who, seen)
    if id == nil then return UI.hidePrompt() end
    UI.showPrompt(id, Talk.can(RT.bodies[id], HN.Store.get(id), RT.walkState(id), p, now))
end

function UI.tick(now)
    if not RT.active then return end
    if UI.open ~= nil then return UI.watch(now) end
    UI.lookRound(now)
end
HN.Sched:add({ name = "talk.ui", every = UI.LOOK_MS, clock = "game", perNpc = false, fn = UI.tick, minRealMs = RT.FAST_CAP_MS,
    why = "who are you facing; is the open talk window still wanted" })

-- Once per key press: one compare unless it is our key. (While the window is open the key
-- goes to the window and does not come here.)
function UI.onKeyPressed(key)
    if key ~= Options.talkKey() or UI.who == nil or not RT.active then return end
    if MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance:isReallyVisible() then return end -- (v0.2.124: not over the game's menu)
    HN.tryOnce("talkui.ask", UI.ask, nil)
end

-- A new world: whatever is left of the old one goes.
function UI.reset()
    if UI.open ~= nil then UI.putAway() end
    UI.hidePrompt()
    UI.win, UI.prompt = nil, nil
    UI.testLost = false
end

function UI.onResolutionChange()
    HN.tryOnce("talkui.resize", function()
        if UI.open ~= nil and UI.win ~= nil then UI.win:fill() end
        if UI.prompt ~= nil and UI.prompt.up then UI.prompt:fill(UI.prompt.why) end
    end)
end

Options.placeHook = function()
    UI.spotRead, UI.spot = true, nil
    UI.saveSpot()
    if UI.open ~= nil and UI.win ~= nil then UI.win:place() end
end

Events.OnKeyPressed.Add(UI.onKeyPressed)
Events.OnResolutionChange.Add(UI.onResolutionChange)
Events.OnGameStart.Add(UI.reset)

return UI
