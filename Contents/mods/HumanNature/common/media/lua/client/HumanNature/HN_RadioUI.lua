-- HN_RadioUI.lua (radio-plan.md R5): the radio window. One key (the options; comma at first).
--
-- At the top the dial of the set you hold, sit beside or drive with: its channels from end to end,
-- a needle where you are, a mark wherever you have heard somebody. Click on it to tune, turn the
-- wheel over it to go step by step, or press Scan: the set goes from channel to channel, listens a
-- moment on each, and stops where somebody talks or has just been talking. That takes minutes for
-- the whole dial (Joe, 2026-12-25: a radio out has to cost you something), and meanwhile you hear
-- nothing of your own channel. Turning it by hand tells you nothing sooner: only a scan says that a
-- channel was in use a moment ago, and starting one again waits the full moment again.
-- Under it on the left the channels you know and whose voices they were; on the right what was
-- said, by you and to you, garbled where it came garbled. At the bottom what you could say now
-- (HN_Air: Air.offers); click one. A line that is not so says that it is a lie, as in a talk.
-- No set in your hand: it says what is missing, and does it for you if it can (take out the walkie
-- you carry, switch it on).
--
-- It is a side window: you can walk, fight and read it. The number keys stay the hotbar's unless
-- the mouse is on the window. It can be dragged, and stays where it was left. Esc or the key puts
-- it away. Dressed by HN_Style like every window of ours: the third colour is on the needle and on
-- the line you are about to say.
-- Controller: open the options of a set you can talk into, as the game has it, and this opens beside
-- them and takes the buttons. Up and down, A says it; left and right tune; X
-- scans; B puts it away.
--
-- The game's own radio window is left as it is; volume, battery and headphones are there.
--
-- Call rate: shut: one compare for each key press. Open: drawn each frame by the game, no tables or
-- strings made in that; twice a second it looks whether anything has changed, and is laid out again
-- only then. Scanning: a step every RU.SCAN_MS of game time (none while paused). A line on the air:
-- one table write.
--
-- Read from vanilla 42.23: ISRadioAction (a set is switched on and tuned by DeviceData.setIsTurnedOn
-- and setChannel, with playSoundSend for the click), ISInventoryPaneContextMenu.equipWeapon,
-- PZAPI.ModOptions:getOptions.

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Options"
require "HumanNature/HN_Style"
require "HumanNature/HN_TalkUI"
require "ISUI/ISPanel"
require "RadioCom/ISRadioWindow"

local HN = HumanNature
local RT, Style, Options, Air, Radio, Talk = HN.RT, HN.Style, HN.Options, HN.Air, HN.Radio, HN.Talk

local RU = {}
HN.RadioUI = RU

RU.KEY = Keyboard.KEY_COMMA or 51   -- (free in the game's own list)
RU.WIDE = 44                 -- times the height of the text ...
RU.MOST_W, RU.MOST_H = 0.44, 0.7 -- ... and at most these shares of the screen
RU.LOOK_MS = 500
RU.SCAN_MS = 500             -- a scan listens so long on each channel (320 of them on this dial: under three minutes)
RU.HOT_MS = 60000            -- somebody talked there so lately: the scan stops all the same
RU.STEP = 200                -- a click of the wheel: 0.2, as on the game's dial
RU.FROM, RU.TO = 86000, 150000 -- the part of the dial that is drawn: where a cheap walkie and people's own channels are
RU.SAID = 7                  -- lines of what was said, at least
RU.OFFERS = 7                -- things to say, at most at once
RU.FILE = "HumanNature_radio.txt"
RU.open = false
RU.scanning = false
RU.hot = {}                  -- channel -> when somebody last talked on it, where your set could have heard it

local FONT = UIFont.Small
local NUMBERS = {} -- (what stands on the dial: 88, 98, 108 ...)
for i = 1, 32, 5 do NUMBERS[i] = tostring(math.floor((RU.FROM + (RU.TO - RU.FROM) * i / 32) / 1000 + 0.5)) end
local NUM = { "1", "2", "3", "4", "5", "6", "7", "8", "9" }

local keyOption = nil
HN.tryOnce("radioui.option", function()
    local page = PZAPI.ModOptions:getOptions("HumanNature")
    if page ~= nil then keyOption = page:addKeyBind("radio", "IGUI_HN_opt_radio", RU.KEY, "IGUI_HN_opt_radio_tip") end
end)
function RU.key()
    local v = keyOption ~= nil and keyOption:getValue() or nil
    return v or RU.KEY
end

local function you() return getSpecificPlayer(0) end

---------------------------------------------------------------------------
-- The set
---------------------------------------------------------------------------

-- A walkie on you, not in your hand.
function RU.carried(player)
    local l = player:getInventory():getAllEvalRecurse(function(it) return instanceof(it, "Radio") end) -- (in a bag too)
    local best = nil
    for i = 0, l:size() - 1 do
        local it = l:get(i)
        if instanceof(it, "Radio") then
            local d = it:getDeviceData()
            if d ~= nil and d:getIsTwoWay() and d:getIsPortable() and (best == nil or d:getTransmitRange() > best:getDeviceData():getTransmitRange()) then best = it end
        end
    end
    return best
end
-- Switched off: "off", or "dead" (no battery) or "nopower" (a car's own is flat, the mains are off).
function RU.dark(d)
    if d:getIsBatteryPowered() then return d:getPower() <= 0 and "dead" or "off" end
    return d:canBePoweredHere() and "off" or "nopower"
end
-- { d = the device, why = nil | "none" | "off" | "muted" | "bag" | "dead" | "nopower", item }
function RU.state()
    local p = you()
    if p == nil then return { why = "none" } end
    local d, why = Air.yourDevice(p)
    if d ~= nil then
        if why == "off" then why = RU.dark(d) end
        return { d = d, why = why }
    end
    local it = RU.carried(p)
    if it ~= nil and it:getAttachedSlot() > -1 then return { d = it:getDeviceData(), why = RU.dark(it:getDeviceData()) } end -- (on your belt it works, once it is on)
    if it ~= nil then return { why = "bag", item = it } end
    return { why = "none" }
end
function RU.tune(ch)
    local s = RU.state()
    if s.d == nil or s.why ~= nil and s.why ~= "muted" then return false end
    ch = math.floor(ch / RU.STEP + 0.5) * RU.STEP
    ch = math.max(s.d:getMinChannelRange(), math.min(s.d:getMaxChannelRange(), ch))
    if ch == s.d:getChannel() then return false end
    HN.tryOnce("radioui.tune", function() s.d:setChannel(ch) end)
    return true
end
-- What can be done about it when there is no set to talk into.
function RU.help()
    local s, p = RU.state(), you()
    if s.why == "bag" then
        HN.tryOnce("radioui.take", function() ISInventoryPaneContextMenu.equipWeapon(s.item, false, false, p:getPlayerNum()) end)
        HN.tryOnce("radioui.on", function() local d = s.item:getDeviceData() if not d:getIsTurnedOn() and d:getPower() > 0 then d:playSoundSend("RadioButton", false) d:setIsTurnedOn(true) end end)
    elseif s.why == "off" then
        HN.tryOnce("radioui.on", function() s.d:playSoundSend("RadioButton", false) s.d:setIsTurnedOn(true) end)
    elseif s.why == "muted" then HN.tryOnce("radioui.mic", function() s.d:setMicIsMuted(false) end) end
end

-- A voice: the scan stops if it has just come by there, and you hear it. If not, the channel stays
-- warm for a while, for the scan to find.
local toYou = Air.toYou
Air.toYou = function(m)
    local p = you()
    if p ~= nil then
        local d2 = HN.dist2(p:getX(), p:getY(), m.x, m.y)
        if d2 > 9 and d2 < m.r * m.r then
            if RU.scanning and m.ch == RU.needle then RU.scanning = false else RU.hot[m.ch] = HN.now() end
        end
    end
    return toYou(m)
end
-- Those of yours near you go to the channel your set is on: not to every one the needle passes.
local share = Air.share
Air.share = function() if RU.scanning then return end return share() end
-- The scan is broken off: back to the channel it set out from (stay: here is where you want to be).
function RU.stop(stay)
    if not RU.scanning then return end
    RU.scanning = false
    local d = RU.setOut
    if d ~= nil and not stay then HN.tryOnce("radioui.back", function() d:setChannelRaw(RU.from) end) end
    RU.setOut = nil
end
-- The set really is on the channel the needle shows, so what you miss meanwhile you miss.
function RU.step(now)
    local s = RU.state()
    if s.d == nil or s.why ~= nil or s.d ~= RU.setOut then return RU.stop() end
    local lo, hi = math.max(RU.FROM, s.d:getMinChannelRange()), math.min(RU.TO, s.d:getMaxChannelRange())
    local ch = (RU.needle or s.d:getChannel()) + RU.STEP
    if ch > hi or ch < lo then ch = math.ceil(lo / RU.STEP) * RU.STEP end
    RU.needle = ch
    s.d:setChannelRaw(ch) -- (without the click of the dial: that comes once, where it stops)
    local at = RU.hot[ch]
    if at == nil or now - at > RU.HOT_MS then return end
    RU.hot[ch], RU.scanning = nil, false
    s.d:setChannel(ch)
    Air.note({ name = Radio.mhz(ch), text = getText("IGUI_HN_radio_warm"), ch = ch, kind = "warm" })
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local Win = ISPanel:derive("HNRadioWindow")
RU.Win = Win

function Win:new()
    local o = ISPanel.new(self, 0, 0, 500, 400)
    o.background = false
    o.sel, o.top = nil, 1
    o:setWantKeyEvents(true)
    return o
end

-- Where everything goes: plain numbers in, plain numbers out. chans: rows of channels; offers: how many.
function RU.layout(sw, sh, f, S, chans, offers)
    local L = {}
    L.pad = math.floor(f * 0.9)
    L.w = math.floor(math.max(360, math.min(f * RU.WIDE, sw * RU.MOST_W)))
    L.bar = S.bar ~= nil and f + 8 or 0
    L.headY = L.bar + L.pad
    L.dialX, L.dialW = L.pad, L.w - L.pad * 2
    L.dialY = L.headY + f * 2 + math.floor(f * 0.4)
    L.dialH = math.floor(f * 2.6)
    L.midY = L.dialY + L.dialH + L.pad
    L.rowH = f + math.floor(f * 0.7)
    L.step = L.rowH + S.gap * 4
    L.rows = math.min(offers, RU.OFFERS)
    local foot = f + L.pad
    local most = math.floor(sh * RU.MOST_H)
    local rest = L.midY + L.pad * 3 + foot + f
    -- (little room: fewer lines of what was said first, then fewer things to say)
    local function room() return math.floor((most - rest - L.rows * L.step) / f) end
    while L.rows > 5 and room() < 4 do L.rows = L.rows - 1 end
    while L.rows > 2 and room() < 2 do L.rows = L.rows - 1 end
    L.lines = math.max(2, math.min(math.max(RU.SAID, 12), room()))
    L.listW = math.floor(L.w * 0.32)
    L.sayX = L.pad + L.listW + L.pad
    L.sayW = L.w - L.sayX - L.pad
    L.midH = (L.lines + 1) * f + math.floor(f * 0.3)
    L.chans = math.min(chans, math.floor((L.midH - f) / (f * 1.5)))
    L.chanH = math.floor(f * 1.5)
    L.toY = L.midY + L.midH + math.floor(f * 0.3)
    L.rowsY = L.toY + f + math.floor(f * 0.5)
    L.rowX = S.inset * L.pad
    L.rowW = L.w - L.rowX * 2
    L.footY = L.rowsY + L.rows * L.step + math.floor(L.pad / 2)
    L.h = L.rowsY + L.rows * L.step + foot
    return L
end
-- The place of a channel on the dial, 0 to 1, and back.
function RU.at(ch) return math.max(0, math.min(1, (ch - RU.FROM) / (RU.TO - RU.FROM))) end
function RU.channelAt(share) return RU.FROM + math.max(0, math.min(1, share)) * (RU.TO - RU.FROM) end

-- Everything that would change what is shown, as one text: another one, and it is laid out again.
local function sum(s, ch)
    local rec, w = Air.talkingTo()
    local p = you()
    return math.floor(p:getX() / 20) .. "," .. math.floor(p:getY() / 20) .. "|" .. Air.version() .. "|" .. tostring(RU.scanning or ch) .. "|" .. tostring(s.why) .. "|" .. Options.look() .. "|" .. (rec ~= nil and rec.id .. tostring(w.kind) .. tostring(rec.missing ~= nil) .. tostring(rec.come ~= nil) or "") .. "|" .. getCore():getScreenWidth() .. "x" .. getCore():getScreenHeight() .. "|" .. getTextManager():getFontHeight(FONT) 
end

local function fit(text, w) -- (cut short, with dots, when it is too long)
    local tm = getTextManager()
    if tm:MeasureStringX(FONT, text) <= w then return text end
    while #text > 4 and tm:MeasureStringX(FONT, text .. "...") > w do text = string.sub(text, 1, #text - 1) end
    return text .. "..."
end
RU.fit = fit

function Win:fill()
    local s = RU.state()
    local ch = s.d ~= nil and s.d:getChannel() or nil
    self.s, self.ch, self.sum = s, ch, sum(s, ch)
    local S = Style.get(Options.look())
    self.S = S
    local tm, core = getTextManager(), getCore()
    local f = tm:getFontHeight(FONT)
    self.f = f
    local live = s.d ~= nil and (s.why == nil)
    local offers = live and Air.offers() or {}
    self.offers = offers
    if not live then offers = { { act = "help", key = "IGUI_HN_radio_do_" .. (s.why or "none") } } self.offers = offers end
    if s.why == "none" or s.why == "dead" or s.why == "nopower" then self.offers = {} end
    local known = Air.known()
    local L = RU.layout(core:getScreenWidth(), core:getScreenHeight(), f, S, #known, math.max(1, #self.offers))
    self.L = L
    self.title = getText("IGUI_HN_radio_title")
    self.titleW = tm:MeasureStringX(FONT, self.title)
    self.big = ch ~= nil and Radio.mhz(ch) or "--"
    self.bigW = tm:MeasureStringX(UIFont.Medium, self.big)
    self.power = ""
    if s.d ~= nil and s.d:getIsBatteryPowered() then self.power = getText("IGUI_HN_radio_battery", tostring(math.floor(s.d:getPower() * 100))) end
    self.reach = s.d ~= nil and getText("IGUI_HN_radio_reach", tostring(math.floor(s.d:getTransmitRange() / 10) * 10)) or ""
    self.powerW = tm:MeasureStringX(FONT, self.power)
    self.scan = getText(RU.scanning and "IGUI_HN_radio_stop" or "IGUI_HN_radio_scan")
    self.scanW = tm:MeasureStringX(FONT, self.scan) + f
    self.scanX = L.w - L.pad - self.scanW
    -- the channels you know
    self.chans = {}
    for i = 1, L.chans do
        local k = known[i]
        self.chans[i] = { ch = k.ch, mhz = Radio.mhz(k.ch), names = fit(#k.names > 0 and table.concat(k.names, ", ") or getText(k.open and "IGUI_HN_radio_open" or "IGUI_HN_radio_silent"), L.listW - f * 4) }
    end
    self.marks = {}
    for i = 1, #known do self.marks[i] = RU.at(known[i].ch) end
    -- what was said: the last lines that fit
    self.said = {}
    local log, n = Air.log, L.lines
    for i = #log, 1, -1 do
        local l = log[i]
        local wrapped = HN.TalkUI.wrap(l.name .. ": " .. l.text, FONT, L.sayW)
        if #wrapped > n then break end
        for j = #wrapped, 1, -1 do table.insert(self.said, 1, { text = wrapped[j], you = l.you, old = l.ch ~= ch }) end
        n = n - #wrapped
        if n <= 0 then break end
    end
    if #self.said == 0 then
        local text = getText(s.why ~= nil and "IGUI_HN_radio_why_" .. s.why or "IGUI_HN_radio_quiet")
        for i, t in ipairs(HN.TalkUI.wrap(text, FONT, L.sayW)) do self.said[i] = { text = t, old = true } end
    elseif s.why ~= nil then
        local t = HN.TalkUI.wrap(getText("IGUI_HN_radio_why_" .. s.why), FONT, L.sayW)
        for i = 1, #t do if #self.said >= L.lines then table.remove(self.said, 1) end self.said[#self.said + 1] = { text = t[i], old = true } end
    end
    self.rows = {}
    for i = 1, #self.offers do
        local o = self.offers[i]
        local text = o.act ~= nil and getText(o.key) or Talk.text(o.key, o.args)
        local w = L.rowW - f * 3
        -- (the mark is never what is cut off)
        if o.lie then text = getText("IGUI_HNT_lie", fit(text, w - tm:MeasureStringX(FONT, getText("IGUI_HNT_lie", "")))) else text = fit(text, w) end
        self.rows[i] = text
    end
    if self.sel ~= nil and self.rows[self.sel] == nil then self.sel = nil end
    self.top = math.max(1, math.min(self.top, #self.rows - L.rows + 1))
    local to = Air.talkingTo()
    self.to = #self.offers > 0 and s.why == nil and (to ~= nil and getText("IGUI_HN_radio_to", Air.label(to)) or getText("IGUI_HN_radio_toall")) or ""
    self.foot = fit(getText("IGUI_HN_radio_foot", getKeyName(RU.key())), L.w - L.pad * 2)
    self.heads = { getText("IGUI_HN_radio_known"), getText("IGUI_HN_radio_said") }
    self:setWidth(L.w)
    self:setHeight(L.h)
    self:place()
end

-- At the right edge, above the middle, till you drag it somewhere.
function Win:place()
    local core = getCore()
    local sw, sh = core:getScreenWidth(), core:getScreenHeight()
    local x, y = sw - self.L.w - self.f * 3, math.floor(sh * 0.16)
    if RU.spot ~= nil then x, y = RU.spot.x * sw, RU.spot.y * sh end
    self:setX(math.floor(math.max(0, math.min(sw - self.L.w, x))))
    self:setY(math.floor(math.max(0, math.min(sh - self.L.h, y))))
end

function Win.draw(self)
    local S, L, f = self.S, self.L, self.f
    if L == nil then return end
    Style.frame(self, S, 0, 0, L.w, L.h)
    Style.bar(self, S, 0, 0, L.w, L.bar, self.title, self.titleW, FONT, f)
    -- the head: the channel, the set, the scan
    Style.text(self, S, S.line, self.big, L.pad, L.headY, UIFont.Medium)
    Style.text(self, S, S.dim, self.reach, L.pad + self.bigW + f, L.headY, FONT)
    Style.text(self, S, S.dim, self.power, L.pad + self.bigW + f, L.headY + f, FONT)
    if self.s.d ~= nil then
        Style.fill(self, S.chip, self.scanX, L.headY, self.scanW, f + 6, S.round)
        Style.border(self, S.chipBorder or S.dim, self.scanX, L.headY, self.scanW, f + 6, S.round, self.overScan and 1 or 0.5)
        Style.text(self, S, S.text, self.scan, self.scanX + math.floor(f / 2), L.headY + 3, FONT)
    end
    -- the dial: a scale, a mark for each voice you know, the needle
    local x, y, w, h = L.dialX, L.dialY, L.dialW, L.dialH
    Style.fill(self, S.face, x, y, w, h, S.round)
    Style.border(self, S.faceBorder, x, y, w, h, S.round)
    local d = S.dim
    for i = 0, 32 do
        local tx, big = x + math.floor(w * i / 32), HN.mod(i, 5) == 1
        if HN.mod(i, 5) ~= 2 then self:drawRect(tx, y + h - math.floor(big and h * 0.42 or h * 0.22), 1, math.floor(big and h * 0.42 or h * 0.22), 0.55, d[1], d[2], d[3]) end -- (that one would run through the number)
        if big and i < 31 then Style.text(self, S, d, NUMBERS[i], tx + 4, y + h - f, FONT, 0.8) end
    end
    for i = 1, #self.marks do
        local t = S.text
        self:drawRect(x + math.floor(w * self.marks[i]) - 1, y + math.floor(h * 0.16), 3, math.floor(h * 0.3), 0.9, t[1], t[2], t[3])
    end
    if self.ch ~= nil then
        local at = RU.at(self.ch)
        local k = S.id == "sleek" and S.key or S.line
        self:drawRect(x + math.floor((w - 2) * at), y + 1, 2, h - 2, 1, k[1], k[2], k[3])
    end
    -- the channels you know
    Style.text(self, S, S.dim, self.heads[1], L.pad, L.midY, FONT)
    for i = 1, #self.chans do
        local c = self.chans[i]
        local cy = L.midY + f + math.floor(f * 0.3) + (i - 1) * L.chanH
        local on = c.ch == self.ch
        if on or self.overChan == i then self:drawRect(L.pad, cy, L.listW, L.chanH - 2, on and 0.14 or 0.07, S.text[1], S.text[2], S.text[3]) end
        Style.text(self, S, S.text, c.mhz, L.pad + 4, cy + math.floor((L.chanH - f) / 2), FONT)
        Style.text(self, S, S.dim, c.names, L.pad + math.floor(f * 3.6), cy + math.floor((L.chanH - f) / 2), FONT)
    end
    -- what was said
    Style.text(self, S, S.dim, self.heads[2], L.sayX, L.midY, FONT)
    local from = L.midY + f + math.floor(f * 0.3)
    for i = 1, #self.said do
        local l = self.said[i]
        Style.text(self, S, l.you and S.dim or S.line, l.text, L.sayX, from + (i - 1) * f, FONT, l.old and 0.6 or 1)
    end
    -- what you could say
    Style.text(self, S, S.dim, self.to, L.pad, L.toY, FONT)
    for r = 1, L.rows do
        local i = self.top + r - 1
        if self.rows[i] ~= nil then Style.row(self, S, L.rowX, L.rowsY + (r - 1) * L.step, L.rowW, L.rowH, NUM[r] or "", self.rows[i], i == self.sel, FONT, f) end
    end
    if #self.rows > L.rows then
        local th = L.rows * L.step
        self:drawRect(L.w - 3, L.rowsY + math.floor(th * (self.top - 1) / #self.rows), 2, math.floor(th * L.rows / #self.rows), 0.6, d[1], d[2], d[3])
    end
    Style.text(self, S, S.dim, self.foot, L.pad, L.footY, FONT)
end

-- Is anything different? Twice a second while it is open. And the scan's needle.
function Win:watch()
    local ms = getTimestampMs()
    if RU.scanning and HN.now() >= RU.scanAt and isGamePaused() ~= true then
        RU.scanAt = HN.now() + RU.SCAN_MS
        RU.step(HN.now())
        self.ch, self.big = RU.needle, Radio.mhz(RU.needle)
        self.bigW = getTextManager():MeasureStringX(UIFont.Medium, self.big)
        if not RU.scanning then self:fill() end
    end
    if self.lookAt ~= nil and ms < self.lookAt and self.lookAt - ms <= RU.LOOK_MS then return end
    self.lookAt = ms + RU.LOOK_MS
    local p = you()
    if p == nil or p:isDead() then return RU.close() end
    local s = RU.state()
    if RU.scanning and s.why ~= nil then RU.stop() end
    if sum(s, s.d ~= nil and s.d:getChannel() or nil) ~= self.sum then self:fill() end
end
function Win:prerender()
    if HN.disabled["radioui.draw"] or HN.disabled["radioui.watch"] then return RU.close() end
    HN.tryOnce("radioui.watch", Win.watch, self)
    if RU.open then HN.tryOnce("radioui.draw", Win.draw, self) end
end
function Win:render() end

---------------------------------------------------------------------------
-- Mouse, keys, controller
---------------------------------------------------------------------------

-- What is under the mouse: "row", i | "chan", i | "dial", share | "scan" | "close" | nil.
function Win:under(x, y)
    local L = self.L
    if L == nil then return nil end
    if L.bar > 0 and y <= L.bar then
        local cx, cw = Style.closeAt(self.S, 0, L.w, L.bar)
        if x >= cx and x <= cx + cw then return "close" end
        return nil
    end
    if self.s.d ~= nil and x >= self.scanX and x <= self.scanX + self.scanW and y >= L.headY and y <= L.headY + self.f + 6 then return "scan" end
    if x >= L.dialX and x <= L.dialX + L.dialW and y >= L.dialY and y <= L.dialY + L.dialH then return "dial", (x - L.dialX) / L.dialW end
    if x >= L.pad and x <= L.pad + L.listW then
        local i = math.floor((y - L.midY - self.f - math.floor(self.f * 0.3)) / L.chanH) + 1
        if self.chans[i] ~= nil and y < L.midY + L.midH then return "chan", i end
    end
    if x >= L.rowX and x < L.rowX + L.rowW and y >= L.rowsY then
        local r = math.floor((y - L.rowsY) / L.step) + 1
        local i = self.top + r - 1
        if r <= L.rows and y < L.rowsY + (r - 1) * L.step + L.rowH and self.rows[i] ~= nil then return "row", i end
    end
    return nil
end
function Win:pick(i)
    local o = self.offers[i]
    if o == nil then return end
    RU.stop()
    if o.act == "help" then RU.help()
    else HN.tryOnce("radioui.say", Air.say, o) end
    self.sel = nil
    self:fill()
end
function RU.scan()
    local s = RU.state()
    if s.d == nil or s.why ~= nil then return end
    if RU.scanning then RU.stop()
    else
        RU.scanning, RU.setOut, RU.from = true, s.d, s.d:getChannel()
        RU.needle, RU.scanAt = RU.from, HN.now() + RU.SCAN_MS
    end
    if RU.win ~= nil then RU.win:fill() end
end
function Win:does(what, i)
    if what == "row" then self:pick(i)
    elseif what == "chan" then RU.scanning = false RU.tune(self.chans[i].ch) self:fill()
    elseif what == "dial" then
        RU.scanning = false
        -- (a mark near by is what was meant)
        local ch, best = RU.channelAt(i), nil
        for _, k in ipairs(Air.known()) do local off = math.abs(RU.at(k.ch) - i) if off < 0.012 and (best == nil or off < best) then best, ch = off, k.ch end end
        RU.tune(ch) self:fill()
    elseif what == "scan" then RU.scan()
    elseif what == "close" then RU.close() end
end
function Win:onMouseDown(x, y)
    self.down, self.downI = self:under(x, y)
    self.moving, self.moved = self.down == nil, false
    self:bringToTop()
    return true
end
function Win:onMouseUp(x, y)
    if self.moving then return self:dropped() end
    local what, i = self:under(x, y)
    local down, di = self.down, self.downI
    self.down = nil
    if what ~= nil and what == down and (what == "dial" or i == di) then self:does(what, i) end
    return true
end
function Win:onMouseUpOutside() self.down = nil if self.moving then self:dropped() end end
function Win:dropped()
    self.moving = false
    if not self.moved then return true end
    local core = getCore()
    RU.spot = { x = self.x / core:getScreenWidth(), y = self.y / core:getScreenHeight() }
    self:place()
    RU.saveSpot()
    return true
end
function Win:onMouseMove(dx, dy)
    if self.moving then
        if dx ~= 0 or dy ~= 0 then self.moved = true self:setX(self.x + dx) self:setY(self.y + dy) end
        return true
    end
    if dx ~= 0 or dy ~= 0 then
        local what, i = self:under(self:getMouseX(), self:getMouseY())
        self.sel = what == "row" and i or nil
        self.overChan, self.overScan = what == "chan" and i or nil, what == "scan"
    end
    return true
end
function Win:onMouseMoveOutside(dx, dy)
    if self.moving then self.moved = true self:setX(self.x + dx) self:setY(self.y + dy) return end
    self.sel, self.overChan, self.overScan = nil, nil, false
end
function Win:onMouseWheel(del)
    local what = self:under(self:getMouseX(), self:getMouseY())
    if what == "row" then
        self.top = math.max(1, math.min(math.max(1, #self.rows - self.L.rows + 1), self.top + (del > 0 and 1 or -1)))
    elseif self.ch ~= nil and self:getMouseY() < self.L.midY then
        RU.scanning = false
        RU.tune(self.ch + (del > 0 and -RU.STEP or RU.STEP))
        self:fill()
    end
    return true
end
function Win:onRightMouseUp() return true end
function Win:onRightMouseDown() return true end

local function number(key) return key >= Keyboard.KEY_1 and key < Keyboard.KEY_1 + 9 and key - Keyboard.KEY_1 + 1 or nil end
function Win:isKeyConsumed(key)
    return key == Keyboard.KEY_ESCAPE or key == RU.key() or number(key) ~= nil and self:isMouseOver() == true
end
function Win:onKeyRelease(key)
    if key == Keyboard.KEY_ESCAPE or key == RU.key() then return RU.close() end
    local n = number(key)
    if n ~= nil and self:isMouseOver() == true and n <= self.L.rows then self:pick(self.top + n - 1) end
end

function Win:move(by)
    local n = #self.rows
    if n == 0 then return end
    local i = (self.sel or (by > 0 and 0 or n + 1)) + by
    if i < 1 then i = n elseif i > n then i = 1 end
    self.sel = i
    if i < self.top then self.top = i elseif i > self.top + self.L.rows - 1 then self.top = i - self.L.rows + 1 end
end
function Win:onJoypadDirUp() self:move(-1) end
function Win:onJoypadDirDown() self:move(1) end
function Win:onJoypadDirLeft() RU.scanning = false if self.ch ~= nil then RU.tune(self.ch - RU.STEP) self:fill() end end
function Win:onJoypadDirRight() RU.scanning = false if self.ch ~= nil then RU.tune(self.ch + RU.STEP) self:fill() end end
function Win:onJoypadDown(button)
    if button == Joypad.AButton then if self.sel ~= nil then self:pick(self.sel) end
    elseif button == Joypad.XButton then RU.scan()
    elseif button == Joypad.BButton then RU.close() end
end

---------------------------------------------------------------------------
-- Opening and shutting
---------------------------------------------------------------------------

RU.spot, RU.spotRead = nil, false
function RU.loadSpot()
    if RU.spotRead then return end
    RU.spotRead = true
    HN.tryOnce("radioui.loadSpot", function()
        local store = getModStorage()
        if not store:exists(RU.FILE) then return end
        local r = store:reader(RU.FILE)
        if r == nil then return end
        local text = r:readLine()
        r:close()
        local x, y = string.match(text or "", "^radio (%d+) (%d+)")
        if x ~= nil then RU.spot = { x = tonumber(x) / 10000, y = tonumber(y) / 10000 } end
    end)
end
function RU.saveSpot()
    HN.tryOnce("radioui.saveSpot", function()
        local w = getModStorage():writer(RU.FILE)
        w:write("radio " .. math.floor(RU.spot.x * 10000 + 0.5) .. " " .. math.floor(RU.spot.y * 10000 + 0.5) .. "\n")
        w:close()
    end)
end

local function pad() return JoypadState ~= nil and JoypadState.players ~= nil and JoypadState.players[1] ~= nil end
function RU.show()
    if RU.open then return end
    local p = you()
    if p == nil or p:isDead() then return end
    RU.loadSpot()
    RU.open = true
    local _, ok = HN.try("radioui.window", function()
        if RU.win == nil then
            RU.win = Win:new()
            RU.win:initialise()
        end
        local w = RU.win
        w.sel, w.top, w.moving, w.lookAt = nil, 1, false, nil
        w:addToUIManager()
        w:setVisible(true)
        w:fill()
        w:bringToTop()
        if pad() then setJoypadFocus(0, w) end
    end)
    if not ok then RU.close() end
end
function RU.close()
    if not RU.open then return end
    RU.open = false
    RU.stop()
    local w = RU.win
    if w == nil then return end
    HN.tryOnce("radioui.away", function()
        w:setVisible(false)
        w:removeFromUIManager()
        if pad() and getJoypadFocus(0) == w then -- (to what is behind it: a talk, the game's radio window it came from, or your character)
            local back = HN.TalkUI.open ~= nil and HN.TalkUI.win or RU.back
            if back ~= nil and back == RU.back and back:getIsVisible() ~= true then back = nil end
            setJoypadFocus(0, back)
        end
        RU.back = nil
    end)
end
function RU.toggle() if RU.open then RU.close() else RU.show() end end

-- Once per key press: one compare unless it is our key. (While it is open the key goes to the window.)
function RU.onKeyPressed(key)
    if key ~= RU.key() or not RT.active or RU.open then return end
    if MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance:isReallyVisible() then return end
    HN.tryOnce("radioui.show", RU.show)
end
function RU.reset()
    RU.close()
    RU.win, RU.hot = nil, {}
end
-- With a controller: the game's own window of a set you can talk into opens ours beside it.
if ISRadioWindow ~= nil and ISRadioWindow.activate ~= nil and not ISRadioWindow.hnRadio then
    ISRadioWindow.hnRadio = true
    local own = ISRadioWindow.activate
    ISRadioWindow.activate = function(player, device, ...)
        local w = own(player, device, ...)
        if pad() and not RU.open and RT.active then
            HN.tryOnce("radioui.pad", function()
                if player:getPlayerNum() == 0 and device:getDeviceData():getIsTwoWay() then
                    RU.show()
                    RU.back = w
                end
            end)
        end
        return w
    end
end
Events.OnKeyPressed.Add(RU.onKeyPressed)
Events.OnGameStart.Add(RU.reset)

return RU
