-- Human Nature: the floating test window and the trimmed right-click menu.
-- Run from the HumanNature folder: lua5.1 tests/test_testwindow.lua
-- (PZ_SKILL = the pz skill folder; HN_LUA = another media/lua folder for break-it checks)
-- The game's window, button, label and tile-cursor classes are small stand-ins here:
-- this checks our wiring, not how the game draws.

local H = dofile((os.getenv("PZ_SKILL") or "C:/Users/josep/.claude/skills/pz") .. "/scripts/kahlua_harness.lua")
local LUA = os.getenv("HN_LUA") or "Contents/mods/HumanNature/common/media/lua"
package.path = LUA .. "/shared/?.lua;" .. LUA .. "/client/?.lua;" .. package.path

-- game stand-ins ------------------------------------------------------------
local calls = {}
local function bump(name, ...) calls[#calls + 1] = { name, ... } end
local function called(name)
    local n, last = 0, nil
    for _, c in ipairs(calls) do if c[1] == name then n = n + 1; last = c end end
    return n, last
end

local function class(name, parent)
    local c = { Type = name }
    c.__index = c
    if parent then setmetatable(c, { __index = parent }) end
    c.derive = function(self, n) return class(n, self) end
    return c
end
local uiManager = {}
ISUIElement = class("ISUIElement")
function ISUIElement:initialise() self.inited = true end
function ISUIElement:instantiate() self.made = true end
function ISUIElement:addChild(ch) self.children = self.children or {}; self.children[#self.children + 1] = ch end
function ISUIElement:setVisible(v) self.visible = v end
function ISUIElement:getIsVisible() return self.visible == true end
function ISUIElement:setWidth(w) self.width = w end
function ISUIElement:setHeight(h) self.height = h end
function ISUIElement:setX(x) self.x = x end
function ISUIElement:setY(y) self.y = y end
function ISUIElement:bringToTop() bump("bringToTop") end
function ISUIElement:addToUIManager()
    uiManager[self] = true
    if not self.built then self.built = true; self:createChildren() end
end
function ISUIElement:removeFromUIManager() uiManager[self] = nil end
function ISUIElement:createChildren() end

ISCollapsableWindow = class("ISCollapsableWindow", ISUIElement)
function ISCollapsableWindow.new(self, x, y, w, h)
    return setmetatable({ x = x, y = y, width = w, height = h }, self)
end
function ISCollapsableWindow:createChildren() bump("baseCreateChildren") end
function ISCollapsableWindow:titleBarHeight() return 16 end
function ISCollapsableWindow:setResizable(v) self.resizable = v end

ISButton = class("ISButton", ISUIElement)
function ISButton:new(x, y, w, h, title, target, onclick)
    return setmetatable({ x = x, y = y, width = w, height = h, title = title, target = target, onclick = onclick, enable = true }, self)
end
function ISButton:setEnable(v) self.enable = v end
local function click(b) if b.enable then b.onclick(b.target, b) end end

ISPanel = class("ISPanel", ISUIElement)
function ISPanel:new(x, y, w, h) return setmetatable({ x = x, y = y, width = w, height = h }, self) end

ISLabel = class("ISLabel", ISUIElement)
function ISLabel:new(x, y, h, name) return setmetatable({ x = x, y = y, name = name }, self) end
function ISLabel:setName(n) self.name = n end

-- the game's list box: only what the window uses (new, initialise, instantiate,
-- setFont, clear, addItem, selected, items, height)
ISScrollingListBox = class("ISScrollingListBox", ISUIElement)
function ISScrollingListBox:new(x, y, w, h)
    return setmetatable({ x = x, y = y, width = w, height = h, items = {}, selected = 1, count = 0 }, self)
end
function ISScrollingListBox:setFont(f, pad) self.font = f end
function ISScrollingListBox:clear() self.items = {}; self.selected = 1; self.count = 0 end
function ISScrollingListBox:addItem(text, item)
    local i = { text = text, item = item }
    self.items[#self.items + 1] = i
    self.count = self.count + 1
    return i
end

local drag = nil
ISSelectCursor = { new = function(_, chr, ui, fn) bump("cursor"); return { chr = chr, ui = ui, fn = fn } end }
function getCell() return H.java("IsoCell", { setDrag = function(_, c) drag = c end }) end
-- like the game's cursor on a click: drops itself, then tells the window
local function clickTile(x, y, z)
    local c = drag
    drag = nil
    c.ui:onSquareSelected(H.java("IsoGridSquare", { getX = function() return x end, getY = function() return y end, getZ = function() return z end }))
end

Keyboard = { KEY_K = 37, KEY_J = 36, KEY_T = 20, KEY_ESCAPE = 1, KEY_1 = 2 }
UIFont = { Small = "small" }
-- the screen and the font, changeable: the window sizes itself from these
scrW, scrH, fontPx = 1920, 1080, 14
function getTextManager() return H.java("TextManager", {
    getFontHeight = function() return fontPx end,
    MeasureStringX = function(_, font, text) return math.floor(#text * fontPx / 2) end }) end
function getCore() return H.java("Core", { getScreenWidth = function() return scrW end, getScreenHeight = function() return scrH end }) end
function getKeyName(k) if k == 37 then return "K" elseif k == 36 then return "J" elseif k == 20 then return "T" end return "?" end
local modOptionLoads = 0
modOpts = {} -- id -> the option, as the game's own page keeps them
PZAPI = { ModOptions = {
    create = function(_, id, name)
        bump("modOptions", id, name)
        local function option(oid, v)
            local o = { id = oid, key = v }
            o.getValue = function(self) return self.key end
            modOpts[oid] = o
            return o
        end
        return {
            addKeyBind = function(_, oid, oname, key) local o = option(oid, key); if oid == "testWindow" then PZAPI.theOption = o end return o end,
            addTickBox = function(_, oid, oname, v) return option(oid, v) end,
            addComboBox = function(_, oid)
                local o = option(oid, 1)
                o.items = {}
                o.addItem = function(self, text, on) self.items[#self.items + 1] = text; if on then self.key = #self.items end end
                return o
            end,
            addButton = function(_, oid, oname, tip, fn) modOpts[oid] = { click = fn } end,
        }
    end,
    load = function() modOptionLoads = modOptionLoads + 1 end,
} }
local single = true
isClient = function() return not single end

local menu = {}
ISContextMenu = { getNew = function() return { addOption = function(_, text, target, fn, arg) menu[#menu + 1] = { text = text, target = target, fn = fn, arg = arg } end } end }

for _, m in ipairs({ "ISUI/ISCollapsableWindow", "ISUI/ISButton", "ISUI/ISLabel", "ISUI/ISPanel", "ISUI/ISScrollingListBox" }) do package.loaded[m] = true end

-- our own modules: the real core, stand-ins for what the buttons call
local HN = require "HumanNature/HN_Core"
HN.debug = true
HN.Move = { on = false, detail = false }
HN.moveLog = function(v) bump("moveLog", v); HN.Move.on = (v ~= false); HN.Move.detail = (v == "detail") end
HN.moveProbe = function() bump("probe") end
HN.routeMap = function() bump("routeMap") end
HN.RT = {}
for _, f in ipairs({ "comingTest", "swapTest", "threatTest", "spawnNear", "removeAll", "list", "zombieSelfTest", "sightSelfTest", "sightTest", "fleeTest", "escapeTest", "hideTest", "allyTest", "creepTest", "hitTest", "shoveTest", "biteTest", "turnTest", "bandageTest", "weaponTest", "standTest", "crowdTest", "pressureTest", "backstepTest", "stompTest", "downTest", "kiteTest", "wallTest", "gapTest", "windedTest", "companyTest", "sizeTest", "paceTest", "runnerTest", "toughTest", "kindTest", "greyList", "hitMeTest", "struckTest", "grudgeTest", "defendTest", "duelTest", "getAwayTest", "gunTest", "shotTest", "reloadTest", "gunfightTest", "shootMeTest", "combatTest", "giveGun", "witnessTest", "amendsTest", "shoveOverTest", "pinTest", "shoveMeTest", "hostileTest", "alarmTest", "carryTest", "carryList", "stayTest", "backTest", "outTest", "drinkTest", "eatTest", "sleepTest", "goalsTest", "routeTest", "walkTo", "zombieHere", "chaseTest", "noiseTest", "hearSelfTest" }) do
    HN.RT[f] = function(...) bump(f, ...) end
end
-- the nearest survivor's skills, as HN_Runtime hands them over
skillNear = true
skillLv = { Woodwork = 0, Axe = 3 }
skillAbout = nil -- who they are (v0.1.58); nil = the older two-value answer
HN.RT.skillRows = function(p)
    bump("skillRows", p)
    if not skillNear then return nil end
    return "Mara Hale", {
        { id = "Axe", name = "Axe", level = skillLv.Axe, text = "Axe " .. skillLv.Axe },
        { id = "Woodwork", name = "Carpentry", level = skillLv.Woodwork, text = "Carpentry " .. skillLv.Woodwork },
    }, skillAbout
end
HN.RT.skillsList = function(p) bump("skillsList", p) end
HN.RT.learnTest = function(p) bump("learnTest", p) end
HN.RT.senseTest = function(p) bump("senseTest", p) end
HN.RT.needUp = function(kind, p) bump("needUp", kind, p); return "Mara Hale: Hunger 26 (Hungry), thirst 0, tiredness 0" end
HN.RT.needsTest = function(p) bump("needsTest", p) end
HN.RT.frighten = function(p) bump("frighten", p); return "Mara Hale: panic 65 (Frightened)" end
HN.RT.panicTest = function(p) bump("panicTest", p) end
HN.RT.winded = function(p) bump("winded", p); return "Mara Hale: breath 20 (Excessive Exertion)" end
HN.RT.breathTest = function(p) bump("breathTest", p) end
HN.RT.whoTest = function(p) bump("whoTest", p) end
HN.RT.voiceTest = function(p) bump("voiceTest", p) end
-- the scheduler (v0.1.105)
HN.RT.schedTest = function(p) bump("schedTest", p); return "SCHEDULER TEST: 12 of 12 OK" end
HN.RT.schedReport = function() bump("schedReport"); return { "Background jobs (budget 2 ms a frame)", "sense.update: every 1 game s, per survivor, staggered | 40 | 0.12 | 1" } end
schedBudgetMs = 2
HN.RT.schedBudget = function() bump("schedBudget"); schedBudgetMs = schedBudgetMs + 1; return schedBudgetMs end
HN.Skills = { debugMult = 1 }
HN.xp100 = function(on) bump("xp100", on); if on then HN.Skills.debugMult = 100 else HN.Skills.debugMult = 1 end end
HN.RT.skillUp = function(id, p) bump("skillUp", id, p); skillLv[id] = skillLv[id] + 1; return skillLv[id] end
HN.Tests = { testB = function(...) bump("testB", ...) end }
package.loaded["HumanNature/HN_Runtime"] = HN.RT
package.loaded["HumanNature/HN_Tests"] = HN.Tests
-- Run all checks (v0.1.67)
checksAnswer = "All checks running: about a minute, the list goes to the console"
HN.Checks = { start = function(p) bump("checkAll", p); return checksAnswer end }
package.loaded["HumanNature/HN_Checks"] = HN.Checks

H.player = H.java("IsoPlayer", { getPlayerNum = function() return 0 end })
local Win = require "HumanNature/HN_TestWindow"
require "HumanNature/HN_DebugMenu"

-- the key ---------------------------------------------------------------------
local n, c = called("modOptions")
H.expect(n == 1 and c[2] == "HumanNature", "the key is registered with the game's mod options, once")
H.expect(Win.key() == 37 and Win.keyName() == "K", "default key is K")
H.fire("OnGameStart")
H.expect(modOptionLoads == 1, "the saved key is read at game start")

H.fire("OnKeyPressed", 30)
H.expect(Win.instance == nil, "another key: nothing happens")
HN.debug = false
H.fire("OnKeyPressed", 37)
H.expect(Win.instance == nil, "debug tools off: the key does nothing")
HN.debug = true
H.fire("OnKeyPressed", 37)
local w = Win.instance
H.expect(w ~= nil and w:getIsVisible() and uiManager[w] == true, "K opens the window")
H.expect(called("baseCreateChildren") == 1, "the window is built once")
H.fire("OnKeyPressed", 37)
H.expect(not w:getIsVisible() and uiManager[w] == nil, "K again closes it")
H.fire("OnKeyPressed", 37)
H.expect(Win.instance == w and w:getIsVisible() and called("baseCreateChildren") == 1, "K again shows the same window, not a new one")
PZAPI.theOption.key = 36 -- the player picked J in Options
H.fire("OnKeyPressed", 37)
H.expect(w:getIsVisible(), "key changed to J: K no longer closes it")
H.fire("OnKeyPressed", 36)
H.expect(not w:getIsVisible(), "J does")
H.fire("OnKeyPressed", 36)

-- the buttons -------------------------------------------------------------------
local rows, seen = 0, {}
for _, row in ipairs(Win.ROWS) do
    if row.head == nil then
        rows = rows + 1
        H.expect(w.buttons[row[2]] ~= nil and Win.ACTIONS[row[2]] ~= nil and not seen[row[2]], "button '" .. row[1] .. "' exists and does something")
        seen[row[2]] = true
    end
end
H.expect(rows == 197, "197 buttons (copying a building: one; zones, trade, set-up: three; groups: one; passing: one; riding: one; building and homes: three; squads: seven; weather and food: four; the land and graves: three; groups: one, and four for groups near you; prices: one; zones: one; zones, trade, set-up, work: four; the world and spawning: six; zones, trade: two; riding and driving: three; riding, driving and cars: five) (" .. rows .. ")")
local okLayout = true
for id, b in pairs(w.buttons) do
    if b.x < 0 or b.x + b.width > w.width or b.y + b.height > w.height then okLayout = false end
end
H.expect(okLayout, "every button sits inside the window")

local simple = { spawn = "spawnNear", removeAll = "removeAll", list = "list", zombieTest = "zombieSelfTest",
                 sightTest = "sightSelfTest", sightCheck = "sightTest", flee = "fleeTest", escape = "escapeTest", hide = "hideTest", ally = "allyTest", creep = "creepTest", hit = "hitTest", shove = "shoveTest", bite = "biteTest", turn = "turnTest", bandage = "bandageTest", weapon = "weaponTest", stand = "standTest", crowd = "crowdTest", pressure = "pressureTest", backstep = "backstepTest", stomp = "stompTest", down = "downTest", kite = "kiteTest", wall = "wallTest", gap = "gapTest", windedTest = "windedTest", company = "companyTest", sizeUp = "sizeTest", pace = "paceTest", runner = "runnerTest", tough = "toughTest", kind = "kindTest", greyList = "greyList", hitMe = "hitMeTest", struck = "struckTest", grudge = "grudgeTest", defend = "defendTest", duel = "duelTest", getAway = "getAwayTest", gun = "gunTest", shot = "shotTest", gunReload = "reloadTest", gunfight = "gunfightTest", coming = "comingTest", swap = "swapTest", threat = "threatTest", shootMe = "shootMeTest", combat = "combatTest", witness = "witnessTest", amends = "amendsTest", shoveOver = "shoveOverTest", pin = "pinTest", shoveMe = "shoveMeTest", hostile = "hostileTest", alarm = "alarmTest", carry = "carryTest", carryList = "carryList", stay = "stayTest", back = "backTest", out = "outTest", drink = "drinkTest", eat = "eatTest", sleep = "sleepTest", goalsTest = "goalsTest", chase = "chaseTest", noise = "noiseTest", hearTest = "hearSelfTest", probe = "probe",
                 routeMap = "routeMap", testB = "testB" }
for id, fn in pairs(simple) do
    calls = {}
    click(w.buttons[id])
    H.expect(called(fn) == 1, "'" .. w.buttons[id].title .. "' runs its command once")
end
for _, kind in ipairs({ "fence", "window", "stairs" }) do
    calls = {}
    click(w.buttons[kind])
    local k, last = called("routeTest")
    H.expect(k == 1 and last[2] == kind and last[3] == H.player, "route button '" .. kind .. "' passes its kind and the player")
end
calls = {}
click(w.buttons.moveLog)
H.expect(HN.Move.on == true and w.status.name == "Last: Movement log is on", "movement log button switches it on and says so")
click(w.buttons.moveLog)
H.expect(HN.Move.on == false and w.status.name == "Last: Movement log is off", "and off again")
click(w.buttons.moveDetail)
H.expect(HN.Move.detail == true, "detail button switches detail lines on")
click(w.buttons.moveDetail)
H.expect(HN.Move.detail == false and HN.Move.on == true, "and off again, leaving the log on")
click(w.buttons.spawn)
H.expect(w.status.name == "Last: Spawn a survivor near me", "the status line names the last button")

-- tabs and fitting the screen (2026-12-20) ---------------------------------------------
do
    local nTabs = 0
    for _, row in ipairs(Win.ROWS) do
        if row.head ~= nil then
            nTabs = nTabs + 1
            H.expect(type(row.tab) == "string" and #row.tab > 0 and #row.tab <= 10, "page '" .. row.head .. "' has a short tab name")
        end
    end
    H.expect(#w.tabButtons == nTabs and nTabs == 15, "one tab per page, 15 pages (" .. #w.tabButtons .. ")")
    local function shown()
        local n, tabs = 0, {}
        for _, b in pairs(w.buttons) do if b:getIsVisible() then n = n + 1; tabs[b.tab] = true end end
        local t = 0
        for _ in pairs(tabs) do t = t + 1 end
        return n, t
    end
    local n1, t1 = shown()
    H.expect(w.tab == 1 and n1 == 7 and t1 == 1 and w.buttons.checkAll:getIsVisible(), "it opens on the first page: only its 7 buttons show (" .. n1 .. ")")
    H.expect(w.pageHead.name == Win.ROWS[1].head, "with that page's heading above them")
    click(w.buttons.pickZombie)
    click(w.tabButtons[3])
    local n3, t3 = shown()
    H.expect(w.tab == 3 and t3 == 1 and n3 == 7 and w.buttons.escape:getIsVisible() and not w.buttons.checkAll:getIsVisible(),
        "clicking a tab swaps the page (" .. n3 .. ")")
    H.expect(w.pageHead.name == w.tabButtons[3].head and w.tabButtons[3].backgroundColor == Win.COLOR.tabOn
        and w.tabButtons[1].backgroundColor == Win.COLOR.tab, "the heading follows and only the picked tab is lit")
    H.expect(drag == nil, "changing page puts the tile cursor away")
    H.fire("OnKeyPressed", 36)
    H.fire("OnKeyPressed", 36)
    H.expect(w.tab == 3 and w.buttons.escape:getIsVisible(), "closed and opened again: still on the same page")
    -- no two buttons of one page on top of each other, none over the list or the tabs
    local clash = nil
    for ida, a in pairs(w.buttons) do
        for idb, b in pairs(w.buttons) do
            if ida ~= idb and a.tab == b.tab and a.x < b.x + b.width and b.x < a.x + a.width and a.y < b.y + b.height and b.y < a.y + a.height then
                clash = ida .. "/" .. idb
            end
        end
        if a.x < w.side.x + w.side.width or a.y + a.height > w.status.y then clash = ida .. " off the page" end
        local l = w.skillList
        if a.x < l.x + l.width and l.x < a.x + a.width and a.y < l.y + l.height and l.y < a.y + a.height then clash = ida .. " over the list" end
    end
    H.expect(clash == nil, "no button overlaps another, the tabs, the list or the status line (" .. tostring(clash) .. ")")
    local lastTab = w.tabButtons[#w.tabButtons]
    H.expect(lastTab.y + lastTab.height <= w.side.height and w.side.y + w.side.height <= w.status.y, "every tab sits inside its strip, above the status line")
    H.expect(Win.isTest("Hit test: does a shove push a zombie?") and Win.isTest("Run all checks") and not Win.isTest("Spawn a survivor near me"),
        "tests are told from the other buttons")
    H.expect(w.buttons.hit.backgroundColor == Win.COLOR.test and w.buttons.spawn.backgroundColor == Win.COLOR.plain, "and coloured apart")
    H.expect(w.x == math.floor((scrW - w.width) / 2) and w.y == math.floor((scrH - w.height) / 2), "a new window opens in the middle of the screen")

    -- the same window on other screens and fonts: always inside the screen
    local tabs, pageRows, sideW, colW = Win.measure()
    local sizes = { { 1024, 768, 14 }, { 1280, 720, 14 }, { 1366, 768, 16 }, { 1920, 1080, 14 }, { 1920, 1080, 22 }, { 2560, 1440, 18 }, { 3840, 2160, 28 } }
    for _, sz in ipairs(sizes) do
        fontPx = sz[3]
        local t2, r2, s2, c2 = Win.measure()
        local L = Win.layout(sz[1], sz[2], sz[3], 16, s2, c2, t2, r2)
        local tag = sz[1] .. "x" .. sz[2] .. " font " .. sz[3]
        H.expect(L.width <= sz[1] and L.height <= sz[2] and L.x >= 0 and L.y >= 0 and L.x + L.width <= sz[1] and L.y + L.height <= sz[2],
            tag .. ": the window is inside the screen (" .. L.width .. "x" .. L.height .. ")")
        H.expect(L.listH >= Win.LIST_MIN_ROWS * L.rowH and L.listY + L.listH <= L.statusY and L.listX + L.listW <= L.width,
            tag .. ": the list has room and sits inside")
        H.expect(L.pageX + L.pageW <= L.width and (not L.wide or L.pageX + L.pageW <= L.listX), tag .. ": the buttons sit inside, clear of the list")
    end
    fontPx = 14
    local big = Win.layout(1920, 1080, 14, 16, sideW, colW, tabs, pageRows)
    local low = Win.layout(1920, 460, 14, 16, sideW, colW, tabs, pageRows)
    local narrow = Win.layout(800, 1080, 14, 16, sideW, colW, tabs, pageRows)
    H.expect(big.wide and big.listX > big.pageX and big.listH >= Win.LIST_ROWS * big.rowH - big.rowH, "wide screen: the list is beside the buttons, full height")
    H.expect(low.wide and low.listH <= big.listH and low.height <= 460, "low screen: the list is no longer, and it all fits (" .. low.listH .. " < " .. big.listH .. ")")
    H.expect(not narrow.wide and narrow.listX == narrow.pageX and narrow.listHeadY > narrow.top and narrow.width <= 800,
        "narrow screen: the list moves under the buttons")
    local tiny = Win.layout(640, 480, 14, 16, sideW, colW, tabs, pageRows)
    H.expect(tiny.colW < colW and tiny.width <= 640, "very narrow screen: the buttons get narrower instead of leaving the screen")

    -- the screen size changes: the old window is put away, the next one fits
    click(w.tabButtons[1])
    scrW, scrH = 1280, 720
    H.fire("OnResolutionChange", 1920, 1080, 1280, 720)
    H.expect(Win.instance == nil and not w:getIsVisible() and uiManager[w] == nil, "screen size changed: the old window is closed and dropped")
    H.fire("OnResolutionChange", 1920, 1080, 1280, 720)
    H.fire("OnKeyPressed", 36)
    local w2 = Win.instance
    H.expect(w2 ~= nil and w2 ~= w and w2.width <= 1280 and w2.height <= 720 and w2.x + w2.width <= 1280, "the next one is built for the new screen")
    scrW, scrH = 1920, 1080
    H.fire("OnResolutionChange", 1280, 720, 1920, 1080)
    H.fire("OnKeyPressed", 36)
    w = Win.instance
    H.expect(w ~= nil and w ~= w2 and w:getIsVisible() and w.x == math.floor((1920 - w.width) / 2), "and again when it changes back")
end

-- skills ------------------------------------------------------------------------
local list = w.skillList
H.expect(list ~= nil and list.y + list.height <= w.height and list.x + list.width <= w.width, "the skill list sits inside the window")
H.expect(#list.items == 2 and list.items[2].text == "Carpentry 0" and w.skillHead.name == "Who and skills: Mara Hale",
    "opening the window fills the skill list for the nearest survivor")
calls = {}
click(w.buttons.skills)
H.expect(called("skillsList") == 1 and called("skillRows") == 1 and w.status.name == "Last: Mara Hale: 2 skills",
    "'Show skills' lists them in the console and fills the list again")
list.selected = 2 -- the player clicks Carpentry
calls = {}
click(w.buttons.skillUp)
local nUp, lastUp = called("skillUp")
H.expect(nUp == 1 and lastUp[2] == "Woodwork" and lastUp[3] == H.player, "'+1 level' raises the picked skill of the nearest survivor")
H.expect(list.items[2].text == "Carpentry 1" and list.selected == 2, "the list shows the new level and keeps the skill picked")
H.expect(w.status.name == "Last: +1 level: Carpentry is now 1", "the status line says the new level")
skillNear = false
click(w.buttons.skills)
H.expect(#list.items == 0 and w.skillHead.name == "Skills: no survivor nearby", "no survivor nearby: the list is empty and says so")
calls = {}
click(w.buttons.skillUp)
H.expect(called("skillUp") == 0 and w.status.name == "Last: Click a skill in the list first", "'+1 level' with nothing picked does nothing")
skillNear = true
-- who they are, above the skills
skillAbout = { "Profession: Carpenter", "Traits: Brave", "Points: 2 + 0 free - 2 spent = 0 left", "Personality: nerve 70" }
click(w.buttons.skills)
H.expect(#list.items == 6 and list.items[1].text == "Profession: Carpenter" and list.items[4].text == "Personality: nerve 70"
    and list.items[6].text == "Carpentry 1" and w.skillHead.name == "Who and skills: Mara Hale", "who they are is listed above the skills")
list.selected = 2 -- a line about them, not a skill
calls = {}
click(w.buttons.skillUp)
H.expect(called("skillUp") == 0 and w.status.name == "Last: Click a skill in the list first", "'+1 level' on a line that is not a skill does nothing")
list.selected = 6
click(w.buttons.skillUp)
local nUp2, lastUp2 = called("skillUp")
H.expect(nUp2 == 1 and lastUp2[2] == "Woodwork" and list.selected == 6 and list.items[6].text == "Carpentry 2", "below the about lines, the picked skill is still the one raised and kept")

-- learning (v0.1.62)
calls = {}
click(w.buttons.xp100)
H.expect(HN.Skills.debugMult == 100 and w.status.name == "Last: XP x100 is on", "'XP x100' switches fast learning on and says so")
click(w.buttons.xp100)
H.expect(HN.Skills.debugMult == 1 and w.status.name == "Last: XP x100 is off", "and off again")
click(w.buttons.learnTest)
local nL, lastL = called("learnTest")
H.expect(nL == 1 and lastL[2] == H.player, "'Learning self-test' runs it for the player")
click(w.buttons.senseTest)
local nS, lastS = called("senseTest")
H.expect(nS == 1 and lastS[2] == H.player, "'Ears and eyes self-test' runs it for the player")

-- hunger, thirst, tiredness (v0.1.68)
calls = {}
click(w.buttons.hungry)
local nN, lastN = called("needUp")
H.expect(nN == 1 and lastN[2] == "hunger" and lastN[3] == H.player, "'Hungrier' raises the nearest survivor's hunger")
H.expect(w.status.name == "Last: Mara Hale: Hunger 26 (Hungry), thirst 0, tiredness 0", "and the status line shows the three numbers")
H.expect(called("skillRows") >= 1, "and the list above is filled again")
click(w.buttons.thirsty)
click(w.buttons.tired)
local nN2, lastN2 = called("needUp")
H.expect(nN2 == 3 and lastN2[2] == "fatigue", "'Thirstier' and 'More tired' too")
click(w.buttons.needsTest)
H.expect(called("needsTest") == 1, "'Needs self-test' runs it")
-- panic (v0.1.69)
click(w.buttons.frighten)
H.expect(called("frighten") == 1 and w.status.name == "Last: Mara Hale: panic 65 (Frightened)", "'Frighten' scares the nearest survivor and says so")
click(w.buttons.panicTest)
H.expect(called("panicTest") == 1, "'Panic self-test' runs it")
-- breath (v0.1.70)
click(w.buttons.winded)
H.expect(called("winded") == 1 and w.status.name == "Last: Mara Hale: breath 20 (Excessive Exertion)", "'Wind them' takes the nearest survivor's breath and says so")
click(w.buttons.breathTest)
H.expect(called("breathTest") == 1, "'Breath self-test' runs it")
click(w.buttons.whoTest)
H.expect(called("whoTest") == 1, "'Who they are self-test' runs it (v0.1.72)")
click(w.buttons.voiceTest)
H.expect(called("voiceTest") == 1, "'Voice self-test' runs it (v0.1.74)")
-- the scheduler (v0.1.105)
click(w.buttons.schedTest)
H.expect(called("schedTest") == 1 and w.status.name == "Last: SCHEDULER TEST: 12 of 12 OK", "'Scheduler self-test' runs it and shows its verdict")
click(w.buttons.schedReport)
H.expect(called("schedReport") == 1 and #list.items == 2 and w.skillHead.name == "Background jobs"
    and string.find(list.items[2].text, "sense.update: every 1 game s", 1, true) == 1,
    "'Show job timings' fills the list with one line per job")
click(w.buttons.schedBudget)
H.expect(called("schedBudget") == 1 and w.status.name == "Last: Background work budget: 3 ms a frame (this session)", "the budget button changes it and says the new value")
click(w.buttons.skills)
H.expect(w.skillHead.name == "Who and skills: Mara Hale" and string.find(list.items[#list.items].text, "Carpentry", 1, true) == 1,
    "'Show them' puts the survivor back in the list")

-- run all checks (v0.1.67)
H.expect(Win.ROWS[2][2] == "checkAll" and Win.ROWS[1].head ~= nil, "'Run all checks' is the first button, under its own heading")
click(w.buttons.checkAll)
local nA, lastA = called("checkAll")
H.expect(nA == 1 and lastA[2] == H.player, "'Run all checks' starts them for the player")
H.expect(w.status.name == "Last: " .. checksAnswer, "and the status line says what it answered (" .. tostring(w.status.name) .. ")")
checksAnswer = "All checks are already running"
click(w.buttons.checkAll)
H.expect(w.status.name == "Last: All checks are already running", "pressed again while running: the status line says so")

-- pick a tile ---------------------------------------------------------------------
calls = {}
click(w.buttons.pickWalk)
H.expect(drag ~= nil and called("cursor") == 1 and called("walkTo") == 0, "send-to-tile arms the tile cursor and waits")
clickTile(120, 130, 0)
local k, last = called("walkTo")
H.expect(k == 1 and last[2] == 120 and last[3] == 130 and last[4] == 0, "clicking a tile sends the survivor there")
H.expect(drag == nil, "send-to-tile is one click: the cursor is put away")
calls = {}
click(w.buttons.pickZombie)
clickTile(10, 11, 0)
clickTile(12, 13, 0)
k, last = called("zombieHere")
H.expect(k == 2 and last[2] == 12 and last[3] == 13, "zombie cursor stays armed: two clicks, two zombies")
H.expect(drag ~= nil, "still armed for the next one")
click(w.buttons.list)
H.expect(drag == nil, "another button puts the cursor away")
click(w.buttons.pickZombie)
w:close()
H.expect(drag == nil, "closing the window puts the cursor away")
H.fire("OnKeyPressed", 36)

-- a button whose command breaks: said once, and the rest still work
HN.RT.spawnNear = function() error("boom") end
H.clear()
click(w.buttons.spawn)
click(w.buttons.spawn)
H.expect(H.count("win%.spawn failed") == 1, "a broken command is logged once")
H.expect(string.find(w.status.name, "failed") ~= nil, "and the status line says it failed")
calls = {}
click(w.buttons.list)
H.expect(called("list") == 1, "other buttons still work")

-- multiplayer: single-player buttons are greyed out; a new game makes a new window
single = false
H.fire("OnGameStart")
H.expect(Win.instance == nil, "a new game starts without the old window")
H.fire("OnKeyPressed", 36)
w = Win.instance
local anyOn = false
for _, b in pairs(w.buttons) do if b.enable ~= false then anyOn = true end end
H.expect(w.buttons.spawn.enable == false and not anyOn, "in multiplayer every button is greyed out (survivors are single player for now)")
single = true

-- the right-click menu is short now
menu = {}
local ctx = { addOption = function() return {} end, addSubMenu = function() end }
local sqObj = H.java("IsoObject", { getSquare = function() return H.java("IsoGridSquare", {
    getX = function() return 5 end, getY = function() return 6 end, getZ = function() return 0 end }) end })
H.fire("OnFillWorldObjectContextMenu", 0, ctx, { sqObj }, false)
H.expect(#menu == 3, "right-click menu has 3 entries (" .. #menu .. ")")
H.expect(string.find(menu[1].text, "Open the test window %(key J%)") ~= nil, "the first opens the test window and names the key")
calls = {}
menu[3].fn(menu[3].target, menu[3].arg)
k, last = called("zombieHere")
H.expect(k == 1 and last[2] == 5 and last[3] == 6, "'Make a zombie here' still works from the right-click menu")
local wasVisible = w:getIsVisible()
menu[1].fn(menu[1].target)
H.expect(w:getIsVisible() ~= wasVisible, "the menu entry opens or closes the window")
HN.debug = false
menu = {}
H.fire("OnFillWorldObjectContextMenu", 0, ctx, { sqObj }, false)
H.expect(#menu == 0, "debug tools off: no menu")

-- Reload the world (v0.2.29, HN_Reload.lua)
;(function()
    local file, writes = {}, 0
    local function writer(_, name)
        return H.java("LuaFileWriter", { write = function(_, t) writes = writes + 1; file[name] = t end, close = function() end })
    end
    local function reader(_, name)
        if file[name] == nil then return nil end
        return H.java("BufferedReader", { readLine = function() if file[name] == "" then return nil end return file[name] end, close = function() end })
    end
    getModStorage = function() return H.java("ModStorage", { writer = writer, reader = reader }) end
    getFileWriter, getFileReader = nil, nil -- (42.23: the old calls end up in the same place, with a warning each time)
    local fns = {}
    Events.OnMainMenuEnter = { Add = function(f) fns.menu = f end }
    Events.OnFETick = { Add = function(f) fns.tick = f; bump("feAdd") end, Remove = function(f) if fns.tick == f then fns.tick = nil end bump("feRemove") end }
    local debugOn, cooldown, client = true, false, false
    isDebugEnabled = function() return debugOn end
    isQuitCooldown = function() return cooldown end
    isClient = function() return client end
    setGameSpeed = function(v) bump("speed", v) end
    pauseSoundAndMusic = function() bump("hush") end
    setShowPausedMessage = function(v) bump("paused", v) end
    getCore = function() return H.java("Core", { quit = function() bump("quit") end, DelayResetLua = function(_, a, b) bump("reset", a, b) end }) end
    local latest = { "2026-12-15_22-14-28", "Sandbox" }
    getLatestSave = function() return latest end
    GameMode = { SANDBOX = "SANDBOX!" }
    getWorld = function() return H.java("IsoWorld", { setGameMode = function(_, m) bump("mode", m) end, setWorld = function(_, w) bump("world", w) end }) end
    local info = { activeMods = "the save's mods" }
    getSaveInfo = function(w) bump("info", w); return info end
    ActiveMods = { getById = function(id) if id == "default" then return "the default mods" end return H.java("ActiveMods", { copyFrom = function(_, m) bump("mods", id, m) end }) end }
    ChallengeList = { { gameMode = "The Studio" } }
    MainScreen = { continueLatestSave = function(m, w) bump("continue", m, w) end }
    package.loaded["HumanNature/HN_Reload"] = nil
    require "HumanNature/HN_Reload"
    local R, F = HN.Reload, "HumanNature_reload.txt"
    local bat = io.open("test-game.bat", "r"); local bt = bat:read("*a"); bat:close()
    H.expect(string.find(bt, "mod_storage\\humannature\\" .. R.FILE, 1, true) ~= nil, "the shortcut leaves its word where the mod reads it")
    H.expect(fns.menu ~= nil and fns.tick == nil, "it waits for the main menu, and does nothing else")

    -- the button
    calls = {}
    local said = Win.ACTIONS.reload(nil, nil)
    H.expect(said == "Reloading the world" and file[F] == "reload" and called("quit") == 1 and called("hush") == 1 and called("paused") == 1, "Reload: the word is left, and the world is left as Quit does it")
    calls, file[F] = {}, nil
    cooldown = true
    H.expect(string.find(R.now(), "can't be left just now", 1, true) ~= nil and called("quit") == 0 and file[F] == nil, "not while the game won't let you quit")
    cooldown, client = false, true
    H.expect(string.find(R.now(), "multiplayer", 1, true) ~= nil and called("quit") == 0, "not in multiplayer")
    client, debugOn = false, false
    H.expect(string.find(R.now(), "debug", 1, true) ~= nil and called("quit") == 0 and file[F] == nil, "not without debug mode")
    debugOn = true

    -- the main menu
    fns.menu()
    H.expect(fns.tick == nil, "no word: the main menu is left alone")
    file[F] = "reload"
    fns.menu()
    H.expect(file[F] == "" and fns.tick ~= nil, "a word: wiped at once, before anything is done about it")
    fns.tick(); fns.tick()
    H.expect(called("reset") == 0, "the menu is not there yet: wait")
    MainScreen.instance = { delay = 200, isReallyVisible = function() return false end }
    fns.tick()
    H.expect(called("reset") == 0, "nor ready: wait")
    MainScreen.instance.delay = 0
    calls = {}
    fns.tick()
    local n, c = called("reset")
    H.expect(n == 1 and c[2] == "currentGame" and c[3] == "continueSave" and fns.tick == nil, "ready: the game's own reset of all mod files, for continuing a save")
    local _, md = called("mode"); local _, wd = called("world"); local _, ms = called("mods")
    H.expect(md[2] == "SANDBOX!" and wd[2] == "2026-12-15_22-14-28" and ms[2] == "currentGame" and ms[3] == "the save's mods", "for the last save, with that save's own mods")
    H.expect(called("continue") == 0, "(the game continues it by itself after the reset)")
    fns.menu()
    H.expect(fns.tick == nil, "the menu opens again after the reset: no going round in circles")
    -- an old save without a list of mods
    info.activeMods = nil
    file[F], calls = "reload", {}
    fns.menu(); fns.tick()
    _, ms = called("mods")
    H.expect(ms[3] == "the default mods", "a save with no list of its own: the default mods")
    -- the shortcut (the word comes from a batch file, with a line end)
    file[F], calls = "start\r", {}
    fns.menu(); fns.tick()
    n, c = called("continue")
    H.expect(n == 1 and c[2] == "Sandbox" and c[3] == "2026-12-15_22-14-28" and called("reset") == 0, "from the shortcut: just Continue, nothing read twice")
    -- where there is nothing to go back to
    for _, l in ipairs({ { "x", "Multiplayer" }, { "x", "The Studio" }, {} }) do
        latest = l
        file[F], calls = "reload", {}
        fns.menu(); fns.tick()
        H.expect(called("reset") == 0 and called("continue") == 0 and fns.tick == nil, "last save " .. tostring(l[2]) .. ": the menu is left to you")
    end
    latest = { "w", "Apocalypse" }
    file[F], calls = "reload", {}
    fns.menu(); fns.tick()
    _, md = called("mode")
    H.expect(md[2] == "Apocalypse" and called("reset") == 1, "another game mode: by its name")
    -- the menu never gets ready
    MainScreen.instance = nil
    file[F], calls = "reload", {}
    fns.menu()
    for _ = 1, R.GIVE_UP do if fns.tick then fns.tick() end end
    H.expect(fns.tick == nil and called("reset") == 0 and H.logged("the main menu was not ready"), "it gives up and says so")
    debugOn = false
    file[F] = "start"
    fns.menu()
    H.expect(fns.tick == nil and file[F] == "", "without debug mode the word is wiped and nothing happens")
    H.expect(not HN.disabled["reload.go"] and not HN.disabled["reload.menu"], "nothing failed along the way")

    -- (v0.2.77) the self-running tests' "quit" leaves the word "exit": from the menu, close the game
    local quits = 0
    getCore = function() return H.java("Core", { quit = function() bump("quit") end, quitToDesktop = function() quits = quits + 1 end,
        DelayResetLua = function(_, a, b) bump("reset", a, b) end }) end
    debugOn, calls = true, {}
    MainScreen.instance = { delay = 0, isReallyVisible = function(m) return m.up == true end }
    file[F] = "exit"
    fns.menu()
    fns.tick()
    H.expect(quits == 1 and called("continue") == 0 and called("reset") == 0 and file[F] == "" and fns.tick == nil, "the word 'exit' in the menu closes the game, and continues nothing")
end)()

-- Tests that run themselves (v0.2.77, HN_Auto.lua)
;(function()
    local files = {}
    local function lines(name)
        local out = {}
        for l in string.gmatch(files[name] or "", "[^\n]+") do out[#out + 1] = l end
        return out
    end
    local store = H.java("ModStorage", {
        exists = function(_, name) return files[name] ~= nil end,
        writer = function(_, name) return H.java("LuaFileWriter", { write = function(_, s) files[name] = s end, close = function() end }) end,
        appender = function(_, name) return H.java("LuaFileWriter", { write = function(_, s) files[name] = (files[name] or "") .. s end, close = function() end }) end,
        reader = function(_, name)
            if files[name] == nil then return nil end
            local ls, i = lines(name), 0
            return H.java("BufferedReader", { readLine = function() i = i + 1; return ls[i] end, close = function() end })
        end,
    })
    getModStorage = function() return store end
    local fns = {}
    Events.OnGameStart = { Add = function(f) fns.start = f end }
    Events.OnMainMenuEnter = { Add = function(f) fns.menu = f end }
    Events.EveryOneMinute = { Add = function(f) fns.minute = f; bump("minuteAdd") end }
    local debugOn, client = true, false
    isDebugEnabled = function() return debugOn end
    isClient = function() return client end
    isQuitCooldown = function() return false end
    setGameSpeed = function() end
    pauseSoundAndMusic = function() end
    setShowPausedMessage = function() end
    local quits, errs = 0, 0
    getCore = function() return H.java("Core", { quit = function() quits = quits + 1 end }) end
    getLuaDebuggerErrorCount = function() return errs end
    local cheats, healed = {}, 0
    local P = H.java("IsoPlayer", { getPlayerNum = function() return 0 end,
        setInvisible = function(_, v) cheats.invisible = v end, setGodMod = function(_, v) cheats.god = v end,
        getBodyDamage = function() return H.java("BodyDamage", { RestoreToFullHealth = function() healed = healed + 1 end }) end })
    getSpecificPlayer = function() return P end
    -- the clock and the mod's timers
    local clock, timers = 100000, {}
    local realNow = HN.now
    HN.now = function() return clock end
    HN.RT.after = function(s, f) timers[#timers + 1] = { at = clock + s * 1000, fn = f } end
    local function advance(secs)
        for _ = 1, math.floor(secs * 4 + 0.5) do
            clock = clock + 250
            local due = {}
            for i = #timers, 1, -1 do
                if timers[i].at <= clock then due[#due + 1] = table.remove(timers, i) end
            end
            for i = 1, #due do due[i].fn() end
        end
    end
    local busy = false
    HN.RT.testBusy = function() return busy end
    HN.RT.active = true
    HN.RT.spawnNear = function(p) bump("spawnNear", p) end -- (a check above left it throwing)
    local breaks = {}
    UIManager = { setShowLuaDebuggerOnError = function(v) breaks[#breaks + 1] = v end }
    package.loaded["HumanNature/HN_Auto"], package.loaded["HumanNature/HN_AutoOrder"] = nil, nil
    local A = require "HumanNature/HN_Auto"
    local CMD, OUT, STATE, WORD = A.CMD, A.OUT, A.STATE, "HumanNature_reload.txt"

    H.expect(#breaks == 0, "no order: the debugger's break on error is left alone as the file loads")
    -- reading the order, and the words
    local id, steps = A.parse("31 combat  gun quit")
    H.expect(id == "31" and #steps == 3 and steps[1] == "combat" and steps[3] == "quit", "an order: a run number, then the steps")
    H.expect(A.parse(nil) == nil and A.parse("") == nil and A.parse("combat gun") == nil and A.parse("31") == nil, "no number or no steps: no order")
    H.expect(A.verdict("GUN TEST PASS: x") == "PASS" and A.verdict("RELOAD TEST FAIL: y") == "FAIL" and A.verdict("Shot test NOT RUN: z") == "NOT RUN"
        and A.verdict("GUNFIGHT TEST NOT PROVEN: w") == "NOT PROVEN" and A.verdict("Hand a gun NOT DONE: v") == "NOT DONE"
        and A.verdict("COMBAT TEST: 12 of 12 OK (Mara)") == "PASS" and A.verdict("COMBAT TEST: 11 of 12 OK (Mara)") == "FAIL"
        and A.verdict("Reload test: a test is already running") == "NOT RUN" and A.verdict("Mara plans a way with 2 stops") == nil,
        "the words a test ends on are read off its line; '11 of 12 OK' is a FAIL; other lines carry none")

    -- nobody left an order: nothing at all
    fns.start()
    H.expect(fns.minute == nil and files[OUT] == nil and A.armed == false, "no order file: one look as the world opens, and nothing after")
    files[CMD] = "7 god:on invisible:off heal do:spawn wait:2 gun shot nope boom quit"
    debugOn = false
    fns.start()
    H.expect(fns.minute == nil and files[OUT] == nil, "not without debug mode")
    debugOn, client = true, true
    fns.start()
    H.expect(fns.minute == nil and files[OUT] == nil, "not in multiplayer")
    client = false

    -- an order
    Win.instance = nil
    local pressed = {}
    local realGun, realShot = Win.ACTIONS.gun, Win.ACTIONS.shot
    Win.ACTIONS.gun = function(win, p)
        pressed[#pressed + 1] = { "gun", win, p }
        busy = true
        HN.RT.after(4, function() errs = errs + 1; busy = false; HN.log("GUN TEST PASS: Mara Hale carries a pistol") end)
        return "Gun test: the answer shows over your head"
    end
    Win.ACTIONS.shot = function(win, p) HN.log("Shot test NOT RUN: turn Invisible on first") end
    Win.ACTIONS.boom = function() error("the button broke") end
    calls = {}
    fns.start()
    H.expect(fns.minute ~= nil and A.armed == true and files[OUT] == "WORLD UP\n" and H.logged("self%-running tests: watching for an order"), "an order file: 'WORLD UP' is written, and it watches once a game minute")
    advance(5); fns.minute()
    H.expect(A.run == nil and #lines(OUT) == 1, "the world has only just opened: not yet")
    advance(6); fns.minute()
    H.expect(A.run ~= nil and A.run.id == "7" and lines(OUT)[2] == "RUN 7: 10 steps, from step 1, Human Nature v" .. HN.VERSION and HN.logHook ~= nil, "after " .. A.START_S .. " s the run starts, and says so")
    H.expect(cheats.god == true and files[STATE] == "7 2" and lines(OUT)[3] == "STEP 1/10 | god:on | SET | 0 s | errors +0", "god:on sets the cheat, is written down, and the place is kept")
    advance(5)
    H.expect(cheats.invisible == false and healed == 1 and called("spawn") == 0 and called("spawnNear") == 1, "invisible:off, heal, and do:spawn presses the Spawn button")
    H.expect(lines(OUT)[4] == "STEP 2/10 | invisible:off | SET | 0 s | errors +0" and lines(OUT)[5] == "STEP 3/10 | heal | SET | 0 s | errors +0"
        and lines(OUT)[6] == "STEP 4/10 | do:spawn | DONE | 1.5 s | errors +0", "each on its own line; a do: step is not waited on (" .. tostring(lines(OUT)[6]) .. ")")
    H.expect(#pressed == 0, "wait:2 waits")
    advance(2)
    H.expect(lines(OUT)[7] == "STEP 5/10 | wait:2 | WAITED | 2 s | errors +0" and #pressed == 1 and pressed[1][3] == P and pressed[1][2].chr == P and busy == true,
        "then the Gun test's button is pressed, with the player, as a click would (" .. tostring(lines(OUT)[7]) .. ")")
    advance(3.5)
    H.expect(busy == false and #lines(OUT) == 7, "the answer has come, but it waits " .. A.QUIET_S .. " s of quiet before moving on")
    advance(3)
    H.expect(lines(OUT)[8] == "STEP 6/10 | gun | PASS | 7 s | errors +1" and lines(OUT)[9] == "    GUN TEST PASS: Mara Hale carries a pistol",
        "the test's own word, how long, the Lua errors the game counted meanwhile, and the line itself (" .. tostring(lines(OUT)[8]) .. ")")
    advance(4)
    H.expect(lines(OUT)[10] == "STEP 7/10 | shot | NOT RUN | 3 s | errors +0" and lines(OUT)[11] == "    Shot test NOT RUN: turn Invisible on first", "a test that will not run says why")
    H.expect(lines(OUT)[12] == "STEP 8/10 | nope | NO SUCH BUTTON | 0 s | errors +0", "a step that is no button: said, and the run goes on")
    H.expect(lines(OUT)[13] == "STEP 9/10 | boom | ERROR | 0 s | errors +0" and string.find(lines(OUT)[14], "the button broke", 1, true) ~= nil, "a button that throws: ERROR, with what it threw")
    advance(1)
    H.expect(#breaks == 1 and breaks[1] == false, "an order found with the world already up: break on error goes off")
    H.expect(lines(OUT)[15] == "STEP 10/10 | quit | LEAVING" and files[STATE] == "7 11" and files[WORD] == "exit" and quits == 1 and A.run == nil and HN.logHook == nil,
        "quit: the place is kept first, the word 'exit' is left for the menu, and the world is left as Quit does it")
    local n0 = #timers
    advance(5)
    H.expect(#lines(OUT) == 15, "nothing more happens after leaving")

    -- the game opened again on a finished order: nothing; a new order is seen while the world is up
    fns.start()
    advance(11); fns.minute()
    H.expect(A.run == nil and lines(OUT)[16] == "WORLD UP" and #lines(OUT) == 16 and called("minuteAdd") == 1, "a finished order is not run again; the minute watch is added once")
    files[CMD], files[WORD], quits = "8 reload gun", nil, 0
    fns.minute()
    H.expect(lines(OUT)[17] == "RUN 8: 2 steps, from step 1, Human Nature v" .. HN.VERSION and lines(OUT)[18] == "STEP 1/2 | reload | LEAVING" and lines(OUT)[19] == "    Reloading the world"
        and files[STATE] == "8 2" and files[WORD] == "reload" and quits == 1 and A.run == nil, "reload: the place is kept, then the world is reloaded as the button does it")
    fns.start()
    advance(11); fns.minute()
    H.expect(lines(OUT)[20] == "WORLD UP" and lines(OUT)[21] == "RUN 8: 2 steps, from step 2, Human Nature v" .. HN.VERSION and #pressed == 2, "back in the world, the run carries on at the next step")
    advance(7.25)
    H.expect(lines(OUT)[22] == "STEP 2/2 | gun | PASS | 7 s | errors +1" and A.run ~= nil, "which answers")
    advance(1)
    H.expect(lines(OUT)[24] == "DONE 8: 1 passed, 0 failed, 0 without a clear answer, 1 Lua errors (since the last reload)" and files[STATE] == "8 3" and A.run == nil and HN.logHook == nil,
        "the end: DONE with the tally, and it stops listening (" .. tostring(lines(OUT)[24]) .. ")")
    H.expect(breaks[#breaks] == true, "and break on error is switched back on")

    -- (v0.2.85, v0.2.86) the clock, and a survivor placed in sight
    local hourSet, placed = nil, {}
    local realGT = getGameTime
    getGameTime = function() return H.java("GameTime", { setTimeOfDay = function(_, v) hourSet = v end }) end
    HN.RT.spawnInSight = function(p, d) placed[#placed + 1] = d; if d > 8 then placed.pick = HN.RT.testPick; return nil end; return { id = "x" } end
    files[CMD], files[OUT] = "85 hour:12 place:4 place:9", nil
    fns.minute()
    advance(3)
    H.expect(hourSet == 12 and lines(OUT)[2] == "STEP 1/3 | hour:12 | SET | 0 s | errors +0", "hour:12 puts the clock to midday (" .. tostring(lines(OUT)[2]) .. ")")
    H.expect(placed[1] == 4 and placed[2] == 9 and lines(OUT)[3] == "STEP 2/3 | place:4 | SET | 0 s | errors +0" and lines(OUT)[4] == "STEP 3/3 | place:9 | NO OPEN GROUND | 0 s | errors +0",
        "place:4 asks for a survivor 4 tiles off; with no open row it says so (" .. tostring(lines(OUT)[4]) .. ")")
    H.expect(placed.pick == "x" and HN.RT.testPick == nil, "the placed one is the tests' survivor from then on, until the run ends")
    getGameTime = realGT
    -- (v0.2.95) a picture taken by the game itself
    local realCore, shot = getCore, nil
    getCore = function() return H.java("Core", { TakeFullScreenshot = function(_, n) shot = n end }) end
    files[CMD], files[OUT] = "86 shot:eat../1", nil
    fns.minute()
    advance(2)
    getCore = realCore
    H.expect(shot == "HN_eat1.png" and lines(OUT)[2] == "STEP 1/1 | shot:eat../1 | SET | 0 s | errors +0", "shot:<name> asks the game for a picture, with a safe file name (" .. tostring(shot) .. ")")

    -- the worst word stands; a self-test's count; a test that never answers
    Win.ACTIONS.gun = function()
        HN.log("voice test 3 FAIL: the game lacks a clip")
        HN.RT.after(1, function() HN.log("voice test 4 PASS: the next clip is there"); HN.log("VOICE TEST: 5 of 6 OK") end)
    end
    Win.ACTIONS.shot = function() return "SCHEDULER TEST: 12 of 12 OK" end
    Win.ACTIONS.boom = function() busy = true end
    files[CMD], files[OUT] = "9 gun shot boom boom", nil
    fns.minute()
    advance(5)
    H.expect(lines(OUT)[2] == "STEP 1/4 | gun | FAIL | 4 s | errors +0" and lines(OUT)[3] == "    voice test 3 FAIL: the game lacks a clip" and lines(OUT)[4] == "    voice test 4 PASS: the next clip is there" and lines(OUT)[5] == "    VOICE TEST: 5 of 6 OK",
        "a self-test: each line with a word is kept, and the worst word stands (" .. tostring(lines(OUT)[2]) .. ")")
    advance(4)
    H.expect(lines(OUT)[6] == "STEP 2/4 | shot | PASS | 3 s | errors +0" and lines(OUT)[7] == "    SCHEDULER TEST: 12 of 12 OK", "a self-test that hands its last line back: read as well")
    advance(A.TIMEOUT_S - 2)
    H.expect(#lines(OUT) == 7, "a test still running is waited on")
    advance(3)
    H.expect(lines(OUT)[8] == "STEP 3/4 | boom | NO ANSWER | " .. A.TIMEOUT_S .. " s | errors +0" and lines(OUT)[9] == "    (still running after " .. A.TIMEOUT_S .. " s)",
        "but not for ever: NO ANSWER after " .. A.TIMEOUT_S .. " s, and it says the test was still going (" .. tostring(lines(OUT)[8]) .. ")")
    busy = false
    Win.ACTIONS.boom = function() end
    advance(A.SILENT_S + 1)
    H.expect(lines(OUT)[10] == "STEP 4/4 | boom | NO ANSWER | " .. A.SILENT_S .. " s | errors +0", "a button that runs nothing and says nothing: NO ANSWER after " .. A.SILENT_S .. " s (" .. tostring(lines(OUT)[10]) .. ")")
    advance(1)
    H.expect(lines(OUT)[11] == "DONE 9: 1 passed, 1 failed, 2 without a clear answer, 0 Lua errors (since the last reload)", "the tally counts each kind (" .. tostring(lines(OUT)[11]) .. ")")

    -- face: the nearest survivor is turned to the player
    local faced = nil
    HN.RT.bodies = { n7 = H.java("IsoZombie", { faceLocationF = function(_, x, y) faced = { x, y } end }) }
    HN.RT.nearestRecordWithBody = function() return nil end
    P.getX, P.getY = nil, nil
    local P2 = H.java("IsoPlayer", { getX = function() return 12.5 end, getY = function() return 34.5 end })
    getSpecificPlayer = function() return P2 end
    files[CMD], files[OUT] = "12 face", nil
    fns.minute()
    H.expect(lines(OUT)[2] == "STEP 1/1 | face | NO SURVIVOR | 0 s | errors +0" and faced == nil, "face with nobody near: said")
    advance(1)
    HN.RT.nearestRecordWithBody = function(x, y) if x == 12.5 and y == 34.5 then return "n7" end end
    files[CMD], files[OUT] = "13 face", nil
    fns.minute()
    H.expect(lines(OUT)[2] == "STEP 1/1 | face | SET | 0 s | errors +0" and faced ~= nil and faced[1] == 12.5 and faced[2] == 34.5, "face: the survivor nearest the player is turned to the player")
    advance(1)
    getSpecificPlayer = function() return P end

    -- the mod is off in this world
    HN.RT.active = false
    files[CMD], files[OUT] = "10 gun", nil
    fns.minute()
    H.expect(lines(OUT)[2] == "DONE 10: NOT RUN, Human Nature is not running in this world" and A.run == nil and files[STATE] == "10 2", "the mod off in this world: said once, and the order is finished")
    HN.RT.active = true
    -- as the mod's first (shared) file loads: an order that waits switches break on error off, before
    -- every mod's client files and the game's boot events
    local function load()
        breaks = {}
        package.loaded["HumanNature/HN_AutoOrder"] = nil
        require "HumanNature/HN_AutoOrder"
    end
    files[CMD], files[STATE] = "11 gun quit", "10 2"
    H.clear()
    load()
    H.expect(#breaks == 1 and breaks[1] == false and H.logged("an order waits, so errors are logged but do not stop the game"), "an order waits as the files load: break on error is switched off, and it says so")
    -- (the game switches it back on at the end of its start-up, after our files have loaded:
    -- seen in game 2026-12-24. The main menu opening is the first moment after that.)
    breaks = {}
    fns.menu()
    H.expect(#breaks == 1 and breaks[1] == false, "and again as the main menu opens, after the game's start-up has switched it back on")
    files[STATE] = "11 2"
    load()
    H.expect(#breaks == 1 and breaks[1] == false, "half way through an order (after a reload): the same")
    files[STATE] = "11 3"
    load()
    fns.menu()
    H.expect(#breaks == 0, "a finished order: the box is not touched, as the files load or as the menu opens")
    files[STATE], debugOn = "10 2", false
    load()
    H.expect(#breaks == 0, "not without debug mode")
    debugOn = true
    H.expect(not HN.disabled["auto.check"] and not HN.disabled["auto.start"] and not HN.disabled["auto.quiet"], "nothing failed along the way")
    Win.ACTIONS.gun, Win.ACTIONS.shot, Win.ACTIONS.boom = realGun, realShot, nil
    HN.now = realNow
end)()

---------------------------------------------------------------------------
-- The talk window and the buttons by the hotbar (v0.2.105, HN_Options, HN_Style, HN_TalkUI)
---------------------------------------------------------------------------
;(function()
    local realFont, realCore, realGetText = getTextManager, getCore, getText
    package.loaded["ISUI/ISUI3DModel"] = true
    UIFont.Medium = "medium"
    IsoDirections = { S = "S" }
    Joypad = { AButton = "A", BButton = "B", XButton = "X", YButton = "Y", LBumper = "LB", RBumper = "RB" }
    local words = {}
    local f = io.open(LUA .. "/shared/Translate/EN/IG_UI.json", "r")
    for k, w in string.gmatch(f:read("*a"), '"([%w_]+)"%s*:%s*"([^"]*)"') do words[k] = w end
    f:close()
    getText = function(k, a) local w = words[k] or k; if a ~= nil then w = string.gsub(w, "%%1", function() return a end) end return w end
    local options = HN.Options
    -- the options page
    H.expect(modOpts.talk.key == 20 and modOpts.testWindow.key == 36, "the Talk key is T at first; the test window's key is on the same page")
    H.expect(options.look() == "sleek" and #modOpts.look.items == 3 and options.pause() == false, "Sleek at first, of three; the game does not pause at first")
    local missing = nil
    for _, k in ipairs({ "opt_talk", "opt_talk_tip", "opt_look", "opt_look_tip", "opt_pause", "opt_pause_tip", "opt_place", "opt_place_tip", "look_sleek", "look_vanilla", "look_cleanui", "chip_talk", "chip_trade", "chip_medical" }) do
        if words["IGUI_HN_" .. k] == nil then missing = k end
    end
    H.expect(missing == nil, "every name on the options page and the buttons has its words (" .. tostring(missing) .. ")")

    -- the game's parts, as far as ours use them
    function ISPanel.new(self, x, y, w, h) return setmetatable({ x = x, y = y, width = w, height = h }, { __index = self }) end
    function ISPanel:createChildren() end
    function ISUIElement:setWantKeyEvents(v) self.wantKeys = v end
    function ISUIElement:getWidth() return self.width end
    function ISUIElement:getX() return self.x end
    function ISUIElement:getY() return self.y end
    local mouse = { x = -1, y = -1 }
    function ISUIElement:isMouseOver() return mouse.x >= self.x and mouse.x < self.x + self.width and mouse.y >= self.y and mouse.y < self.y + self.height end
    function ISUIElement:getMouseX() return mouse.x - self.x end
    function ISUIElement:getMouseY() return mouse.y - self.y end
    local drawn = {}
    function ISUIElement:drawRect(x, y, w, h, a, r, g, b) drawn[#drawn + 1] = { "rect", x, y, w, h, a, r, g, b } end
    function ISUIElement:drawRectBorder(x, y, w, h, a, r, g, b) drawn[#drawn + 1] = { "border", x, y, w, h } end
    function ISUIElement:drawText(t, x, y, r, g, b, a, font) assert(type(t) == "string", "text"); drawn[#drawn + 1] = { "text", x, y, t, r, g, b, a } end
    function ISUIElement:drawTextCentre(t, x, y, r, g, b, a, font) drawn[#drawn + 1] = { "text", x, y, t } end
    function ISUIElement:drawTextureScaled(t, x, y, w, h) drawn[#drawn + 1] = { "tex", x, y, w, h } end
    getTexture = function(n) return n end
    ISUI3DModel = class("ISUI3DModel", ISUIElement)
    function ISUI3DModel:new(x, y, w, h) return setmetatable({ x = x, y = y, width = w, height = h }, { __index = self }) end
    for _, n in ipairs({ "setState", "setDirection", "setIsometric", "setAnimateWhilePaused", "setZoom", "setYOffset" }) do ISUI3DModel[n] = function() end end
    local faceBreaks = false
    function ISUI3DModel:setCharacter(b) if faceBreaks then error("no such body") end self.chr = b end
    local bar = { x = 700, y = 1000, w = 500, up = true }
    getPlayerHotbar = function() return { getIsVisible = function() return bar.up end, getX = function() return bar.x end, getY = function() return bar.y end, getWidth = function() return bar.w end } end
    scrW, scrH, fontPx = 1920, 1080, 16
    getCore = function() return H.java("Core", { getScreenWidth = function() return scrW end, getScreenHeight = function() return scrH end }) end
    getTextManager = function() return H.java("TextManager", { getFontHeight = function(_, fo) return fo == "medium" and fontPx + 6 or fontPx end,
        MeasureStringX = function(_, fo, t) return math.floor(#t * (fo == "medium" and fontPx + 6 or fontPx) / 2) end }) end
    local files = {}
    local realStore = getModStorage
    getModStorage = function() return {
        exists = function(_, n) return files[n] ~= nil end,
        reader = function(_, n) return { readLine = function() return (string.gsub(files[n], "\n.*", "")) end, close = function() end } end,
        writer = function(_, n) files[n] = ""; return { write = function(_, t) files[n] = files[n] .. t end, close = function() end } end,
    } end
    local speed, msg = 1, true
    local realUI = UIManager
    UIManager = { getSpeedControls = function() return { getCurrentGameSpeed = function() return speed end, SetCurrentGameSpeed = function(_, n) speed = n end } end, setShowPausedMessage = function(v) msg = v end }

    -- a survivor, and a talk that only remembers what it was told
    local clock = 100000
    local realNow = HN.now
    HN.now = function() return clock end
    local jobs = {}
    HN.Sched = { add = function(_, j) jobs[j.name] = j end }
    HN.Store = { get = function(id) return { id = id } end }
    local why, renewed, ends, chosen = nil, 0, {}, {}
    local Talk
    local known = {}
    local view = { n = 1, note = "armed", noteKey = "IGUI_HNT_note_armed_1", arm = "Baseball Bat", line = "IGUI_HNT_open_terse_1", picks = { { thread = "x", key = "IGUI_HNT_you_meeting_hello" }, { thread = "x", key = "IGUI_HNT_you_now_holding" }, { thread = "x", key = "IGUI_HNT_you_now_dead" }, { act = "bye", key = "IGUI_HNT_bye" } } }
    Talk = {
        held = {}, REACH = 3,
        text = function(k, a) if a == nil then return getText(k) end return getText(k, a[1]) end,
        knowsName = function(r) return known[r.id] == true end,
        nameFor = function(r) return known[r.id] and "Mara Hale" or getText("IGUI_HNT_stranger") end,
        can = function() return why end,
        begin = function(id) if why ~= nil then return why end Talk.held[id] = true return nil end,
        view = function() return view end,
        renew = function() renewed = renewed + 1 end,
        choose = function(id, i) chosen[#chosen + 1] = i; if view.picks[i] == nil then return nil end if view.picks[i].act == "bye" then Talk.finish(id, "bye") return "end" end view.n = view.n + 1; return true end,
        finish = function(id, w) Talk.held[id] = nil; ends[#ends + 1] = w; if Talk.endHook then Talk.endHook(id, w) end end,
        pick = function(px, py, pz, fx, fy, bodies) for id in pairs(bodies) do return id, 1 end end,
    }
    HN.Talk = Talk
    HN.RT.active, HN.RT.FAST_CAP_MS = true, 100
    HN.RT.walk = {}
    HN.RT.walkState = function() return {} end
    local body = H.java("IsoZombie", { getCurrentSquare = function() return H.java("IsoGridSquare", { isCanSee = function() return true end }) end })
    HN.RT.bodies = {}
    local inCar, asleep = nil, false
    local me = H.java("IsoPlayer", { getX = function() return 1 end, getY = function() return 1 end, getZ = function() return 0 end, isDead = function() return false end, isAsleep = function() return asleep end,
        getVehicle = function() return inCar end, getForwardDirectionX = function() return 1 end, getForwardDirectionY = function() return 0 end, getPlayerNum = function() return 0 end })
    local realPlayer = getSpecificPlayer
    getSpecificPlayer = function() return me end
    local newWorld
    Events.OnGameStart = { Add = function(f) newWorld = f end } -- (an earlier section keeps this event to itself)
    local UI = require "HumanNature/HN_TalkUI"
    local function tick(ms) clock = clock + (ms or 250); jobs["talk.ui"].fn(clock) end
    H.expect(jobs["talk.ui"].every == 250 and jobs["talk.ui"].clock == "game", "one look round, four times a second")

    -- the buttons
    tick()
    H.expect(UI.prompt == nil and UI.who == nil, "nobody in the world: nothing on screen")
    HN.RT.bodies.a = body
    tick()
    local p = UI.prompt
    H.expect(p ~= nil and uiManager[p] and UI.who == "a", "facing somebody: the buttons show")
    H.expect(p.y + p.height == 992 and math.abs(p.x + p.width / 2 - 950) <= 1, "just above the hotbar, centred on it (" .. p.y + p.height .. ")")
    H.expect(p.chips[1].key == "T" and p.chips[2].key == nil and p.chips[1].why == nil and p.chips[2].why == nil and p.chips[3].why == nil, "Talk has its key on it; the others are clicked")
    drawn = {}
    p:prerender()
    local hot = 0
    for _, d in ipairs(drawn) do if d[1] == "rect" and d[7] == 0.886 then hot = hot + 1 end end
    H.expect(hot == 1 and not HN.disabled["talkui.drawPrompt"], "ember on the Talk key and nowhere else")
    why = "far"; tick()
    H.expect(p.chips[1].why == "too far" and p.chips[3].why == "", "too far off: dimmed, and says so (once)")
    p:onMouseUp(p.width - 5, 5)
    H.expect(UI.open == nil, "Medical no more than Talk")
    H.fire("OnKeyPressed", 20)
    H.expect(UI.open == nil, "and the key opens nothing")
    why = nil; tick()
    bar.y = 950; tick()
    H.expect(p.y + p.height == 942, "the hotbar moves: so do they")
    bar.up = false; tick()
    H.expect(p.y + p.height == 1072, "no hotbar: at the bottom of the screen")
    bar.up, bar.y = true, 1000
    inCar = "car"; tick()
    H.expect(uiManager[p] == nil and UI.who == nil, "in a car: gone")
    H.fire("OnKeyPressed", 20)
    H.expect(UI.open == nil, "and so is what the key does")
    inCar = nil; asleep = true; tick()
    H.expect(uiManager[p] == nil, "asleep: gone")
    asleep = false; tick()
    modOpts.talk.key = 36; tick()
    H.expect(p.chips[1].key == "J", "another Talk key in the options: it is on the button")
    modOpts.talk.key = 20; tick()

    -- the wheel of things to say (v0.3.4, HN_Wheel)
    do
        local keepWorld = newWorld -- (UI.reset, which the end of this section fires)
        local W = require "HumanNature/HN_Wheel"
        newWorld = keepWorld
        local ms, realMs, keyDown, told = 100000, getTimestampMs, {}, {}
        getTimestampMs = function() return ms end
        isKeyDown = function(k) return keyDown[k] == true end
        isMouseButtonDown = function(k) return keyDown[10000 + k] == true end
        getMouseX, getMouseY = function() return mouse.x end, function() return mouse.y end
        HN.Order = HN.Order or {}
        HN.Order.ON, HN.Order.REACH = true, { word = 15, whisper = 6 }
        HN.Grudge = HN.Grudge or { key = function() return "you" end }
        local give, read0 = HN.Order.give, W.read
        HN.Order.give = function(_, _, k, way) told[#told + 1] = k .. " " .. way end
        local no = {}
        W.read = function(_, w) w.no, w.note, w.far, w.any = no, { tend = "bleeding" }, 3, 2 end
        local sneak = false
        rawset(me, "addLineChatElement", function(_, s) told.line = s end)
        rawset(me, "playerVoiceSound", function(_, s) told.voice = s end)
        rawset(me, "isSneaking", function() return sneak end)
        local function toward(i, r) -- (the mouse, toward slice i)
            local w, t9 = W.win, (i - 1) / 8 * 2 * math.pi
            mouse.x, mouse.y = w.x + w.width / 2 + math.sin(t9) * w.width * r, w.y + w.height / 2 - math.cos(t9) * w.height * r
        end
        local function open(key) mouse.x, mouse.y = 900, 500; keyDown[key] = true; H.fire("OnKeyStartPressed", key) end
        local function letGo(key) ms = ms + 400; W.win:prerender(); keyDown[key] = nil; W.win:prerender() end
        H.expect(options.wheelKey() == 58 and options.wheelMouse() == 10002, "Caps Lock, or the middle mouse button; both in the options")
        open(58)
        local w = W.win
        H.expect(W.up and uiManager[w] and math.abs(w.x + w.width / 2 - 900) <= 1 and math.abs(w.y + w.height / 2 - 500) <= 1, "held: the wheel, its middle under the mouse")
        drawn = {}; w:prerender()
        local tex, hot1 = 0, 0
        for _, d in ipairs(drawn) do if d[1] == "tex" then tex = tex + 1 end end
        H.expect(tex == 17 and w.hot == nil and not HN.disabled["wheel.draw"] and not HN.disabled["wheel.watch"], "eight slices, eight pictures and the middle; none picked yet (" .. tex .. ")")
        local names = {}
        for i = 1, 8 do toward(i, 0.4); w:prerender(); names[i] = w.hot end
        H.expect(table.concat(names, ",") == "1,2,3,4,5,6,7,8", "the mouse toward each: that one (" .. table.concat(names, ",") .. ")")
        open(58); open(58) -- (away, and up again)
        toward(5, 0.4); letGo(58)
        H.expect(told[1] == "hold word" and told.line == words["IGUI_HN_say_hold_" .. math.floor(HN.mod(W.n, 3) + 1)] and not W.up and uiManager[w] == nil, "down and let go: Wait here, said aloud, and the wheel is gone (" .. tostring(told[1]) .. ")")
        open(10002); toward(7, 2); letGo(10002)
        H.expect(told[2] == "run shout" and told.line == string.upper(told.line) and told.voice == "ShoutHey", "the mouse button, a push well past the edge: Run!, shouted, in your own voice (" .. tostring(told[2]) .. ")")
        sneak = true; open(58); toward(1, 0.4); letGo(58); sneak = false
        H.expect(told[3] == "with whisper" and told.voice == "ShoutHey", "creeping: whispered (" .. tostring(told[3]) .. ")")
        open(58); letGo(58)
        H.expect(told[4] == nil and not W.up, "let go in the middle: nothing said")
        -- a quick press: it stays for a click
        open(58); ms = ms + 60; w:prerender(); keyDown[58] = nil; w:prerender()
        H.expect(W.up, "a quick press: it stays up")
        ms = ms + 900; w:prerender()
        toward(5, 0.4); w:prerender(); w:onMouseDown(mouse.x - w.x, mouse.y - w.y)
        H.expect(told[4] == "hold word" and not W.up, "and a click says it")
        open(58); ms = ms + 60; keyDown[58] = nil; w:prerender(); H.fire("OnKeyStartPressed", 58)
        H.expect(not W.up and told[5] == nil, "or the key again puts it away")
        open(58); keyDown[58] = nil; w:prerender(); w:onMouseDownOutside(5, 5)
        H.expect(not W.up, "or a click beside it")
        -- what is no use now
        no = { tend = "tend" }
        open(58); toward(6, 0.4); w:prerender()
        drawn = {}; w:prerender()
        local why1 = false
        for _, d in ipairs(drawn) do if d[1] == "text" and d[4] == words.IGUI_HN_wheel_no_tend then why1 = true end end
        letGo(58)
        H.expect(why1 and told[5] == nil and not W.up, "not hurt: Patch me up is dim, the middle says why, and nothing is said")
        no = {}
        -- (a player, 2026-12-24: "I click more in the radial and nothing happens but the wheel disappearing")
        local function click() w:onMouseDown(mouse.x - w.x, mouse.y - w.y); w:onMouseUp(mouse.x - w.x, mouse.y - w.y); w:prerender() end
        local n8 = #told
        open(58); toward(2, 0.4); w:prerender(); ms = ms + 300; w:prerender()
        click()
        H.expect(W.up and W.LIST == W.NICHE, "held, resting on More, then clicked: the second wheel, and it stays")
        mouse.x = mouse.x + 20; w:prerender(); ms = ms + 300; keyDown[58] = nil; w:prerender()
        H.expect(W.up and W.LIST == W.NICHE and #told == n8, "the key let go with the hand not quite still: it stays")
        toward(3, 0.4); w:prerender(); click()
        H.expect(told[n8 + 1] == "rear word" and not W.up, "and a click on one says it (" .. tostring(told[n8 + 1]) .. ")")
        told[n8 + 1] = nil
        open(58); keyDown[58] = nil; w:prerender(); ms = ms + 600; toward(2, 0.4); w:prerender(); click()
        H.expect(W.up and W.LIST == W.NICHE, "a quick press, then a click on More: the second wheel")
        click(); click()
        H.expect(W.up and W.LIST == W.NICHE, "(clicked twice: still there)")
        toward(8, 0.4); w:prerender(); click()
        H.expect(W.up and W.LIST == W.MAIN, "Back, by a click: the first")
        click()
        H.expect(W.up and #told == n8, "a click in the middle does nothing")
        no = { tend = "tend" }; w:readNow(me); toward(6, 0.4); w:prerender(); click()
        H.expect(W.up and #told == n8, "a click on a dim one: it stays, and says why")
        no = {}; w:onRightMouseDown()
        H.expect(not W.up, "the right button puts it away")
        -- the second wheel
        open(58); toward(2, 0.4); w:prerender()
        H.expect(W.LIST == W.MAIN, "(More: not for just passing over it)")
        ms = ms + 200; w:prerender()
        H.expect(W.LIST == W.NICHE and math.abs(w.x + w.width / 2 - mouse.x) <= 1, "resting on More: the second wheel, its middle under the mouse")
        toward(2, 0.4); letGo(58)
        H.expect(told[5] == "clear word" and not W.up, "on to Clear building without letting go once (" .. tostring(told[5]) .. ")")
        open(58)
        H.expect(W.LIST == W.MAIN, "next time it begins with the first")
        toward(2, 0.4); w:prerender(); keyDown[58] = nil; w:prerender()
        H.expect(W.up and W.LIST == W.NICHE, "let go on More: the second wheel, and it stays")
        ms = ms + 900; toward(8, 0.4); w:prerender(); w:onMouseDown(mouse.x - w.x, mouse.y - w.y)
        H.expect(W.up and W.LIST == W.MAIN, "Back: the first again")
        W.hide()
        mouse.x, mouse.y = 5, 5; keyDown[58] = true; H.fire("OnKeyStartPressed", 58)
        H.expect(w.x >= 0 and w.y >= 0, "in a corner: whole on the screen all the same")
        local n0 = #told
        w:prerender(); ms = ms + 60; w:prerender(); keyDown[58] = nil; w:prerender()
        H.expect(#told == n0 and W.up, "and a mere tap there says nothing")
        w:onMouseDown(mouse.x - w.x, mouse.y - w.y)
        H.expect(#told == n0 and W.up, "nor a click with the mouse still where it was")
        W.hide()
        open(58); ms = ms + 50; w:prerender(); toward(7, 0.4); w:prerender(); mouse.x, mouse.y = w.x + w.width / 2, w.y + w.height / 2; w:prerender(); ms = ms + 500; keyDown[58] = nil; w:prerender()
        H.expect(#told == n0 and not W.up, "out and back to the middle: thought better of it")
        open(58); toward(7, 0.4); w:prerender(); ISChat = { instance = {}, focused = true }; keyDown[58] = nil; w:prerender()
        H.expect(#told == n0 and not W.up, "the chat opens meanwhile: nothing said")
        ISChat = nil
        open(58); inCar = "car"; w:prerender(); inCar = nil
        H.expect(not W.up, "into a car with it open: gone")
        keyDown = {}
        local missing2 = nil
        for _, l in ipairs({ W.MAIN, W.NICHE }) do for _, k in ipairs(l) do
            if words["IGUI_HN_wheel_" .. k] == nil then missing2 = k end
            if k ~= "more" and k ~= "back" then for n = 1, 3 do if words["IGUI_HN_say_" .. k .. "_" .. n] == nil then missing2 = k .. n end end end
            local f9 = io.open("Contents/mods/HumanNature/common/media/ui/HumanNature/" .. k .. ".png", "rb")
            if f9 == nil then missing2 = k .. ".png" else f9:close() end
        end end
        H.expect(missing2 == nil, "each has its name, three ways to say it, and its picture (" .. tostring(missing2) .. ")")
        inCar = "car"; H.fire("OnKeyStartPressed", 58)
        H.expect(not W.up, "in a car: no wheel")
        inCar = nil; keyDown = {}
        HN.Order.give, W.read, getTimestampMs = give, read0, realMs
        mouse.x, mouse.y = -10, -10
    end

    -- the window
    H.fire("OnKeyPressed", 20)
    local w = UI.win
    H.expect(UI.open == "a" and uiManager[w] and w.wantKeys and uiManager[p] == nil, "T: the window opens, and the buttons go")
    H.expect(w.faceOf == body and w.face.chr == body, "with their portrait")
    H.expect(table.concat(w.notes, " ") == "Keeps a hand on the Baseball Bat." and table.concat(w.lines, " ") == words.IGUI_HNT_open_terse_1 and #w.picks == 4 and w.title == "Stranger", "a stranger; what you notice; what they say; what you can say")
    H.expect(w.y + w.height == 992 and w.width <= 1920 * 0.4 and w.height <= 1080 * 0.34, "above the hotbar, no more than its share of the screen (" .. w.width .. " x " .. w.height .. ")")
    H.expect(w.L.rows == 4, "all four replies in sight")
    drawn = {}
    w:prerender()
    hot = 0
    for _, d in ipairs(drawn) do if d[1] == "rect" and d[7] == 0.886 then hot = hot + 1 end end
    H.expect(hot == 1 and not HN.disabled["talkui.draw"], "ember on the one reply you are about to pick")
    H.expect(w:isKeyConsumed(1) and w:isKeyConsumed(2) and w:isKeyConsumed(9) and w:isKeyConsumed(20) and not w:isKeyConsumed(17), "it takes Esc, the numbers and its own key, and leaves walking alone")
    tick(); tick()
    H.expect(renewed == 0, "(not yet)")
    tick(600)
    H.expect(renewed == 1, "the hold is renewed about once a second")
    -- the mouse
    local L = w.L
    local function rowY(i) return L.rowsY + (i - 1) * L.step + 3 end
    mouse.x, mouse.y = w.x + 50, w.y + rowY(3)
    w:onMouseMove(1, 0)
    H.expect(w.sel == 3, "the mouse on a reply: that one lights up")
    w:onMouseDown(50, rowY(3)); w:onMouseUp(50, rowY(2))
    H.expect(#chosen == 0, "pressed on one and let go on another: nothing")
    w:onMouseDown(50, rowY(3)); w:onMouseUp(50, rowY(3))
    H.expect(#chosen == 1 and chosen[1] == 3 and w.viewN == view.n, "clicked: said, and the answer is shown")
    w:onKeyRelease(3)
    H.expect(chosen[2] == 2, "2 on the keyboard: the second")
    w:onKeyRelease(8)
    H.expect(#chosen == 2, "a number with no reply: nothing")
    -- a controller
    w:onJoypadDirUp()
    H.expect(w.sel == 4, "up from the first: the last")
    w:onJoypadDirDown(); w:onJoypadDirDown()
    H.expect(w.sel == 2, "and down")
    w:onJoypadDown("A")
    H.expect(chosen[3] == 2, "A says it")
    -- dragging
    local x0, y0 = w.x, w.y
    w:onMouseDown(20, 20); w:onMouseMove(-300, -200); w:onMouseMoveOutside(-10, 0); w:onMouseUp(20, 20)
    H.expect(w.x == x0 - 310 and w.y == y0 - 200, "dragged by its top")
    H.expect(string.find(files["HumanNature_ui.txt"] or "", "^talk %d+ %d+") ~= nil, "and the spot is kept")
    tick()
    H.expect(math.abs(w.x - (x0 - 310)) <= 1 and math.abs(w.y - (y0 - 200)) <= 1, "it stays there")
    local kept = w.y + w.height
    view.line = "IGUI_HNT_meeting_hello_rough_2"; view.picks = { { thread = "x", key = "IGUI_HNT_you_now_holding" }, { act = "bye", key = "IGUI_HNT_bye" } }; w:fill()
    H.expect(math.abs(w.y + w.height - kept) <= 1, "fewer replies: its foot stays where it was")
    w:onMouseDown(20, 20); w:onMouseMove(-5000, -5000); w:onMouseUp(20, 20)
    H.expect(w.x == 0 and w.y == 0, "never off the screen")
    UI.spotRead, UI.spot = false, nil
    UI.loadSpot()
    H.expect(UI.spot ~= nil, "read again next time the game is played")
    modOpts.place.click()
    H.expect(w.y + w.height == 992 and UI.spot == nil and string.find(files["HumanNature_ui.txt"], "home") ~= nil, "the button in the options takes it home")
    -- the looks
    local heights = {}
    for i, id in ipairs({ "sleek", "vanilla", "cleanui" }) do
        modOpts.look.key = i; tick()
        H.expect(w.lookId == id, id .. ": at once")
        drawn = {}
        w:prerender()
        H.expect(#drawn > 5 and not HN.disabled["talkui.draw"], id .. " draws")
        local outside = nil
        for _, d in ipairs(drawn) do if d[2] < 0 or d[3] < 0 or d[2] > w.width or d[3] > w.height or (d[1] ~= "text" and (d[2] + d[4] > w.width or d[3] + d[5] > w.height)) then outside = d[1] .. " " .. d[2] .. "," .. d[3] end end
        H.expect(outside == nil, id .. ": nothing drawn outside the window (" .. tostring(outside) .. ")")
        for _, s in ipairs({ { 1280, 720, 14 }, { 1366, 768, 18 }, { 3840, 2160, 32 }, { 1920, 1080, 28 } }) do
            local S = HN.Style.get(id)
            local l = UI.layout(s[1], s[2], s[3], s[3] + 6, S, 1, 2, 9)
            H.expect(l.rows >= 2 and l.w <= math.max(320, s[1] * 0.4) and l.footY + s[3] <= l.h and l.rowsY >= l.faceY + l.faceH and (l.rows == 2 or l.h <= s[2] * 0.34 + 1),
                id .. " " .. s[1] .. "x" .. s[2] .. " font " .. s[3] .. ": fits (" .. l.w .. " x " .. l.h .. ", " .. l.rows .. " of 9 replies)")
        end
        if w.L.bar > 0 then
            local cx, cw = HN.Style.closeAt(w.S, 0, w.width, w.L.bar)
            local n = #ends
            w:onMouseDown(cx + 3, 6); w:onMouseUp(cx + 3, 6)
            H.expect(#ends == n + 1 and ends[#ends] == "closed" and UI.open == nil, id .. ": its close button closes it")
            tick(); H.fire("OnKeyPressed", 20)
        end
    end
    HN.Style.add("mine", { fill = { 1, 1, 1, 1 }, round = 0, inset = 0, gap = 0 })
    H.expect(HN.Style.get("mine").id == "mine" and HN.Style.get("nothing").id == "sleek", "an add-on's look can be added; one that is not there: Sleek")
    modOpts.look.key = 1; tick()
    -- more replies than fit
    view.picks = { { thread = "x", key = "IGUI_HNT_you_meeting_hello" }, { thread = "x", key = "IGUI_HNT_you_now_holding" }, { thread = "x", key = "IGUI_HNT_you_now_dead" }, { thread = "x", key = "IGUI_HNT_you_meeting_hello" }, { thread = "x", key = "IGUI_HNT_you_now_holding" }, { thread = "x", key = "IGUI_HNT_you_now_dead" }, { thread = "x", key = "IGUI_HNT_you_meeting_hello" }, { act = "bye", key = "IGUI_HNT_bye" } }; w:fill()
    H.expect(w.L.rows < 8, "(eight replies do not fit)")
    w:onMouseWheel(1)
    H.expect(w.top == 2, "the wheel scrolls them")
    for _ = 1, 20 do w:onMouseWheel(1) end
    H.expect(w.top == 8 - w.L.rows + 1, "to the last and no further")
    w:select(1); H.expect(w.top == 1, "and a controller's pick is always in sight")
    -- their name, once they have told you
    view.line, view.args, view.who = "IGUI_HNT_meeting_name_warm_1", { "Mara Hale" }, "Mara Hale"; w:fill()
    H.expect(table.concat(w.lines, " ") == (string.gsub(words.IGUI_HNT_meeting_name_warm_1, "%%1", "Mara Hale")) and w.title == "Mara Hale", "they say their name: in the line, and at the top from then on")
    view.picks[1].lie = true; w:fill()
    H.expect(string.find(w.picks[1], " (a lie)", 1, true) ~= nil and string.find(w.picks[2], "lie", 1, true) == nil, "a lie among the things you can say is marked as one")
    view.line, view.args, view.who = "IGUI_HNT_now_ok_plain_2", nil, nil
    -- closing
    w:onKeyRelease(1)
    H.expect(UI.open == nil and uiManager[w] == nil and ends[#ends] == "closed", "Esc closes it")
    tick()
    H.expect(uiManager[p] == true, "and the buttons are back")
    H.fire("OnKeyPressed", 20)
    H.expect(UI.win == w and uiManager[w], "the same window opens again")
    Talk.finish("a", "danger")
    H.expect(uiManager[w] == nil and UI.open == nil, "danger: it closes by itself")
    tick(); p:onMouseDown(5, 5); p:onMouseUp(5, 5)
    H.expect(UI.open == "a", "the Talk button does what the key does")
    Talk.held.a = nil
    tick()
    H.expect(UI.open == nil and uiManager[w] == nil, "they are gone altogether: so is the window")
    tick()
    local brought = nil
    Talk.bring = function(id, th) brought = th end
    p:onMouseUp(p.width - 5, 5)
    H.expect(UI.open == "a" and brought == "aid.tend", "Medical: the talk, and straight to their wounds")
    UI.close("closed"); tick()
    UI.testLost = true; UI.ask(); renewed = 0; tick(2000); tick(2000)
    H.expect(renewed == 0, "(the test's lost window does not renew the hold)")
    UI.testLost = false; UI.close("closed")
    -- pausing
    H.expect(speed == 1, "the game never stopped so far")
    modOpts.pause.key = true; speed = 2
    tick(); UI.ask(); tick()
    H.expect(speed == 1, "the option to pause: first they stop and turn, at the ordinary pace")
    tick(600)
    H.expect(speed == 0 and msg == false, "then the game stands still")
    speed = 1; tick()
    H.expect(speed == 1, "started again by the player: left running")
    speed = 0; UI.close("closed")
    H.expect(speed == 1 and msg == true, "closed: it runs again")
    modOpts.pause.key = false
    -- (v0.2.112) the panel beside it, and your hands (HN_SidePanel, HN_Hands)
    package.loaded["TimedActions/ISBaseTimedAction"], package.loaded["TimedActions/ISInventoryTransferUtil"] = true, true
    local queue, stopped = {}, 0
    ISBaseTimedAction = class("ISBaseTimedAction")
    function ISBaseTimedAction.new(self, chr) return setmetatable({ character = chr }, { __index = self }) end
    function ISBaseTimedAction:setActionAnim(a) self.played = a end
    function ISBaseTimedAction:setOverrideHandModels() end
    function ISBaseTimedAction:getJobDelta() return 0.5 end
    function ISBaseTimedAction:stop() stopped = stopped + 1 end
    function ISBaseTimedAction:perform() end
    ISTimedActionQueue = { add = function(a) queue[#queue + 1] = a end }
    ISInventoryTransferUtil = { newInventoryTransferAction = function(_, item) return { moves = item } end }
    BodyPartType = { FromIndex = function(i) return i end, getDisplayName = function(i) return "Part " .. i end }
    Perks = { Doctor = "Doctor" }
    words.IGUI_health_Cut, words.IGUI_health_Severe = "Cut", "Severe"
    local getText1 = getText
    getText = function(k, a, b) local w = words[k] or k; if a ~= nil then w = string.gsub(w, "%%1", function() return a end) end if b ~= nil then w = string.gsub(w, "%%2", function() return b end) end return w end
    function ISUIElement:drawTextureScaledUniform(t, x, y, k) drawn[#drawn + 1] = { "pic", x, y, 0, 0, t } end
    getTexture = function(n) return { name = n, getHeightOrig = function() return 302 end } end
    local pocket, bag = {}, {}
    local mine = { getItems = function() return { size = function() return #pocket end, get = function(_, i) return pocket[i + 1] end } end, containsRecursive = function(_, x) return x.lost ~= true end }
    local function thing(name, more)
        local t = { getDisplayName = function() return name end, getFullType = function() return "Base." .. name end, IsInventoryContainer = function() return false end, isEquipped = function() return false end, isFavorite = function() return false end, getContainer = function() return mine end }
        for k, v in pairs(more or {}) do t[k] = v end
        return t
    end
    local me0 = me
    local dragging = false
    me = setmetatable({ isDraggingCorpse = function() return dragging end, getInventory = function() return mine end, getPerkLevel = function() return 2 end, isEquippedClothing = function(_, x) return x.worn == true end, faceThisObject = function() end, shouldBeTurning = function() return false end,
        SetVariable = function() end, reportEvent = function() end, playSound = function() return 7 end, getEmitter = function() return { isPlaying = function() return true end } end, stopOrTriggerSound = function() me0.hushed = true end, isTimedActionInstant = function() return false end }, { __index = me0 })
    body = H.java("IsoZombie", { getX = function() return 2 end, getY = function() return 1 end, getZ = function() return 0 end, getCurrentSquare = function() return H.java("IsoGridSquare", { isCanSee = function() return true end }) end })
    HN.RT.bodies.a, HN.RT.walk = body, {}
    local pat = { id = "a", female = true, hp = {} }
    HN.Store.get = function() return pat end
    HN.dist2 = function(a, b, c, d) return (a - c) * (a - c) + (b - d) * (b - d) end
    HN.Grudge = { key = function() return "me" end }
    HN.Health = { N = 17, now = function() return 0 end, advance = function() end, open = function(q) return q.cut and "cu" or nil, q.cut and 5 or nil end }
    HN.Treat = { TIMES = { bandage = { 120, 4 }, suture = { 150, 4 }, glasshand = { 300, 4 } }, SOUNDS = { bandage = "snd" } }
    local rag = { d = "Rag", item = thing("Rag") }
    local opts, wounds, doneWith, shows = nil, nil, nil, "hurt"
    opts = { [3] = { { kind = "bandage", i = 3, e = rag }, { kind = "unstitch", i = 3 } }, [5] = {} }
    HN.Tend = { REACH = 2, touch = function() return true end, yours = function() return { doc = 2 } end, status = function() return "Hurt" end, shows = function() return shows end,
        wounds = function(_, i) return pat.hp[i] ~= nil and { { key = "IGUI_health_Cut", how = i == 3 and "IGUI_health_Severe" or nil } } or {} end,
        options = function(_, i) return opts[i] or {} end,
        done = function(id, a) doneWith = a if a.fails then return false, "gone" end pat.hp[a.i] = { cut = true, ba = { l = 2 } } return true end }
    local takes = true
    HN.Give = { fromYou = function(id, _, it) if takes then for i, x in ipairs(pocket) do if x == it then table.remove(pocket, i) break end end return true, nil, 0.9 end return false, "nouse", 0 end }
    local told = {}
    Talk.tell = function(_, t) told[#told + 1] = t end
    local Side = require "HumanNature/HN_SidePanel"
    HN.SidePanel = Side
    HaloTextHelper = { addBadText = function() end }
    local function tap(win, x, y) win:onMouseDown(x, y) win:onMouseUp(x, y) end
    local function rtap(win, x, y) win:onRightMouseDown(x, y) win:onRightMouseUp(x, y) end
    local Hands = HN.Hands
    tick(); UI.ask()
    pat.hp[3], pat.hp[5] = { cut = true }, { cut = true, ba = { l = 2 } }
    Talk.panelHook("a", "medical")
    H.expect(#queue == 1 and queue[1].anim == "MedicalCheck" and queue[1].maxTime == 145 and Side.open == nil, "to see their wounds you look them over first, for as long as in the game")
    local act = queue[1]
    H.expect(act:isValid() == true and act:waitToStart() == false, "(beside them)")
    act:start(); act:perform()
    local sw = Side.win
    H.expect(Side.open ~= nil and uiManager[sw] and Side.open.kind == "medical" and sw.title == "Wounds: Stranger", "then the panel shows")
    local function list() local o = {} for _, x in ipairs(sw.rows) do o[#o + 1] = x.t .. ":" .. x.text end return table.concat(o, "|") end
    H.expect(list() == "part:Part 2|wound:Cut (Severe)|do:ContextMenu_Bandage: Rag|do:ContextMenu_Remove_Stitch|part:Part 4|wound:Cut", "the worst part first, open, with what can be done (" .. list() .. ")")
    H.expect(sw.x == w.x + w.width + 8 and sw.y + sw.height == w.y + w.height, "beside the talk window, the bottom edges in line")
    for i, id in ipairs({ "sleek", "vanilla", "cleanui" }) do
        modOpts.look.key = i; tick()
        H.expect(sw.lookId == id, id .. ": the panel too")
        sw.sel = 3; drawn = {}; sw:prerender()
        local n, out = 0, nil
        for _, d in ipairs(drawn) do
            if d[1] == "pic" then n = n + 1 elseif d[2] < 0 or d[3] < 0 or d[2] > sw.width or d[3] > sw.height or (d[1] ~= "text" and (d[2] + d[4] > sw.width or d[3] + d[5] > sw.height)) then out = d[1] .. " " .. tostring(d[4]) end
        end
        H.expect(n == 4 and out == nil and not HN.disabled["side.draw"], id .. ": the figure, its outline, two hurt parts; and nothing outside it (" .. n .. ", " .. tostring(out) .. ")")
    end
    modOpts.look.key = 1; tick()
    hot = 0; sw.sel = 3; drawn = {}; sw:prerender()
    for _, d in ipairs(drawn) do if d[1] == "rect" and d[7] == 0.886 then hot = hot + 1 end end
    H.expect(hot == 1, "ember on the one thing you are about to do")
    w:onMouseDown(20, 20); w:onMouseMove(-100, -50); w:onMouseUp(20, 20)
    H.expect(sw.x == w.x + w.width + 8 and sw.y + sw.height == w.y + w.height, "the talk window is dragged: the panel comes along")
    w:onMouseDown(20, 20); w:onMouseMove(5000, 0); w:onMouseUp(20, 20)
    H.expect(sw.x + sw.width == w.x - 8, "no room on the right: on the left")
    modOpts.place.click(); tick()
    -- one treatment
    local function rowPoint(i) return sw.L.listX + 10, sw.L.listY + (i - 1) * sw.L.step + 3 end
    tap(sw, rowPoint(5))
    H.expect(Side.open.part == 5 and list() == "part:Part 2|wound:Cut (Severe)|part:Part 4|wound:Cut|wound:Nothing on you for this.", "another part: that one opens; nothing for it, and it says so")
    tap(sw, rowPoint(1))
    queue = {}
    tap(sw, rowPoint(3))
    H.expect(#queue == 1 and queue[1].what == "treat" and queue[1].maxTime == 112 and queue[1].things[1] == rag.item, "a treatment picked: the game's time for it, less for your First Aid")
    act = queue[1]
    tap(sw, rowPoint(4))
    H.expect(#queue == 1, "one at a time")
    act:start()
    H.expect(act.played == "Loot" and Hands.busy("a") and UI.handsBusy(), "with the move the game has for treating somebody")
    rag.item.lost = true
    H.expect(act:isValid() == false, "the rag gone: it can't go on")
    rag.item.lost = nil
    act:perform()
    H.expect(doneWith == opts[3][1] and told[#told] == "treated" and not Hands.busy() and me0.hushed, "done: they say so, and its sound stops")
    tap(sw, rowPoint(1)) -- (shut)
    -- broken off
    pat.hp[3] = { cut = true }; Side.open.part = 3; Side.again(); queue = {}; doneWith = nil
    local row = 1
    for i, x in ipairs(sw.rows) do if x.t == "do" then row = i break end end
    tap(sw, rowPoint(row)); act = queue[1]; act:start(); act:stop()
    H.expect(doneWith == nil and stopped == 1 and Side.open.doing == nil, "you walk off half way: nothing done, and you can start again")
    pat.hp = {}; shows = nil; tick(1100)
    H.expect(list() == "wound:Nothing left to patch up.", "all seen to: it says so, within a second")
    -- things in a bag come out first
    rag.item.getContainer = function() return bag end
    queue = {}
    Hands.treat(me, "a", { kind = "bandage", i = 3, e = rag }, { doc = 0 }, function() end)
    H.expect(#queue == 2 and queue[1].moves == rag.item, "something in a bag is taken out first")
    -- give
    pocket = { thing("Beans"), thing("Hat", { worn = true }), thing("Beans"), thing("Ring", { isFavorite = function() return true end }), thing("Apple") }
    Side.show("give", "a")
    H.expect(sw.title == "Hand over" and list() == "do:Apple|do:Beans (x2)", "what you have: not what you wear, nor a favourite (" .. list() .. ")")
    queue = {}
    tap(sw, rowPoint(2)); act = queue[1]
    H.expect(act.what == "hand" and act.maxTime == Hands.GIVE, "handed over")
    act:start(); act:perform()
    H.expect(told[#told] == "giftneed" and list() == "do:Apple|do:Beans", "taken gladly: one tin less")
    takes = false; queue = {}
    tap(sw, rowPoint(1)); queue[1]:start(); queue[1]:perform()
    H.expect(told[#told] == "nouse" and list() == "do:Apple|do:Beans", "not wanted: they say so, and it is still yours")
    pocket = {}; Side.again()
    H.expect(list() == "wound:You have nothing to give.", "nothing on you")
    pocket = {}
    for i = 1, 60 do pocket[i] = thing("Thing" .. i) end
    Side.again()
    H.expect(sw.L.rows < 60 and sw.height <= 1080 * Side.MOST_H + 1 and sw.y >= 0, "sixty things: scrolled, and no more than half the screen")
    sw:onMouseWheel(1)
    H.expect(sw.top == 2, "by the wheel")
    -- trade (v0.2.117, HN_TradePanel): two columns and one button
    do
        local ver, verdict, sealed, canYou = 1, "start", nil, true
        local beans, rope = { d = "Beans" }, { d = "Rope" }
        local shelf = { { key = "b", name = "Beans", items = { beans, { d = "Beans" }, { d = "Beans" } } }, { key = "r", name = "Rope", items = { rope } } }
        HN.Carry = { version = function() return ver end, read = function(it) return { d = it:getDisplayName() } end }
        HN.Moment = {}
        HN.Trade = { MOST = 20, theirs = function() return shelf end, weigh = function() return { verdict = verdict } end, youCan = function() return canYou end,
            seal = function(_, _, a, b) sealed = { a, b } if verdict == "short" then return nil, "short" end return verdict, { forced = false } end }
        local w0, m0, t0 = Talk.wording, Talk.manner, Talk.text
        Talk.wording, Talk.manner, Talk.text = function(x) return x end, function() return "plain" end, function(k) return k .. " and then some more words to go round the corner" end
        package.loaded["HumanNature/HN_TradePanel"] = nil
        local TP = require "HumanNature/HN_TradePanel"
        pocket = { thing("Water"), thing("Water"), thing("Pencil") }
        Side.show("trade", "a")
        local tw = Side.win
        H.expect(Side.open ~= nil and Side.open.kind == "trade" and uiManager[tw] and tw ~= sw and #tw.cols[1] == 2 and #tw.cols[2] == 2, "the swap panel: your things on one side, theirs on the other")
        H.expect(tw.x == w.x + w.width + 8 or tw.x + tw.width == w.x - 8, "beside the talk window")
        for i, id in ipairs({ "sleek", "vanilla", "cleanui" }) do
            modOpts.look.key = i; tick(1100)
            drawn = {}; tw:prerender()
            local out = nil
            for _, d in ipairs(drawn) do if d[2] < 0 or d[3] < 0 or d[2] > tw.width or d[3] > tw.height or (d[1] ~= "text" and (d[2] + d[4] > tw.width or d[3] + d[5] > tw.height)) then out = d[1] end end
            H.expect(tw.lookId == id and #drawn > 8 and out == nil and not HN.disabled["trade.draw"], id .. ": drawn, and nothing outside it (" .. tostring(out) .. ")")
        end
        modOpts.look.key = 1; tick(1100)
        local function hots() hot = 0; drawn = {}; tw:prerender(); for _, d in ipairs(drawn) do if d[1] == "rect" and d[7] == 0.886 then hot = hot + 1 end end return hot end
        local function at(c, i) return (c == 1 and tw.L.leftX or tw.L.rightX) + 5, tw.L.listY + (i - 1) * tw.L.step + 3 end
        H.expect(hots() == 0, "nothing agreed: no ember anywhere")
        tap(tw, at(1, 2)); tap(tw, at(2, 1)); tap(tw, at(2, 1))
        local a, b = TP.offer(Side.open)
        H.expect(#a == 1 and a[1].item:getDisplayName() == "Water" and #b == 2 and tw.cols[2][1].tail == "2 of 3", "a click: one of it; again: one more")
        rtap(tw, at(2, 1))
        H.expect(#select(2, TP.offer(Side.open)) == 1, "the right button: one back")
        tap(tw, at(2, 1)); tap(tw, at(2, 1)); tap(tw, at(2, 1))
        H.expect(#select(2, TP.offer(Side.open)) == 0, "past the last of them: none")
        tap(tw, at(2, 1))
        verdict = "short"; tw:fill(); queue = {}
        local bx, by = tw.L.pad + 5, tw.L.btnY + 3
        tap(tw, bx, by)
        H.expect(#queue == 0 and hots() == 0 and string.find(tw.mind[1], "swapshort", 1, true) ~= nil and #tw.mind <= 2, "too little: they say so, and the button does nothing")
        verdict = "fair"; canYou = false; tw:fill()
        H.expect(hots() == 0 and Side.open.ready == false, "more than you can carry: not that either")
        canYou = true; tw:fill()
        H.expect(hots() == 1, "agreed: ember on the button, and only there")
        tap(tw, bx, by)
        H.expect(#queue == 1 and queue[1].what == "swap" and #queue[1].things == 1 and Side.open.doing == true, "pressed: you hand it over")
        tap(tw, at(2, 2))
        H.expect(#select(2, TP.offer(Side.open)) == 1, "(nothing changes while your hands are at it)")
        queue[1]:start(); queue[1]:perform()
        H.expect(sealed ~= nil and #sealed[1] == 1 and #sealed[2] == 1 and told[#told] == "swapdone" and #TP.offer(Side.open) == 0 and Side.open.doing == nil, "done: they say so, and the panel is empty for the next one")
        shelf = { shelf[2] }; ver = 2; tick(1100)
        H.expect(#tw.cols[2] == 1, "something of theirs is gone: seen within a second")
        tap(tw, tw.L.w - 4, tw.L.headY + 2)
        H.expect(Side.open == nil and UI.open == "a", "its cross closes it, and the talk goes on")
        -- with a controller (v0.2.124, HN_Pad)
        package.loaded["ISUI/ISButtonPrompt"] = true
        local prompts, busyButton = {}, nil
        ISButtonPrompt = { getBestInteractButtonAction = function(p) p.aPrompt = busyButton end, setButtonBindingPrompt = function(p, _, text, fn) p.aPrompt, p.aFunc = text, fn end }
        CharacterJoypadButtonBinding = { Interact = "i" }
        local focused, realFocus, realState = nil, setJoypadFocus, JoypadState
        setJoypadFocus = function(_, x) focused = x end
        getJoypadFocus = function() return focused end
        JoypadState = { players = { {} } }
        me.getVehicle = function() return nil end
        package.loaded["HumanNature/HN_Pad"] = nil
        local Pad = require "HumanNature/HN_Pad"
        shelf = { { key = "b", name = "Beans", items = { beans, { d = "Beans" } } }, { key = "r", name = "Rope", items = { rope } } }; ver = 9
        Side.show("trade", "a")
        local w3 = Side.win
        H.expect(focused == w3 and w3.hotC == 1 and w3.hotI == 1, "with a controller the panel takes it, and its first row")
        w3:onJoypadDirRight(); w3:onJoypadDown("A"); w3:onJoypadDown("A")
        H.expect(#select(2, TP.offer(Side.open)) == 2, "right: their column; A twice: two of it")
        w3:onJoypadDown("X")
        H.expect(#select(2, TP.offer(Side.open)) == 1, "X: one back")
        w3:onJoypadDirDown(); w3:onJoypadDirDown()
        H.expect(w3.hotC == 3, "past the last row: the Swap button")
        w3:onJoypadDirUp()
        H.expect(w3.hotC == 2 and w3.hotI == 2, "and back up")
        w3:onJoypadDown("LB")
        H.expect(focused == w, "LB: back to the talk window, the panel still there")
        w:onJoypadDown("RB")
        H.expect(focused == w3, "RB: over to it again")
        w3:onJoypadDown("B")
        H.expect(Side.open == nil and focused == w and UI.open == "a", "B: closed, and the talk has the controller")
        pocket = { thing("Water"), thing("Apple") }
        Side.show("give", "a")
        local w4 = Side.win
        H.expect(focused == w4 and w4.sel == 1, "a list: the first row")
        w4:onJoypadDirDown(); H.expect(w4.sel == 2, "down")
        w4:onJoypadDirDown(); H.expect(w4.sel == 1, "round to the first")
        queue = {}; w4:onJoypadDown("A")
        H.expect(#queue == 1, "A: handed over")
        queue[1]:start(); queue[1]:stop()
        H.expect(string.find(w.footL, "LB", 1, true) ~= nil, "with a panel open the foot of the talk says what its buttons do")
        w.activeWhilePaused = w.activeWhilePaused == true and w4.activeWhilePaused == true
        H.expect(w.activeWhilePaused, "the buttons of all of them work with the clock stopped")
        JoypadState.players[1].activeWhilePaused = true
        UI.close("closed")
        H.expect(focused == nil and Side.open == nil and JoypadState.players[1].activeWhilePaused == nil, "the talk ends with a panel open: the controller is yours again")
        tick(); UI.ask()
        w:fill()
        H.expect(string.find(w.footL, "A:", 1, true) ~= nil, "what the buttons do stands at the foot of the window")
        -- in the street
        local open0, who0, why0 = UI.open, UI.who, UI.whoWhy
        UI.open, UI.who, UI.whoWhy = nil, "a", nil
        local pr = setmetatable({ player = 0 }, { __index = ISButtonPrompt })
        pr:getBestInteractButtonAction("N")
        H.expect(pr.aPrompt == words.IGUI_HN_chip_talk and pr.aFunc == Pad.talk, "facing a survivor: the interact button says Talk")
        busyButton = "Open door"; HN.RT.bodies.a = H.java("IsoZombie", { getX = function() return me:getX() + 3 end, getY = function() return me:getY() end })
        pr:getBestInteractButtonAction("N")
        H.expect(pr.aPrompt == "Open door", "a door, and they stand further off: the door")
        HN.RT.bodies.a = body
        UI.whoWhy = "busy"; busyButton = nil; pr:getBestInteractButtonAction("N")
        H.expect(pr.aPrompt == nil, "somebody who can't talk now: nothing")
        UI.open, UI.who, UI.whoWhy = open0, who0, why0
        setJoypadFocus, JoypadState = realFocus, realState
        Talk.wording, Talk.manner, Talk.text = w0, m0, t0
    end
    Side.show("give", "a")
    pocket = {}
    for i = 1, 60 do pocket[i] = thing("Thing" .. i) end
    Side.again()
    -- v0.2.124: what fresh eyes found
    do
        queue = {}
        sw:onMouseUp(rowPoint(2))
        H.expect(#queue == 0, "something dragged here and let go over a row: that row is not handed over")
        sw:onMouseDown(rowPoint(2)); sw:onMouseUp(rowPoint(3))
        H.expect(#queue == 0, "pressed on one, let go on another: neither")
        dragging = true; tap(sw, rowPoint(2))
        H.expect(#queue == 0 and Side.open.doing == nil, "dragging a body: nothing is begun, and the panel is not stuck")
        dragging = false; tap(sw, rowPoint(2))
        H.expect(#queue == 1, "let go of it, and they work again")
        queue[1]:start(); queue[1]:stop()
        local mx, my = mouse.x, mouse.y
        local function embers(win) local n = 0 drawn = {} win:prerender() for _, d in ipairs(drawn) do if d[1] == "rect" and d[7] == 0.886 then n = n + 1 end end return n end
        mouse.x, mouse.y = sw.x + 5, sw.y + 5
        H.expect(embers(w) == 0, "a panel open and the mouse on it: no reply in the third colour")
        mouse.x, mouse.y = w.x + 5, w.y + 5
        H.expect(embers(w) == 1, "back over the talk: the reply again")
        mouse.x, mouse.y = mx, my
        -- small screens: the talk and the panel, side by side
        local core0 = getCore
        for _, size in ipairs({ { 1280, 720 }, { 1920, 1080 }, { 2560, 1440 } }) do
            getCore = function() local c = core0() return setmetatable({ getScreenWidth = function() return size[1] end, getScreenHeight = function() return size[2] end }, { __index = c }) end
            for _, kind in ipairs({ "give", "medical" }) do
                w:fill(); Side.again(); sw:place()
                local apart = sw.x >= w.x + w.width or sw.x + sw.width <= w.x
                H.expect(apart and sw.x >= 0 and sw.x + sw.width <= size[1] and w.x >= 0 and w.x + w.width <= size[1], size[1] .. " wide: neither covers the other (" .. w.x .. "+" .. w.width .. ", " .. sw.x .. "+" .. sw.width .. ")")
                break
            end
            local L0 = sw.L.w
            sw.L.w = math.floor(size[1] * 0.42); w:place()
            H.expect((sw.x >= w.x + w.width or sw.x + sw.L.w <= w.x) and sw.x + sw.L.w <= size[1], size[1] .. " wide, and a panel as wide as the swap: the talk moves over")
            sw.L.w = L0
        end
        getCore = core0
        local function mark() drawn = {} w:prerender() for _, d in ipairs(drawn) do if d[1] == "rect" and d[2] == w.L.w - 3 then return true end end return false end
        local rows = w.L.rows
        H.expect(mark() == (#w.picks > rows), "all replies in sight: no mark")
        w.L.rows = math.max(1, #w.picks - 1)
        H.expect(#w.picks > 1 and mark(), "one out of sight: a mark says there is more")
        w.L.rows = rows
        w:fill(); sw:place()
    end
    -- the clock
    modOpts.pause.key = true; speed = 1; UI.wasPaused = false; UI.openAt, UI.workAt = clock, nil; tick(1000)
    H.expect(speed == 0, "(paused while talking)")
    tap(sw, rowPoint(1))
    H.expect(speed == 1, "the option to pause: it runs on while you do something with your hands")
    queue[#queue]:start(); tick(1000)
    H.expect(speed == 1, "till it is done")
    queue[#queue]:perform(); tick(1000)
    H.expect(speed == 0, "and stands still again after")
    modOpts.pause.key = false
    -- closing
    tap(sw, sw.L.w - 4, sw.L.headY + 2)
    H.expect(Side.open == nil and uiManager[sw] == nil and UI.open == "a", "its own cross closes it, and the talk goes on")
    Side.show("give", "a"); UI.close("closed")
    H.expect(Side.open == nil and uiManager[sw] == nil, "the talk ends: so does the panel")
    Side.show("give", "a")
    H.expect(Side.open == nil, "never without a talk")
    getText, me = getText1, me0
    HN.RT.walk = {}
    speed = 4
    tick(); UI.ask()
    H.expect(UI.open == "a" and speed == 1, "a talk begun on fast forward: back to the ordinary pace")
    UI.close("closed"); tick()
    MainScreen.instance = { isReallyVisible = function() return true end }
    H.fire("OnKeyPressed", 20)
    H.expect(UI.open == nil, "the key with the game's menu up: nothing")
    MainScreen.instance = nil
    speed = 1
    -- a body the portrait won't take, and a fault in the drawing
    tick(); faceBreaks = true; UI.ask()
    H.expect(UI.open == "a" and w.faceOf == nil and w.face.visible == false, "no portrait to be had: the window opens without")
    HN.disabled["talkui.draw"] = true
    w:prerender()
    H.expect(UI.open == nil and Talk.held.a == nil, "a window that can't be drawn is closed, and they are let go")
    HN.disabled["talkui.draw"], HN.disabled["talkui.character"], faceBreaks = nil, nil, false
    tick(); UI.ask()
    H.fire("OnResolutionChange")
    H.expect(UI.open == "a", "the screen changes: it is laid out again")
    newWorld()
    H.expect(UI.open == nil and UI.win == nil and UI.prompt == nil, "another world: nothing of the old one")
    -- the name as you point at somebody (v0.2.108, HN_NameTag)
    isoToScreenX = function(_, x, y, z) return x * 10 end
    isoToScreenY = function(_, x, y, z) return y * 10 end
    local zoom, mx, my = 1, 0, 0
    local core0 = getCore
    getCore = function() return H.java("Core", { getScreenWidth = function() return scrW end, getScreenHeight = function() return scrH end, getZoom = function() return zoom end }) end
    getMouseX = function() return mx end
    getMouseY = function() return my end
    function ISUIElement:setWantMouseEvents(v) self.takesMouse = v end
    function ISUIElement:backMost() end
    local function bodyAt(x, y, see) return H.java("IsoZombie", { getX = function() return x end, getY = function() return y end, getZ = function() return 0 end, isDead = function() return false end,
        getCurrentSquare = function() return H.java("IsoGridSquare", { isCanSee = function() return see ~= false end }) end }) end
    HN.Body = { isAlive = function(b) return not b:isDead() end }
    HN.RT.bodies = { a = bodyAt(3, 40) }
    me = H.java("IsoPlayer", { getX = function() return 1 end, getY = function() return 40 end, getZ = function() return 0 end, isDead = function() return false end, isAsleep = function() return asleep end,
        getVehicle = function() return inCar end, getForwardDirectionX = function() return 1 end, getForwardDirectionY = function() return 0 end })
    local newWorld2
    Events.OnGameStart = { Add = function(f) newWorld2 = f end }
    local Tag = require "HumanNature/HN_NameTag"
    mx, my = 30, 340 -- (60 above their feet: their chest)
    tick()
    H.expect(Tag.who == "a" and Tag.text == "Stranger" and uiManager[Tag.box] and Tag.box.takesMouse == false, "pointing at a stranger two tiles off: Stranger; and the tag takes no clicks")
    Tag.box:prerender()
    H.expect(Tag.box.y + Tag.box.height == 400 - Tag.HIGH - Tag.OVER and math.abs(Tag.box.x + Tag.box.width / 2 - 30) <= 1 and not HN.disabled["nametag.draw"], "over their head")
    mx = 90; tick()
    H.expect(Tag.who == nil and uiManager[Tag.box] == nil, "the mouse off them: gone")
    mx, my = 30, 420; tick()
    H.expect(Tag.who == nil, "below their feet is not on them")
    mx, my, zoom = 30, 340, 3; tick()
    H.expect(Tag.who == nil, "zoomed out a person is smaller")
    zoom = 1
    known.a = true; tick()
    H.expect(Tag.text == "Mara Hale", "somebody whose name you know: that")
    HN.RT.bodies = { a = bodyAt(3, 60) }; my = 540; tick()
    H.expect(Tag.text == "Mara Hale", "20 tiles off too")
    known.a = nil; tick()
    H.expect(Tag.who == nil, "a stranger that far off: nothing")
    known.a = true
    HN.RT.bodies = { a = bodyAt(3, 60, false) }; tick()
    H.expect(Tag.who == nil, "nobody you can't see")
    HN.RT.bodies = { a = bodyAt(3, 40), b = bodyAt(4.5, 40) }; known = {}; mx, my = 44, 340; tick()
    H.expect(Tag.who == "b", "two side by side: the one the mouse is more on")
    HN.RT.bodies = {}; tick()
    H.expect(Tag.who == nil, "nobody in the world: nothing")
    HN.RT.bodies = { a = bodyAt(3, 40) }; mx = 30; tick()
    H.expect(Tag.who == "a", "(there again)")
    UI.ask(); tick()
    H.expect(UI.open == "a" and Tag.who == nil, "not while you talk")
    UI.close("closed")
    newWorld2()
    H.expect(Tag.box == nil and Tag.who == nil, "another world: nothing of the old one")
    getCore = core0
    local bad = nil
    for k in pairs(HN.disabled) do if string.find(k, "talkui", 1, true) or string.find(k, "nametag", 1, true) or string.find(k, "side", 1, true) or string.find(k, "hands", 1, true) or string.find(k, "options", 1, true) then bad = k end end
    H.expect(bad == nil, "nothing failed along the way (" .. tostring(bad) .. ")")
    getTextManager, getCore, getText, getModStorage, UIManager, getSpecificPlayer, HN.now = realFont, realCore, realGetText, realStore, realUI, realPlayer, realNow
end)()

H.done()
