-- HN_Wheel.lua (v0.3.4, tactics-plan.md T3): a wheel of things to say to the people with you.
--
-- Joe, 2026-12-24: "a visualized radial menu would be ideal. Something someone can read and see at
-- a glance and access it quickly. Something accessible with a pinky or mouse button." And: "radial >
-- main most used actions with one button that > niche/targeted commands."
--
-- Hold Caps Lock, or the middle mouse button (both in the options), push the mouse toward one, let
-- go: your character says it. A quick press leaves the wheel up instead: then click one (or press
-- again to put it away). Always the same eight, each in its own place, so the hand learns it:
--
--              Come on                             Scout ahead
--      Help me!       More ...              Back        Clear building
--    Run!                 Look around    Shoot              Watch behind
--      Patch me up    Food, water           No guns     Go round
--              Wait here                           Stay close
--
-- More: rest the mouse on it a moment, or let go on it, or click: the second wheel is there.
--
-- What is no use just now is dim, and the middle says why. How loud goes by itself: whispered
-- while you creep, shouted for Run!, Help me! and whoever is far off; the dead hear it as well.
-- The words show over your head, with your character's own voice where the game has one.
-- What becomes of it: HN_Order (heard, weighed, answered) and HN_Ask (done).
--
-- Pictures: media/ui/HumanNature, drawn by tools/make_wheel_art.py; tinted by the look
-- (HN_Style). The third colour is on the one you are about to say, and nowhere else.
--
-- Call rate: closed: one compare for each key press. Open: its own drawing, and once a
-- second what is of use now.
--
-- Game calls (javap, 42.23): OnKeyStartPressed (mouse buttons come as 10000 + the button);
-- isKeyDown(int), isMouseButtonDown(int), getMouseX, getMouseY; IsoPlayer.playerVoiceSound(String);
-- IsoGameCharacter.addLineChatElement(String, float, float, float); Stats.getNumChasingZombies().

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_TalkUI"
require "HumanNature/HN_Style"
require "HumanNature/HN_Options"
require "ISUI/ISPanel"

local HN = HumanNature
local RT, UI, Style, Options = HN.RT, HN.TalkUI, HN.Style, HN.Options

local Wheel = {}
HN.Wheel = Wheel

-- (from the top, clockwise; eight each: the pictures are drawn so)
Wheel.MAIN = { "with", "more", "search", "feed", "hold", "tend", "run", "help" }
Wheel.NICHE = { "ahead", "clear", "rear", "flank", "close", "quiet", "fire", "back" }
Wheel.LIST = Wheel.MAIN
Wheel.DWELL_MS = 160
Wheel.PUSH = 12          -- pixels: less is no choice
Wheel.READ_MS = 1000     -- what is of use now, looked at again
Wheel.TAP_MS = 220
Wheel.SIZE, Wheel.LEAST = 22, 340  -- so many text heights across; at least so many pixels
Wheel.MID = 0.4                    -- the middle, as a share of it (the pictures are drawn so)
Wheel.SHOWN = 0.355                -- where the pictures stand
Wheel.LINES = 3                    -- ways to say each (IGUI_HN_say_<kind>_<n>)
Wheel.FAR = 30
Wheel.VOICE = { with = "LureCmon", run = "ShoutHey", help = "ShoutHey" }
Wheel.up, Wheel.n = false, 0

local FONT = UIFont.Small
local DIR = "media/ui/HumanNature/"
local ms = function() return getTimestampMs() end

---------------------------------------------------------------------------
-- What is of use now
---------------------------------------------------------------------------

-- Fills w.no[kind] = why not (a key), w.note[kind] = a word on it, w.far = how far the furthest is.
function Wheel.read(p, w)
    w.no, w.note, w.far, w.any = {}, {}, 0, 0
    local l = HN.Party.of(HN.Grudge.key(p)) or {}
    local held, busy = 0, 0
    for i = 1, #l do
        local r, b = HN.Store.get(l[i]), RT.bodies[l[i]]
        if r ~= nil and b ~= nil and r.party ~= nil and r.party.lost == nil then
            local d = math.sqrt(HN.dist2(p:getX(), p:getY(), b:getX(), b:getY()))
            if d <= Wheel.FAR then
                w.any, w.far = w.any + 1, math.max(w.far, d)
                if r.party.stay ~= nil then held = held + 1 end
                if RT.walkState(l[i]).ord ~= nil then busy = busy + 1 end
            end
        end
    end
    if w.any == 0 then
        for i = 1, 8 do w.no[Wheel.MAIN[i]], w.no[Wheel.NICHE[i]] = "nobody", "nobody" end
        w.no.back = nil
        return
    end
    if held + busy == 0 then w.no.with = "with" end
    if held == w.any then w.no.hold = "hold" end
    local hurt = HN.tryOnce("wheel.hurt", HN.Tend.youHurt, p)
    if hurt == nil then w.no.tend = "tend" else w.note.tend = hurt end
    local kind, need = HN.Ask.need(p)
    if need <= 0 then w.no.feed = "feed" else w.note.feed = kind end
    if p:getStats():getNumChasingZombies() < 1 then w.no.help = "help" end
    if not (HN.Scout.ON and math.floor(p:getZ()) == 0) and HN.Order.doorAhead(p:getX(), p:getY(), math.floor(p:getZ()), p:getForwardDirectionX(), p:getForwardDirectionY(), 4) ~= nil then w.note.ahead = "door" end
    if HN.tryOnce("wheel.house", HN.Ask.house, p:getX(), p:getY(), math.floor(p:getZ()), p:getForwardDirectionX(), p:getForwardDirectionY()) == nil then w.no.clear = "clear" end
end

function Wheel.way(p, kind, far)
    if kind == "run" or kind == "help" then return "shout" end
    if p:isSneaking() == true then return far <= HN.Order.REACH.whisper and "whisper" or "word" end
    return far > HN.Order.REACH.word - 1 and "shout" or "word"
end
function Wheel.say(p, kind, far)
    local way = Wheel.way(p, kind, far or 0)
    Wheel.n = Wheel.n + 1
    local text = getText("IGUI_HN_say_" .. kind .. "_" .. math.floor(HN.mod(Wheel.n, Wheel.LINES) + 1))
    if way == "shout" then text = string.upper(text) end
    HN.tryOnce("wheel.words", function() p:addLineChatElement(text, 0.93, 0.90, 0.82) end)
    if Wheel.VOICE[kind] ~= nil and way ~= "whisper" then HN.tryOnce("wheel.voice", function() p:playerVoiceSound(Wheel.VOICE[kind]) end) end
    HN.tryOnce("wheel.order", HN.Order.give, HN.Grudge.key(p), p, kind, way, p:getForwardDirectionX(), p:getForwardDirectionY())
end

---------------------------------------------------------------------------
-- The wheel
---------------------------------------------------------------------------
local Win = ISPanel:derive("HNWheel")
Wheel.Win = Win
function Win:new()
    local o = ISPanel.new(self, 0, 0, 100, 100)
    o.background = false
    return o
end
-- Where the mouse is: a push is enough. But whole on the screen.
function Win:centre()
    local core, s = getCore(), self.width
    self.mx, self.my = getMouseX(), getMouseY()
    self:setX(math.floor(math.max(4, math.min(core:getScreenWidth() - s - 4, getMouseX() - s / 2))))
    self:setY(math.floor(math.max(4, math.min(core:getScreenHeight() - s - 4, getMouseY() - s / 2))))
end
function Win:fill(p)
    local tm = getTextManager()
    self.f = tm:getFontHeight(FONT)
    self.S = Style.get(Options.look())
    local s = math.max(Wheel.LEAST, self.f * Wheel.SIZE)
    self:setWidth(s)
    self:setHeight(s)
    self:centre()
    self.tex = {}
    for i = 1, 8 do self.tex[i] = getTexture(DIR .. "slice_" .. i .. ".png") end
    self.midTex = getTexture(DIR .. "slice_mid.png")
    self:page(Wheel.MAIN)
    self:readNow(p)
end
function Win:page(list)
    Wheel.LIST = list
    self.hot, self.onMore = nil, nil
    self.labels, self.pic = {}, {}
    for i = 1, #Wheel.LIST do
        self.labels[i] = getText("IGUI_HN_wheel_" .. Wheel.LIST[i])
        self.pic[i] = getTexture(DIR .. Wheel.LIST[i] .. ".png")
    end
end
-- "More" and "Back": the other wheel, its middle under the mouse (no half-made choice).
function Win:turn(kind)
    self:page(kind == "more" and Wheel.NICHE or Wheel.MAIN)
    self:centre()
    self.turned = true
end
function Win:readNow(p)
    self.readAt = ms()
    HN.tryOnce("wheel.read", Wheel.read, p, self)
end
-- Which slice a point is toward (from the middle outward, however far): its number or nil.
function Win:toward(x, y)
    local c = self.width / 2
    local dx, dy = x - c, y - c
    if dx * dx + dy * dy < (c * Wheel.MID) * (c * Wheel.MID) then return nil end
    local n = #Wheel.LIST
    local a = math.atan2(dx, -dy) / (2 * math.pi) * n
    return math.floor(HN.mod(a + 0.5 + n, n)) + 1
end
function Win.draw(self)
    local p = getSpecificPlayer(0)
    if self.S == nil or p == nil then return end
    if ms() - self.readAt >= Wheel.READ_MS then self:readNow(p) end
    local S, s, f = self.S, self.width, self.f
    -- (pushed at all? At the edge of the screen the wheel is not round the mouse, and a mere tap must say nothing)
    if self.mx ~= nil and (getMouseX() - self.mx) ^ 2 + (getMouseY() - self.my) ^ 2 > Wheel.PUSH * Wheel.PUSH then self.mx = nil end
    self.hot = self.forced or self.mx == nil and self:toward(self:getMouseX(), self:getMouseY()) or nil
    -- (resting on "More" while the key is held: the second wheel, without letting go)
    if Wheel.key ~= nil and self.hot ~= nil and Wheel.LIST[self.hot] == "more" and self.no.more == nil then
        self.onMore = self.onMore or ms()
        if ms() - self.onMore >= Wheel.DWELL_MS then self:turn("more") return end
    else self.onMore = nil end
    local ink, dim, dark, lit, over = S.text, S.dim, S.fill, S.rowHot, S.textHot
    for i = 1, #Wheel.LIST do
        local k = Wheel.LIST[i]
        local off = self.no[k] ~= nil
        local hot = i == self.hot and not off
        local c = hot and lit or dark
        self:drawTextureScaled(self.tex[i], 0, 0, s, s, hot and 1 or (i == self.hot and 0.95 or 0.84), c[1], c[2], c[3])
        local t = (i - 1) / #Wheel.LIST * 2 * math.pi
        local x, y, z = s / 2 + s * Wheel.SHOWN * math.sin(t), s / 2 - s * Wheel.SHOWN * math.cos(t), math.floor(s * 0.11)
        c = hot and over or ink
        local fade = off and 0.38 or 1
        self:drawTextureScaled(self.pic[i], math.floor(x - z / 2), math.floor(y - z / 2 - f * 0.65), z, z, fade, c[1], c[2], c[3])
        self:drawTextCentre(self.labels[i], math.floor(x), math.floor(y + z / 2 - f * 0.5), c[1], c[2], c[3], fade, FONT)
    end
    self:drawTextureScaled(self.midTex, 0, 0, s, s, 0.84, dark[1], dark[2], dark[3])
    local k = self.hot ~= nil and Wheel.LIST[self.hot] or nil
    local a, b = nil, nil
    if self.any == 0 then a = getText("IGUI_HN_wheel_no_nobody")
    elseif k ~= nil then
        a = self.labels[self.hot]
        if self.no[k] ~= nil then b = getText("IGUI_HN_wheel_no_" .. self.no[k]) elseif self.note[k] ~= nil then b = getText("IGUI_HN_wheel_note_" .. self.note[k]) end
    end
    local y = math.floor(s / 2 - (b ~= nil and f or f / 2))
    if a ~= nil then self:drawTextCentre(a, math.floor(s / 2), y, ink[1], ink[2], ink[3], 1, FONT) end
    if b ~= nil then self:drawTextCentre(b, math.floor(s / 2), y + f, dim[1], dim[2], dim[3], 1, FONT) end
end
-- The key that opened it: still down? (asked while it is open; a mouse button let go over a
-- window of ours sends no event)
function Wheel.down(key)
    if key >= 10000 then return isMouseButtonDown(key - 10000) end
    return isKeyDown(key)
end
function Wheel.watch(w)
    if not Wheel.up then return end
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() or p:getVehicle() ~= nil or UI.open ~= nil then return Wheel.hide() end
    if Wheel.key == nil or Wheel.down(Wheel.key) then return end
    if ISChat ~= nil and ISChat.instance ~= nil and ISChat.focused then return Wheel.hide() end -- (typing now: not let go)
    Wheel.key = nil
    if w.hot == nil and ms() - Wheel.at < Wheel.TAP_MS then return end -- (a tap: it stays, for a click)
    if w.hot == nil and w.turned then return end -- (let go after "More": it stays, for a click)
    Wheel.pick(w.hot)
end
function Win:prerender()
    HN.tryOnce("wheel.draw", Win.draw, self)
    HN.tryOnce("wheel.watch", Wheel.watch, self)
end
function Win:render() end
-- (seen by Joe: "I click more in the radial and nothing happens but the wheel disappearing". The
-- second wheel had come up by itself under the resting mouse, and the click landed in its middle.)
-- A click in the middle, or on one that is of no use now, does nothing: the wheel stays.
function Win:onMouseDown(x, y)
    local i = self.mx == nil and self:toward(x, y) or nil
    if i ~= nil and self.no[Wheel.LIST[i]] == nil then Wheel.pick(i) end
    return true
end
function Win:onMouseUp() return true end
function Win:onMouseDownOutside() Wheel.hide() end
function Win:onRightMouseDown() Wheel.hide() return true end
function Win:onRightMouseUp() return true end

function Wheel.pick(i)
    local w, p = Wheel.win, getSpecificPlayer(0)
    local kind = i ~= nil and Wheel.LIST[i] or nil
    if (kind == "more" or kind == "back") and w.no[kind] == nil then return w:turn(kind) end -- (still up, for a click)
    Wheel.hide()
    if kind == nil or p == nil or p:isDead() or w.no[kind] ~= nil then return end
    Wheel.say(p, kind, w.far)
end
function Wheel.show(key)
    local p = getSpecificPlayer(0)
    if p == nil or not RT.active or not HN.Order.ON or p:isDead() or p:isAsleep() or p:getVehicle() ~= nil or UI.open ~= nil then return end
    if Wheel.win == nil then
        Wheel.win = Win:new()
        Wheel.win:initialise()
    end
    Wheel.up, Wheel.key, Wheel.at = true, key, ms()
    Wheel.win.forced, Wheel.win.turned = nil, nil
    Wheel.win:fill(p)
    Wheel.win:addToUIManager()
    Wheel.win:setVisible(true)
end
function Wheel.hide()
    if not Wheel.up then return end
    Wheel.up, Wheel.key = false, nil
    Wheel.win:setVisible(false)
    Wheel.win:removeFromUIManager()
end

function Wheel.onKeyStart(key)
    if key ~= Options.wheelKey() and key ~= Options.wheelMouse() then return end
    if Wheel.up then return Wheel.hide() end
    if MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance:isReallyVisible() then return end
    HN.tryOnce("wheel.show", Wheel.show, key)
end
function Wheel.reset() Wheel.hide() Wheel.win = nil end

Events.OnKeyStartPressed.Add(Wheel.onKeyStart)
Events.OnGameStart.Add(Wheel.reset)

return Wheel
