-- Human Nature: the test window. A small floating window with one button per test
-- command, opened and closed with a key (default K). Only when the Debug tools
-- sandbox setting is on, or the game runs in debug mode.
--
-- The key can be changed: Options, Mods tab, "Human Nature". The game keeps mod keys
-- there (PZAPI.ModOptions, vanilla since Build 42) and saves them itself.
--
-- "Pick a tile" buttons (send a survivor, make a zombie) arm the game's own tile
-- cursor (ISSelectCursor, the one vanilla's Horde Manager uses): click the button,
-- then click the ground. The zombie one stays armed so several can be placed;
-- right-click stops it.
--
-- Everything the buttons do lives in HN_Runtime and HN_Tests. This file only calls it.
--
-- Call rate: OnKeyPressed fires once per key press and returns after one number
-- compare unless it is our key. A button runs once per click. The window is built
-- once per session, the first time it is opened; while open, the game draws it like
-- any other window and none of our code runs per frame.
--
-- Read from vanilla 42.23 Lua: ISCollapsableWindow (createChildren, close,
-- titleBarHeight, setResizable), ISButton:new(x, y, w, h, title, target, onclick) and
-- its click call onclick(target, button), ISSelectCursor (calls ui:onSquareSelected
-- and needs ui.cursor set), PZAPI.ModOptions (create, addKeyBind, getValue, load).

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Tests"
require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISLabel"

local HN = HumanNature

local Win = ISCollapsableWindow:derive("HNTestWindow")
HN.TestWindow = Win

Win.DEFAULT_KEY = Keyboard.KEY_K
Win.COL_W = 230
Win.PAD = 10

-- The changeable key. Shown in Options, Mods tab.
local keyOption = nil
HN.tryOnce("win.keyOption", function()
    local options = PZAPI.ModOptions:create("HumanNature", "Human Nature")
    keyOption = options:addKeyBind("testWindow", "Open or close the test window (debug tools)", Win.DEFAULT_KEY,
        "Shows Human Nature's test buttons. Works only with the mod's Debug tools setting on.")
end)

function Win.key()
    if keyOption ~= nil then return keyOption:getValue() end
    return Win.DEFAULT_KEY
end

-- The rows: a heading, or a button { title, id }. sp = single player only, like the
-- old right-click menu. Two buttons sit side by side.
Win.ROWS = {
    { head = "Survivors" },
    { "Spawn a survivor near me", "spawn", sp = true },
    { "Remove all survivors", "removeAll", sp = true },
    { "List survivors (console)", "list", sp = true },
    { head = "Pick a tile: click the button, then the ground" },
    { "Send nearest survivor to a tile", "pickWalk", sp = true },
    { "Make zombies on tiles", "pickZombie", sp = true },
    { head = "Zombies and sight" },
    { "Zombie self-test", "zombieTest", sp = true },
    { "Sight self-test", "sightTest", sp = true },
    { "Sight check: why am I (not) seen?", "sightCheck", sp = true },
    { "Zombie by the nearest survivor", "flee", sp = true },
    { "Chase test: does a zombie come?", "chase", sp = true },
    { "Noise test: do zombies hear?", "noise", sp = true },
    { "Hearing self-test", "hearTest", sp = true },
    { "Nearest survivor coughs", "cough", sp = true },
    { "Nearest survivor sneezes", "sneeze", sp = true },
    { head = "Nearest survivor: routes" },
    { "Over the nearest low fence", "fence", sp = true },
    { "Through the nearest window", "window", sp = true },
    { "Take the nearest stairs", "stairs", sp = true },
    { head = "Logs (console)" },
    { "Movement log on/off", "moveLog", sp = true },
    { "Movement detail on/off", "moveDetail", sp = true },
    { "Movement probe", "probe", sp = true },
    { "Room-and-door map here", "routeMap", sp = true },
    { head = "Old tests" },
    { "Test A: spawn, zombies None", "testA", sp = true },
    { "Test B: population cap", "testB", sp = true },
    { "Test C: who moves a body (MP)", "testC" },
}

-- What each button does. Runs once per click. Returns the status line, or nil.
Win.ACTIONS = {
    spawn = function(win, p) HN.RT.spawnNear(p) end,
    removeAll = function() HN.RT.removeAll() end,
    list = function() HN.RT.list() return "Survivor list is in the console" end,
    pickWalk = function(win) return win:pick("walk") end,
    pickZombie = function(win) return win:pick("zombie") end,
    zombieTest = function(win, p) HN.RT.zombieSelfTest(p) end,
    sightTest = function(win, p) HN.RT.sightSelfTest(p) end,
    sightCheck = function(win, p) HN.RT.sightTest(p) end,
    flee = function(win, p) HN.RT.fleeTest(p) end,
    chase = function(win, p) HN.RT.chaseTest(p) return "Chase test: the answer shows over your head in 12 seconds" end,
    noise = function(win, p) HN.RT.noiseTest(p) return "Noise test: the answer shows over your head in 12 seconds" end,
    hearTest = function(win, p) HN.RT.hearSelfTest(p) end,
    cough = function(win, p) HN.RT.coughTest(p, "cough") end,
    sneeze = function(win, p) HN.RT.coughTest(p, "sneeze") end,
    fence = function(win, p) HN.RT.routeTest("fence", p) end,
    window = function(win, p) HN.RT.routeTest("window", p) end,
    stairs = function(win, p) HN.RT.routeTest("stairs", p) end,
    moveLog = function()
        HN.moveLog(not HN.Move.on)
        if HN.Move.on then return "Movement log is on" end
        return "Movement log is off"
    end,
    moveDetail = function()
        if HN.Move.detail then HN.moveLog(true) return "Movement detail lines are off" end
        HN.moveLog("detail")
        return "Movement detail lines are on"
    end,
    probe = function() HN.moveProbe() return "Movement probe is in the console" end,
    routeMap = function() HN.routeMap() return "Room-and-door map is in the console" end,
    testA = function(win, p) HN.Tests.testA(p) end,
    testB = function(win, p) HN.Tests.testB(p) end,
    testC = function() HN.Tests.testC() end,
}

function Win:setStatus(text)
    self.statusText = text
    if self.status ~= nil then self.status:setName(text) end
end

-- A button was clicked (ISButton calls onclick(target, button)).
function Win:onButton(button)
    local fn = Win.ACTIONS[button.internal]
    if fn == nil then return end
    self:stopPick()
    -- HN.try: a button whose command throws is logged once and switched off, and
    -- the status line says so instead of pretending it worked
    local said, ok = HN.try("win." .. button.internal, fn, self, self.chr)
    if not ok then
        self:setStatus("That button failed and is off for this session (see the console)")
        return
    end
    if said == nil then said = button.title end
    self:setStatus("Last: " .. said)
end

-- Arm the game's tile cursor. what = "walk" or "zombie".
function Win:pick(what)
    self.pickWhat = what
    self.cursor = ISSelectCursor:new(self.chr, self, self.onSquareSelected)
    getCell():setDrag(self.cursor, self.chr:getPlayerNum())
    if what == "zombie" then return "Click tiles to make zombies. Right-click to stop" end
    return "Click the tile to send the nearest survivor to"
end

function Win:stopPick()
    if self.cursor == nil then return end
    self.cursor = nil
    self.pickWhat = nil
    getCell():setDrag(nil, self.chr:getPlayerNum())
end

-- The tile cursor calls this with the clicked square (it has dropped itself first).
function Win:onSquareSelected(square)
    local what = self.pickWhat
    self.cursor, self.pickWhat = nil, nil
    if square == nil or what == nil then return end
    local x, y, z = square:getX(), square:getY(), square:getZ()
    if what == "walk" then
        HN.RT.walkTo(x, y, z, self.chr)
        self:setStatus("Last: sent the nearest survivor to " .. x .. "," .. y)
    elseif what == "zombie" then
        HN.RT.zombieHere(x, y, z, self.chr)
        self:setStatus("Zombie made at " .. x .. "," .. y .. ". Click another tile, or right-click to stop")
        self:pick("zombie") -- stay armed for the next one
    end
end

function Win:createChildren()
    ISCollapsableWindow.createChildren(self)
    local fontH = getTextManager():getFontHeight(UIFont.Small)
    local btnH = fontH + 8
    local pad = Win.PAD
    local single = HN.isSinglePlayer()
    local y = self:titleBarHeight() + pad
    local col = 0
    self.buttons = {}
    for _, row in ipairs(Win.ROWS) do
        if row.head ~= nil then
            if col == 1 then y = y + btnH + 4; col = 0 end
            y = y + 4
            local label = ISLabel:new(pad, y, fontH, row.head, 0.7, 0.85, 1, 1, UIFont.Small, true)
            label:initialise()
            self:addChild(label)
            y = y + fontH + 4
        else
            local x = pad + col * (Win.COL_W + pad)
            local b = ISButton:new(x, y, Win.COL_W, btnH, row[1], self, Win.onButton)
            b.internal = row[2]
            b:initialise()
            b:instantiate()
            b.borderColor = { r = 1, g = 1, b = 1, a = 0.2 }
            self:addChild(b)
            if row.sp and not single then b:setEnable(false) end
            self.buttons[row[2]] = b
            if col == 0 then col = 1 else col = 0; y = y + btnH + 4 end
        end
    end
    if col == 1 then y = y + btnH + 4 end
    y = y + 6
    self.status = ISLabel:new(pad, y, fontH, self.statusText or "", 1, 1, 0.6, 1, UIFont.Small, true)
    self.status:initialise()
    self:addChild(self.status)
    y = y + fontH + pad
    self:setWidth(pad * 3 + Win.COL_W * 2)
    self:setHeight(y)
end

function Win:close()
    self:stopPick()
    self:setVisible(false)
    self:removeFromUIManager()
end

function Win:new(x, y, character)
    local o = ISCollapsableWindow.new(self, x, y, Win.PAD * 3 + Win.COL_W * 2, 400)
    o.chr = character
    o.title = "Human Nature tests"
    o.moveWithMouse = true
    o:setResizable(false)
    o.statusText = "Press " .. Win.keyName() .. " to close. Change the key in Options, Mods"
    return o
end

function Win.keyName()
    return HN.tryOnce("win.keyName", function() return getKeyName(Win.key()) end) or "the key"
end

-- Open it, or close it if it is open. Built once per session; it keeps its place.
function Win.toggle(playerObj)
    if not HN.debug then return end
    playerObj = playerObj or getSpecificPlayer(0)
    if playerObj == nil then return end
    local w = Win.instance
    if w ~= nil and w:getIsVisible() then
        w:close()
        return
    end
    if w == nil then
        w = Win:new(80, 120, playerObj)
        w:initialise()
        Win.instance = w
    end
    w.chr = playerObj
    w:addToUIManager()
    w:setVisible(true)
    w:bringToTop()
end

-- Once per key press. One compare unless it is our key.
function Win.onKeyPressed(key)
    if key ~= Win.key() then return end
    HN.tryOnce("win.toggle", Win.toggle)
end

-- A new game or a reload: the old window belongs to the old session. And read the
-- saved key, in case the options screen has not done so yet.
function Win.onGameStart()
    Win.instance = nil
    if keyOption ~= nil then
        HN.tryOnce("win.loadKey", function() PZAPI.ModOptions:load() end)
    end
end

Events.OnKeyPressed.Add(Win.onKeyPressed)
Events.OnGameStart.Add(Win.onGameStart)

return Win
