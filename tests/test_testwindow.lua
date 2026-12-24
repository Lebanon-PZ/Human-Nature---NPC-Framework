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

Keyboard = { KEY_K = 37, KEY_J = 36 }
UIFont = { Small = "small" }
-- the screen and the font, changeable: the window sizes itself from these
scrW, scrH, fontPx = 1920, 1080, 14
function getTextManager() return H.java("TextManager", {
    getFontHeight = function() return fontPx end,
    MeasureStringX = function(_, font, text) return math.floor(#text * fontPx / 2) end }) end
function getCore() return H.java("Core", { getScreenWidth = function() return scrW end, getScreenHeight = function() return scrH end }) end
function getKeyName(k) if k == 37 then return "K" elseif k == 36 then return "J" end return "?" end
local modOptionLoads = 0
PZAPI = { ModOptions = {
    create = function(_, id, name)
        bump("modOptions", id, name)
        return { addKeyBind = function(_, oid, oname, key)
            local o = { id = oid, key = key }
            o.getValue = function(self) return self.key end
            PZAPI.theOption = o
            return o
        end }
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
HN.RT.schedTest = function(p) bump("schedTest", p); return "SCHEDULER TEST: 9 of 9 OK" end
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
H.expect(rows == 121, "121 buttons (v0.2.104: the Living self-test and the Day test) (" .. rows .. ")")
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
    H.expect(#w.tabButtons == nTabs and nTabs == 13, "one tab per page, 13 pages (" .. #w.tabButtons .. ")")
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
    local low = Win.layout(1920, 420, 14, 16, sideW, colW, tabs, pageRows)
    local narrow = Win.layout(800, 1080, 14, 16, sideW, colW, tabs, pageRows)
    H.expect(big.wide and big.listX > big.pageX and big.listH >= Win.LIST_ROWS * big.rowH - big.rowH, "wide screen: the list is beside the buttons, full height")
    H.expect(low.wide and low.listH < big.listH and low.height <= 420, "low screen: the list gets shorter (" .. low.listH .. " < " .. big.listH .. ")")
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
H.expect(called("schedTest") == 1 and w.status.name == "Last: SCHEDULER TEST: 9 of 9 OK", "'Scheduler self-test' runs it and shows its verdict")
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
    MainScreen.instance = { delay = 200 }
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
    MainScreen.instance = { delay = 0 }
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
    Win.ACTIONS.shot = function() return "SCHEDULER TEST: 9 of 9 OK" end
    Win.ACTIONS.boom = function() busy = true end
    files[CMD], files[OUT] = "9 gun shot boom boom", nil
    fns.minute()
    advance(5)
    H.expect(lines(OUT)[2] == "STEP 1/4 | gun | FAIL | 4 s | errors +0" and lines(OUT)[3] == "    voice test 3 FAIL: the game lacks a clip" and lines(OUT)[4] == "    voice test 4 PASS: the next clip is there" and lines(OUT)[5] == "    VOICE TEST: 5 of 6 OK",
        "a self-test: each line with a word is kept, and the worst word stands (" .. tostring(lines(OUT)[2]) .. ")")
    advance(4)
    H.expect(lines(OUT)[6] == "STEP 2/4 | shot | PASS | 3 s | errors +0" and lines(OUT)[7] == "    SCHEDULER TEST: 9 of 9 OK", "a self-test that hands its last line back: read as well")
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

H.done()
