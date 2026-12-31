require "HumanNature/HN_Core"
require "HumanNature/HN_Settings"
require "HumanNature/HN_Style"
require "HumanNature/HN_Options"
require "ISUI/ISPanel"
require "ISUI/ISPanelJoypad"
require "ISUI/ISLabel"
require "OptionScreens/MainScreen"
require "OptionScreens/SandboxOptions"

local HN = HumanNature
local Settings, Style, Options = HN.Settings, HN.Style, HN.Options

local Menu = {}
HN.SetupMenu = Menu

Menu.FILE = "HumanNature_setup.txt"
Menu.v = nil
Menu.seen = false
Menu.PIC = { alone = "base_stand", quiet = "base_peace", lived = "base_people", hard = "base_raid" }
local BIG, MID, SMALL = UIFont.NewLarge or UIFont.Large, UIFont.NewMedium or UIFont.Medium, UIFont.NewSmall or UIFont.Small
local function T(k, a) if a ~= nil then return getText("IGUI_HNB_set_" .. k, a) end return getText("IGUI_HNB_set_" .. k) end

function Menu.load()
    if Menu.v ~= nil then return end
    Menu.v = Settings.defaults()
    HN.tryOnce("setup.load", function()
        local store = getModStorage()
        if not store:exists(Menu.FILE) then return end
        local r = store:reader(Menu.FILE)
        if r == nil then return end
        local line = r:readLine()
        while line ~= nil do
            local k, x = string.match(line, "^(%w+) = (%w+)")
            if k == "seen" then Menu.seen = true end
            for i = 1, k ~= nil and #Settings.LIST or 0 do local s = Settings.LIST[i] if s.k == k then Menu.v[k] = Settings.good(s, x) end end
            line = r:readLine()
        end
        r:close()
    end)
end
function Menu.save()
    HN.tryOnce("setup.save", function()
        local w = getModStorage():writer(Menu.FILE)
        w:write("seen = yes\n")
        for i = 1, #Settings.LIST do
            local k = Settings.LIST[i].k
            local x = Menu.v[k]
            w:write(k .. " = " .. (type(x) == "number" and string.format("%d", x) or tostring(x)) .. "\n")
        end
        w:close()
    end)
end

function Menu.into(options)
    Menu.load()
    HN.tryOnce("setup.into", Settings.into, options, Menu.v)
end
local function control(screen, k) return screen.controls ~= nil and screen.controls["HumanNature." .. k] or nil end
local function onPage(screen)
    local v = {}
    for i = 1, #Settings.LIST do
        local s = Settings.LIST[i]
        local c = control(screen, s.k)
        if c == nil then v[s.k] = s.d elseif s.n ~= nil then v[s.k] = c.selected elseif s.min ~= nil then v[s.k] = Settings.good(s, c:getText()) else v[s.k] = c.selected[1] == true end
    end
    return v
end
local function putOnPage(screen, v)
    for i = 1, #Settings.LIST do
        local s = Settings.LIST[i]
        local c = control(screen, s.k)
        if c ~= nil then if s.n ~= nil then c.selected = v[s.k] elseif s.min ~= nil then c:setText(string.format("%d", v[s.k])) else c.selected[1] = v[s.k] end end
    end
    local p = control(screen, "Preset")
    if p ~= nil then p.selected = Settings.which(v) end
end
Menu.onPage, Menu.putOnPage = onPage, putOnPage
function Menu.push()
    local screen = MainScreen.instance ~= nil and MainScreen.instance.sandOptions or nil
    if screen == nil or screen.presets == nil then return end
    for i = 1, #screen.presets do if not screen.presets[i].userDefined then Menu.into(screen.presets[i].options) end end
    local now = screen.presetList ~= nil and screen.presets[screen.presetList.selected] or nil
    if now ~= nil and not now.userDefined then putOnPage(screen, Menu.v) end
end

function Menu.hook()
    if MainScreen.hnSetup then return end
    MainScreen.hnSetup = true
    local preset = MainScreen.setSandboxPreset
    MainScreen.setSandboxPreset = function(self, p, ...)
        preset(self, p, ...)
        if p == nil or not p.userDefined then
            Menu.into(getSandboxOptions())
            getSandboxOptions():toLua()
        end
    end
    local add = SandboxOptionsScreen.addPresetToList
    SandboxOptionsScreen.addPresetToList = function(self, file, text, mine, ...)
        add(self, file, text, mine, ...)
        local p = not mine and self.presets[#self.presets] or nil
        if p ~= nil then Menu.into(p.options) end
    end
    local combo = SandboxOptionsScreen.onComboBoxSelected
    SandboxOptionsScreen.onComboBoxSelected = function(self, c, name, ...)
        combo(self, c, name, ...)
        HN.tryOnce("setup.page", Menu.changed, self, name)
    end
    local tick = SandboxOptionsScreen.onTickBoxSelected
    SandboxOptionsScreen.onTickBoxSelected = function(self, i, x, name, ...)
        tick(self, i, x, name, ...)
        HN.tryOnce("setup.page", Menu.changed, self, name)
    end
end
function Menu.changed(screen, name)
    if type(name) ~= "string" or string.sub(name, 1, 12) ~= "HumanNature." then return end
    local p = control(screen, "Preset")
    if p == nil then return end
    if name == "HumanNature.Preset" then
        if Settings.PRESETS[p.selected] ~= nil then putOnPage(screen, Settings.take(onPage(screen), p.selected)) end
    else p.selected = Settings.which(onPage(screen)) end
end
HN.tryOnce("setup.hook", Menu.hook)

local Screen = ISPanel:derive("HNSetupScreen")
Menu.Screen = Screen
local EMBER, INK = { 0.886, 0.439, 0.173 }, { 0.110, 0.075, 0.035 }

local function wrap(text, font, w)
    local out, now, tm = {}, "", getTextManager()
    for word in string.gmatch(text, "%S+") do
        local try = now == "" and word or now .. " " .. word
        if now ~= "" and tm:MeasureStringX(font, try) > w then out[#out + 1] = now now = word else now = try end
    end
    if now ~= "" then out[#out + 1] = now end
    return out
end
function Menu.word(s, x)
    if s.n ~= nil then return (string.gsub(getText("Sandbox_HumanNature_" .. s.k .. "_option" .. string.format("%d", x)), " %(.*%)$", "")) end
    if s.min ~= nil then return string.format("%d", x) .. (s.unit or "") end
    return T(x and "yes" or "no")
end
function Menu.about(s, x)
    if s.n ~= nil then return T(s.k .. "_" .. string.format("%d", x)) end
    if s.min ~= nil then return T(s.k) end
    return T(s.k .. "_" .. (x and "1" or "2"))
end
function Menu.step(s, by)
    local v, x = Menu.v, Menu.v[s.k]
    if s.n ~= nil then v[s.k] = HN.mod(x - 1 + by, s.n) + 1
    elseif s.min ~= nil then v[s.k] = math.max(s.min, math.min(s.max, x + by * s.step))
    else v[s.k] = not x end
    Menu.dirty()
end
function Menu.pick(i) Settings.take(Menu.v, i) Menu.dirty() end
function Menu.dirty() if Menu.screen ~= nil then Menu.screen.L = nil end end

function Screen:layout()
    local tm, v = getTextManager(), Menu.v
    local f, s, b = tm:getFontHeight(MID), tm:getFontHeight(SMALL), tm:getFontHeight(BIG)
    local sw, sh = self.width, self.height
    local L = { f = f, s = s, b = b, pad = f, cards = {}, rows = {}, hits = {}, sub = nil }
    L.w = math.min(sw - f * 2, f * 58)
    L.x = math.floor((sw - L.w) / 2)
    local inner = L.w - L.pad * 2
    L.sub = wrap(Menu.lent ~= nil and Menu.lent.sub or T("sub"), SMALL, inner)
    local which = Settings.which(v)
    local n = #Settings.PRESETS
    local gap = math.floor(f * 0.6)
    local cw = math.floor((inner - gap * (n - 1)) / n)
    local most = 0
    for i = 1, n do
        local p = Settings.PRESETS[i]
        local c = { id = p.id, name = T("p_" .. p.id), lines = wrap(T("a_" .. p.id), SMALL, cw - gap * 2), on = which == i, i = i, x = L.x + L.pad + (i - 1) * (cw + gap), w = cw }
        most = math.max(most, #c.lines)
        L.cards[i] = c
    end
    local pic = math.floor(f * 2.4)
    local ch = gap * 3 + pic + f + most * s + math.floor(gap / 2)
    local rh = f + math.floor(f * 0.55)
    local rows = 0
    for i = 1, #Settings.LIST do if Settings.counts(Settings.LIST[i], v) then rows = rows + 1 end end
    local h = L.pad * 2 + b + 6 + #L.sub * s + gap + ch + gap + rows * rh + gap + s + 8 + gap + f + gap
    L.h = math.min(sh - 8, h)
    L.y = math.max(4, math.floor((sh - L.h) / 2))
    local y = L.y + L.pad
    L.titleY, L.subY = y, y + b + 6
    y = L.subY + #L.sub * s + gap
    L.pic = pic
    for i = 1, n do
        local c = L.cards[i]
        c.y, c.h = y, ch
        L.hits[#L.hits + 1] = { x = c.x, y = c.y, w = c.w, h = c.h, id = "card" .. i, fn = function() Menu.pick(i) end }
    end
    y = y + ch + gap
    L.own = which == Settings.OWN and T("p_own") .. ": " .. T("a_own") or nil
    L.ownX = L.own ~= nil and L.x + L.w - L.pad - tm:MeasureStringX(SMALL, L.own) or nil
    local nw, vw = 0, 0
    for i = 1, #Settings.LIST do
        local q = Settings.LIST[i]
        nw = math.max(nw, tm:MeasureStringX(MID, getText("Sandbox_HumanNature_" .. q.k)))
        for x = 1, q.n or 0 do vw = math.max(vw, tm:MeasureStringX(MID, Menu.word(q, x))) end
    end
    L.nameX = L.x + L.pad
    L.valX = L.nameX + nw + f
    L.valW = vw + rh * 2 + gap * 3
    L.aboutX = L.valX + L.valW + f
    L.aboutW = L.x + L.w - L.pad - L.aboutX
    for i = 1, #Settings.LIST do
        local q = Settings.LIST[i]
        if Settings.counts(q, v) then
            local r = { q = q, y = y, h = rh, name = getText("Sandbox_HumanNature_" .. q.k), word = Menu.word(q, v[q.k]) }
            r.about = wrap(Menu.about(q, v[q.k]), SMALL, L.aboutW)
            L.rows[#L.rows + 1] = r
            L.hits[#L.hits + 1] = { x = L.valX, y = y, w = rh, h = rh, id = q.k .. "-", fn = function() Menu.step(q, -1) end }
            L.hits[#L.hits + 1] = { x = L.valX + rh, y = y, w = L.valW - rh, h = rh, id = q.k .. "+", fn = function() Menu.step(q, 1) end }
            y = y + rh
        end
    end
    y = y + gap
    L.keysY = y
    L.keys = {}
    local x = L.nameX + tm:MeasureStringX(SMALL, T("keys")) + f
    for _, k in ipairs({ { Options.talkKey(), "talk" }, { Options.wheelKey(), "wheel" }, { Options.baseKey(), "base" } }) do
        local key, text = Options.keyName(k[1]), T("key_" .. k[2])
        local kw, tw = tm:MeasureStringX(SMALL, key) + 10, tm:MeasureStringX(SMALL, text)
        L.keys[#L.keys + 1] = { x = x, key = key, w = kw, text = text }
        x = x + kw + 6 + tw + f
    end
    y = y + s + 8 + gap
    local bw = tm:MeasureStringX(MID, T("done")) + f * 4
    L.done = { x = L.x + L.w - L.pad - bw, y = y, w = bw, h = f + gap }
    L.hits[#L.hits + 1] = { x = L.done.x, y = y, w = bw, h = L.done.h, id = "done", fn = function() Menu.close() end }
    if which ~= Settings.LIVED then
        L.back = { x = L.nameX, y = y, w = tm:MeasureStringX(MID, T("back")) + f * 2, h = f + gap }
        L.hits[#L.hits + 1] = { x = L.back.x, y = y, w = L.back.w, h = L.back.h, id = "back", fn = function() Menu.pick(Settings.LIVED) end }
    end
    L.whereX = (L.back ~= nil and L.back.x + L.back.w or L.nameX - f) + f
    local right = L.done.x
    if Menu.lent == nil and HN.CustomMenu ~= nil then
        local ow = tm:MeasureStringX(MID, T("people")) + f * 2
        L.people = { x = L.done.x - gap - ow, y = y, w = ow, h = f + gap }
        right = L.people.x
        L.hits[#L.hits + 1] = { x = L.people.x, y = y, w = ow, h = L.people.h, id = "people", fn = function() HN.CustomMenu.open() end }
    end
    L.where = wrap(Menu.lent ~= nil and Menu.lent.where or T("where"), SMALL, right - L.whereX - f)
    self.L = L
    return L
end
function Screen:over(x, y)
    local L = self.L
    for i = 1, L ~= nil and #L.hits or 0 do local q = L.hits[i] if x >= q.x and x < q.x + q.w and y >= q.y and y < q.y + q.h then return q end end
    return nil
end
local texs = {}
local function tex(n) if texs[n] == nil then texs[n] = getTexture("media/ui/HumanNature/" .. n .. ".png") or false end return texs[n] or nil end
local function box(ui, x, y, w, h, c, a) ui:drawRect(x, y, w, h, a, c[1], c[2], c[3]) end
function Screen:prerender()
    local core = getCore()
    if self.width ~= core:getScreenWidth() or self.height ~= core:getScreenHeight() then
        self:setWidth(core:getScreenWidth())
        self:setHeight(core:getScreenHeight())
        self.L = nil
    end
    local L, S = self.L or self:layout(), Style.get("sleek")
    self:drawRect(0, 0, self.width, self.height, 0.62, 0, 0, 0)
    box(self, L.x, L.y, L.w, L.h, S.fill, 0.97)
    self:drawRect(L.x, L.y, L.w, 2, 1, S.line[1], S.line[2], S.line[3])
    Style.text(self, S, S.text, Menu.lent ~= nil and Menu.lent.title or T("title"), L.nameX, L.titleY, BIG)
    for i = 1, #L.sub do Style.text(self, S, S.dim, L.sub[i], L.nameX, L.subY + (i - 1) * L.s, SMALL) end
    if L.own ~= nil then Style.text(self, S, S.text, L.own, L.ownX, L.titleY + math.floor((L.b - L.s) / 2), SMALL) end
    local hot = self.pad == nil and self:over(self:getMouseX(), self:getMouseY()) or self.pad ~= nil and L.hits[self.pad] or nil
    local id = hot ~= nil and hot.id or nil
    local gap = math.floor(L.f * 0.6)
    for i = 1, #L.cards do
        local c = L.cards[i]
        if c.on then box(self, c.x, c.y, c.w, c.h, EMBER, 1) else
            box(self, c.x, c.y, c.w, c.h, S.line, id == "card" .. i and 0.14 or 0.06)
            if id == "card" .. i then self:drawRectBorder(c.x, c.y, c.w, c.h, 0.55, S.line[1], S.line[2], S.line[3]) end
        end
        local ink, soft = c.on and S.textHot or S.text, c.on and S.textHot or S.dim
        local t = tex(Menu.PIC[c.id])
        if t ~= nil then self:drawTextureScaledAspect(t, c.x + math.floor((c.w - L.pic) / 2), c.y + gap, L.pic, L.pic, 1, ink[1], ink[2], ink[3]) end
        self:drawTextCentre(c.name, c.x + math.floor(c.w / 2), c.y + gap * 2 + L.pic, ink[1], ink[2], ink[3], 1, MID)
        for k = 1, #c.lines do self:drawTextCentre(c.lines[k], c.x + math.floor(c.w / 2), c.y + gap * 2 + L.pic + L.f + math.floor(gap / 2) + (k - 1) * L.s, soft[1], soft[2], soft[3], 1, SMALL) end
    end
    for i = 1, #L.rows do
        local r = L.rows[i]
        local ty = r.y + math.floor((r.h - L.f) / 2)
        if id == r.q.k .. "-" or id == r.q.k .. "+" then box(self, L.x + 2, r.y, L.w - 4, r.h, S.line, 0.06) end
        self:drawRect(L.nameX, r.y + r.h - 1, L.w - L.pad * 2, 1, 0.10, S.line[1], S.line[2], S.line[3])
        Style.text(self, S, S.text, r.name, L.nameX, ty, MID)
        for _, side in ipairs({ { "-", "<", L.valX }, { "+", ">", L.valX + L.valW - r.h } }) do
            box(self, side[3], r.y + 2, r.h, r.h - 5, S.line, id == r.q.k .. side[1] and 0.30 or 0.10)
            self:drawTextCentre(side[2], side[3] + math.floor(r.h / 2), ty, S.text[1], S.text[2], S.text[3], 1, MID)
        end
        self:drawTextCentre(r.word, L.valX + math.floor(L.valW / 2), ty, S.text[1], S.text[2], S.text[3], 1, MID)
        for k = 1, math.min(2, #r.about) do Style.text(self, S, S.dim, r.about[k], L.aboutX, r.y + math.floor((r.h - L.s * math.min(2, #r.about)) / 2) + (k - 1) * L.s, SMALL) end
    end
    Style.text(self, S, S.dim, T("keys"), L.nameX, L.keysY + 3, SMALL)
    for i = 1, #L.keys do
        local k = L.keys[i]
        box(self, k.x, L.keysY, k.w, L.s + 6, S.line, 0.92)
        self:drawText(k.key, k.x + 5, L.keysY + 3, INK[1], INK[2], INK[3], 1, SMALL)
        Style.text(self, S, S.dim, k.text, k.x + k.w + 6, L.keysY + 3, SMALL)
    end
    for _, q in ipairs({ { L.done, "done", 0.92 }, L.back ~= nil and { L.back, "back", 0.10 } or { L.people, "people", 0.10 }, L.back ~= nil and L.people ~= nil and { L.people, "people", 0.10 } or nil }) do
        local d = q[1]
        if d == nil then break end
        box(self, d.x, d.y, d.w, d.h, S.line, id == q[2] and math.min(1, q[3] + 0.12) or q[3])
        local c = q[3] > 0.5 and INK or S.text
        self:drawTextCentre(T(q[2]), d.x + math.floor(d.w / 2), d.y + math.floor((d.h - L.f) / 2), c[1], c[2], c[3], 1, MID)
    end
    for i = 1, math.min(2, #L.where) do Style.text(self, S, S.dim, L.where[i], L.whereX, L.done.y + math.floor((L.done.h - L.s * math.min(2, #L.where)) / 2) + (i - 1) * L.s, SMALL) end
end
function Screen:render() end
function Screen:onMouseDown(x, y) self.pressed = self:over(x, y) self.pad = nil return true end
function Screen:onMouseUp(x, y)
    local q, was = self:over(x, y), self.pressed
    self.pressed = nil
    if q ~= nil and was ~= nil and q.id == was.id then
        getSoundManager():playUISound("UIActivateButton")
        HN.tryOnce("setup.click", q.fn)
    end
    return true
end
function Screen:onRightMouseDown() return true end
function Screen:onRightMouseUp() return true end
function Screen:onMouseMove() self.pad = nil return true end
function Screen:onMouseWheel(del)
    local q = self:over(self:getMouseX(), self:getMouseY())
    if q ~= nil and self.L ~= nil then for i = 1, #self.L.rows do local r = self.L.rows[i].q if q.id == r.k .. "-" or q.id == r.k .. "+" then Menu.step(r, del > 0 and -1 or 1) end end end
    return true
end
function Screen:isKeyConsumed(k) return k == Keyboard.KEY_ESCAPE or k == Keyboard.KEY_RETURN end
function Screen:onKeyRelease(k) if k == Keyboard.KEY_ESCAPE or k == Keyboard.KEY_RETURN then Menu.close(k == Keyboard.KEY_ESCAPE) end end
function Screen:move(dx, dy)
    local L = self.L or self:layout()
    local at = L.hits[self.pad or 1]
    if self.pad == nil then self.pad = Settings.PRESETS[Settings.which(Menu.v)] ~= nil and Settings.which(Menu.v) or 1 return end
    if dx ~= 0 then
        for i = 1, #L.rows do
            local r = L.rows[i].q
            if at.id == r.k .. "+" then Menu.step(r, dx) return end
        end
    end
    local best, bestD = nil, nil
    for i = 1, #L.hits do
        local q = L.hits[i]
        if string.sub(q.id, -1) ~= "-" and i ~= self.pad and (dy ~= 0 and (q.y - at.y) * dy > 0 or dx ~= 0 and q.y == at.y and (q.x - at.x) * dx > 0) then
            local d = math.abs(q.y - at.y) * 100 + math.abs(q.x - at.x)
            if bestD == nil or d < bestD then best, bestD = i, d end
        end
    end
    self.pad = best or self.pad
end
function Screen:onJoypadDirUp() self:move(0, -1) end
function Screen:onJoypadDirDown() self:move(0, 1) end
function Screen:onJoypadDirLeft() self:move(-1, 0) end
function Screen:onJoypadDirRight() self:move(1, 0) end
function Screen:onJoypadDown(button)
    if button == Joypad.BButton then return Menu.close(true) end
    if button ~= Joypad.AButton then return end
    local q = self.pad ~= nil and self.L ~= nil and self.L.hits[self.pad] or nil
    if q ~= nil then HN.tryOnce("setup.click", q.fn) else self:move(0, 0) end
end
function Screen:onGainJoypadFocus() self:move(0, 0) end
function Screen:onLoseJoypadFocus() end

function Menu.open()
    local m = MainScreen.instance
    if m == nil or m.inGame or Menu.screen ~= nil then return false end
    Menu.load()
    local core = getCore()
    local u = Screen:new(0, 0, core:getScreenWidth(), core:getScreenHeight())
    u:initialise()
    u:setWantKeyEvents(true)
    Menu.screen = u
    m.bottomPanel:setVisible(false)
    u:addToUIManager()
    u:bringToTop()
    local pad = JoypadState ~= nil and JoypadState.getMainMenuJoypad ~= nil and JoypadState.getMainMenuJoypad() or nil
    if pad ~= nil then pad.focus = u updateJoypadFocus(pad) end
    return true
end
function Menu.borrow(lent)
    if Menu.screen ~= nil then return false end
    Menu.load()
    Menu.own, Menu.lent, Menu.v = Menu.v, lent, lent.v
    if Menu.open() then return true end
    Menu.v, Menu.own, Menu.lent = Menu.own, nil, nil
    return false
end
function Menu.close(away)
    local u = Menu.screen
    if u == nil then return end
    if Menu.lent ~= nil then
        local lent, v = Menu.lent, Menu.v
        Menu.v, Menu.own, Menu.lent, Menu.screen = Menu.own, nil, nil, nil
        u:setVisible(false)
        u:removeFromUIManager()
        return lent.done(not away and v or nil)
    end
    Menu.screen, Menu.seen = nil, true
    u:setVisible(false)
    u:removeFromUIManager()
    Menu.save()
    HN.tryOnce("setup.push", Menu.push)
    local m = MainScreen.instance
    if m == nil then return end
    m.bottomPanel:setVisible(true)
    local pad = JoypadState ~= nil and JoypadState.getMainMenuJoypad ~= nil and JoypadState.getMainMenuJoypad() or nil
    if pad ~= nil then m.defaultJoypadOption = m.hnOption pad.focus = m updateJoypadFocus(pad) end
end

function Menu.addLine()
    local m = MainScreen.instance
    if m == nil or m.inGame or m.hnOption ~= nil or m.survivalOption == nil then return false end
    local solo = m.survivalOption
    local h, y = solo:getHeight(), solo:getY() + solo:getHeight()
    for _, c in pairs(m.bottomPanel:getChildren()) do if c ~= solo and c:getY() >= y then c:setY(c:getY() + h) end end
    local o = ISLabel:new(solo:getX(), y, h, T("menu"), 1, 1, 1, 1, UIFont.Large, true)
    o.internal = "HUMANNATURE"
    o:initialise()
    m.bottomPanel:addChild(o)
    o.onMouseDown = function() getSoundManager():playUISound("UIActivateMainMenuItem") HN.tryOnce("setup.open", Menu.open) end
    o.fade = UITransition.new()
    o.fade:setFadeIn(false)
    o.prerender = MainScreen.prerenderBottomPanelLabel
    o:setWidth(solo:getWidth())
    m.maxMenuItemWidth = math.max(m.maxMenuItemWidth or 0, getTextManager():MeasureStringX(UIFont.Large, T("menu")))
    m.bottomPanel:setHeight(m.bottomPanel:getHeight() + h)
    m.hnOption = o
    local gain = m.onGainJoypadFocus
    m.onGainJoypadFocus = function(self, pad)
        gain(self, pad)
        o:setJoypadFocused(false)
        for i = 1, #self.joypadButtonsY do if self.joypadButtonsY[i][1] == solo then table.insert(self.joypadButtonsY, i + 1, { o }) break end end
        if self.defaultJoypadOption == o then
            for i = 1, #self.joypadButtonsY do if self.joypadButtonsY[i][1] == o then self.joypadIndexY, self.joypadIndex, self.joypadButtons = i, 1, self.joypadButtonsY[i] o:setJoypadFocused(true) end end
        end
    end
    return true
end

local waited = 0
local function first()
    waited = waited + 1
    local m = MainScreen.instance
    if m == nil or m.inGame or Menu.seen or Menu.screen ~= nil or waited > 3000 or HN.Reload ~= nil and HN.Reload.word ~= nil then Events.OnFETick.Remove(first) return end
    if waited < 60 or (m.delay or 0) > 0 or m.checkSavefileModal ~= nil or not m.bottomPanel:getIsVisible() then return end
    Events.OnFETick.Remove(first)
    HN.tryOnce("setup.first", Menu.open)
end
function Menu.onMenu()
    Menu.load()
    if MainScreen.instance == nil or MainScreen.instance.inGame then return end
    Menu.addLine()
    Menu.push()
    if not Menu.seen then waited = 0 Events.OnFETick.Remove(first) Events.OnFETick.Add(first) end
end
Events.OnMainMenuEnter.Add(function() HN.tryOnce("setup.menu", Menu.onMenu) end)

return Menu
