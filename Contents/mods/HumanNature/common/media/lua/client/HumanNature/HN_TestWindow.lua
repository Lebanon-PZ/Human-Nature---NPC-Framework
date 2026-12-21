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
-- Skills (v0.1.56): a list of every skill of the survivor nearest you, with their
-- level and XP, in your game's language. Click a skill, then "+1 level". The list is
-- filled when the window opens and on the two skill buttons, never while it is open.
-- v0.1.58: the list starts with who they are: profession, traits, the points sum and
-- their personality.
--
-- v0.1.68: hunger, thirst and tiredness: the about lines show the three numbers and
-- their moodles; "Hungrier", "Thirstier" and "More tired" add one moodle level.
-- v0.1.70: breath: shown after panic; "Wind them" sets it to 20 (Excessive Exertion).
-- v0.1.69: panic: shown after the three needs; "Frighten" sets it to 65 (Frightened).
-- v0.1.105: background work: the scheduler's self-test, the job timings (shown in
-- the list and the console) and the budget (1, 2, 3, 4, 6, 8 ms a frame, this session).
-- v0.1.108: the old Test A and Test C buttons are gone (see HN_Tests).
-- v0.1.110: "Eat test", next to "Drink test". v0.1.114: "Sleep test".
-- v0.1.67: "Run all checks" at the top runs every self-test in a row on one survivor
-- and prints one pass/fail list to the console (HN_Checks).
--
-- Call rate: OnKeyPressed fires once per key press and returns after one number
-- compare unless it is our key. A button runs once per click. The window is built
-- once per session, the first time it is opened; while open, the game draws it like
-- any other window and none of our code runs per frame.
--
-- Read from vanilla 42.23 Lua: ISCollapsableWindow (createChildren, close,
-- titleBarHeight, setResizable), ISButton:new(x, y, w, h, title, target, onclick) and
-- its click call onclick(target, button), ISScrollingListBox (new, setFont, clear,
-- addItem(text, item), selected, items[i].item), ISSelectCursor (calls ui:onSquareSelected
-- and needs ui.cursor set), PZAPI.ModOptions (create, addKeyBind, getValue, load).

require "HumanNature/HN_Core"
require "HumanNature/HN_Runtime"
require "HumanNature/HN_Tests"
require "HumanNature/HN_Checks"
require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISLabel"
require "ISUI/ISScrollingListBox"

local HN = HumanNature

local Win = ISCollapsableWindow:derive("HNTestWindow")
HN.TestWindow = Win

Win.DEFAULT_KEY = Keyboard.KEY_K
Win.COL_W = 230
Win.PAD = 10
Win.SKILL_ROWS = 16      -- skill list height, in rows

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
    { head = "Everything at once (about a minute, list in the console)" },
    { "Run all checks", "checkAll", sp = true },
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
    { "Escape test: do they lose the zombies?", "escape", sp = true },
    { "Hide test: do they hide behind a door?", "hide", sp = true },
    { "Ally test: do they run to you?", "ally", sp = true },
    { "Creep test: do they back away quietly?", "creep", sp = true },
    { "Indoors test: do they stay in?", "stay", sp = true },
    { "Way-back test: do they avoid the spot?", "back", sp = true },
    { "Come-out test: do they look out first?", "out", sp = true },
    { "Chase test: does a zombie come?", "chase", sp = true },
    { "Noise test: do zombies hear?", "noise", sp = true },
    { "Hearing self-test", "hearTest", sp = true },
    { "Voice self-test", "voiceTest", sp = true },
    { "Nearest survivor coughs", "cough", sp = true },
    { "Nearest survivor sneezes", "sneeze", sp = true },
    { head = "Fighting" },
    { "Hit test: does a shove push a zombie?", "hit", sp = true },
    { head = "Nearest survivor: who they are and skills (list below)" },
    { "Show them (and list in console)", "skills", sp = true },
    { "+1 level to the picked skill", "skillUp", sp = true },
    { "XP x100 on/off (learn fast)", "xp100", sp = true },
    { "Learning self-test", "learnTest", sp = true },
    { "Who they are self-test", "whoTest", sp = true },
    { "Ears and eyes self-test", "senseTest", sp = true },
    { head = "Nearest survivor: hunger, thirst, tiredness (one moodle more), panic, breath" },
    { "Hungrier", "hungry", sp = true },
    { "Thirstier", "thirsty", sp = true },
    { "More tired", "tired", sp = true },
    { "Needs self-test", "needsTest", sp = true },
    { "Frighten (panic 65)", "frighten", sp = true },
    { "Panic self-test", "panicTest", sp = true },
    { "Wind them (breath 20)", "winded", sp = true },
    { "Breath self-test", "breathTest", sp = true },
    { "Drink test: do they find water?", "drink", sp = true },
    { "Eat test: do they find food?", "eat", sp = true },
    { "Sleep test: do they find a bed?", "sleep", sp = true },
    { "Goals self-test", "goalsTest", sp = true },
    { head = "Nearest survivor: health and body parts" },
    { "Body parts (console)", "body", sp = true },
    { "Trip them (the fall can hurt)", "trip", sp = true },
    { "Health self-test", "healthTest", sp = true },
    { head = "Nearest survivor: routes" },
    { "Over the nearest low fence", "fence", sp = true },
    { "Through the nearest window", "window", sp = true },
    { "Take the nearest stairs", "stairs", sp = true },
    { head = "Background work (the scheduler)" },
    { "Scheduler self-test", "schedTest", sp = true },
    { "Show job timings (and console)", "schedReport", sp = true },
    { "Change the budget (ms a frame)", "schedBudget", sp = true },
    { head = "Logs (console)" },
    { "Movement log on/off", "moveLog", sp = true },
    { "Movement detail on/off", "moveDetail", sp = true },
    { "Movement probe", "probe", sp = true },
    { "Room-and-door map here", "routeMap", sp = true },
    { head = "Old tests" },
    { "Test B: population cap", "testB", sp = true },
}

-- What each button does. Runs once per click. Returns the status line, or nil.
Win.ACTIONS = {
    checkAll = function(win, p) return HN.Checks.start(p) end,
    spawn = function(win, p) HN.RT.spawnNear(p) end,
    removeAll = function() HN.RT.removeAll() end,
    list = function() HN.RT.list() return "Survivor list is in the console" end,
    pickWalk = function(win) return win:pick("walk") end,
    pickZombie = function(win) return win:pick("zombie") end,
    zombieTest = function(win, p) HN.RT.zombieSelfTest(p) end,
    sightTest = function(win, p) HN.RT.sightSelfTest(p) end,
    sightCheck = function(win, p) HN.RT.sightTest(p) end,
    flee = function(win, p) HN.RT.fleeTest(p) end,
    escape = function(win, p) HN.RT.escapeTest(p) return "Escape test: the answer shows over your head in under 45 seconds" end,
    hide = function(win, p) HN.RT.hideTest(p) return "Hide test: the answer shows over your head in under a minute" end,
    ally = function(win, p) HN.RT.allyTest(p) return "Ally test: the answer shows over your head in under 30 seconds" end,
    creep = function(win, p) HN.RT.creepTest(p) return "Creep test: the answer shows over your head in under 10 seconds" end,
    stay = function(win, p) HN.RT.stayTest(p) return "Indoors test: the answer shows over your head in under 10 seconds" end,
    back = function(win, p) HN.RT.backTest(p) return "Way-back test: the answer shows over your head in under 80 seconds" end,
    out = function(win, p) HN.RT.outTest(p) return "Come-out test: the answer shows over your head in under 3 minutes" end,
    hit = function(win, p) HN.RT.hitTest(p) return "Hit test: the answer shows over your head in 8 seconds" end,
    chase = function(win, p) HN.RT.chaseTest(p) return "Chase test: the answer shows over your head in 12 seconds" end,
    noise = function(win, p) HN.RT.noiseTest(p) return "Noise test: the answer shows over your head in 12 seconds" end,
    hearTest = function(win, p) HN.RT.hearSelfTest(p) end,
    voiceTest = function(win, p) HN.RT.voiceTest(p) end,
    cough = function(win, p) HN.RT.coughTest(p, "cough") end,
    sneeze = function(win, p) HN.RT.coughTest(p, "sneeze") end,
    skills = function(win, p)
        HN.RT.skillsList(p)
        return win:fillSkills(p)
    end,
    skillUp = function(win, p)
        local id = win:pickedSkill()
        if id == nil then return "Click a skill in the list first" end
        local lv = HN.RT.skillUp(id, p)
        win:fillSkills(p)
        if lv == nil then return "+1 level: nothing changed (see the console)" end
        return "+1 level: " .. tostring(win.skillName) .. " is now " .. tostring(lv)
    end,
    xp100 = function()
        local on = HN.Skills.debugMult == 1
        HN.xp100(on)
        if on then return "XP x100 is on" end
        return "XP x100 is off"
    end,
    learnTest = function(win, p) HN.RT.learnTest(p) end,
    whoTest = function(win, p) HN.RT.whoTest(p) end,
    senseTest = function(win, p) HN.RT.senseTest(p) end,
    hungry = function(win, p) local t = HN.RT.needUp("hunger", p); win:fillSkills(p); return t end,
    thirsty = function(win, p) local t = HN.RT.needUp("thirst", p); win:fillSkills(p); return t end,
    tired = function(win, p) local t = HN.RT.needUp("fatigue", p); win:fillSkills(p); return t end,
    needsTest = function(win, p) HN.RT.needsTest(p) end,
    frighten = function(win, p) local t = HN.RT.frighten(p); win:fillSkills(p); return t end,
    panicTest = function(win, p) HN.RT.panicTest(p) end,
    winded = function(win, p) local t = HN.RT.winded(p); win:fillSkills(p); return t end,
    breathTest = function(win, p) HN.RT.breathTest(p) end,
    drink = function(win, p) HN.RT.drinkTest(p) return "Drink test: the answer shows over your head in under 3 minutes" end,
    eat = function(win, p) HN.RT.eatTest(p) return "Eat test: the answer shows over your head in under 3 minutes" end,
    sleep = function(win, p) HN.RT.sleepTest(p) return "Sleep test: the answer shows over your head in under 3 minutes" end,
    goalsTest = function(win, p) HN.RT.goalsTest(p) end,
    body = function(win, p) return HN.RT.bodyParts(p) end,
    trip = function(win, p) local t = HN.RT.trip(p); win:fillSkills(p); return t end,
    healthTest = function(win, p) HN.RT.healthTest(p) end,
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
    schedTest = function(win, p) return HN.RT.schedTest(p) end,
    schedReport = function(win)
        local lines = HN.RT.schedReport()
        win:fillLines("Background jobs", lines)
        return "Job timings: in the list below and the console"
    end,
    schedBudget = function()
        local ms = HN.RT.schedBudget()
        return "Background work budget: " .. tostring(ms) .. " ms a frame (this session)"
    end,
    testB = function(win, p) HN.Tests.testB(p) end,
}

-- The skill picked in the list (its id), or nil.
function Win:pickedSkill()
    local list = self.skillList
    if list == nil or list.items == nil then return nil end
    local it = list.items[list.selected]
    if it == nil then return nil end
    self.skillName = it.skillName
    return it.item
end

-- Fill the skill list for the survivor nearest the player, keeping the picked skill
-- picked. On opening the window and on the skill buttons only. Returns a status line.
function Win:fillSkills(p)
    local list = self.skillList
    if list == nil then return nil end
    local keep = self:pickedSkill()
    list:clear()
    local name, rows, about = HN.RT.skillRows(p or self.chr)
    if name == nil or rows == nil then
        self.skillHead:setName("Skills: no survivor nearby")
        return "No survivor nearby"
    end
    self.skillHead:setName("Who and skills: " .. name)
    about = about or {}
    for i = 1, #about do list:addItem(about[i], nil) end
    for i = 1, #rows do
        local r = rows[i]
        local it = list:addItem(r.text, r.id)
        it.skillName = r.name
        if r.id == keep then list.selected = #about + i end
    end
    return name .. ": " .. #rows .. " skills"
end

-- Show plain lines in the list (the job timings). The skill buttons refill it.
function Win:fillLines(head, lines)
    local list = self.skillList
    if list == nil then return end
    list:clear()
    self.skillHead:setName(head)
    for i = 1, #lines do list:addItem(lines[i], nil) end
end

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
    -- the skill list
    self.skillHead = ISLabel:new(pad, y, fontH, "Skills", 0.7, 0.85, 1, 1, UIFont.Small, true)
    self.skillHead:initialise()
    self:addChild(self.skillHead)
    y = y + fontH + 4
    local list = ISScrollingListBox:new(pad, y, Win.COL_W * 2 + pad, (fontH + 4) * Win.SKILL_ROWS)
    list:initialise()
    list:instantiate()
    list:setFont(UIFont.Small, 2)
    list.drawBorder = true
    self:addChild(list)
    self.skillList = list
    y = y + list.height + 6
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
    if HN.isSinglePlayer() then HN.tryOnce("win.fillSkills", w.fillSkills, w, playerObj) end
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
