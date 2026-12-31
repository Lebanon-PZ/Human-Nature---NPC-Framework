require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Options"
require "HumanNature/HN_Style"
require "HumanNature/HN_First"
require "HumanNature/HN_TalkUI"
require "ISUI/ISPanel"

local HN = HumanNature
local Style, Options, First = HN.Style, HN.Options, HN.First

local Guide = { win = nil, page = 1 }
HN.Guide = Guide
Guide.WIDE, Guide.MOST_W = 34, 0.86
Guide.LOOK_MS = 500
local HEAD, FONT, SMALL = UIFont.NewLarge or UIFont.Large, UIFont.NewMedium or UIFont.Medium, UIFont.NewSmall or UIFont.Small
local EMBER = { 0.886, 0.439, 0.173 }
local function T(k, ...) return getText("IGUI_HN_guide_" .. k, ...) end

local function emote() return HN.tryOnce("guide.emote", function() return getKeyName(getCore():getKey(KeybindId.EMOTE)) end) or "Q" end
Guide.PAGES = {
    { head = "1", rows = { { "base_house", "1_a" }, { "base_gift", "1_b" }, { "base_warn", "1_c" } } },
    { head = "2", rows = { { "base_talk", "2_a", key = function() return Options.keyName(Options.talkKey()) end, pad = "A" }, { "hold", "2_b", key = emote, pad = false }, { "fire", "2_c" } } },
    { head = "3", rows = { { "with", "3_a" }, { "more", "3_b", key = function() return Options.keyName(Options.wheelKey()) end, pad = "LB" }, { "feed", "3_c" } } },
    { head = "4", rows = { { "base_house", "4_a", key = function() return Options.keyName(Options.baseKey()) end, pad = false },
        { "base_radio", "4_b", key = function() return HN.RadioUI ~= nil and Options.keyName(HN.RadioUI.key()) or nil end, pad = false },
        { "base_folk", "4_c", key = function() return HN.Others ~= nil and Options.keyName(HN.Others.key()) or nil end, pad = false } } },
}

local Win = ISPanel:derive("HNGuide")
Guide.Win = Win
function Win:new()
    local o = ISPanel.new(self, 0, 0, 600, 400)
    o.background = false
    o:setWantKeyEvents(true)
    return o
end
local function couch()
    return HN.tryOnce("guide.couch", function()
        if JoypadState == nil then return false end
        if MainScreen ~= nil and MainScreen.instance ~= nil and not MainScreen.instance.inGame then return JoypadState.getMainMenuJoypad ~= nil and JoypadState.getMainMenuJoypad() ~= nil end
        return JoypadState.players ~= nil and JoypadState.players[1] ~= nil
    end) == true
end
local function lay(p, S, tm, f, w)
    local L = { rows = {}, pic = math.floor(f * 2.6), chip = 0 }
    local pad = couch()
    for i = 1, #p.rows do
        local k = p.rows[i].key ~= nil and HN.tryOnce("guide.key", p.rows[i].key) or nil
        if pad and p.rows[i].pad ~= nil then k = p.rows[i].pad or nil end
        L.rows[i] = { pic = getTexture("media/ui/HumanNature/" .. p.rows[i][1] .. ".png"), key = k }
        if k ~= nil then L.rows[i].kw, L.rows[i].font = math.max(math.floor(f * 1.5), tm:MeasureStringX(FONT, k) + math.floor(f * 0.9)), #k == 1 and HEAD or FONT L.chip = math.max(L.chip, L.rows[i].kw) end
    end
    L.x = f + L.pic + f + (L.chip > 0 and L.chip + f or 0)
    local y = 0
    for i = 1, #p.rows do
        local r = L.rows[i]
        r.lines = HN.TalkUI.wrap(T(p.rows[i][2] .. (pad and p.rows[i].pad ~= nil and "_pad" or "")), FONT, w - L.x - f)
        r.y, r.h = y, math.max(L.pic, #r.lines * f)
        y = y + r.h + f
    end
    L.h = y
    return L
end
function Win:fill()
    local S, tm, core = Style.get(Options.look()), getTextManager(), getCore()
    local f, fh = tm:getFontHeight(FONT), tm:getFontHeight(HEAD)
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    self.S, self.f, self.fh, self.pad = S, f, fh, f
    self.w = math.floor(math.min(f * Guide.WIDE, sw * Guide.MOST_W))
    self.bar = S.bar ~= nil and f + 8 or 0
    self.title = T("title")
    self.titleW = tm:MeasureStringX(FONT, self.title)
    self.head = T("head_" .. Guide.PAGES[Guide.page].head)
    self.headY = self.bar + self.pad
    self.topY = self.headY + fh + f
    local most = 0
    for i = 1, #Guide.PAGES do
        local L = lay(Guide.PAGES[i], S, tm, f, self.w)
        most = math.max(most, L.h)
        if i == Guide.page then self.L = L end
    end
    self.lineY = self.topY + most
    self.footY = self.lineY + math.floor(f * 0.7)
    local bh = f + math.floor(f * 0.8)
    self.foot = T("foot")
    local last = Guide.page == #Guide.PAGES
    self.buttons = {}
    local function button(act, words, right, main)
        local bw = tm:MeasureStringX(FONT, words) + f * 2
        self.buttons[#self.buttons + 1] = { act = act, words = words, w = bw, h = bh, y = self.footY, x = right and right - bw or self.pad, main = main }
        return right and right - bw - math.floor(f / 2) or nil
    end
    local x = button("next", T(last and "done" or "next"), self.w - self.pad, true)
    if Guide.page > 1 then button("back", T("back"), x) end
    if not last then button("skip", T("skip")) end
    self.dotW = math.floor(f * 0.5)
    self.dotX = math.floor(self.w / 2 - #Guide.PAGES * self.dotW)
    local h = self.footY + bh + self.pad
    if last then self.noteY = self.footY + math.floor((bh - tm:getFontHeight(SMALL)) / 2) h = h else self.noteY = nil end
    self:setWidth(self.w) self:setHeight(h)
    self:setX(math.floor((sw - self.w) / 2)) self:setY(math.max(0, math.floor((sh - h) / 2)))
    self.sel = nil
end
function Win.draw(self)
    local S, L, f = self.S, self.L, self.f
    Style.frame(self, S, 0, 0, self.w, self.height)
    self:drawRect(0, 0, self.w, self.height, 0.45, 0, 0, 0)
    Style.bar(self, S, 0, 0, self.w, self.bar, self.title, self.titleW, FONT, f)
    Style.text(self, S, S.line, self.head, self.pad, self.headY, HEAD)
    local c = S.line
    for i = 1, #L.rows do
        local r = L.rows[i]
        local y = self.topY + r.y
        if r.pic ~= nil then self:drawTextureScaledAspect(r.pic, self.pad, y + math.floor((r.h - L.pic) / 2), L.pic, L.pic, 1, c[1], c[2], c[3]) end
        if r.key ~= nil then
            local kx, kh = self.pad + L.pic + f, f + math.floor(f * 0.5)
            local ky = y + math.floor((r.h - kh) / 2)
            self:drawRect(kx, ky, L.chip, kh, 0.92, c[1], c[2], c[3])
            self:drawTextCentre(r.key, kx + math.floor(L.chip / 2), ky + math.floor((kh - (r.font == HEAD and self.fh or f)) / 2), 0.08, 0.08, 0.06, 1, r.font)
        end
        local ty = y + math.floor((r.h - #r.lines * f) / 2)
        for k = 1, #r.lines do Style.text(self, S, S.text, r.lines[k], L.x, ty + (k - 1) * f, FONT) end
    end
    self:drawRect(self.pad, self.lineY, self.w - self.pad * 2, 1, 0.2, c[1], c[2], c[3])
    if self.noteY ~= nil then Style.text(self, S, S.dim, self.foot, self.pad, self.noteY, SMALL)
    else
        for i = 1, #Guide.PAGES do
            local d = self.dotW
            self:drawRect(self.dotX + (i - 1) * d * 2, self.footY + math.floor(self.buttons[1].h / 2 - d / 2), d, d, i == Guide.page and 0.95 or 0.25, c[1], c[2], c[3])
        end
    end
    for i = 1, #self.buttons do
        local b = self.buttons[i]
        local hot = i == self.sel
        if b.main then self:drawRect(b.x, b.y, b.w, b.h, hot and 1 or 0.88, EMBER[1], EMBER[2], EMBER[3])
        else self:drawRect(b.x, b.y, b.w, b.h, hot and 0.24 or 0.10, c[1], c[2], c[3]) end
        local t = b.main and 0.07 or nil
        self:drawTextCentre(b.words, b.x + math.floor(b.w / 2), b.y + math.floor((b.h - f) / 2), t or S.text[1], t or S.text[2], t or S.text[3], 1, FONT)
    end
end
function Win:prerender()
    if HN.disabled["guide.draw"] then return Guide.close() end
    HN.tryOnce("guide.draw", Win.draw, self)
end
function Win:render() end
function Win:under(x, y)
    for i = 1, #self.buttons do local b = self.buttons[i] if x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h then return i end end
    return nil
end
function Win:onMouseDown(x, y) self.down = self:under(x, y) return true end
function Win:onMouseUp(x, y)
    local i, was = self:under(x, y), self.down
    self.down = nil
    if i ~= nil and i == was then Guide.does(self.buttons[i].act) end
    return true
end
function Win:onMouseMove() self.sel = self:under(self:getMouseX(), self:getMouseY()) return true end
function Win:onMouseMoveOutside() self.sel = nil end
function Win:onRightMouseDown() return true end
function Win:onRightMouseUp() return true end
local KEYS = { [Keyboard.KEY_ESCAPE] = "skip", [Keyboard.KEY_RETURN] = "next", [Keyboard.KEY_RIGHT] = "next", [Keyboard.KEY_LEFT] = "back" }
function Win:isKeyConsumed(key) return KEYS[key] ~= nil end
function Win:onKeyRelease(key) if KEYS[key] ~= nil then Guide.does(KEYS[key]) end end
function Win:onJoypadDown(b)
    if b == Joypad.AButton then Guide.does("next") elseif b == Joypad.XButton then Guide.does("back") elseif b == Joypad.BButton then Guide.does("skip") end
end

local function pad(w, on)
    HN.tryOnce("guide.pad", function()
        if JoypadState == nil then return end
        local menu = MainScreen ~= nil and MainScreen.instance ~= nil and not MainScreen.instance.inGame
        local p = nil
        if menu then p = JoypadState.getMainMenuJoypad ~= nil and JoypadState.getMainMenuJoypad() or nil else p = JoypadState.players ~= nil and JoypadState.players[1] or nil end
        if p == nil then return end
        if menu then p.focus = on and w or MainScreen.instance updateJoypadFocus(p) return end
        p.activeWhilePaused = on or nil
        setJoypadFocus(0, on and w or nil)
    end)
end
function Guide.open()
    if Guide.win ~= nil then return false end
    Guide.page = 1
    local w = Win:new()
    w:initialise()
    w:addToUIManager()
    Guide.win = w
    w:fill()
    w:bringToTop()
    pad(w, true)
    if HN.RT.active then HN.tryOnce("guide.pause", function()
        local sc = UIManager.getSpeedControls()
        if sc:getCurrentGameSpeed() == 0 then return end
        Guide.speed = sc:getCurrentGameSpeed()
        UIManager.setShowPausedMessage(false)
        sc:SetCurrentGameSpeed(0)
    end) end
    return true
end
function Guide.close()
    local w, speed = Guide.win, Guide.speed
    Guide.win, Guide.speed = nil, nil
    if w == nil then return end
    w:setVisible(false)
    w:removeFromUIManager()
    pad(w, false)
    HN.tryOnce("guide.seen", First.learn, "guide")
    if speed ~= nil then HN.tryOnce("guide.go", function()
        local sc = UIManager.getSpeedControls()
        if sc:getCurrentGameSpeed() == 0 then sc:SetCurrentGameSpeed(speed) end
        UIManager.setShowPausedMessage(true)
    end) end
end
function Guide.does(what)
    if what == "skip" then return Guide.close() end
    local to = Guide.page + (what == "next" and 1 or -1)
    if to > #Guide.PAGES then return Guide.close() end
    if to < 1 then return end
    Guide.page = to
    HN.tryOnce("guide.fill", Win.fill, Guide.win)
end

function Guide.wait()
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() or p:isAsleep() or HN.RT.settling() then return true end
    if HN.AlifeScreen ~= nil and HN.AlifeScreen.win ~= nil or HN.TalkUI.open ~= nil then return true end
    local g = SurvivalGuide ~= nil and SurvivalGuide.instance or nil
    return g ~= nil and g:getIsVisible() == true
end
local at = 0
local function look()
    local ms = getTimestampMs()
    if ms - at < Guide.LOOK_MS and ms >= at then return end
    at = ms
    if HN.tryOnce("guide.wait", Guide.wait) ~= false then
        if HN.disabled["guide.wait"] then Events.OnTick.Remove(look) end
        return
    end
    Events.OnTick.Remove(look)
    HN.tryOnce("guide.open", Guide.open)
end
Events.OnGameStart.Add(function()
    Guide.win, Guide.speed = nil, nil
    Events.OnTick.Remove(look)
    if not HN.RT.active or First.knows("guide") then return end
    if isDebugEnabled() and HN.Auto ~= nil and getModStorage():exists(HN.Auto.CMD) then return end
    at = getTimestampMs()
    Events.OnTick.Add(look)
end)
HN.tryOnce("guide.option", function()
    local page = PZAPI.ModOptions:getOptions("HumanNature")
    if page ~= nil then page:addButton("guide", "IGUI_HN_guide_opt", "IGUI_HN_guide_opt_tip", function() HN.tryOnce("guide.open", Guide.open) end) end
end)

return Guide
