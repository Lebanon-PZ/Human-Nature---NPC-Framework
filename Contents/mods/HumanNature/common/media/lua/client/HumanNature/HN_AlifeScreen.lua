require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_AlifeImport"
require "HumanNature/HN_Options"
require "HumanNature/HN_Style"
require "HumanNature/HN_TalkUI"
require "ISUI/ISPanel"

local HN = HumanNature
local Import, Style, Options = HN.AlifeImport, HN.Style, HN.Options
local FONT = UIFont.Small

local Screen = { win = nil }
HN.AlifeScreen = Screen
Screen.WIDE, Screen.MOST_W = 46, 0.8
Screen.NAMES = 12

local function T(key, ...) return getText("IGUI_HN_alife_" .. key, ...) end

function Screen.ask(plan)
    local n, far = plan.come, plan.n.far or 0
    local out = { T("ask"), n > 0 and T("near", tostring(n), tostring(Import.NEAR)) or T("nobody", tostring(Import.NEAR)) }
    if far > 0 then out[#out + 1] = T("far", tostring(far)) end
    local here = plan.n.here or 0
    if here > 0 then out[#out + 1] = T("here", tostring(here)) end
    if n > 0 then out[#out + 1] = T("backup") end
    out[#out + 1] = T("bodies")
    out[#out + 1] = T("not")
    local rows = {}
    if n > 0 then rows[1] = { "run", T("do_run") } end
    rows[#rows + 1] = { "close", T("do_later") }
    if (Import.state().runs or 0) == 0 then rows[#rows + 1] = { "never", T("do_never") } end
    return out, rows
end
function Screen.told(run)
    local l, out = {}, {}
    for i = 1, math.min(#run.brought, Screen.NAMES) do l[i] = run.brought[i] end
    if #run.brought > #l then l[#l + 1] = T("more", tostring(#run.brought - #l)) end
    out[1] = #run.brought > 0 and T("came", tostring(#run.brought), table.concat(l, ", ")) or T("came_none")
    if run.homes > 0 then out[#out + 1] = T("homes", tostring(run.homes)) end
    for _, k in ipairs({ "here", "gone", "far", "hates", "dead", "full" }) do if (run.n[k] or 0) > 0 then out[#out + 1] = T("n_" .. k, tostring(run.n[k])) end end
    local bad = (run.n.broken or 0) + (run.n.failed or 0)
    if bad > 0 then out[#out + 1] = T("n_broken", tostring(bad)) end
    if run.things > 0 then out[#out + 1] = T("things", tostring(run.things)) end
    out[#out + 1] = run.logged and T("log", "Zomboid/mod_storage/humannature/" .. Import.FILE) or T("nolog")
    return out, { { "close", T("do_close") } }
end

local Win = ISPanel:derive("HNAlifeScreen")
Screen.Win = Win
function Win:new()
    local o = ISPanel.new(self, 0, 0, 500, 300)
    o.background = false
    o:setWantKeyEvents(true)
    return o
end
function Win:fill(texts, rows, title, does)
    self.rows, self.sel, self.does = rows, nil, does or Screen.does
    local S, tm, core = Style.get(Options.look()), getTextManager(), getCore()
    local f = tm:getFontHeight(FONT)
    self.S, self.f = S, f
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    self.pad, self.w = f, math.floor(math.min(f * Screen.WIDE, sw * Screen.MOST_W))
    self.bar = S.bar ~= nil and f + 8 or 0
    self.title = title or T("title")
    self.titleW = tm:MeasureStringX(FONT, self.title)
    self.lines, self.at = {}, {}
    local y = self.bar + self.pad
    if self.bar == 0 then self.headY = y y = y + tm:getFontHeight(UIFont.Medium) + math.floor(f / 2) end
    for i = 1, #texts do
        for _, l in ipairs(HN.TalkUI.wrap(texts[i], FONT, self.w - self.pad * 2)) do
            self.lines[#self.lines + 1], self.at[#self.at + 1] = l, y
            y = y + f
        end
        y = y + math.floor(f / 2)
    end
    self.rowH, self.rowsY = f + math.floor(f * 0.7), y + math.floor(f / 2)
    self.step = self.rowH + S.gap * 4
    local h = self.rowsY + #rows * self.step + self.pad
    self:setWidth(self.w) self:setHeight(h)
    self:setX(math.floor((sw - self.w) / 2)) self:setY(math.max(0, math.floor((sh - h) / 2)))
end
local NUM = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "" }
function Win.draw(self)
    local S = self.S
    Style.frame(self, S, 0, 0, self.w, self.height)
    self:drawRect(0, 0, self.w, self.height, 0.35, 0, 0, 0)
    Style.bar(self, S, 0, 0, self.w, self.bar, self.title, self.titleW, FONT, self.f)
    if self.headY ~= nil and self.bar == 0 then Style.text(self, S, S.line, self.title, self.pad, self.headY, UIFont.Medium) end
    for i = 1, #self.lines do Style.text(self, S, S.text, self.lines[i], self.pad, self.at[i], FONT) end
    for i = 1, #self.rows do Style.row(self, S, 0, self.rowsY + (i - 1) * self.step, self.w, self.rowH, NUM[i], self.rows[i][2], i == self.sel, FONT, self.f) end
end
function Win:prerender()
    if HN.disabled["alife.draw"] then return Screen.close() end
    HN.tryOnce("alife.draw", Win.draw, self)
end
function Win:render() end
function Win:under(x, y)
    if x < 0 or x > self.w then return nil end
    local i = math.floor((y - self.rowsY) / self.step) + 1
    return self.rows[i] ~= nil and y >= self.rowsY and i or nil
end
function Win:onMouseDown(x, y) self.down = self:under(x, y) return true end
function Win:onMouseUp(x, y)
    local i = self:under(x, y)
    if i ~= nil and i == self.down then self.does(self.rows[i][1]) end
    self.down = nil
    return true
end
function Win:onMouseMove() self.sel = self:under(self:getMouseX(), self:getMouseY()) return true end
function Win:onMouseMoveOutside() self.sel = nil end
function Win:onRightMouseDown() return true end
function Win:onRightMouseUp() return true end
function Win:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE or key >= Keyboard.KEY_1 and key < Keyboard.KEY_1 + #self.rows end
function Win:onKeyRelease(key)
    if key == Keyboard.KEY_ESCAPE then return self.does("close") end
    local r = self.rows[key - Keyboard.KEY_1 + 1]
    if r ~= nil then self.does(r[1]) end
end
function Win:onJoypadDirUp() self.sel = (self.sel or 1) > 1 and self.sel - 1 or #self.rows end
function Win:onJoypadDirDown() self.sel = (self.sel or 0) < #self.rows and (self.sel or 0) + 1 or 1 end
function Win:onJoypadDown(button)
    if button == Joypad.AButton and self.sel ~= nil then self.does(self.rows[self.sel][1])
    elseif button == Joypad.BButton then self.does("close") end
end

local function pause()
    HN.tryOnce("alife.pause", function()
        local sc = UIManager.getSpeedControls()
        if Screen.speed ~= nil or sc:getCurrentGameSpeed() == 0 then return end
        Screen.speed = sc:getCurrentGameSpeed()
        UIManager.setShowPausedMessage(false)
        sc:SetCurrentGameSpeed(0)
    end)
end
local function go()
    local speed = Screen.speed
    Screen.speed = nil
    if speed == nil then return end
    HN.tryOnce("alife.go", function()
        local sc = UIManager.getSpeedControls()
        if sc:getCurrentGameSpeed() == 0 then sc:SetCurrentGameSpeed(speed) end
        UIManager.setShowPausedMessage(true)
    end)
end
function Screen.show(texts, rows)
    if Screen.win == nil then
        local w = Win:new()
        w:initialise()
        w:addToUIManager()
        Screen.win = w
        if JoypadState ~= nil and JoypadState.players ~= nil and JoypadState.players[1] ~= nil then HN.tryOnce("alife.pad", function()
            JoypadState.players[1].activeWhilePaused = true
            setJoypadFocus(0, w)
        end) end
    end
    Screen.win:fill(texts, rows)
    Screen.win:bringToTop()
    pause()
end
function Screen.close()
    local w = Screen.win
    Screen.win = nil
    if w ~= nil then
        w:setVisible(false)
        w:removeFromUIManager()
        if JoypadState ~= nil and JoypadState.players ~= nil and JoypadState.players[1] ~= nil then HN.tryOnce("alife.padOff", function()
            JoypadState.players[1].activeWhilePaused = nil
            setJoypadFocus(0, nil)
        end) end
    end
    go()
end
function Screen.does(act)
    if act == "run" then
        local run, why = Import.run()
        if run == nil then return Screen.show({ T("why_" .. why) }, { { "close", T("do_close") } }) end
        return Screen.show(Screen.told(run))
    elseif act == "never" then Import.state().never = true end
    Screen.close()
end
function Screen.open()
    local p = getSpecificPlayer(0)
    local why = (not HN.RT.active or p == nil) and "off" or not Import.there() and "none" or Import.isOn() and "on" or nil
    if why ~= nil then
        if p ~= nil then Screen.show({ T("why_" .. why) }, { { "close", T("do_close") } }) end
        return why
    end
    Screen.show(Screen.ask(Import.look(p:getX(), p:getY())))
end

local function first()
    Events.OnTick.Remove(first)
    HN.tryOnce("alife.first", function()
        if not HN.RT.active or not Import.there() then return end
        if Import.isOn() then return HN.say("this world has people from A-Life. To bring them over, switch A-Life off and open the world again") end
        local s = Import.state()
        if s.never or (s.runs or 0) > 0 then return end
        Screen.open()
    end)
end
Events.OnGameStart.Add(function()
    Screen.win, Screen.speed = nil, nil
    if ModData.exists(Import.TABLE) == true then Events.OnTick.Add(first) end
end)

HN.tryOnce("alife.option", function()
    local page = PZAPI.ModOptions:getOptions("HumanNature")
    if page ~= nil then page:addButton("alife", "IGUI_HN_alife_opt", "IGUI_HN_alife_opt_tip", function() HN.tryOnce("alife.open", Screen.open) end) end
end)

return Screen
