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

Wheel.MAIN = { "with", "more", "search", "feed", "hold", "tend", "run", "help" }
Wheel.NICHE = { "ahead", "clear", "shapes", "gobase", "close", "quiet", "fire", "back" }
Wheel.SHAPES = { "line", "spread", "flank", "rear", "behind", "relax", "with", "back" }
Wheel.HOLD = 5
Wheel.RIDE = { "carout", "more", "carswap", "carjobs", "carstop", "carpark", "carhome", "back" }
Wheel.CAR = { "carfuel", "", "carmend", "", "carload", "", "carunload", "back" }
Wheel.PAGES = { Wheel.MAIN, Wheel.NICHE, Wheel.SHAPES, Wheel.RIDE, Wheel.CAR }
Wheel.TURNS = { more = true, back = true, shapes = true, carjobs = true }
Wheel.UP = { [Wheel.SHAPES] = Wheel.NICHE, [Wheel.CAR] = Wheel.RIDE }
Wheel.LIST = Wheel.MAIN
Wheel.DWELL_MS = 160
Wheel.PUSH = 12
Wheel.READ_MS = 1000
Wheel.TAP_MS = 220
Wheel.SIZE, Wheel.LEAST = 22, 340
Wheel.MID = 0.4
Wheel.SHOWN = 0.355
Wheel.LINES = 3
Wheel.FAR = 30
Wheel.VOICE = { with = "LureCmon", follow = "LureCmon", run = "ShoutHey", help = "ShoutHey", carout = "ShoutHey" }
Wheel.up, Wheel.n = false, 0

local FONT = UIFont.Small
local DIR = "media/ui/HumanNature/"
local ms = function() return getTimestampMs() end

function Wheel.dim(w, why)
    for _, l in ipairs(Wheel.PAGES) do for _, k in ipairs(l) do w.no[k] = why(k) end end
    w.no.hold, w.no.follow, w.no.back = why("hold"), why("follow"), nil
end
function Wheel.read(p, w)
    w.no, w.note, w.far, w.any, w.calls, w.lone = {}, {}, 0, 0, nil, nil
    w.waiting, w.allin = false, false
    local l = HN.Party.of(HN.Grudge.key(p)) or {}
    local held, busy, lost, asleep, near, loose, riding = 0, 0, 0, 0, false, 0, 0
    for i = 1, #l do
        local r, b = HN.Store.get(l[i]), RT.bodies[l[i]]
        if r ~= nil and r.party ~= nil and r.party.lost ~= nil then lost = lost + 1
        elseif r ~= nil and b ~= nil and r.party ~= nil then
            local d = math.sqrt(HN.dist2(p:getX(), p:getY(), b:getX(), b:getY()))
            if d <= Wheel.FAR then
                w.any, w.far = w.any + 1, math.max(w.far, d)
                if r.party.stay ~= nil then held = held + 1 end
                if RT.walkState(l[i]).ord ~= nil or r.party.gap ~= nil then busy = busy + 1 end
                if r.party.gap == "loose" then loose = loose + 1 end
                if r.ride ~= nil then riding = riding + 1 end
                if RT.walkState(l[i]).asleep then asleep, near = asleep + 1, near or d <= HN.Goals.WAKE_FELT end
            end
        end
    end
    local mine = HN.Held ~= nil and HN.Held.near(p, Wheel.FAR) or {}
    w.led = #mine > 0
    if w.any == 0 and #mine > 0 then
        Wheel.dim(w, function(k) return not HN.Held.ORDERS[k] and "nobody" or nil end)
        w.no.shapes, w.no.more, w.any, w.far = nil, nil, #mine, Wheel.FAR / 2
        return
    end
    if w.any == 0 and lost > 0 then
        Wheel.dim(w, function(k) return k ~= "with" and k ~= "run" and k ~= "help" and "lost" or nil end)
        w.note.with, w.calls, w.lone = "lost", HN.Order.REACH.word, "lost"
        if p:getStats():getNumChasingZombies() < 1 then w.no.help = "help" end
        return
    end
    if w.any == 0 then
        Wheel.dim(w, function() return "nobody" end)
        return
    end
    if asleep > 0 then w.lone = near and "asleep" or "asleepfar" end
    if held + busy == 0 then
        if lost > 0 then w.note.with, w.calls = "lost", HN.Order.REACH.word elseif asleep > 0 then w.note.with = w.lone else w.no.with = "with" end
    end
    w.waiting = held == w.any and not w.led
    if held == w.any then w.no.hold = "hold" end
    if loose == w.any then w.no.relax = "relax" end
    if w.led then w.no.with, w.no.hold = nil, nil end
    local hurt = HN.tryOnce("wheel.hurt", HN.Tend.youHurt, p)
    if hurt == nil then w.no.tend = "tend" else w.note.tend = hurt end
    if HN.Chauffeur ~= nil and HN.tryOnce("wheel.base", HN.Chauffeur.home, p) == nil then w.no.gobase = HN.tryOnce("wheel.hasbase", HN.Chauffeur.hasBase, p) and "carhere" or "carnobase" end
    local kind, need = HN.Ask.need(p)
    if need <= 0 then w.no.feed = "feed" else w.note.feed = kind end
    if p:getStats():getNumChasingZombies() < 1 then w.no.help = "help" end
    if not (HN.Scout.ON and math.floor(p:getZ()) == 0) and HN.Order.doorAhead(p:getX(), p:getY(), math.floor(p:getZ()), p:getForwardDirectionX(), p:getForwardDirectionY(), 4) ~= nil then w.note.ahead = "door" end
    if HN.tryOnce("wheel.house", HN.Ask.house, p:getX(), p:getY(), math.floor(p:getZ()), p:getForwardDirectionX(), p:getForwardDirectionY()) == nil then w.no.clear = "clear" end
    w.allin = riding == w.any
end

function Wheel.riders(p)
    local Ch, v = HN.Chauffeur, p:getVehicle()
    return v ~= nil and Ch ~= nil and Ch.ON and #Ch.riders(p, v) or 0
end
Wheel.OUTSIDE = { "with", "search", "hold", "help", "ahead", "clear", "close", "shapes", "run" }
function Wheel.readRide(p, w)
    Wheel.read(p, w)
    local Ch, v = HN.Chauffeur, p:getVehicle()
    local n = Wheel.riders(p)
    if w.any == 0 then
        if n == 0 then return end
        w.no, w.note, w.lone, w.any, w.allin = {}, {}, nil, n, true
    end
    w.no.tend, w.no.feed = "incar", "incar"
    if w.allin then for _, k in ipairs(Wheel.OUTSIDE) do w.no[k] = "allin" end end
    if HN.CarOrders ~= nil then HN.tryOnce("wheel.car", HN.CarOrders.read, p, w.no) end
    local id = Ch ~= nil and n > 0 and Ch.driverOf(p) or nil
    local why = v:getSeat(p) == 0 and "caryou" or n == 0 and "carwheel" or nil
    w.no.carout, w.no.carhome, w.no.carstop, w.no.carswap = why, why, why, n == 0 and "carwheel" or nil
    if why == nil then
        if HN.Drive.of(v) == nil and (id == nil or Ch.jobs[id] == nil) then w.no.carstop = "carstands" end
        if Ch.home(p) == nil then w.no.carhome = Ch.hasBase(p) and "carhere" or "carnobase" end
    end
    if n > 0 and why ~= nil then w.no.gobase = why end
end
function Wheel.way(p, kind, far)
    if kind == "run" or kind == "help" then return "shout" end
    if p:isSneaking() == true then return far <= HN.Order.REACH.whisper and "whisper" or "word" end
    return far > HN.Order.REACH.word - 1 and "shout" or "word"
end
Wheel.DOES = { carout = true, carhome = true, carstop = true, carswap = true, gobase = true }
function Wheel.base(p, way)
    local Ch = HN.Chauffeur
    if p:getVehicle() ~= nil then
        if Wheel.riders(p) > 0 then return Ch.does(p, "home") end
    else
        local v = HN.CarOrders ~= nil and HN.CarOrders.car(p, "carfuel") or nil
        if v ~= nil and Ch.canGo(p, v) then
            Ch.callOut(p, "home")
            return HN.Order.give(HN.Grudge.key(p), p, "with", way, p:getForwardDirectionX(), p:getForwardDirectionY())
        end
    end
    HN.tryOnce("wheel.noise", function() addSound(p, math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ()), HN.Order.NOISE[way], HN.Order.NOISE[way]) end)
    return HN.MeetAt.base(p, HN.Order.REACH[way])
end
function Wheel.say(p, kind, far)
    local way = kind == "carout" and "shout" or Wheel.way(p, kind, far or 0)
    Wheel.n = Wheel.n + 1
    local text = getText("IGUI_HN_say_" .. kind .. "_" .. math.floor(HN.mod(Wheel.n, Wheel.LINES) + 1))
    if way == "shout" then text = string.upper(text) end
    HN.tryOnce("wheel.words", function() p:addLineChatElement(text, 0.93, 0.90, 0.82) end)
    if Wheel.VOICE[kind] ~= nil and way ~= "whisper" then HN.tryOnce("wheel.voice", function() p:playerVoiceSound(Wheel.VOICE[kind]) end) end
    if Wheel.DOES[kind] then
        local Ch = HN.Chauffeur
        if kind == "carstop" then HN.tryOnce("wheel.stop", Ch.stop, p)
        elseif kind == "carswap" then HN.tryOnce("wheel.swap", Ch.swap, p)
        elseif kind == "gobase" then HN.tryOnce("wheel.gobase", Wheel.base, p, way)
        elseif p:getVehicle() ~= nil then HN.tryOnce("wheel.does", Ch.does, p, kind == "carhome" and "home" or "out")
        else
            HN.tryOnce("wheel.call", Ch.callOut, p, kind == "carhome" and "home" or "out")
            HN.tryOnce("wheel.order", HN.Order.give, HN.Grudge.key(p), p, "with", way, p:getForwardDirectionX(), p:getForwardDirectionY())
        end
        return
    end
    HN.tryOnce("wheel.order", HN.Order.give, HN.Grudge.key(p), p, kind == "follow" and "with" or kind, way, p:getForwardDirectionX(), p:getForwardDirectionY())
end

local Win = ISPanel:derive("HNWheel")
Wheel.Win = Win
function Win:new()
    local o = ISPanel.new(self, 0, 0, 100, 100)
    o.background = false
    return o
end
function Win:centre()
    local core, s = getCore(), self.width
    self.mx, self.my = getMouseX(), getMouseY()
    if self.pad then
        self:setX(math.floor((core:getScreenWidth() - s) / 2))
        self:setY(math.floor((core:getScreenHeight() - s) / 2))
        return
    end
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
    self.foot = self.pad and Wheel.footText() or nil
    self.footW = self.foot ~= nil and tm:MeasureStringX(FONT, self.foot) or 0
    self.inCar = p:getVehicle() ~= nil
    self:readNow(p)
    self:page(self.inCar and self.any > 0 and (self.allin or Wheel.riders(p) > 0 and p:getVehicle():getSeat(p) ~= 0) and Wheel.RIDE or Wheel.MAIN)
end
function Win:page(list)
    Wheel.LIST = list
    self.hot, self.onMore = nil, nil
    if self.pad then self.forced = 1 end
    self:names()
end
function Win:names()
    self.labels, self.pic = {}, {}
    for i = 1, #Wheel.LIST do
        if Wheel.LIST[i] ~= "" then
            self.labels[i] = getText("IGUI_HN_wheel_" .. Wheel.LIST[i])
            self.pic[i] = getTexture(DIR .. Wheel.LIST[i] .. ".png")
        end
    end
end
function Win:turn(kind)
    if kind == "back" then self:page(Wheel.UP[Wheel.LIST] or Wheel.MAIN)
    elseif kind == "shapes" then self:page(Wheel.SHAPES)
    elseif kind == "carjobs" then self:page(Wheel.CAR)
    else self:page(Wheel.LIST == Wheel.MAIN and self.inCar and Wheel.RIDE or Wheel.NICHE) end
    self:centre()
    self.turned = true
end
function Win:readNow(p)
    self.readAt = ms()
    HN.tryOnce("wheel.read", self.inCar and Wheel.readRide or Wheel.read, p, self)
    local k = self.waiting and "follow" or "hold"
    if Wheel.MAIN[Wheel.HOLD] ~= k then
        Wheel.MAIN[Wheel.HOLD] = k
        if Wheel.LIST == Wheel.MAIN and self.labels ~= nil then self:names() end
    end
end
function Win:toward(x, y)
    local c = self.width / 2
    local dx, dy = x - c, y - c
    if dx * dx + dy * dy < (c * Wheel.MID) * (c * Wheel.MID) then return nil end
    local n = #Wheel.LIST
    local a = math.atan2(dx, -dy) / (2 * math.pi) * n
    local i = math.floor(HN.mod(a + 0.5 + n, n)) + 1
    if Wheel.LIST[i] == "" then return math.floor(HN.mod(a / 2 + 0.5 + n / 2, n / 2)) * 2 + 1 end
    return i
end
function Win.draw(self)
    local p = getSpecificPlayer(0)
    if self.S == nil or p == nil then return end
    if ms() - self.readAt >= Wheel.READ_MS then self:readNow(p) end
    local S, s, f = self.S, self.width, self.f
    if self.mx ~= nil and (getMouseX() - self.mx) ^ 2 + (getMouseY() - self.my) ^ 2 > Wheel.PUSH * Wheel.PUSH then self.mx = nil end
    self.hot = self.forced or self.mx == nil and self:toward(self:getMouseX(), self:getMouseY()) or nil
    local on = self.hot ~= nil and Wheel.LIST[self.hot] or nil
    if Wheel.key ~= nil and on ~= nil and on ~= "back" and Wheel.TURNS[on] and self.no[on] == nil then
        self.onMore = self.onMore or ms()
        if ms() - self.onMore >= Wheel.DWELL_MS then self:turn(on) return end
    else self.onMore = nil end
    local ink, dim, dark, lit, over = S.text, S.dim, S.fill, S.rowHot, S.textHot
    for i = 1, #Wheel.LIST do
        local k = Wheel.LIST[i]
        if k == "" then self:drawTextureScaled(self.tex[i], 0, 0, s, s, 0.4, dark[1], dark[2], dark[3])
        else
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
    end
    self:drawTextureScaled(self.midTex, 0, 0, s, s, 0.84, dark[1], dark[2], dark[3])
    local k = self.hot ~= nil and Wheel.LIST[self.hot] or nil
    local a, b = nil, nil
    if self.any == 0 and self.lone == nil then a = getText("IGUI_HN_wheel_no_nobody")
    elseif k ~= nil then
        a = self.labels[self.hot]
        if self.no[k] ~= nil then b = getText("IGUI_HN_wheel_no_" .. self.no[k]) elseif self.note[k] ~= nil then b = getText("IGUI_HN_wheel_note_" .. self.note[k]) end
    elseif self.lone ~= nil then a = getText("IGUI_HN_wheel_note_" .. self.lone)
    end
    local y = math.floor(s / 2 - (b ~= nil and f or f / 2))
    if a ~= nil then self:drawTextCentre(a, math.floor(s / 2), y, ink[1], ink[2], ink[3], 1, FONT) end
    if b ~= nil then self:drawTextCentre(b, math.floor(s / 2), y + f, dim[1], dim[2], dim[3], 1, FONT) end
    if self.foot ~= nil then
        self:drawRect(math.floor((s - self.footW) / 2 - f), s + 4, self.footW + f * 2, f + 8, 0.84, dark[1], dark[2], dark[3])
        self:drawTextCentre(self.foot, math.floor(s / 2), s + 8, ink[1], ink[2], ink[3], 1, FONT)
    end
end
function Wheel.down(key)
    if key >= 10000 then return isMouseButtonDown(key - 10000) end
    return isKeyDown(key)
end
function Wheel.watch(w)
    if not Wheel.up then return end
    local p = getSpecificPlayer(0)
    if p == nil or p:isDead() or (p:getVehicle() ~= nil) ~= (w.inCar == true) or UI.open ~= nil then return Wheel.hide() end
    if Wheel.key == nil or Wheel.down(Wheel.key) then return end
    if ISChat ~= nil and ISChat.instance ~= nil and ISChat.focused then return Wheel.hide() end
    Wheel.key = nil
    if w.hot == nil and ms() - Wheel.at < Wheel.TAP_MS then return end
    if w.hot == nil and w.turned then return end
    Wheel.pick(w.hot)
end
function Win:prerender()
    if self.pad and HN.disabled["wheel.draw"] then return Wheel.hide() end
    HN.tryOnce("wheel.draw", Win.draw, self)
    HN.tryOnce("wheel.watch", Wheel.watch, self)
end
function Win:render() end
function Win:onMouseDown(x, y)
    local i = self.mx == nil and self:toward(x, y) or nil
    if i ~= nil and self.no[Wheel.LIST[i]] == nil then Wheel.pick(i) end
    return true
end
function Win:onMouseUp() return true end
function Win:onMouseDownOutside() Wheel.hide() end
function Win:onRightMouseDown() Wheel.hide() return true end
function Win:onRightMouseUp() return true end

function Wheel.footText() return getText("IGUI_HNB_pad_wheel") end
function Win:padTo(side)
    if not self.pad then return end
    local n = #Wheel.LIST
    side = math.floor(HN.mod((side - 1) / 8 * n + 0.5, n)) + 1
    local by = HN.mod(side - self.forced + 4, n) - 4
    if math.abs(by) == 4 then self.forced = side elseif by ~= 0 then
        repeat self.forced = HN.mod(self.forced - 1 + (by > 0 and 1 or -1), n) + 1 until Wheel.LIST[self.forced] ~= ""
    end
end
function Win:onJoypadDirUp() self:padTo(1) end
function Win:onJoypadDirRight() self:padTo(3) end
function Win:onJoypadDirDown() self:padTo(5) end
function Win:onJoypadDirLeft() self:padTo(7) end
function Win:onJoypadDown(button)
    if button == Joypad.BButton then return Wheel.hide() end
    if not self.pad then return end
    if button == Joypad.AButton then if self.no[Wheel.LIST[self.forced]] == nil then Wheel.pick(self.forced) end
    elseif button == Joypad.LBumper or button == Joypad.RBumper then self:turn(Wheel.LIST == Wheel.MAIN and "more" or "back")
    elseif button == Joypad.YButton then Wheel.hide() HN.Pad.go("people")
    elseif button == Joypad.XButton then Wheel.hide() HN.Pad.go("base") end
end

function Wheel.pick(i)
    local w, p = Wheel.win, getSpecificPlayer(0)
    local kind = i ~= nil and Wheel.LIST[i] or nil
    if kind ~= nil and Wheel.TURNS[kind] and w.no[kind] == nil then return w:turn(kind) end
    Wheel.hide()
    if kind == nil or p == nil or p:isDead() or w.no[kind] ~= nil then return end
    Wheel.say(p, kind, kind == "with" and w.calls or w.far)
end
function Wheel.show(key, pad)
    local p = getSpecificPlayer(0)
    if p == nil or not RT.active or not HN.Order.ON or p:isDead() or p:isAsleep() or UI.open ~= nil then return end
    if Wheel.win == nil then
        Wheel.win = Win:new()
        Wheel.win:initialise()
    end
    Wheel.up, Wheel.key, Wheel.at = true, key, ms()
    Wheel.win.forced, Wheel.win.turned, Wheel.win.pad = nil, nil, pad == true
    Wheel.win:fill(p)
    Wheel.win:addToUIManager()
    Wheel.win:setVisible(true)
    if pad then setJoypadFocus(0, Wheel.win) end
end
function Wheel.hide()
    if not Wheel.up then return end
    Wheel.up, Wheel.key = false, nil
    Wheel.win:setVisible(false)
    Wheel.win:removeFromUIManager()
    if Wheel.win.pad then
        Wheel.win.pad = false
        if getJoypadFocus(0) == Wheel.win then setJoypadFocus(0, nil) end
    end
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
