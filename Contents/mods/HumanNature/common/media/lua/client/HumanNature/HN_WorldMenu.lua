require "HumanNature/HN_Core"
require "HumanNature/HN_Settings"
require "HumanNature/HN_SetupMenu"
require "HumanNature/HN_AlifeScreen"

local HN = HumanNature
local Settings, Setup, Win = HN.Settings, HN.SetupMenu, HN.AlifeScreen.Win

local WM = { win = nil }
HN.WorldMenu = WM
WM.PAGE = 7
WM.ALIFE = "ProjectALifeNPCs"
WM.OURS = "HumanNature"
local function T(k, ...) return getText("IGUI_HNB_world_" .. k, ...) end

function WM.worlds()
    local out = {}
    for _, k in ipairs(getFullSaveDirectoryTable()) do
        local e = { path = k, key = Settings.key(k) }
        if e.key ~= nil then
            e.name, e.when = string.match(e.key, "/(.*)$"), ""
            pcall(function() e.when = tostring(getLastPlayedDate(k)) end)
            pcall(function()
                local info = getSaveInfo(k)
                local mods = info.activeMods
                e.old = tonumber(info.worldVersion) ~= nil and tonumber(info.worldVersion) < IsoWorld.getWorldVersion()
                if mods ~= nil then e.alife, e.ours = mods:isModActive(WM.ALIFE) == true, mods:isModActive(WM.OURS) == true end
            end)
            out[#out + 1] = e
        end
    end
    return out
end

local function pad(w)
    local p = JoypadState ~= nil and JoypadState.getMainMenuJoypad ~= nil and JoypadState.getMainMenuJoypad() or nil
    if p ~= nil then p.focus = w updateJoypadFocus(p) end
end
function WM.show(texts, rows)
    local m = MainScreen.instance
    if WM.win == nil then
        local w = Win:new()
        w:initialise()
        w:addToUIManager()
        WM.win = w
        m.bottomPanel:setVisible(false)
    end
    WM.win:fill(texts, rows, T("title"), WM.does)
    WM.win:bringToTop()
    pad(WM.win)
end
local function away()
    local w = WM.win
    WM.win = nil
    if w ~= nil then w:setVisible(false) w:removeFromUIManager() end
end
function WM.close()
    away()
    local m = MainScreen.instance
    if m == nil then return end
    m.bottomPanel:setVisible(true)
    pad(m)
end

function WM.list(from)
    WM.from = from or 1
    local l, rows = WM.all, {}
    for i = WM.from, math.min(#l, WM.from + WM.PAGE - 1) do
        local e = l[i]
        rows[#rows + 1] = { "w" .. i, e.name .. "  (" .. e.when .. ")" .. (e.alife and "  " .. T("tag_alife") or e.ours and "  " .. T("tag_ours") or "") }
    end
    if #l > WM.PAGE then rows[#rows + 1] = { "more", T("more") } end
    rows[#rows + 1] = { "close", T("close") }
    WM.show({ #l > 0 and T("which") or T("nothing") }, rows)
end
function WM.open()
    local m = MainScreen.instance
    if m == nil or m.inGame or Setup.screen ~= nil or WM.win ~= nil then return false end
    WM.all, WM.world = WM.worlds(), nil
    WM.list()
    return true
end
function WM.choose(e)
    WM.world = e
    away()
    local v = Settings.notes()[e.key] or Settings.defaults()
    if not Setup.borrow({ v = v, title = e.name, sub = T(e.ours and "sub_ours" or "sub"), where = T("where"), done = function(got)
        if got == nil then return WM.list(WM.from) end
        WM.v = got
        WM.copy()
    end }) then WM.close() end
end
function WM.copy()
    WM.before = {}
    for _, k in ipairs(getFullSaveDirectoryTable()) do WM.before[Settings.key(k) or k] = true end
    WM.show({ T("copy", WM.world.name), T("copy_how", WM.world.name), WM.world.old and T("old", WM.world.name) or nil }, { { "folder", T("folder") }, { "copied", T("copied") }, { "back", T("back") } })
end
function WM.copied()
    for _, k in ipairs(getFullSaveDirectoryTable()) do
        local key = Settings.key(k)
        if key ~= nil and not WM.before[key] then return WM.ready(string.match(key, "/(.*)$")) end
    end
    WM.show({ T("no_copy", WM.world.name) }, { { "folder", T("folder") }, { "copied", T("look_again") }, { "elsewhere", T("elsewhere") }, { "back", T("back") } })
end
function WM.ready(copy)
    if not Settings.leave(WM.world.key, WM.v) then return WM.show({ T("failed") }, { { "close", T("close") } }) end
    local e = WM.world
    local texts = { copy ~= nil and T("found", copy) or T("trust"), T("ready", e.name) }
    texts[3] = e.alife and T("mods_alife", e.name) or not e.ours and T("mods", e.name) or nil
    WM.show(texts, { { "load", T("load") }, { "close", T("close") } })
end
function WM.does(what)
    HN.tryOnce("worldmenu." .. what, function()
        local i = tonumber(string.match(what, "^w(%d+)$"))
        if i ~= nil then WM.choose(WM.all[i])
        elseif what == "more" then WM.list(WM.from + WM.PAGE <= #WM.all and WM.from + WM.PAGE or 1)
        elseif what == "folder" then showFolderInDesktop(getAbsoluteSaveFolderName(string.match(WM.world.key, "^([^/]+)/")))
        elseif what == "copied" then WM.copied()
        elseif what == "elsewhere" then WM.ready(nil)
        elseif what == "back" then WM.choose(WM.world)
        elseif what == "load" then
            WM.close()
            local m = MainScreen.instance
            m.loadOption.onMouseDown(m.loadOption, 0, 0)
        else WM.close() end
    end)
end

function WM.addLine()
    local m = MainScreen.instance
    if m == nil or m.inGame or m.hnWorld ~= nil or m.hnOption == nil then return false end
    local above = m.hnOption
    local h, y = above:getHeight(), above:getY() + above:getHeight()
    for _, c in pairs(m.bottomPanel:getChildren()) do if c ~= above and c:getY() >= y then c:setY(c:getY() + h) end end
    local o = ISLabel:new(above:getX(), y, h, T("menu"), 1, 1, 1, 1, UIFont.Large, true)
    o.internal = "HUMANNATUREWORLD"
    o:initialise()
    m.bottomPanel:addChild(o)
    o.onMouseDown = function() getSoundManager():playUISound("UIActivateMainMenuItem") HN.tryOnce("worldmenu.open", WM.open) end
    o.fade = UITransition.new()
    o.fade:setFadeIn(false)
    o.prerender = MainScreen.prerenderBottomPanelLabel
    local w = getTextManager():MeasureStringX(UIFont.Large, T("menu"))
    o:setWidth(math.max(above:getWidth(), w))
    m.maxMenuItemWidth = math.max(m.maxMenuItemWidth or 0, w)
    m.bottomPanel:setHeight(m.bottomPanel:getHeight() + h)
    m.hnWorld = o
    local gain = m.onGainJoypadFocus
    m.onGainJoypadFocus = function(self, p)
        gain(self, p)
        o:setJoypadFocused(false)
        for i = 1, #self.joypadButtonsY do if self.joypadButtonsY[i][1] == above then table.insert(self.joypadButtonsY, i + 1, { o }) break end end
    end
    return true
end
Events.OnMainMenuEnter.Add(function() WM.win = nil HN.tryOnce("worldmenu.line", WM.addLine) end)

return WM
